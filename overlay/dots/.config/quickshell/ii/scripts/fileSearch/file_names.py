#!/usr/bin/env python3
"""The launcher's file search from memory, with fd's answers.

For every word typed fd walked the whole home folder, two thirds of a second of processor time.
Here it walks once. After that the kernel (inotify) notes which folders change, and the next
search has fd read only those again. In between this sleeps, whatever happens on the disk.
In:  {"id": 7, "command": ["fd", OPTIONS…, PATTERN, FOLDER]}, one per line
Out: "= 7" and then a path per line, or "? 7" where fd itself has to be asked; a NUL after each
"""
import ctypes
import errno
import json
import os
import select
import struct
import sys
import threading
import time
from bisect import bisect_right
from itertools import accumulate

# An ignore file edited in place or a folder's new permissions are not reported here. A walk this
# often, beside the searches, catches up with those.
MAX_AGE = 2 * 3600
# From this many changed folders on, a whole walk is cheaper.
MAX_CHANGED = 1500
# Timestamps can be two seconds coarse. A folder this fresh may have changed since fd read it.
MARGIN_NS = 2_100_000_000
# Elsewhere folders can change without the kernel here hearing of it.
LOCAL = {b"ext2", b"ext3", b"ext4", b"btrfs", b"xfs", b"f2fs", b"tmpfs", b"bcachefs", b"zfs",
         b"overlay", b"vfat", b"exfat", b"ntfs3", b"ecryptfs"}
# What decides which names below a folder fd shows.
RULES = {b".gitignore", b".ignore", b".fdignore", b".git", b".jj"}

# From <linux/inotify.h>: created, deleted, moved in or out; folders only, no links followed.
WATCHED = 0x100 | 0x200 | 0x80 | 0x40 | 0x01000000 | 0x02000000
OVERFLOW, IGNORED, ISDIR = 0x4000, 0x8000, 0x40000000
EVENT = struct.Struct("iIII")

libc = ctypes.CDLL(None, use_errno=True)


class AskFd(Exception):
    """Nothing the names in memory can answer."""


def words_of(pattern):
    """The literal words in the launcher's `word.*word` pattern."""
    words, word, i = [], "", 0
    while i < len(pattern):
        if pattern[i] == "\\" and i + 1 < len(pattern) and not pattern[i + 1].isalnum():
            word += pattern[i + 1]
            i += 2
        elif pattern.startswith(".*", i):
            words.append(word)
            word = ""
            i += 2
        elif pattern[i] in "\\^$.|?*+()[]{}":
            raise AskFd("a real pattern")
        else:
            word += pattern[i]
            i += 1
    words.append(word)
    # Beyond ASCII, fd knows better which letters are the same.
    if not all(words) or not pattern.isascii():
        raise AskFd("letters")
    return words


def split_options(options):
    """The options that mean the same in every folder, and the excluded paths below the root."""
    plain, excluded, i = [], [], 0
    while i < len(options):
        value = options[i + 1] if i + 1 < len(options) else ""
        if options[i] in ("--absolute-path", "--hidden"):
            plain.append(options[i])
            i += 1
        elif options[i] == "--exclude" and "/" in value.rstrip("/"):
            if value.endswith("/") or set(value) & set("*?[]{}\\!"):
                raise AskFd(value)
            excluded.append(os.fsencode(value.strip("/")))
            i += 2
        elif options[i] in ("--color", "--threads", "--exclude") and value:
            plain += [options[i], value]
            i += 2
        else:
            raise AskFd(options[i])
    return plain, excluded


def mounts_at(root):
    """The mounts a walk of `root` meets."""
    root = os.fsencode(os.path.realpath(root)) + b"/"
    under, inside = None, []
    with open("/proc/self/mountinfo", "rb") as table:
        for line in table:
            fields = line.split()
            point = fields[4].decode("unicode_escape").encode("latin-1").rstrip(b"/") + b"/"
            mount = (fields[2], fields[3], point, fields[fields.index(b"-") + 1])
            if root.startswith(point) and (not under or len(point) >= len(under[2])):
                under = mount
            elif point.startswith(root):
                inside.append(mount)
    for mount in [under, *inside]:
        if mount and mount[3] not in LOCAL:
            raise AskFd(mount)
    return under, inside


def lines(entries):
    return b"".join([entry + b"\n" for entry in entries])


class Names:
    """Every name fd shows below a folder. Folders end in a slash."""

    def __init__(self, options, root):
        self.root = os.fsencode(root.rstrip("/") + "/")
        self.options, excluded = split_options(options)
        self.excluded = [self.root + path for path in excluded]
        self.walked = time.monotonic()
        self.names = {}
        self.watches, self.folders = {}, {}
        # Folders that may have changed before their watch was there, and those not to be opened.
        self.unsure, self.closed = set(), set()
        self.text = None
        self.notify = libc.inotify_init1(os.O_CLOEXEC | os.O_NONBLOCK)
        if self.notify < 0:
            raise OSError(ctypes.get_errno(), "inotify_init1")
        self.add([self.root])

    def __del__(self):
        if getattr(self, "notify", -1) >= 0:
            os.close(self.notify)

    def read(self, folders, *more):
        """What fd shows below `folders`, by the folder it is in."""
        found = {folder: [] for folder in folders}
        if not folders:
            return found
        reader, writer = os.pipe()
        command = ["fd", *self.options, *more, "--print0", ".", *folders]
        pid = os.posix_spawnp(command[0], command, os.environ,
                              file_actions=[(os.POSIX_SPAWN_DUP2, writer, 1)])
        os.close(writer)
        with open(reader, "rb") as pipe:
            paths = pipe.read().split(b"\0")
        os.waitpid(pid, 0)
        for path in paths:
            cut = path.rfind(b"/", 0, -1) + 1
            # A line break in a name would make two results of it.
            if cut and b"\n" not in path:
                found.setdefault(path[:cut], []).append(path[cut:])
        for path in self.excluded:
            for folder in [folder for folder in found if folder.startswith(path + b"/")]:
                del found[folder]
            folder, name = path[:path.rfind(b"/") + 1], path[path.rfind(b"/") + 1:]
            if folder in found:
                found[folder] = [entry for entry in found[folder] if entry.rstrip(b"/") != name]
        return found

    def add(self, trees):
        """Take in everything below some folders."""
        before = time.time_ns()
        found = self.read(trees)
        for parent, entries in list(found.items()):
            for entry in entries:
                if entry.endswith(b"/"):
                    found.setdefault(parent + entry, [])
        for folder, entries in found.items():
            self.names[folder] = lines(entries)
            if self.watch(folder) and self.changed_since(folder, before - MARGIN_NS):
                self.unsure.add(folder)

    def drop(self, folder):
        """Forget a folder and everything below it."""
        below = [folder]
        while below:
            folder = below.pop()
            if folder not in self.names:
                continue
            below += self.folders_in(folder)
            del self.names[folder]
            self.unsure.discard(folder)
            self.closed.discard(folder)
            watch = self.watches.pop(folder, None)
            if watch is not None and self.folders.get(watch) == folder:
                del self.folders[watch]
                libc.inotify_rm_watch(self.notify, watch)

    def folders_in(self, folder):
        return {folder + entry for entry in self.names[folder].split(b"\n") if entry.endswith(b"/")}

    def watch(self, folder):
        """Have the kernel note changes in a folder. False if it may not be opened."""
        watch = libc.inotify_add_watch(self.notify, folder, WATCHED)
        if watch < 0:
            if ctypes.get_errno() in (errno.ENOSPC, errno.ENOMEM):
                raise AskFd("no more watches")
            self.closed.add(folder)
            return False
        known = self.folders.get(watch, folder)
        if known != folder and os.path.exists(known) and os.path.samefile(known, folder):
            raise AskFd("a folder with two places")
        self.closed.discard(folder)
        self.folders[watch] = folder
        self.watches[folder] = watch
        return True

    @staticmethod
    def changed_since(folder, moment):
        try:
            return os.stat(folder).st_ctime_ns > moment
        except OSError:
            return True

    def events(self):
        """The folders whose entries changed, the folders in them that came or went, and those
        with other rules. None if there was more than the kernel keeps."""
        changed, others, ruled = set(), set(), set()
        while True:
            try:
                data = os.read(self.notify, 1 << 20)
            except BlockingIOError:
                return changed, others, ruled
            at = 0
            while at < len(data):
                watch, mask, _, size = EVENT.unpack_from(data, at)
                name = data[at + EVENT.size:at + EVENT.size + size].rstrip(b"\0")
                at += EVENT.size + size
                if mask & OVERFLOW:
                    return None
                folder = self.folders.get(watch)
                if folder is None:
                    continue
                if mask & IGNORED:
                    del self.folders[watch]
                    continue
                changed.add(folder)
                if mask & ISDIR:
                    others.add(folder + name + b"/")
                if name in RULES:
                    ruled.add(folder)

    def refresh(self):
        """Catch up with the disk. False if that takes a new walk."""
        news = self.events()
        if news is None:
            return False
        changed, others, ruled = news
        changed |= self.unsure
        changed.update([folder for folder in list(self.closed) if self.watch(folder)])
        if len(changed) > MAX_CHANGED:
            return False
        self.unsure.clear()
        for folder in others:
            self.drop(folder)
        changed = sorted(changed & self.names.keys())
        if not changed:
            return True
        self.text = None
        found = self.read(changed, "--max-depth", "1", "--threads", "1")
        trees = []
        for folder in changed:
            # Not if it went just now, with the folder it was in.
            if folder in self.names:
                known = self.folders_in(folder)
                self.names[folder] = lines(found[folder])
                present = self.folders_in(folder)
                for gone in known - present:
                    self.drop(gone)
                trees += present - self.names.keys()
        trees += [folder for folder in ruled if folder in self.names]
        tops = []
        for folder in sorted(trees):
            if not tops or not folder.startswith(tops[-1]):
                tops.append(folder)
        for folder in tops:
            self.drop(folder)
        self.add(tops)
        return True

    def search(self, words):
        """Paths whose name holds the words in this order; case counts from one capital on."""
        if self.text is None:
            self.paths = list(self.names)
            self.starts = list(accumulate(map(len, self.names.values()), initial=1))
            self.text = b"\n" + b"".join(self.names.values())
            self.plain = self.text.lower()
        first, *rest = [word.encode() for word in words]
        text = self.plain if words == [word.lower() for word in words] else self.text
        found = []
        at = text.find(first)
        while at >= 0:
            begin, end = text.rfind(b"\n", 0, at) + 1, text.find(b"\n", at)
            after = at + len(first)
            for word in rest:
                after = text.find(word, after, end)
                if after < 0:
                    break
                after += len(word)
            if after >= 0:
                folder = self.paths[bisect_right(self.starts, begin) - 1]
                found.append(folder + self.text[begin:end])
            at = text.find(first, end)
        return found


class Walk(threading.Thread):
    """A walk beside the searches."""

    def __init__(self, options, root):
        super().__init__(daemon=True)
        self.wanted = (options, root)
        self.names = None
        self.start()

    def run(self):
        os.nice(10)
        try:
            self.names = Names(*self.wanted)
        except (AskFd, OSError) as reason:
            print(f"file_names: no names: {reason!r}", file=sys.stderr)


class Search:
    # What is searched, its names, the walk for the next ones, and whether walks are of no use.
    wanted = names = walk = None
    hopeless = False

    def answer(self, command):
        *options, pattern, root = command[1:]
        words = words_of(pattern)
        split_options(options)
        if not root.strip("/"):
            raise AskFd("everything")
        place = os.stat(root)
        wanted = (options, root, place.st_dev, place.st_ino, mounts_at(root))
        if wanted != self.wanted:
            self.wanted, self.names, self.walk = wanted, None, None
            self.hopeless = False
        if self.walk and not self.walk.is_alive():
            self.names, self.walk = self.walk.names, None
            self.hopeless = self.names is None
        # Half caught up they are worth nothing, so they only stay if all of it worked.
        names, self.names = self.names, None
        if names and names.refresh():
            self.names = names
        old = not self.names or time.monotonic() - self.names.walked > MAX_AGE
        if old and not self.walk and not self.hopeless:
            self.walk = Walk(options, root)
        if not self.names:
            raise AskFd("no names yet")
        # A slash is in no name.
        return [] if any("/" in word for word in words) else self.names.search(words)

    def serve(self):
        waiting = b""
        while data := os.read(0, 1 << 16):
            waiting += data
            *requests, rest = waiting.split(b"\n")
            # Only the last word typed still matters.
            if not requests or select.select([0], [], [], 0)[0]:
                continue
            waiting = rest
            request = json.loads(requests[-1])
            try:
                reply = b"= %d\n" % request["id"] + b"\n".join(self.answer(request["command"]))
            except (AskFd, OSError) as reason:
                print(f"file_names: ask fd: {reason!r}", file=sys.stderr)
                reply = b"? %d" % request["id"]
            sys.stdout.buffer.write(reply + b"\0")
            sys.stdout.buffer.flush()


if __name__ == "__main__":
    Search().serve()

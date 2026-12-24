#!/usr/bin/env python3
"""Gives the running game the CPU first. services/GameMode.qml runs it while a game is open.

One JSON object per line on stdin: {"hold": bool, "game": [pid], "apps": [pid],
"keep": [pid], "launcher": [pid]}. It sleeps in between, and puts everything back when
stdin closes, however the shell ended. `recover` undoes what a killed run left.

No root: systemd puts the processes into scopes of the user's own manager. Their cgroup
files are written directly: `systemctl set-property` is a program per app on every alt-tab.
"""

import json
import os
import re
import signal
import subprocess
import sys
import time

CGROUPS = "/sys/fs/cgroup"
UID = os.getuid()
APPS = f"/user.slice/user-{UID}.slice/user@{UID}.service/app.slice"
STATE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{UID}"), "ii-game-mode", "held.json")

# Never slowed: what the desktop itself waits for, and sound.
SPARED = re.compile(r"dbus|dconf|portal|keyring|polkit|a11y|at-spi|pipewire|wireplumber|easyeffects|ydotool")
LAUNCHER_LIMIT = "10000 100000"  # a tenth of one core


def read(path):
    try:
        with open(path, "rb") as f:
            return f.read().decode(errors="replace")
    except OSError:
        return ""


def write(path, value):
    try:
        with open(path, "w") as f:
            f.write(value)
        return True
    except OSError:
        return False


class Processes:
    """Who is whose child, read once per change."""

    def __init__(self):
        self.parent, self.children = {}, {}
        for name in os.listdir("/proc"):
            if not name.isdigit():
                continue
            stat = read(f"/proc/{name}/stat")
            if not stat:
                continue
            pid, parent = int(name), int(stat.rpartition(")")[2].split()[1])
            self.parent[pid] = parent
            self.children.setdefault(parent, []).append(pid)

    def tree(self, pid):
        found, queue = set(), [pid] if pid in self.parent else []
        while queue:
            one = queue.pop()
            if one not in found:
                found.add(one)
                queue += self.children.get(one, [])
        return found

    def above(self, pid):
        found = {pid}
        while self.parent.get(pid, 0) > 1:
            pid = self.parent[pid]
            found.add(pid)
        return found


def prefix(pid):
    """The Wine prefix a process works in: a Proton game is many processes, few of them related."""
    found = dict(part.partition("=")[::2] for part in read(f"/proc/{pid}/environ").split("\0")
                 if part.startswith(("STEAM_COMPAT_DATA_PATH=", "WINEPREFIX=")))
    return found.get("STEAM_COMPAT_DATA_PATH") or found.get("WINEPREFIX") or ""


def cgroup(pid):
    return read(f"/proc/{pid}/cgroup").strip().partition("::")[2]


def unit(pid):
    """The unit right under app.slice that holds it, "" for one outside."""
    path = cgroup(pid)
    return path[len(APPS) + 1:].split("/")[0] if path.startswith(APPS + "/") else ""


def alive(pid):
    """Neither gone nor a zombie, which systemd cannot move."""
    return read(f"/proc/{pid}/stat").rpartition(")")[2].split()[:1] not in ([], ["Z"], ["X"])


def manager(method, signature, *args):
    return subprocess.run(["busctl", "--user", "call", "org.freedesktop.systemd1", "/org/freedesktop/systemd1",
                           "org.freedesktop.systemd1.Manager", method, signature, *map(str, args)],
                          capture_output=True, text=True).returncode == 0


def gather(name, pids):
    """Moves processes into the scope `name`, and makes it if it is not there."""
    path = f"{CGROUPS}{APPS}/{name}"
    for _ in range(3):  # one process that ends on the way fails the whole move
        outside = [pid for pid in pids if alive(pid) and unit(pid) != name]
        if not outside:
            return True
        if os.path.isdir(path):
            manager("AttachProcessesToUnit", "ssau", name, "", len(outside), *outside)
        else:
            # Delegate: systemd lets latecomers only into such a unit.
            # TimeoutStop: a scope's own 90 s would hold up a shutdown.
            manager("StartTransientUnit", "ssa(sv)a(sa(sv))", name, "fail", 4,
                    "PIDs", "au", len(outside), *outside, "Slice", "s", "app.slice",
                    "Delegate", "b", "true", "TimeoutStopUSec", "t", 5000000, 0)
        for _ in range(25):
            if all(unit(pid) == name or not alive(pid) for pid in outside):
                return True
            time.sleep(0.01)
    return False


class Hold:
    def __init__(self):
        self.was = {}  # cgroup file -> what it said before

    def save(self):
        os.makedirs(os.path.dirname(STATE), exist_ok=True)
        with open(STATE + ".new", "w") as f:
            json.dump(self.was, f)
        os.replace(STATE + ".new", STATE)

    def apply(self, wanted):
        """`wanted`: cgroup file -> value. What is no longer in it goes back."""
        new = {path: read(path).strip() for path in wanted if path not in self.was}
        gone = [path for path in self.was if path not in wanted]
        if new:
            self.was.update({path: value for path, value in new.items() if value})
            self.save()  # first, so that a kill from here on can be undone
        for path in gone:
            write(path, self.was.pop(path))
        for path in new:
            if path in self.was:
                write(path, wanted[path])
        if gone:
            self.save()

    def release(self):
        for path, value in self.was.items():
            write(path, value)
        self.was = {}
        if os.path.exists(STATE):
            os.remove(STATE)


def plan(ask, procs):
    """What the ask comes to: scopes to fill, then cgroup files to write."""
    ours = procs.above(os.getpid())  # the shell and Hyprland: a window of theirs is no app
    windows = {key: [pid for pid in ask.get(key, []) if pid in procs.parent and pid not in ours]
               for key in ("game", "apps", "keep", "launcher")}
    owners = set(windows["apps"]) | set(windows["keep"]) | set(windows["launcher"])

    scopes, taken = {}, set()
    for pid in windows["game"]:
        members = procs.tree(pid)
        home = prefix(pid)
        if home:
            members |= {p for p in procs.parent if prefix(p) == home}
        members -= owners | ours | taken
        taken |= members
        scopes[f"app-ii-game-{pid}.scope"] = members
    games = set(scopes)

    # An app the shell started sits in the login session, whose cgroup only root may set.
    for pid in dict.fromkeys(windows["launcher"] + windows["apps"]):
        if not unit(pid) and pid not in taken:
            members = {p for p in procs.tree(pid) - taken - ours - (owners - {pid}) if not unit(p)}
            taken |= members
            scopes[f"app-ii-{pid}.scope"] = members
    return windows, scopes, games


def files(ask, procs, windows, games):
    wanted = {}
    kept = set().union(*(procs.tree(pid) for pid in windows["keep"])) if windows["keep"] else set()
    spared = {unit(pid) for pid in kept} | games
    if ask.get("hold"):
        for name in games:
            wanted[f"{CGROUPS}{APPS}/{name}/cpu.weight"] = "10000"
        for entry in os.scandir(CGROUPS + APPS):
            if entry.name.endswith((".scope", ".service", ".slice")) and entry.name not in spared \
                    and not SPARED.search(entry.name):
                wanted[f"{entry.path}/cpu.idle"] = "1"
    for name in {unit(pid) for pid in windows["launcher"]} - games - {""}:
        wanted[f"{CGROUPS}{APPS}/{name}/cpu.max"] = LAUNCHER_LIMIT
    return wanted


def recover():
    try:
        left = json.loads(read(STATE) or "{}")
    except ValueError:
        left = {}
    hold = Hold()
    hold.was = {path: value for path, value in left.items() if path.startswith(CGROUPS + APPS + "/")}
    hold.release()


def say(**what):
    print(json.dumps(what), flush=True)


def main():
    recover()
    if len(sys.argv) > 1 and sys.argv[1] == "recover":
        return
    for one in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(one, lambda *_: sys.exit(0))
    if "cpu" not in read(f"{CGROUPS}{APPS}/cgroup.subtree_control").split():
        say(error="unsupported")
        return
    hold = Hold()
    try:
        for line in sys.stdin:
            ask = json.loads(line)
            procs = Processes()
            windows, scopes, games = plan(ask, procs)
            placed = [gather(name, members) for name, members in scopes.items() if members]
            hold.apply(files(ask, procs, windows, games))
            held = {pid for pid in windows["apps"] if f"{CGROUPS}{APPS}/{unit(pid)}/cpu.idle" in hold.was}
            say(held=len(held), limited=any(path.endswith("cpu.max") for path in hold.was),
                error="" if all(placed) else "partly")
    finally:
        hold.release()


if __name__ == "__main__":
    main()

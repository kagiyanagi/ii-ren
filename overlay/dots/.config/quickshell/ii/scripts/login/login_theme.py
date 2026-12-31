#!/usr/bin/env python3
"""The login screen: packs the shell's own QML into an SDDM theme, and puts it in place.

    login_theme.py build DIR        the theme, from this shell's files, into DIR
    login_theme.py status [DIR]     JSON: what SDDM shows, what is installed, what DIR holds
    login_theme.py sync             the look, as JSON on stdin, into the data folder
    login_theme.py install DIR [UID] (root) a built theme in place of the current one
    login_theme.py remove           (root) back to the theme that was there before

SDDM has no Quickshell, so a file in login/standins/ takes the place of the shell's file
at the same path; everything else is the shell's own, followed from login/Main.qml.
"""
import base64
import configparser
import hashlib
import json
import os
import pwd
import grp
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

SHELL = Path(__file__).resolve().parents[2]
NAME = "ii-ren"
# A check runs all of this in a folder of its own.
ROOT = Path(os.environ.get("II_LOGIN_ROOT", "/"))
THEMES = ROOT / "usr/share/sddm/themes"
CONFIGS = [ROOT / "usr/lib/sddm/sddm.conf.d", ROOT / "etc/sddm.conf.d"]
MAIN_CONFIG = ROOT / "etc/sddm.conf"
OUR_CONFIG = ROOT / "etc/sddm.conf.d/zz-ii-ren.conf"
DATA = ROOT / "var/lib/ii-ren-login"
# A file name says nothing about what is in it, and SDDM's user reads all of these.
VIDEO_LIMIT = 256 * 1024 * 1024
IMAGE_LIMIT = 64 * 1024 * 1024


# ── The theme, from the shell's files ───────────────────────────────────────

STANDINS = "login/standins"
# The apps' tokens-only copies: no hyprctl, no wallpaper sampling, no services.
APP_COPIES = {"modules/common/Appearance.qml", "modules/common/WeatherIcons.qml"}
IMPORT = re.compile(r'^[ \t]*(?:\.)?import[ \t]+(?:"([^"]+)"|([A-Za-z][\w.]*))(?:[ \t]+[\d.]+)?(?:[ \t]+as[ \t]+(\w+))?[ \t;]*$', re.M)
STRING = re.compile(r'"((?:[^"\\\n]|\\.)*)"|\'((?:[^\'\\\n]|\\.)*)\'')


class Missing(Exception):
    pass


def plain(text):
    """The code without comments and strings, which name types that are not used."""
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.S)
    text = STRING.sub(lambda m: '""', text)
    return re.sub(r"//[^\n]*", " ", text)


class Theme:
    def __init__(self, shell):
        self.shell = shell
        self.files = {}  # path in the theme -> where it comes from
        self.why = {}
        self.queue = []

    def source(self, path):
        if path == "Main.qml":
            return self.shell / "login/Main.qml"
        for candidate in (self.shell / STANDINS / path,
                          self.shell / "apps" / path if path in APP_COPIES else None,
                          self.shell / path):
            if candidate and candidate.is_file():
                return candidate
        return None

    def has_folder(self, path):
        return (self.shell / STANDINS / path).is_dir() or (self.shell / path).is_dir()

    def add(self, path, by):
        path = os.path.normpath(path)
        if path in self.files:
            return
        origin = self.source(path)
        if origin is None:
            raise Missing(f"{by} needs {path}, which is not there")
        self.files[path] = origin
        self.why[path] = by
        self.queue.append(path)

    def chain(self, path):
        steps = [path]
        while self.why.get(steps[-1]):
            steps.append(self.why[steps[-1]])
        return " <- ".join(steps)

    def follow(self, path):
        if not path.endswith((".qml", ".js", ".mjs")):
            return
        text = self.files[path].read_text()
        here = os.path.dirname(path)
        code = plain(text)
        for quoted, module, _ in IMPORT.findall(text):
            if quoted.endswith((".js", ".mjs")):
                self.add(os.path.join(here, quoted), path)
        for a, b in STRING.findall(text):
            name = a or b
            target = os.path.normpath(os.path.join(here, name))
            if re.search(r"\.(qml|qsb|svg|png)$", name) and "://" not in name and self.source(target):
                self.add(target, path)
            elif name.startswith(("assets/", "../")) and (self.shell / target).is_dir() and target.startswith("assets/"):
                for file in sorted((self.shell / target).iterdir()):
                    if file.is_file():
                        self.add(f"{target}/{file.name}", path)
        if not path.endswith(".qml"):
            return
        names = set(re.findall(r"\b[A-Z]\w*", code))
        for folder in [here] + [f for f in (self.folder(here, q, m) for q, m, _ in IMPORT.findall(text)) if f is not None]:
            for name in names:
                target = os.path.normpath(os.path.join(folder, f"{name}.qml"))
                if self.source(target):
                    self.add(target, path)

    def folder(self, here, quoted, module):
        """The folder an import stands for, or None for one of Qt's own modules."""
        if quoted:
            return None if quoted.endswith((".js", ".mjs")) else os.path.normpath(os.path.join(here, quoted))
        if module == "qs":
            return "."
        if module.startswith("qs."):
            return module[3:].replace(".", "/")
        if module == "Quickshell" or module.startswith("Quickshell."):
            return module.replace(".", "/")
        return None

    def rewritten(self, path):
        """The file with the shell's modules as folders beside it."""
        text = self.files[path].read_text()
        here = os.path.dirname(path) or "."
        used = {os.path.dirname(p) or "." for p in self.files if p.endswith(".qml")}

        def one(match):
            quoted, module, alias = match.groups()
            folder = self.folder(here, quoted, module)
            if folder is None:
                return match.group(0)
            if folder not in used or (os.path.normpath(folder) == os.path.normpath(here) and not alias):
                return ""  # nothing of it is used here
            relative = os.path.relpath(folder, here)
            return f'import "{relative}"' + (f" as {alias}" if alias else "")

        return IMPORT.sub(one, text)

    def collect(self):
        self.add("Main.qml", "")
        while self.queue:
            self.follow(self.queue.pop())
        for path in sorted(self.files):
            if not path.endswith(".qml"):
                continue
            for part in re.findall(r"^\s*import\s+Quickshell\.(\S+)", self.files[path].read_text(), re.M):
                if not (self.shell / STANDINS / "Quickshell" / part.replace(".", "/")).is_dir():
                    raise Missing(f"{self.chain(path)} needs Quickshell.{part}: give login/standins/ its own {path}")

    def write(self, out):
        self.collect()
        folders = {}
        for path, origin in sorted(self.files.items()):
            target = out / path
            target.parent.mkdir(parents=True, exist_ok=True)
            if path.endswith(".qml"):
                text = self.rewritten(path)
                target.write_text(text)
                folders.setdefault(os.path.dirname(path) or ".", []).append(
                    (Path(path).stem, bool(re.search(r"^\s*pragma\s+Singleton", text, re.M))))
            else:
                shutil.copyfile(origin, target)
        for folder, types in folders.items():
            lines = [("singleton " if single else "") + f"{name} 1.0 {name}.qml" for name, single in types]
            (out / folder / "qmldir").write_text("\n".join(lines) + "\n")
        (out / "metadata.desktop").write_text((self.shell / "login/metadata.desktop").read_text())
        (out / "theme.conf").write_text("[General]\nlook=\n")
        words = set()
        for path in self.files:
            if path.endswith(".qml"):
                for a, b in re.findall(r"Translation\.tr\(\s*(?:\"((?:[^\"\\\n]|\\.)*)\"|'((?:[^'\\\n]|\\.)*)')", self.files[path].read_text()):
                    words.add(json.loads(f'"{a}"') if a else b)
        (out / "words.json").write_text(json.dumps(sorted(words), ensure_ascii=False, indent=0))
        (out / "build-id").write_text(digest(out) + "\n")


def digest(folder):
    total = hashlib.sha256()
    for file in sorted(p for p in folder.rglob("*") if p.is_file() and not p.is_symlink()):
        name = str(file.relative_to(folder))
        if name not in ("build-id", "theme.conf.user"):
            total.update(name.encode() + b"\0" + hashlib.sha256(file.read_bytes()).digest())
    return total.hexdigest()[:16]


def build(out):
    if out.exists() and any(out.iterdir()) and not (out / "build-id").is_file():
        raise SystemExit(f"{out} is not empty and not a theme of ours")
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    Theme(SHELL).write(out)


# ── What SDDM is set to ─────────────────────────────────────────────────────

def read_config(path):
    parser = configparser.ConfigParser(strict=False, interpolation=None, delimiters=("=",))
    parser.optionxform = str
    try:
        parser.read_string(path.read_text(errors="replace"))
    except (OSError, configparser.Error):
        return {}
    return {(section, key): value for section in parser.sections() for key, value in parser.items(section)}


def effective(without=None):
    """SDDM's settings as it reads them: the folders in order, /etc/sddm.conf over all."""
    values, origin = {}, {}
    files = [f for folder in CONFIGS if folder.is_dir() for f in sorted(folder.iterdir()) if f.is_file()]
    for file in files + [MAIN_CONFIG]:
        if file == without:
            continue
        for key, value in read_config(file).items():
            values[key], origin[key] = value, str(file)
    return values, origin


def names_in(folders):
    """The sessions SDDM offers."""
    found = []
    for folder in folders:
        for file in sorted(folder.glob("*.desktop")) if folder.is_dir() else []:
            entry = {key: value for (section, key), value in read_config(file).items() if section == "Desktop Entry"}
            if entry.get("Name") and "true" not in (entry.get("Hidden", "").lower(), entry.get("NoDisplay", "").lower()):
                found.append(entry["Name"])
    return list(dict.fromkeys(found))


def people():
    """The accounts SDDM lists by default."""
    return [{"name": user.pw_name, "realName": user.pw_gecos.split(",")[0]} for user in sorted(pwd.getpwall(), key=lambda u: u.pw_name)
            if 1000 <= user.pw_uid <= 60000 and os.path.basename(user.pw_shell) not in ("nologin", "false")]


def layouts():
    try:
        text = (ROOT / "etc/X11/xorg.conf.d/00-keyboard.conf").read_text()
    except OSError:
        return []
    found = re.search(r'"XkbLayout"\s+"([^"]*)"', text)
    return [name for name in found.group(1).split(",") if name] if found else []


def status(packed=None):
    values, origin = effective()
    theme = THEMES / NAME
    built = (theme / "build-id").read_text().strip() if (theme / "build-id").is_file() else ""
    current = values.get(("Theme", "Current"), "")
    writable = DATA.is_dir() and os.access(DATA, os.W_OK)
    enabled = ROOT / "etc/systemd/system/display-manager.service"
    print(json.dumps({
        "sddm": shutil.which("sddm") is not None or THEMES.is_dir(),
        "running": os.path.basename(os.path.realpath(enabled)) == "sddm.service",
        "installed": built != "",
        "build": built,
        "current": current,
        "shown": built != "" and current == NAME,
        "chosenBy": origin.get(("Theme", "Current"), ""),
        "mine": writable,
        "synced": (DATA / "theme.conf").is_file(),
        "packed": (packed / "build-id").read_text().strip() if packed and (packed / "build-id").is_file() else "",
        "users": people(),
        "sessions": names_in([ROOT / base / kind for base in ("usr/local/share", "usr/share") for kind in ("wayland-sessions", "xsessions")]),
        "layouts": layouts(),
    }))


# ── The look, where SDDM can read it ────────────────────────────────────────

def keep_copy(source, limit, kept):
    """A copy named after its content, so that one already there is not made again."""
    source = Path(source)
    try:
        info = source.stat()
    except OSError:
        return ""
    if not stat.S_ISREG(info.st_mode) or info.st_size == 0 or info.st_size > limit:
        return ""
    key = hashlib.sha256(f"{source.resolve()}\0{info.st_size}\0{info.st_mtime_ns}".encode()).hexdigest()[:20]
    name = key + re.sub(r"[^.\w]", "", source.suffix.lower())[:8]
    target = DATA / name
    if not target.is_file():
        handle, temporary = tempfile.mkstemp(dir=DATA, prefix=".new-")
        os.close(handle)
        try:
            shutil.copyfile(source, temporary)
            os.chmod(temporary, 0o640)
            os.replace(temporary, target)
        except OSError:
            Path(temporary).unlink(missing_ok=True)
            return ""
    kept.add(name)
    return str(target)


def video_frame(video, seconds, kept):
    """What stands while a video loads, and in its place where it cannot play."""
    key = hashlib.sha256(f"{video}\0{seconds}".encode()).hexdigest()[:20]
    target = DATA / f"{key}.jpg"
    if not target.is_file() and shutil.which("ffmpeg"):
        temporary = DATA / f".new-{key}.jpg"
        environment = {k: v for k, v in os.environ.items() if k not in ("LD_LIBRARY_PATH", "LD_PRELOAD")}
        try:
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(seconds), "-i", str(video), "-frames:v", "1", "-q:v", "2", str(temporary)],
                           stdin=subprocess.DEVNULL, env=environment, timeout=60, check=False)
        except subprocess.TimeoutExpired:
            temporary.unlink(missing_ok=True)
        if temporary.is_file():
            os.chmod(temporary, 0o640)
            os.replace(temporary, target)
    if target.is_file():
        kept.add(target.name)
        return str(target)
    return ""


def small_copy(video):
    """The screen-sized copy the shell plays of a bigger video, when it has made one."""
    done = subprocess.run(["bash", str(SHELL / "scripts/videos/video-proxy.sh"), "path", video],
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30, check=False)
    lines = done.stdout.strip().splitlines()
    return lines[-1] if lines and os.path.isfile(lines[-1]) else video


def words_for(language):
    """The theme's sentences in the shell's language, its own file before the made one."""
    try:
        wanted = json.loads((THEMES / NAME / "words.json").read_text())
    except (OSError, ValueError):
        return {}
    if not re.fullmatch(r"[A-Za-z]{2,3}(_[A-Za-z]+)?", language or ""):
        return {}
    own = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "illogical-impulse/translations"
    found = {}
    for folder in (own, SHELL / "translations"):
        try:
            table = json.loads((folder / f"{language}.json").read_text())
        except (OSError, ValueError):
            continue
        for word in wanted:
            if isinstance(table.get(word), str) and table[word]:
                found[word] = table[word].removesuffix("/*keep*/")
    return found


def font_file(family):
    """The file of a font that only this person has, or None."""
    done = subprocess.run(["fc-match", "--format=%{family}\n%{file}", str(family)], stdin=subprocess.DEVNULL,
                          capture_output=True, text=True, timeout=20, check=False)
    names, _, file = done.stdout.partition("\n")
    if family not in names.split(",") or file.startswith(("/usr/share/fonts/", "/usr/local/share/fonts/")):
        return None
    return file or None


def power():
    supplies = ROOT / "sys/class/power_supply"
    found = {"battery": "", "chargers": []}
    for supply in sorted(supplies.iterdir()) if supplies.is_dir() else []:
        kind = (supply / "type").read_text().strip() if (supply / "type").is_file() else ""
        scope = (supply / "scope").read_text().strip() if (supply / "scope").is_file() else ""
        if kind == "Battery" and scope != "Device" and not found["battery"]:
            found["battery"] = str(supply)
        elif kind != "Battery" and (supply / "online").is_file():
            found["chargers"].append(str(supply))
    return found


def distro():
    for file in (ROOT / "etc/os-release", ROOT / "usr/lib/os-release"):
        if file.is_file():
            found = re.search(r'^NAME="?([^"\n]*)', file.read_text(), re.M)
            return found.group(1) if found else ""
    return ""


def sync():
    look = json.load(sys.stdin)
    if not (DATA.is_dir() and os.access(DATA, os.W_OK)):
        print("the login screen is not installed for this user", file=sys.stderr)
        raise SystemExit(3)
    kept, notes = {"theme.conf"}, []
    for picture in look.get("pictures", {}).values():
        path = picture.get("path", "")
        if picture.get("video"):
            small = small_copy(path)
            picture["frame"] = video_frame(path, float(picture.get("frameAt") or 0), kept)
            picture["path"] = keep_copy(small, VIDEO_LIMIT, kept)
            if not picture["path"]:
                picture.update(path=picture["frame"], video=False)
                notes.append("video")
        else:
            picture["path"] = keep_copy(path, IMAGE_LIMIT, kept)
        subject = picture.get("subject")
        if subject:
            for key, limit in (("image", IMAGE_LIMIT), ("matte", VIDEO_LIMIT)):
                if subject.get(key):
                    subject[key] = keep_copy(subject[key], limit, kept)
            if not subject.get("image") and not (subject.get("matte") and picture.get("video")):
                picture["subject"] = None
    fonts = list(look.get("fonts", []))
    if shutil.which("fc-match"):
        fonts += [file for file in (font_file(family) for family in look.pop("families", [])) if file]
    look["fonts"] = [copy for copy in (keep_copy(f, IMAGE_LIMIT, kept) for f in dict.fromkeys(fonts)) if copy]
    try:
        look["palette"] = json.loads(Path(look.pop("paletteFile", "")).read_text())
    except (OSError, ValueError):
        pass  # the theme's own colours
    look.pop("paletteOf", None)
    look["power"], look["system"] = power(), {"distro": distro()}
    if look.get("person", {}).get("image"):
        look["person"]["image"] = keep_copy(look["person"]["image"], IMAGE_LIMIT, kept)
    look["words"] = words_for(look.pop("language", ""))
    text = "[General]\nlook=" + base64.b64encode(json.dumps(look).encode("ascii")).decode() + "\n"
    target = DATA / "theme.conf"
    if not target.is_file() or target.read_text() != text:
        temporary = DATA / ".new-theme.conf"
        temporary.write_text(text)
        os.chmod(temporary, 0o640)
        os.replace(temporary, target)
    for file in DATA.iterdir():
        if file.is_file() and file.name not in kept:
            file.unlink()
    print(json.dumps({"ok": True, "notes": notes}))


# ── In place, as root ───────────────────────────────────────────────────────

GREETER_SETTINGS = {
    "QML_XHR_ALLOW_FILE_READ": "1",  # the battery, from /sys
    "QT_FFMPEG_DECODING_HW_DEVICE_TYPES": "vaapi",
}


def install(source, uid):
    source = Path(source)
    user = pwd.getpwuid(int(uid))
    if not (source / "Main.qml").is_file() or not (source / "build-id").is_file():
        raise SystemExit(f"{source} is not a built theme")
    group = grp.getgrnam("sddm").gr_gid if ROOT == Path("/") else os.getgid()
    new, target = THEMES / f".{NAME}.new", THEMES / NAME
    shutil.rmtree(new, ignore_errors=True)
    new.mkdir(mode=0o755)
    for file in sorted(source.rglob("*")):
        relative = file.relative_to(source)
        if file.is_symlink() or not (file.is_file() or file.is_dir()):
            raise SystemExit(f"{relative} is neither a file nor a folder")
        if file.is_dir():
            (new / relative).mkdir(mode=0o755, exist_ok=True)
        elif relative.name != "theme.conf.user":
            shutil.copyfile(file, new / relative)
            os.chmod(new / relative, 0o644)
    # The person's own settings: data only, never a line of the theme's code.
    (new / "theme.conf.user").symlink_to(DATA / "theme.conf")
    if DATA.is_symlink():
        raise SystemExit(f"{DATA} is a link")
    DATA.mkdir(mode=0o750, parents=True, exist_ok=True)
    os.chown(DATA, user.pw_uid, group)
    os.chmod(DATA, 0o2750)
    old = THEMES / f".{NAME}.old"
    shutil.rmtree(old, ignore_errors=True)
    if target.exists():
        target.rename(old)
    new.rename(target)
    shutil.rmtree(old, ignore_errors=True)
    values, _ = effective(without=OUR_CONFIG)
    environment = [e for e in values.get(("General", "GreeterEnvironment"), "").split(",") if e.strip()]
    environment = [e for e in environment if e.split("=")[0].strip() not in GREETER_SETTINGS]
    environment += [f"{key}={value}" for key, value in GREETER_SETTINGS.items()]
    text = ("# Written by ii-ren's Settings > Lock screen > Login screen, and removed by it.\n"
            f"[General]\nInputMethod=\nGreeterEnvironment={','.join(environment)}\n\n[Theme]\nCurrent={NAME}\n")
    OUR_CONFIG.parent.mkdir(parents=True, exist_ok=True)
    temporary = OUR_CONFIG.with_suffix(".new")
    temporary.write_text(text)
    os.chmod(temporary, 0o644)
    os.replace(temporary, OUR_CONFIG)


def remove():
    OUR_CONFIG.unlink(missing_ok=True)
    shutil.rmtree(THEMES / NAME, ignore_errors=True)
    if DATA.is_dir() and not DATA.is_symlink():
        shutil.rmtree(DATA)


def main():
    command, *rest = sys.argv[1:] or ["-h"]
    try:
        if command == "build" and len(rest) == 1:
            build(Path(rest[0]))
        elif command == "status" and len(rest) < 2:
            status(*map(Path, rest))
        elif command == "sync" and not rest:
            sync()
        elif command == "install" and (len(rest) == 2 or (len(rest) == 1 and "PKEXEC_UID" in os.environ)):
            install(rest[0], rest[1] if len(rest) == 2 else os.environ["PKEXEC_UID"])
        elif command == "remove" and not rest:
            remove()
        else:
            raise SystemExit(__doc__)
    except Missing as problem:
        raise SystemExit(str(problem)) from None


if __name__ == "__main__":
    main()

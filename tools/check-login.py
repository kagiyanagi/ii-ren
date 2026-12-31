#!/usr/bin/env python3
"""The login screen (scripts/login/, login/, modules/ii/login/), from build/, in a folder of its
own: nothing of this computer's SDDM is read or changed.

What it holds: the theme packs, and asks only for settings it is sent; the login's look has the
lock's names and defaults; install, sync, status and remove do what Settings says, for this user
alone; a home file never becomes theme code; SDDM's own greeter loads it without a word, and
goes dark without one with each clock of the Always On Display.
"""
import base64
import json
import os
import pathlib
import pty
import re
import select
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

SHELL = pathlib.Path(__file__).resolve().parents[1] / "build/dots/.config/quickshell/ii"
SCRIPT = SHELL / "scripts/login/login_theme.py"
OPENING = re.compile(r"property\s+(?:JsonObject|LoginLook)\s+(\w+)\s*:\s*\w+\s*\{")
VALUE = re.compile(r"property\s+([\w<>]+)\s+(\w+)\s*:\s*(.+?)\s*(?://.*)?$")
failures = []


def check(what, right):
    print(("ok    " if right else "WRONG ") + what)
    if not right:
        failures.append(what)


def schema(text):
    """The properties of a JsonObject's body, nested as written."""
    root = {}
    stack = [root]
    for line in text.splitlines():
        line = line.strip()
        if line.startswith("//"):
            continue
        if found := OPENING.search(line):
            stack[-1][found[1]] = inner = {}
            for kind, name, value in re.findall(r"property\s+([\w<>]+)\s+(\w+)\s*:\s*([^;}]+?)\s*(?=[;}])", line[found.end():]):
                inner[name] = (kind, value)
            if line.count("{") > line.count("}"):
                stack.append(inner)
        elif found := VALUE.match(line):
            stack[-1][found[2]] = (found[1], found[3])
            if found[3].count("[") > found[3].count("]"):
                stack.append({})
        elif re.fullmatch(r"[}\]][;,]?", line):
            if len(stack) == 1:
                break
            stack.pop()
    return root


def differences(own, lock, path=""):
    for name, value in own.items():
        here = f"{path}{name}"
        if name not in lock:
            yield f"{here} is not the lock's"
        elif isinstance(value, dict) != isinstance(lock[name], dict):
            yield f"{here} is of another form"
        elif isinstance(value, dict):
            yield from differences(value, lock[name], here + ".")
        elif value != lock[name] and "[" not in value[1]:
            yield f"{here}: {value} here, {lock[name]} there"


def missing(texts, pattern, known):
    """The paths read under `pattern` that `known` does not have."""
    lost = set()
    for path in sorted({m for text in texts for m in re.findall(pattern + r"((?:\??\.[a-zA-Z_]\w*)+)", text)}):
        at = known
        for name in path.replace("?", "").strip(".").split("."):
            if not isinstance(at, dict):
                break
            if name not in at:
                lost.add(path.strip("."))
                break
            at = at[name]
    return lost


def run(root, *words, given=None):
    done = subprocess.run([sys.executable, str(SCRIPT), *map(str, words)], input=given, capture_output=True, text=True,
                          env={**os.environ, "II_LOGIN_ROOT": str(root)}, timeout=60, check=False)
    return done.returncode, done.stdout, done.stderr


def status(root, theme):
    return json.loads(run(root, "status", theme)[1])


def look_in(root):
    text = (root / "var/lib/ii-ren-login/theme.conf").read_text()
    return json.loads(base64.b64decode(text.split("look=", 1)[1]))


def forms(theme):
    config = (SHELL / "modules/common/Config.qml").read_text()
    lock = schema(config[re.search(r"property JsonObject lock: JsonObject \{\n", config).end():])
    look_text = (SHELL / "modules/common/LoginLook.qml").read_text()
    look = schema(look_text[re.search(r"^JsonObject \{\n", look_text, re.M).end():])
    found = list(differences(look, lock))
    check(f"the look has the lock's names and defaults {found or ''}", len(look) > 10 and not found)

    dark = schema(config[re.search(r"property JsonObject oledSaver: JsonObject \{\n", config).end():])
    own = schema(config[re.search(r"property JsonObject aod: JsonObject \{[^\n]*\n", config).end():])
    own.pop("started")
    found = list(differences(own, dark))
    check(f"so has its Always On Display {found or ''}", len(own) > 5 and not found)

    texts = [re.sub(r"//[^\n]*|/\*.*?\*/", "", file.read_text(), flags=re.S) for file in theme.rglob("*.qml")]
    # What only a session has is not asked for.
    texts = [re.sub(r"root\.signedIn && [^?\n]*", "", text) for text in texts]
    node = shutil.which("node")
    if node:
        source = (SHELL / "login/options.js").read_text().replace(".pragma library", "") + "\nconsole.log(JSON.stringify(DEFAULTS))"
        defaults = json.loads(subprocess.run([node, "-e", source], capture_output=True, text=True, check=True).stdout)
        check("all of that one is sent", set(defaults["oledSaver"]) == set(own))
        lost = missing(texts, r"\bConfig\.options", {**defaults, "lock": look})
        check(f"every setting the theme reads is sent to it {sorted(lost) or ''}", not lost)
    lost = missing(texts, r"\broot\.look", look)
    check(f"every part of the look the theme reads is there {sorted(lost) or ''}", not lost)


def life(root, theme):
    (root / "usr/share/sddm/themes").mkdir(parents=True)
    (root / "etc/sddm.conf.d").mkdir(parents=True)
    (root / "etc/sddm.conf.d/kde.conf").write_text("[Theme]\nCurrent=breeze\n[General]\nGreeterEnvironment=A=1,QML_XHR_ALLOW_FILE_READ=0\n")
    sessions = root / "usr/share/wayland-sessions"
    sessions.mkdir()
    (sessions / "a.desktop").write_text("[Desktop Entry]\nName=One\nExec=one\n[Desktop Action x]\nName=No\n")
    (sessions / "b.desktop").write_text("[Desktop Entry]\nName=Hidden\nHidden=true\n")
    before = status(root, theme)
    check("before: SDDM's own theme, one session", (before["installed"], before["current"], before["sessions"]) == (False, "breeze", ["One"]))
    check("sync refuses while nothing is installed", run(root, "sync", given="{}")[0] == 3)

    bad = root / "bad"
    shutil.copytree(theme, bad)
    (bad / "link.qml").symlink_to("/etc/hostname")
    check("a link in the theme is refused", run(root, "install", bad, os.getuid())[0] != 0 and not status(root, theme)["installed"])

    code, _, trouble = run(root, "install", theme, os.getuid())
    now = status(root, theme)
    check(f"install {trouble}", code == 0 and now["installed"] and now["shown"] and now["mine"] and now["build"] == now["packed"])
    ours = (root / "etc/sddm.conf.d/zz-ii-ren.conf").read_text()
    check("others' greeter settings stay", "GreeterEnvironment=A=1,QML_XHR_ALLOW_FILE_READ=1," in ours)
    data = root / "var/lib/ii-ren-login"
    check("the look is for this user and SDDM alone", data.stat().st_mode & 0o777 == 0o750)

    picture = root / "a picture.png"
    picture.write_bytes(b"one")
    asked = {"look": {"dim": 0.3}, "pictures": {"": {"path": str(picture), "video": False, "subject": None}},
             "person": {"name": "me", "image": ""}, "families": [], "fonts": [], "paletteFile": "/nowhere", "language": "../../etc"}
    code, told, trouble = run(root, "sync", given=json.dumps(asked))
    first = look_in(root)
    copy = pathlib.Path(first["pictures"][""]["path"])
    check(f"sync {trouble}", code == 0 and json.loads(told)["ok"] and first["look"]["dim"] == 0.3 and copy.read_bytes() == b"one" and copy.parent == data)
    check("SDDM may read what is copied, others not", all(f.stat().st_mode & 0o777 == 0o640 for f in data.iterdir()))
    picture.write_bytes(b"another")
    run(root, "sync", given=json.dumps(asked))
    check("a changed picture takes the old one's place", not copy.exists() and pathlib.Path(look_in(root)["pictures"][""]["path"]).read_bytes() == b"another")
    asked["pictures"][""]["path"] = "/etc"
    code, _, _ = run(root, "sync", given=json.dumps(asked))
    check("a picture that is gone leaves the colour", code == 0 and look_in(root)["pictures"][""]["path"] == "")

    (root / "etc/sddm.conf").write_text("[Theme]\nCurrent=other\n")
    check("a file with the last word is named", not status(root, theme)["shown"] and status(root, theme)["chosenBy"].endswith("etc/sddm.conf"))
    (root / "etc/sddm.conf").unlink()
    run(root, "remove")
    after = status(root, theme)
    check("remove brings the old one back and leaves nothing", not after["installed"] and after["current"] == "breeze"
          and not data.exists() and not (root / "usr/share/sddm/themes/ii-ren").exists() and [f.name for f in (root / "etc/sddm.conf.d").iterdir()] == ["kde.conf"])


def greeter(program, theme, seconds):
    """What it said, and whether it still ran at the end."""
    environment = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software", "QML_XHR_ALLOW_FILE_READ": "1", "QT_LOGGING_RULES": ""}
    for key in ("WAYLAND_DISPLAY", "DISPLAY"):
        environment.pop(key, None)
    # Without a terminal it tells the journal, not us.
    ours, its = pty.openpty()
    running = subprocess.Popen([program, "--test-mode", "--theme", str(theme)], env=environment, stdin=subprocess.DEVNULL, stdout=its, stderr=its)
    os.close(its)
    said, end = b"", time.monotonic() + seconds
    while (left := end - time.monotonic()) > 0:
        if select.select([ours], [], [], left)[0]:
            try:
                said += os.read(ours, 65536)
            except OSError:  # it ended
                break
    alive = running.poll() is None
    running.kill()
    running.wait()
    return said.decode(errors="replace").splitlines(), alive


def greeters(root, theme):
    program = shutil.which("sddm-greeter-qt6")
    if not program:
        print("skip  no SDDM greeter here to load it")
        return
    faces = re.findall(r'root\.style === "(\w+)"', (theme / "modules/ii/oledSaver/AodClockFace.qml").read_text())
    check("the clocks are found", len(faces) > 5)

    def run_one(face):
        folder = theme
        if face:
            folder = root / f"dark-{face}"
            shutil.copytree(theme, folder)
            look = {"options": {"oledSaver": {"enable": True, "lockTimeout": 0.01, "clockStyle": face, "antiBurnIn": True}}}
            (folder / "theme.conf.user").write_text(f"[General]\nlook={base64.b64encode(json.dumps(look).encode()).decode()}\n")
        lines, alive = greeter(program, folder, 5)
        wrong = [line for line in lines if re.search(r"\.(qml|js):\d|TypeError|ReferenceError|[Ff]allback", line)]
        loaded = any(line.startswith("Loading file:") and line.endswith(f"{folder.name}/Main.qml...") for line in lines)
        return face, alive and loaded and not wrong, wrong

    with ThreadPoolExecutor(3) as pool:
        for face, right, wrong in pool.map(run_one, ["", "widgets", *faces]):
            check((f"it goes dark with {face}" if face else "SDDM's greeter loads it without a word")
                  + "".join("\n        " + line for line in wrong[:12]), right)


def main():
    with tempfile.TemporaryDirectory(prefix="check-login-") as folder:
        root = pathlib.Path(folder)
        theme = root / "theme"
        code, _, trouble = run(root, "build", theme)
        check(f"the theme packs {trouble}", code == 0)
        if code:
            return 1
        alien = [str(f.relative_to(theme)) for f in theme.rglob("*.qml") if re.search(r"^\s*import\s+(?:qs\b|Quickshell)", f.read_text(), re.M)]
        check(f"nothing of Quickshell's is left in it {alien or ''}", not alien)
        forms(theme)
        life(root, theme)
        greeters(root, theme)
    print(f"{len(failures)} wrong" if failures else "all right")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())

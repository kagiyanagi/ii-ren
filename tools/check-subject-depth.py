#!/usr/bin/env python3
"""The wallpaper's subject: where a cut-out of one's own lands, and how a video's is made.
It reads build/, needs no model and no network, and takes some seconds.

What it holds: a placement made from the same picture lies exactly over it, and a resize
keeps the point under the hand. A made-up clip whose subject is known is cut frame for frame,
across a scene cut, with far fewer model runs than frames; one that is stopped goes on from
where it was; one without a subject says so. What the QML loads by name is there.
"""
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile

SHELL = pathlib.Path(__file__).resolve().parents[1] / "build/dots/.config/quickshell/ii"
VENV = pathlib.Path(os.path.expandvars(os.environ.get("ILLOGICAL_IMPULSE_VIRTUAL_ENV") or "$HOME/.local/state/quickshell/.venv"))
failures = []


def check(ok, what):
    print(("ok   " if ok else "FAIL ") + what)
    if not ok:
        failures.append(what)


def placement():
    source = (SHELL / "modules/common/functions/SubjectPlacement.qml").read_text()
    body = source[source.index("    function finite"):source.rindex("}")]
    # Methods of a plain object: QML's functions, called through `root` as they are there.
    methods = re.sub(r"^    function (\w+)", r"root.\1 = function", body, flags=re.M)
    limits = dict(re.findall(r"readonly property real (zoom\w+): ([\d.]+)", source))
    script = f"const root = {{zoomMin: {limits['zoomMin']}, zoomMax: {limits['zoomMax']}}};\n{methods}\n" + """
    const near = (a, b) => Math.abs(a - b) < 1e-6;
    const pic = root.picture(1920, 1080, 1000, 1000), box = root.box(root.normalize(null), pic, 1);
    const at = (p, x, y) => { const b = root.box(p, pic, 0.5); return [(x - b.x) / b.width, (y - b.y) / b.height]; };
    const from = {x: 0.3, y: 0.6, zoom: 0.8, angle: 12, flip: true}, to = root.zoomAt(from, pic, 1.4, 700, 500);
    const a = at(root.normalize(from), 700, 500), b = at(to, 700, 500);
    console.log(JSON.stringify({
        "a cut-out of the same picture lies exactly over it": ["x", "y", "width", "height"].every(k => near(box[k], pic[k])),
        "a square picture covers a wide screen, centred": near(pic.width, 1920) && near(pic.y, (1080 - 1920) / 2),
        "a resize keeps the point under the hand": near(a[0], b[0]) && near(a[1], b[1]) && to.angle === 12 && to.flip,
        "nonsense in the config falls back": root.isDefault({x: "a", y: null, zoom: NaN, angle: 720, flip: 1}),
        "size and place stay in reach": root.normalize({zoom: 99}).zoom === root.zoomMax && root.normalize({x: -3}).x === 0,
        "a turn has one name": root.turn(270) === -90 && root.turn(-180) === 180 && root.equal({angle: 180}, {angle: -180}),
    }));"""
    run = subprocess.run(["node", "-e", script], capture_output=True, text=True)
    if run.returncode:
        return check(False, "SubjectPlacement runs: " + run.stderr.strip()[-300:])
    for what, ok in json.loads(run.stdout).items():
        check(ok, what)


# In the shell's venv, which has cv2: prints what the clips came out as.
CUTTER = r"""
import json, pathlib, subprocess, sys
sys.path[:0] = [sys.argv[1]]
sys.dont_write_bytecode = True
import cv2, numpy as np, depth_video
box = pathlib.Path(sys.argv[2]); W, H, FPS = 640, 360, 30
back = cv2.resize(np.random.default_rng(1).integers(0, 90, (45, 80, 3), np.uint8), (W, H), interpolation=cv2.INTER_CUBIC)
SUBJECT = (240, 40, 60)

def truth(i):
    m = np.zeros((H, W), np.uint8)
    # A scene cut at 40: the subject is elsewhere, on another background.
    x = 80 + i * 4 if i < 40 else 460 - (i - 40) * 3
    cv2.circle(m, (x, 180), 70, 255, -1)
    return m

def film(name, frames, subject=True):
    enc = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
        "-i", "-", "-c:v", "libx264", "-crf", "12", "-pix_fmt", "yuv420p", str(box / name)], stdin=subprocess.PIPE)
    for i in range(frames):
        f = (back if i < 40 else 255 - back[::-1]).copy()
        if subject:
            f[truth(i) > 0] = SUBJECT
        enc.stdin.write(f.tobytes())
    enc.stdin.close(); enc.wait()
    return str(box / name)

runs = 0
def model(rgb):
    global runs
    runs += 1
    return (np.abs(rgb.astype(int) - SUBJECT).sum(2) < 60).astype(np.float32)
def none(coverage): return coverage < 0.004 or coverage > 0.85
def frames(path):
    v = cv2.VideoCapture(path); out = []
    while True:
        ok, f = v.read()
        if not ok: return out
        out.append(cv2.cvtColor(f, cv2.COLOR_BGR2GRAY))

clip = film("a.mp4", 80)
said = []
done = depth_video.cut(clip, box / "key.json", model, none, lambda **f: said.append(f))
got = frames(done["matte"])
wrong = [float(((g > 128) != (truth(i) > 0)).mean()) for i, g in enumerate(got)]
out = {"frames": len(got), "worst": max(wrong), "worst_at": wrong.index(max(wrong)), "runs": runs, "done": done["empty"] is False and said[0]["total"] == 80,
       "left": [p.name for p in box.glob("*.work")]}

# Stopped after ten looks, then again: the ten are not made twice.
whole, runs = runs, 0
def stops(rgb):
    if runs >= 5: raise KeyboardInterrupt
    return model(rgb)
try: depth_video.cut(clip, box / "again.json", stops, none, lambda **f: None)
except KeyboardInterrupt: pass
depth_video.cut(clip, box / "again.json", model, none, lambda **f: None)
out["resumed"] = runs == whole
blank = depth_video.cut(film("b.mp4", 30, False), box / "blank.json", model, none, lambda **f: None)
out["blank"] = blank["empty"] and blank["matte"] == "" and not (box / "blank.mp4").exists()
(box / "bad.mp4").write_text("no film")
try: depth_video.cut(str(box / "bad.mp4"), box / "bad.json", model, none, lambda **f: None); out["bad"] = False
except depth_video.VideoError: out["bad"] = True
print(json.dumps(out))
"""


def video():
    python = VENV / "bin/python"
    with tempfile.TemporaryDirectory() as box:
        run = subprocess.run([python if python.exists() else sys.executable, "-c", CUTTER, SHELL / "scripts/depth", box], capture_output=True, text=True)
    if run.returncode:
        return check(False, "the clips are cut: " + run.stderr.strip()[-400:])
    got = json.loads(run.stdout.strip().splitlines()[-1])
    check(got["frames"] == 80 and got["done"], f"a mask for every frame ({got['frames']} of 80)")
    check(got["worst"] < 0.01, f"each lies on its subject, over a scene cut too (worst {got['worst']:.2%}, frame {got['worst_at']})")
    check(got["runs"] <= 80 / 3, f"most frames need no model ({got['runs']} runs for 80 frames)")
    check(got["resumed"], "a stopped one goes on from where it was")
    check(got["left"] == [], "nothing is left behind")
    check(got["blank"], "a clip without a subject says so")
    check(got["bad"], "a file that is no video is refused in words")


def wiring():
    config = (SHELL / "modules/common/Config.qml").read_text()
    lock = config[config.index("property JsonObject lock: JsonObject {"):]
    depth = lock[lock.index("property JsonObject depth: JsonObject {"):]
    depth = depth[:depth.index("}")]
    used = set()
    for path in SHELL.rglob("*.qml"):
        text = path.read_text()
        used |= set(re.findall(r"Config\.options\.lock\.depth\.(\w+)", text))
        for shader in re.findall(r'"([\w./]*depthVideo\w+\.frag\.qsb)"', text):
            check((path.parent / shader).exists(), f"{path.name} finds {pathlib.Path(shader).name}")
    lost = sorted(name for name in used if not re.search(rf"property \w+ {name}:", depth))
    check(used and not lost, f"every lock.depth option is declared {lost or ''}".strip())
    listed = (SHELL / "modules/settings/configs/background/qmldir").read_text()
    for name in ("OwnCutoutSection", "DepthVideoProgress"):
        check(f"{name} 1.0 {name}.qml" in listed, f"{name} is in its qmldir")


def presets():
    """The lock's cut-out is a file on this machine: a preset leaves it, and does not move it."""
    sys.path.insert(0, str(SHELL / "scripts"))
    sys.dont_write_bytecode = True
    import presets_helper
    mine = {"enable": True, "opacity": 0.5, "image": "/home/me/cat.png", "x": 0.1, "y": 0.2, "zoom": 3, "angle": 5, "flip": True}
    out = presets_helper.sanitize_data({"lock": {"depth": dict(mine)}}, "/home/me")["lock"]["depth"]
    check(out == {"enable": True, "opacity": 0.5}, "a preset carries the lock's look, not its cut-out")



def player():
    """mpvpaper's lock on image effects must not hold the switch that moves the video off it,
    and switchwall.sh has to name the same player as DepthEffect.playsVideo."""
    page = (SHELL / "modules/settings/configs/BackgroundConfig.qml").read_text()
    card = page[page.index('title: Translation.tr("Depth effect")'):]
    card = card[:card.index("onToggled")]
    check("videoLocked" not in card, "the depth card can be used while mpvpaper plays")
    script = (SHELL / "scripts/colors/switchwall.sh").read_text()
    body = re.search(r"^video_backend_is_shell\(\) \{\n.*?^\}", script, re.M | re.S).group()
    own = [{"path": "a", "own": {"image": "/x.png"}}]
    # None: a file from before `videoPlayer`, with only the old key's default in it.
    cases = [("shell", False, [], False, True), (None, False, [], False, True), ("mpvpaper", False, own, True, False), ("mpvpaper", True, [], False, False),
             ("mpvpaper", True, [{"path": "a", "model": "m"}], False, False), ("mpvpaper", True, own, False, True), ("mpvpaper", True, [], True, True)]
    wrong = []
    for backend, on, pictures, model, shell in cases:
        with tempfile.TemporaryDirectory() as box:
            models = pathlib.Path(box, "quickshell/depth/models")
            models.mkdir(parents=True)
            if model:
                (models / "m.onnx").touch()
            config = pathlib.Path(box, "config.json")
            config.write_text(json.dumps({"background": {"videoBackend": "mpvpaper", **({"videoPlayer": backend} if backend else {}), "depthEffect": {"enable": on, "wallpapers": pictures}}}))
            run = subprocess.run(["bash", "-c", body + "\nvideo_backend_is_shell"], env=os.environ | {"XDG_STATE_HOME": box, "SHELL_CONFIG_FILE": str(config)})
        if (run.returncode == 0) != shell:
            wrong.append((backend, on, pictures, model))
    check(not wrong, f"the shell plays with the effect on and something to show, else mpvpaper {wrong or ''}".strip())


placement()
player()
video()
wiring()
presets()
sys.exit(f"{len(failures)} failed" if failures else 0)

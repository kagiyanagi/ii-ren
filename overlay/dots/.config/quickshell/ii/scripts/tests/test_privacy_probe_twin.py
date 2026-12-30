"""Runs privacy_probe.py and its native twin side by side on one made-up machine and
compares what they say after every event.

The machine is a bubblewrap sandbox: its own /dev and /proc, a fake video4linux in
/sys, and pw-dump, dbus-monitor and busctl replaced by scripts that follow files.
"""
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

SCRIPTS = Path(__file__).resolve().parents[1]


def node(node_id, media_class, state="running", **props):
    named = {"media.class": media_class, "object.serial": node_id + 1000}
    # application_name is application.name, node_driver__id is node.driver-id.
    named.update({key.replace("__", "-").replace("_", "."): value for key, value in props.items()})
    return {"id": node_id, "type": "PipeWire:Interface:Node", "info": {"state": state, "props": named}}


def client(client_id, name, pid):
    props = {"application.name": name, "application.process.id": pid, "application.process.binary": name.lower()}
    return {"id": client_id, "type": "PipeWire:Interface:Client", "info": {"props": props}}


def gone(object_id):
    return {"id": object_id, "info": None}


def properties(client_path, **values):
    lines = [f"signal time=1 sender=:1.9 -> destination=(null) serial=1 path={client_path}; "
             "interface=org.freedesktop.DBus.Properties; member=PropertiesChanged",
             '   string "org.freedesktop.GeoClue2"', "   array ["]
    for key, value in values.items():
        shown = f"boolean {str(value).lower()}" if isinstance(value, bool) else f'string "{value}"'
        lines += ["      dict entry(", f'         string "{key}"', f"         variant             {shown}", "      )"]
    return "\n".join([*lines, "   ]", "   array [", "   ]"]) + "\n"


MANAGER = "/org/freedesktop/GeoClue2/Manager"
CLIENT = "/org/freedesktop/GeoClue2/Client/"


class Machine:
    """The inside of the sandbox: both probes, and the things that happen to them."""

    def __init__(self, root: Path, native: str):
        self.root = root
        self.commands = {"python": ["python3", str(SCRIPTS / "privacy_probe.py")], "native": [native]}
        self.results = []
        self.start()

    def start(self):
        self.probes = {}
        for name, command in self.commands.items():
            out = open(self.root / f"{name}.out", "wb")
            self.probes[name] = subprocess.Popen(
                [*command, "--interval", "0.4", "--kinds", "camera,microphone,screen,location,share",
                 "--share-state", str(self.root / name / "share.json")], stdout=out)

    def stop(self):
        for probe in self.probes.values():
            probe.kill()
            probe.wait()

    def pipewire(self, *objects):
        with open(self.root / "pipewire", "a") as graph:
            graph.write(json.dumps(objects, indent=2, ensure_ascii=False) + "\n")

    def bus(self, text):
        with open(self.root / "bus", "a") as signals:
            signals.write(text)

    def power(self, video, status):
        (self.root / "v4l" / video / "device/power/runtime_status").write_text(status + "\n")

    def hold(self, app, video, mode="rb"):
        link = self.root / app
        if not link.exists():
            link.symlink_to(shutil.which("sleep"))
        with open(f"/dev/{video}", mode) as handle:
            return subprocess.Popen([str(link), "600"], stdin=handle)

    def seen(self, name, wait=0.9):
        """After `wait` seconds: what each probe says now, and how many lines that took."""
        time.sleep(wait)
        said = {who: (self.root / f"{who}.out").read_text().splitlines() for who in self.commands}
        self.results.append([name, {who: json.loads(lines[-1]) for who, lines in said.items()},
                             {who: len(lines) for who, lines in said.items()}])


def play(machine: Machine):
    seen = machine.seen
    seen("nothing is used", 1.5)

    machine.pipewire(client(40, "Firefox", 500))
    machine.pipewire(node(50, "Stream/Input/Audio", client_id=40, node_description="Call"))
    seen("microphone")
    machine.pipewire(node(51, "Stream/Output/Audio", application_name="mpv"))
    machine.pipewire(node(52, "Stream/Input/Audio", application_name="cava"),
                     node(53, "Stream/Input/Audio", application_name="Desktop audio", **{"stream_capture_sink": True}),
                     node(54, "Stream/Input/Audio/Internal", application_name="Loop"))
    seen("playback, a visualiser and desktop audio are not it")
    machine.pipewire(node(55, "Stream/Input/Audio", application_name='Zoë "Q" \\ \t', application_process_id=77),
                     node(56, "Stream/Input/Audio", application_name=1234))
    seen("odd names")
    machine.pipewire(gone(50), gone(55), gone(56))
    seen("microphone let go")

    machine.pipewire(node(61, "Stream/Input/Video", **{"node_driver__id": 60}))
    machine.pipewire(node(60, "Video/Source", node_name="portal"),
                     node(62, "Stream/Input/Video", application_name="Discord", application_process_id=9,
                          **{"node_driver__id": 60}))
    seen("screen share")
    machine.pipewire(node(62, "Stream/Input/Video", "idle", application_name="Discord", application_process_id=9,
                          **{"node_driver__id": 60}))
    seen("share paused: held")
    machine.pipewire(node(62, "Stream/Input/Video", application_name="Discord", application_process_id=9,
                          **{"node_driver__id": 60}))
    seen("share goes on")
    time.sleep(1.2)
    machine.stop()
    machine.start()
    seen("a restart keeps the timer", 1.5)
    machine.pipewire(gone(62), gone(60), gone(61))
    seen("share over")
    machine.pipewire(node(63, "Video/Source", node_name="webcam", media_role="Camera"),
                     node(64, "Stream/Input/Video", application_name="Snapshot", node_target="webcam",
                          **{"node_driver__id": 63}))
    seen("a camera through PipeWire is no share")
    machine.pipewire(gone(64), gone(63))
    seen("and ends")

    holder = machine.hold("cheese", "video0")
    seen("a camera held but off")
    machine.power("video0", "active")
    seen("the camera is on")
    machine.power("video0", "suspended")
    seen("off again", 1.2)
    machine.power("video0", "active")
    seen("and on")
    holder.kill()
    holder.wait()
    seen("the holder died")
    for _ in range(8):
        open("/dev/video0", "rb").close()
    seen("listing cameras is not use")
    producer = machine.hold("relay", "video0", "wb")
    seen("a producer is not a user")
    producer.kill()
    producer.wait()
    plug(machine.root, "video1", "USB Camera: Front")
    Path("/dev/video1").touch()
    time.sleep(0.3)
    machine.power("video1", "active")
    holder = machine.hold("cheese", "video1")
    seen("a camera plugged in later")
    holder.kill()
    holder.wait()

    machine.bus(properties(MANAGER, InUse=True) + properties(CLIENT + "1", DesktopId="org.gnome.Maps")
                + properties(CLIENT + "1", Active=True))
    seen("location")
    machine.bus(properties(CLIENT + "2", DesktopId="quickshell") + properties(CLIENT + "2", Active=True)
                + properties(CLIENT + "3", DesktopId="firefox") + properties(CLIENT + "3", Active=True))
    (machine.root / "tree").write_text(f"{MANAGER}\n{CLIENT}1\n{CLIENT}2\n{CLIENT}3\n")
    seen("the shell's own is left out")
    (machine.root / "tree").write_text(f"{MANAGER}\n{CLIENT}2\n{CLIENT}3\n")
    seen("a client that left without a word", 5.5)
    machine.bus('signal time=1 sender=org.freedesktop.DBus; path=/org/freedesktop/DBus; member=NameOwnerChanged\n'
                '   string "org.freedesktop.GeoClue2"\n   string ":1.9"\n   string ""\n')
    seen("GeoClue went away")

    machine.pipewire(node(70, "Stream/Input/Audio", application_name="OBS"))
    seen("microphone again")
    # Both probes follow the graph through one `tail` each.
    for pid in filter(str.isdigit, os.listdir("/proc")):
        if b"pipewire" in Path(f"/proc/{pid}/cmdline").read_bytes():
            os.kill(int(pid), signal.SIGKILL)
    (machine.root / "pipewire").write_text("[\n]\n")
    seen("PipeWire died", 0.5)
    machine.pipewire(node(71, "Stream/Input/Audio", application_name="Back"))
    seen("and is followed again", 2.0)
    machine.stop()

    # The parent is gone; what followed the graph for it goes too.
    time.sleep(0.2)
    left = [pid for pid in os.listdir("/proc") if pid.isdigit() and b"tail" in Path(f"/proc/{pid}/cmdline").read_bytes()]
    machine.results.append(["nothing is left running", {who: len(left) for who in machine.commands}, {}])

    (machine.root / "owned").touch()
    once = {who: json.loads(subprocess.run([*command, "--once", "--kinds=microphone,location"], stdout=subprocess.PIPE,
                                           check=True).stdout) for who, command in machine.commands.items()}
    machine.results.append(["--once", once, {}])


def plug(root: Path, video: str, name: str):
    device = root / "v4l" / video / "device"
    (device / "power").mkdir(parents=True)
    (device / "power/runtime_status").write_text("suspended\n")
    (device.parent / "name").write_text(name + "\n")


def write_program(path: Path, body: str):
    path.write_text("#!/bin/sh\n" + body)
    path.chmod(0o755)


@unittest.skipUnless(shutil.which("bwrap") and shutil.which("g++"), "needs bubblewrap and g++")
class TwinTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory(prefix="privacy-twin-")
        cls.addClassCleanup(cls.temp.cleanup)
        root = Path(cls.temp.name)
        native = root / "privacy_probe"
        subprocess.run(["g++", "-std=c++20", "-O2", "-Wall", "-Wextra", "-Werror", "-o", str(native),
                        str(SCRIPTS / "privacy_probe.cpp")], check=True)
        (root / "bin").mkdir()
        write_program(root / "bin/pw-dump", f'[ "$1" = --monitor ] || exec cat {root}/pipewire\n'
                                            f"exec tail -n +1 -f {root}/pipewire\n")
        write_program(root / "bin/dbus-monitor", f"exec tail -n +1 -f {root}/bus\n")
        write_program(root / "bin/busctl", f'case "$*" in\n*NameHasOwner*|*InUse*) [ -e {root}/owned ] && echo "b true" ;;\n'
                                           f"*tree*) cat {root}/tree ;;\nesac\n")
        (root / "bus").touch()
        (root / "pipewire").write_text(json.dumps([node(30, "Audio/Sink"), node(31, "Audio/Source")], indent=2) + "\n")
        plug(root, "video0", "Integrated_Webcam: HD")
        (root / "node0").touch()
        done = subprocess.run(
            ["bwrap", "--bind", "/", "/", "--unshare-pid", "--proc", "/proc", "--dev", "/dev",
             "--bind", str(root / "node0"), "/dev/video0", "--bind", str(root / "v4l"), "/sys/class/video4linux",
             "--die-with-parent", "--setenv", "PATH", f"{root}/bin:{os.environ['PATH']}",
             sys.executable, __file__, "--inside", str(root), str(native)],
            capture_output=True, text=True, timeout=120)
        if done.returncode != 0:
            raise AssertionError(done.stderr)
        cls.steps = {name: (said, lines) for name, said, lines in json.loads(done.stdout)}

    def said(self, step):
        return self.steps[step][0]["native"]

    def apps(self, step, kind):
        return [item["app"] for item in self.said(step)["items"] if item["kind"] == kind]

    def shared(self, step):
        return [app["name"] for app in self.said(step)["share"]["apps"]]

    def test_both_say_the_same_after_every_event(self):
        for step, (said, _lines) in self.steps.items():
            with self.subTest(step):
                python, native = said["python"], said["native"]
                # Each has its own clock; they may start a share across a second's edge.
                if isinstance(python, dict) and "share" in python:
                    self.assertAlmostEqual(python["share"].pop("since"), native["share"]["since"], delta=1)
                    native = native | {"share": {"apps": native["share"]["apps"]}}
                self.assertEqual(python, native)

    def test_what_does_not_matter_is_not_told(self):
        for quiet, before in (("playback, a visualiser and desktop audio are not it", "microphone"),
                              ("a camera held but off", "and ends"),
                              ("listing cameras is not use", "the holder died"),
                              ("a producer is not a user", "the holder died")):
            with self.subTest(quiet):
                self.assertEqual(self.steps[quiet][1], self.steps[before][1])

    def test_each_access_is_told_and_ends(self):
        self.assertEqual(self.said("nothing is used")["items"], [])
        self.assertEqual(self.apps("microphone", "microphone"), ["Firefox"])
        self.assertEqual(self.apps("odd names", "microphone"), ["1234", "Firefox", 'Zoë "Q" \\'])
        self.assertEqual(self.said("microphone let go")["items"], [])
        self.assertEqual(self.apps("a camera through PipeWire is no share", "camera"), ["Snapshot"])
        self.assertEqual(self.shared("a camera through PipeWire is no share"), [])
        for step, apps in (("a camera held but off", []), ("the camera is on", ["cheese"]), ("off again", []),
                           ("and on", ["cheese"]), ("the holder died", []), ("a camera plugged in later", ["cheese"])):
            self.assertEqual(self.apps(step, "camera"), apps, step)
        self.assertEqual(self.apps("location", "location"), ["org.gnome.Maps"])
        self.assertEqual(self.apps("the shell's own is left out", "location"), ["firefox", "org.gnome.Maps"])
        self.assertEqual(self.apps("a client that left without a word", "location"), ["firefox"])
        self.assertEqual(self.said("GeoClue went away")["items"], [])
        self.assertEqual(self.said("PipeWire died")["items"], [])
        self.assertEqual(self.apps("and is followed again", "microphone"), ["Back"])
        self.assertEqual(self.said("nothing is left running"), 0)
        self.assertEqual(self.said("--once")["items"][0], {"kind": "location", "app": "", "pid": 0, "detail": ""})

    def test_a_share_keeps_its_timer_and_ends_at_once(self):
        since = self.said("screen share")["share"]["since"]
        for step in ("screen share", "share paused: held", "share goes on", "a restart keeps the timer"):
            self.assertIn("Discord", self.shared(step), step)
            self.assertEqual(self.said(step)["share"]["since"], since, step)
        self.assertEqual(self.said("share over")["share"], {"since": 0, "apps": []})


if __name__ == "__main__":
    if sys.argv[1:2] == ["--inside"]:
        inside = Machine(Path(sys.argv[2]), sys.argv[3])
        play(inside)
        print(json.dumps(inside.results))
    else:
        unittest.main()

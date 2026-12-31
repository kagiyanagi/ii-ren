#!/usr/bin/env python3
"""Multi-output's sync, on a PipeWire of its own: no hardware, no sound, nothing of yours is
touched. Two made-up speakers hide a delay from PipeWire, as Bluetooth ones do, and a made-up
microphone hears both under noise. It reads build/, and takes half a minute.

What it holds: the two really do play apart at first; measuring brings them together, whether
the group is playing or not; a second measurement changes nothing; a wait set by hand is the
wait heard; a speaker the microphone cannot hear is named, and nothing is changed for it.
"""
import json
import os
import pathlib
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import wave

import numpy as np

AUDIO = pathlib.Path(__file__).resolve().parents[1] / "build/dots/.config/quickshell/ii/scripts/audio"
SYNC = AUDIO / "multi-output-sync.py"
HIDDEN = {"fake_near": 0.150, "fake_far": 0.212}
RATE = 48000
failures = []

SERVER = """
context.properties = { core.daemon = true core.name = pipewire-0 default.clock.min-quantum = 256 }
context.spa-libs = { audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }
context.modules = [
    { name = libpipewire-module-protocol-native }
    { name = libpipewire-module-metadata }
    { name = libpipewire-module-spa-node-factory }
    { name = libpipewire-module-client-node }
    { name = libpipewire-module-client-device }
    { name = libpipewire-module-adapter }
    { name = libpipewire-module-link-factory }
    { name = libpipewire-module-session-manager }
    { name = libpipewire-module-access }
%s]
context.objects = [
    { factory = spa-node-factory args = {
        factory.name = support.node.driver node.name = Dummy-Driver node.group = pipewire.dummy
        node.sync-group = sync.dummy priority.driver = 200000 } }
    { factory = adapter args = {
        factory.name = support.null-audio-sink node.name = fake_microphone media.class = Audio/Source/Virtual
        audio.position = [ MONO ] monitor.passthrough = true } }
]
"""
SPEAKER = """    { name = libpipewire-module-loopback args = {
        audio.position = [ FL FR ] target.delay.sec = %s
        capture.props = { node.name = %s media.class = Audio/Sink }
        playback.props = { node.name = %s_air node.autoconnect = false } } }
"""


def check(ok, what):
    print(("ok    " if ok else "FAIL  ") + what)
    if not ok:
        failures.append(what)


def run(*command):
    done = subprocess.run([str(c) for c in command], capture_output=True, text=True, timeout=60)
    if command[0] == sys.executable:
        sys.stderr.write(done.stderr)
    return done.stdout


def sync(*args):
    return json.loads(run(sys.executable, SYNC, *args))


def wait_for(what, test):
    for _ in range(100):
        if test():
            return
        time.sleep(0.05)
    sys.exit(f"the test's own PipeWire never got {what}")


def link(source, target):
    return subprocess.run(["pw-link", source, target], capture_output=True).returncode == 0


def gap(folder):
    """How much later the far speaker sounds than the near one, in ms, through the group."""
    noise = np.random.default_rng(4).normal(0, 0.1, RATE * 2)
    sound, heard = f"{folder}/noise.wav", f"{folder}/both.wav"
    with wave.open(sound, "wb") as f:
        f.setparams((1, 2, RATE, 0, "NONE", ""))
        f.writeframes((noise * 32767).astype("<i2").tobytes())
    recorder = subprocess.Popen(["pw-record", "-P", "{ node.name = both node.autoconnect = false }", "--channels", "2",
                                 "--channel-map", "AUX0,AUX1", heard])
    for i, name in enumerate(HIDDEN):
        wait_for("a recorder", lambda: link(f"{name}_air:output_FL", f"both:input_AUX{i}"))
    subprocess.run(["pw-play", "--target", "ii_multi_output", sound], timeout=20)
    time.sleep(0.4)
    recorder.send_signal(signal.SIGINT)
    recorder.wait(5)
    with wave.open(heard) as f:
        near, far = (np.frombuffer(f.readframes(f.getnframes()), "<i2").reshape(-1, 2) / 32768).T
    size = 1 << (len(near).bit_length() + 1)
    match = np.fft.irfft(np.fft.rfft(far, size) * np.conj(np.fft.rfft(near, size)))
    at = int(match.argmax())
    return (at - size if at > size // 2 else at) * 1000 / RATE


def hiss(folder):
    """A room that is never silent, into the microphone."""
    path = f"{folder}/hiss.wav"
    with wave.open(path, "wb") as f:
        f.setparams((1, 2, RATE, 0, "NONE", ""))
        f.writeframes((np.random.default_rng(1).normal(0, 0.01, RATE * 90) * 32767).astype("<i2").tobytes())
    child = subprocess.Popen(["pw-play", "-P", "{ node.name = hiss node.autoconnect = false }", path])
    wait_for("its hiss", lambda: link("hiss:output_MONO", "fake_microphone:input_MONO"))
    return child


class Rig:
    """The private server with its speakers, their group and the microphone, as the environment."""

    def __enter__(self):
        self.folder = folder = tempfile.mkdtemp(prefix="ii-sync-check-")
        for name in ("run", "home", "state", "config"):
            os.mkdir(f"{folder}/{name}", 0o700)
        os.environ.update(XDG_RUNTIME_DIR=f"{folder}/run", HOME=f"{folder}/home", XDG_STATE_HOME=f"{folder}/state",
                          XDG_CONFIG_HOME=f"{folder}/config", DBUS_SESSION_BUS_ADDRESS="disabled:")
        for name in ("PIPEWIRE_RUNTIME_DIR", "PIPEWIRE_REMOTE", "PULSE_SERVER", "PULSE_RUNTIME_PATH"):
            os.environ.pop(name, None)
        pathlib.Path(f"{folder}/server.conf").write_text(
            SERVER % "".join(SPEAKER % (delay, name, name) for name, delay in HIDDEN.items()))
        quiet = {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
        self.children = [subprocess.Popen(["pipewire", "-c", f"{folder}/server.conf"], **quiet)]
        try:
            wait_for("a server", lambda: os.path.exists(f"{folder}/run/pipewire-0"))
            self.children.append(subprocess.Popen(["wireplumber", "-p", "policy"], **quiet))
            self.children.append(subprocess.Popen(["pipewire-pulse"], **quiet))
            wait_for("its speakers", lambda: all(n in run("pactl", "list", "short", "sinks") for n in HIDDEN))
            for name in HIDDEN:
                wait_for("a microphone", lambda: link(f"{name}_air:output_FL", "fake_microphone:input_MONO"))
            run(AUDIO / "multi-output.sh", "set", *HIDDEN)
            self.children.append(hiss(folder))
        except BaseException:
            self.__exit__()
            raise
        return folder

    def __exit__(self, *_):
        run(AUDIO / "multi-output.sh", "set")
        for child in reversed(self.children):
            child.terminate()
        for child in self.children:
            child.wait(5)
        shutil.rmtree(self.folder, ignore_errors=True)


def in_step():
    with Rig() as folder:
        before = gap(folder)
        check(abs(before - 62) < 3, f"the speakers start apart: {before:.1f} ms")
        first = sync("measure", *HIDDEN)
        after = gap(folder)
        check("waits" in first and abs(after) < 1, f"measured, they play together: {after:.2f} ms apart, {first}")
        again = sync("measure", *HIDDEN)
        check("waits" in again and all(abs(again["waits"][n] - first.get("waits", {}).get(n, 1e9)) < 1 for n in HIDDEN),
              f"measured again, nothing moves: {again}")
        by_hand = sync("set", "fake_near=0", "fake_far=25")
        heard = gap(folder)
        check(by_hand == {"waits": {"fake_near": 0.0, "fake_far": 25.0}} and abs(heard - (before + 25)) < 1.5,
              f"held back 25 ms by hand: {heard - before:.1f} ms later than at first, {by_hand}")


def not_heard():
    with Rig() as folder:
        by_hand = sync("set", "fake_near=0", "fake_far=25")
        subprocess.run(["pw-link", "-d", "fake_far_air:output_FL", "fake_microphone:input_MONO"], check=True)
        deaf = sync("measure", *HIDDEN)
        check(deaf == {"error": "not-heard", "names": ["fake_far"]}, f"one out of earshot is named: {deaf}")
        check(sync("waits", *HIDDEN) == by_hand, "and its delay is left alone")
        check(sync("waits", "fake_near", "gone") == {"error": "gone", "names": ["gone"]}, "one that left is named")
        run("pactl", "set-source-mute", "fake_microphone", "1")
        check(sync("measure", *HIDDEN)["error"] == "microphone-muted", "a muted microphone is said, not opened")
        check(not list(pathlib.Path(f"{folder}/run").glob("ii-sync-*")), "no recording is left behind")


def main():
    parts = {"in-step": in_step, "not-heard": not_heard}
    if len(sys.argv) > 1:
        parts[sys.argv[1]]()
        sys.exit(1 if failures else 0)
    # Each on a server of its own, so both can run at once
    running = [subprocess.Popen([sys.executable, __file__, part]) for part in parts]
    sys.exit(max([abs(child.wait(100)) for child in running]))


if __name__ == "__main__":
    main()

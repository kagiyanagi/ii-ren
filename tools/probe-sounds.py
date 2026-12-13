#!/usr/bin/env python3
"""Record what scripts/sounds/player.py actually plays. Needs PipeWire; nothing is heard.

The volume tick went silent twice while everything reported success: Qt said Ready and
playing, the streams uncorked, the log stayed empty. The second time it was a saved
WirePlumber mute on the Notification role, which PipeWire gives every media.role=event
stream. Only recorded samples tell. So this loads a null sink, points the helper at it
(PULSE_SINK) and records it, then drives it as the shell does:

- one level change on the sink: one tick;
- a held key, the level changing every 29 ms: ticks back to back, every one whole (never
  cut into a click), and the last one starting after the last change, at the final level;
- a mute and an unmute: no tick, the level did not move;
- two events: two sounds at the spacing asked for.

Then every stream must be corked and without a role. The null sink is unloaded on exit.

Usage: python3 tools/probe-sounds.py
"""
import array
import json
import math
import os
import subprocess
import sys
import tempfile
import time
import wave
from pathlib import Path

II = Path(__file__).resolve().parent.parent / "dots/.config/quickshell/ii"
PLAYER = II / "scripts/sounds/player.py"
TICK = str(II / "assets/sounds/aosp/stereo/audio-volume-change.wav")
EVENT = str(II / "assets/sounds/aosp/stereo/dialog-error.ogg")
SINK = "ii-probe-sounds"
MARKER = "424242"  # the "shell pid" the helper stamps on its streams
HOLD = [1000 + 29 * i for i in range(12)]  # ms: a held key at Hyprland's repeat here
MUTES = [2600, 2800]
EVENTS = [3300, 3600]


def bursts(samples, rate=48000):
    """(onset ms, length ms) of each sound, split by 3 ms of digital silence. The length runs
    while the sound is within 30 dB of its own peak: the sink's level scales the recording,
    and a quieter tick would otherwise read shorter than a louder one."""
    window = rate // 1000
    peaks = [max(map(abs, samples[ms * window:(ms + 1) * window])) for ms in range(len(samples) // window)]
    found, start, quiet = [], None, 0
    for ms, peak in enumerate(peaks + [0, 0, 0]):
        if peak > 4:
            start = ms if start is None else start
            quiet = 0
        elif start is not None:
            quiet += 1
            if quiet == 3:
                sound = peaks[start:ms - 2]
                within = [i for i, p in enumerate(sound) if p >= max(sound) / 31.6]
                found.append((start, within[-1] + 1))
                start = None
    return found


def left(path):
    with wave.open(path) as w:
        return array.array("h", w.readframes(w.getnframes()))[::w.getnchannels()]


module = subprocess.run(["pactl", "load-module", "module-null-sink", f"sink_name={SINK}",
                         f"sink_properties=device.description={SINK}"],
                        capture_output=True, text=True, check=True).stdout.strip()
recorder = player = None
try:
    with tempfile.TemporaryDirectory(prefix="ii-probe-sounds-") as tmp:
        recording = os.path.join(tmp, "out.wav")
        subprocess.run(["pactl", "set-sink-volume", SINK, "30%"], check=True)
        recorder = subprocess.Popen(["pw-record", "-P", "{ stream.capture.sink=true }", "--target", SINK,
                                     "--rate", "48000", "--channels", "2", "--format", "s16", recording])
        player = subprocess.Popen([sys.executable, str(PLAYER), MARKER, os.path.join(tmp, "cache")],
                                  stdin=subprocess.PIPE, text=True, env=dict(os.environ, PULSE_SINK=SINK))

        def send(*command):
            player.stdin.write(json.dumps(list(command)) + "\n")
            player.stdin.flush()

        send("want", TICK, EVENT)
        send("tick", TICK)
        time.sleep(1.5)
        start = time.monotonic()

        def at(ms):
            time.sleep(max(0.0, start + ms / 1000 - time.monotonic()))

        subprocess.run(["pactl", "set-sink-volume", SINK, "40%"], check=True)
        for i, ms in enumerate(HOLD):
            at(ms)
            subprocess.Popen(["pactl", "set-sink-volume", SINK, f"{42 + 2 * i}%"])
        for ms in MUTES:
            at(ms)
            subprocess.run(["pactl", "set-sink-mute", SINK, "toggle"], check=True)
        for ms in EVENTS:
            at(ms)
            send("play", "event", EVENT)
        time.sleep(1.0)
        inputs = subprocess.run(["pactl", "-f", "json", "list", "sink-inputs"],
                                capture_output=True, text=True, check=True).stdout
        ours = [i for i in json.loads(inputs) if i["properties"].get("application.process.id") == MARKER]
        player.stdin.close()
        assert player.wait(5) == 0, f"player exited {player.returncode}"
        recorder.terminate()
        recorder.wait(5)
        heard = bursts(left(recording))
        whole = bursts(left(TICK))[0][1]

    assert len(ours) == 3, f"expected the tick voice and two event voices, found {len(ours)} streams"
    for stream in ours:
        assert stream["corked"], f"{stream['properties'].get('media.name')} is left uncorked: it holds the sink awake"
        assert "media.role" not in stream["properties"], "a stream carries media.role, so a saved role mute silences it"
    assert heard, "nothing was heard at all"
    # The first sound is the single change at 0 ms; everything else is timed from it.
    origin = heard[0][0]
    timed = [(onset - origin, length) for onset, length in heard]
    seen = f"(onset ms, length ms): {timed}"
    single = [b for b in timed if b[0] < HOLD[0] - 50]
    hold = [b for b in timed if HOLD[0] - 50 <= b[0] < MUTES[0] - 50]
    muted = [b for b in timed if MUTES[0] - 50 <= b[0] < EVENTS[0] - 50]
    events = [b for b in timed if b[0] >= EVENTS[0] - 50]
    assert len(single) == 1, f"one level change, {len(single)} sounds {seen}"
    assert not muted, f"a mute ticked {seen}"
    assert len(events) == 2 and abs(events[1][0] - events[0][0] - (EVENTS[1] - EVENTS[0])) <= 25, \
        f"two events {EVENTS[1] - EVENTS[0]} ms apart {seen}"
    span = HOLD[-1] - HOLD[0]
    most = math.ceil(span / whole) + 1
    assert 2 <= len(hold) <= most, f"a {span} ms hold should tick 2..{most} times back to back {seen}"
    assert all(length >= whole - 3 for _, length in single + hold), f"a tick was cut short of its {whole} ms {seen}"
    # A gap is the tick's quiet tail plus the wait for the graph to play the next one. Under
    # load that wait can miss one more cycle (1024 at 48 kHz): one 52 ms gap in four runs
    # while a browser played to Bluetooth (2026-12-13), against 25-29 ms otherwise.
    gaps = [b[0] - (a[0] + a[1]) for a, b in zip(hold, hold[1:])]
    assert all(gap <= 40 + 1024 * 1000 / 48000 for gap in gaps), \
        f"ticks of a held key did not follow each other: gaps {gaps} {seen}"
    # A change starts on the graph's next cycle: up to one quantum late (1024/48k, ~21 ms).
    assert hold[-1][0] >= HOLD[-1] - 25, f"the held key's last tick began before its last change {seen}"
finally:
    # A recorder left running outlives its null sink: WirePlumber moves it to the default
    # output, and it records whatever plays there.
    for process in (recorder, player):
        if process and process.poll() is None:
            process.kill()
            process.wait()
    subprocess.run(["pactl", "unload-module", module], check=False)

print(f"ok: one change, one tick; a {span} ms hold, {len(hold)} whole ticks back to back, the last after "
      f"the last change; mute silent; 2 events; 3 role-less streams, corked when idle")

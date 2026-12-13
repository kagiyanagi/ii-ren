#!/usr/bin/env python3
"""Audio controls tolerate absent devices; a held key steps from what it asked for; volume
ticks belong to one output.

Run the actual Audio.qml methods under node with absent, incomplete and working
nodes. These keys are available even on machines without a microphone or output,
and while PipeWire is reconnecting; a TypeError otherwise reaches the shell log.

Run Audio.qml's level and steps in Qt against a sink that reports the way Quickshell 0.3.2
did with Bluetooth earbuds (measured 2026-12-13): a set reads back at once; PipeWire
acknowledges each level on the device ~30 ms later, while a held key repeats every 29 ms;
a level set meanwhile waits, and the acknowledgement of the level before it lands after
it. Stepping from that report lost one step in six on the earbuds, and the OSD bar jumped
back.

Run its Bluetooth pacing against earbuds that answer through BlueZ's gdbus signals. BlueZ
sends earbuds one AVRCP level at a time and queues the rest until they answer, and
PipeWire passes it every level at once: through a held key the queue grew, the earbuds fell
behind the bar, and the tick kept the loudness the hold started at. A level must go only
once the last is answered, and it must be the latest asked for; answers from other devices
and other signals must not count; earbuds that never answer must not hold a level forever;
a change too small to move them must not wait; switching outputs must drop what waits.

Run the sound helper's tick rule (scripts/sounds/player.py, Levels) on the level reports a
sound server sends. Startup, an output appearing, switching outputs and mute stay silent;
a level change on the output the tick plays on ticks -- including the first press on an
output that was already known when it became the default (earbuds connecting), which a
reset on every switch used to swallow.
"""
import importlib.util
import re
import subprocess
import tempfile
from pathlib import Path

II = Path(__file__).resolve().parent.parent / "dots/.config/quickshell/ii"
audio = (II / "services/Audio.qml").read_text()
methods = "\n".join(re.search(rf"    function {name}\(\) \{{.*?\n    \}}", audio, re.S)[0]
                    for name in ("toggleMute", "toggleMicMute"))
subprocess.run(["node", "-e", """
const assert = require('node:assert/strict');
let sink, source;
const Audio = {get sink() { return sink; }, get source() { return source; }};
""" + methods + """
for (const node of [null, undefined, {}, {audio: null}, {audio: undefined}]) {
    sink = source = node;
    assert.doesNotThrow(toggleMute, 'mute with no output/audio');
    assert.doesNotThrow(toggleMicMute, 'mute with no microphone/audio');
}
sink = {audio: {muted: false}};
source = {audio: {muted: true}};
toggleMute();
assert.equal(sink.audio.muted, true);
assert.equal(source.audio.muted, true, 'output mute touched the microphone');
toggleMute();
assert.equal(sink.audio.muted, false);
toggleMicMute();
assert.equal(source.audio.muted, false);
assert.equal(sink.audio.muted, false, 'microphone mute touched the output');
toggleMicMute();
assert.equal(source.audio.muted, true);
"""], check=True)
print("ok: mute and mic-mute tolerate missing nodes/audio and toggle only their own device")

level = audio[audio.index("    property real askedVolume"):audio.index("    KeepAliveProcess {")]
steps = "\n".join(re.search(rf"    function {name}\(v?\) \{{.*?\n    \}}", audio, re.S)[0]
                  for name in ("setVolume", "incrementVolume", "decrementVolume"))
sink_changed = re.search(r"    onSinkChanged: \{.*?\n    \}", audio, re.S)[0]
assert "root.value" in steps and "Audio.value" not in steps, "the steps no longer start from root.value"
with tempfile.TemporaryDirectory(prefix="ii-audio-check-") as directory:
    test = Path(directory) / "tst_audio.qml"
    test.write_text('''import QtQuick
import QtTest
TestCase {
    id: root
    name: "SteadyLevel"
    property var sink: null
    readonly property real hardMaxValue: 2.0
    QtObject { id: earbuds; property real volume: 0.1; property bool muted: false; readonly property var volumes: [volume, volume] }
    QtObject { id: speakers; property real volume: 0.3; property bool muted: false; readonly property var volumes: [volume, volume] }
    readonly property var bluetooth: ({"api.bluez5.address": "2C:00:00:00:00:06"})
    function init() { // tests run in name order; each starts from the same devices
        sink = null
        earbuds.volume = 0.1
        speakers.volume = 0.3
    }
    function answer(step, device) {
        _bluezSignal(`/org/bluez/hci0/dev_${device ?? "2C_00_00_00_00_06"}/sep2/fd0: org.freedesktop.DBus.Properties.PropertiesChanged ('org.bluez.MediaTransport1', {'Volume': <uint16 ${step}>}, @as [])`)
    }
    QtObject { id: config; property var options: ({audio: {protection: {enable: false}}}) }
    QtObject { id: volumeProtection; property bool lastReady: false; property real lastVolume: 0; property real lastUserSetTime: 0 }
    QtObject { id: combineSinkProcess; function sync() {} }
''' + (level + steps + "\n" + sink_changed).replace("Config.", "config.") + '''
    function test_heldKey() {
        sink = {audio: earbuds}
        fuzzyCompare(root.value, 0.1, 1e-6, "the level before any press")
        incrementVolume()
        fuzzyCompare(earbuds.volume, 0.12, 1e-6, "first press")
        incrementVolume()
        incrementVolume()
        fuzzyCompare(earbuds.volume, 0.16, 1e-6, "a set reads back at once")
        earbuds.volume = 0.14 // the earbuds report the level before, after the newer set
        fuzzyCompare(root.value, 0.16, 1e-6, "the bar jumped back to a level the device had passed")
        incrementVolume()
        fuzzyCompare(earbuds.volume, 0.18, 1e-6, "a press stepped from the stale level and was lost")
        decrementVolume()
        fuzzyCompare(earbuds.volume, 0.16, 1e-6, "down steps from the level asked for too")
        earbuds.volume = 0.16 // the device catches up
        tryVerify(() => !root.settling, 1000, "the level asked for never gave way to the device's")
        earbuds.volume = 0.5 // another app moves it
        fuzzyCompare(root.value, 0.5, 1e-6, "a level set elsewhere is shown once settled")
        incrementVolume()
        fuzzyCompare(earbuds.volume, 0.52, 1e-6, "and stepped from")
    }

    function test_switchOutput() {
        sink = {audio: earbuds}
        earbuds.volume = 0.2
        incrementVolume()
        verify(root.settling)
        sink = {audio: speakers}
        verify(!root.settling, "the level asked for on the earbuds carried over to the speakers")
        fuzzyCompare(root.value, 0.3, 1e-6)
        incrementVolume()
        fuzzyCompare(speakers.volume, 0.32, 1e-6, "the first press on the new output")
    }

    function test_bluetoothHold() {
        earbuds.volume = 0.1
        sink = {audio: earbuds, properties: bluetooth}
        incrementVolume()
        fuzzyCompare(earbuds.volume, 0.12, 1e-6, "the first press goes at once")
        incrementVolume()
        incrementVolume()
        incrementVolume()
        fuzzyCompare(earbuds.volume, 0.12, 1e-6, "a level went before the earbuds answered the last: BlueZ queues it behind")
        fuzzyCompare(root.value, 0.18, 1e-6, "the bar shows the level asked for")
        answer(15, "AA_BB_CC_DD_EE_FF")
        _bluezSignal("/org/bluez/hci0/dev_2C_00_00_00_00_06: org.freedesktop.DBus.Properties.PropertiesChanged ('org.bluez.Device1', {'RSSI': <int16 -60>}, @as [])")
        fuzzyCompare(earbuds.volume, 0.12, 1e-6, "another device's answer, or a signal that is no answer, let a level through")
        answer(15)
        fuzzyCompare(earbuds.volume, 0.18, 1e-6, "the answer sends the latest level asked for, past the ones between")
        incrementVolume()
        fuzzyCompare(earbuds.volume, 0.18, 1e-6, "the earbuds hold one level at a time")
        answer(23)
        fuzzyCompare(earbuds.volume, 0.20, 1e-6, "and the next goes on their answer")
        answer(25)
        decrementVolume()
        fuzzyCompare(earbuds.volume, 0.18, 1e-6, "with nothing in hand, a press goes at once")
        answer(23)
        root.setVolume(0.182) // under one AVRCP step: PipeWire sends the earbuds nothing
        verify(!root._awaitingAnswer, "a change too small to reach the earbuds waits for an answer that never comes")
    }

    function test_bluetoothNoAnswer() {
        earbuds.volume = 0.3
        sink = {audio: earbuds, properties: bluetooth}
        incrementVolume()
        incrementVolume()
        fuzzyCompare(earbuds.volume, 0.32, 1e-6)
        tryVerify(() => Math.abs(earbuds.volume - 0.34) < 1e-6, 1000, "a level waited forever on earbuds that never answer")
        tryVerify(() => !root._awaitingAnswer, 1000)
    }

    function test_bluetoothSlowAnswer() {
        earbuds.volume = 0.5
        sink = {audio: earbuds, properties: bluetooth}
        incrementVolume()
        wait(300)
        answer(66) // a slow answer: later levels wait about twice as long for theirs
        incrementVolume()
        incrementVolume()
        wait(400) // past the moment the level asked for usually gives way
        fuzzyCompare(earbuds.volume, 0.54, 1e-6, "a slow answer was taken for none, and a second level queued behind the first")
        fuzzyCompare(root.value, 0.56, 1e-6, "the bar fell back while a level waited for the earbuds")
        answer(69)
        fuzzyCompare(earbuds.volume, 0.56, 1e-6)
    }

    function test_bluetoothSwitchOutput() {
        earbuds.volume = 0.2
        speakers.volume = 0.3
        sink = {audio: earbuds, properties: bluetooth}
        incrementVolume()
        incrementVolume()
        sink = {audio: speakers}
        verify(!root._awaitingAnswer && isNaN(root._queuedLevel), "the earbuds' waiting level carried over to the speakers")
        wait(400)
        fuzzyCompare(speakers.volume, 0.3, 1e-6, "a level asked of the earbuds landed on the speakers")
        fuzzyCompare(earbuds.volume, 0.22, 1e-6, "a level waiting when the output changed still went to the earbuds")
        incrementVolume()
        incrementVolume()
        fuzzyCompare(speakers.volume, 0.34, 1e-6, "speakers apply at once and are never held back")
    }
}
''')
    runner = "/usr/lib/qt6/bin/qmltestrunner" if Path("/usr/lib/qt6/bin/qmltestrunner").exists() else "qmltestrunner"
    result = subprocess.run([runner, "-platform", "offscreen", "-input", directory],
                            capture_output=True, text=True, timeout=15)
    assert result.returncode == 0, result.stdout + result.stderr
    print(result.stdout.strip())

# The tick rule. Importing the helper loads libpulse but connects to nothing.
spec = importlib.util.spec_from_file_location("player", II / "scripts/sounds/player.py")
player = importlib.util.module_from_spec(spec)
spec.loader.exec_module(player)
levels = player.Levels()
speakers, earbuds, dock = 56, 500, 777
assert not levels.report(speakers, 15732) and not levels.report(earbuds, 6569), "the levels read at startup"
levels.follow(earbuds)
assert levels.report(earbuds, 7864), "a press on the output the tick plays on"
assert not levels.report(earbuds, 7864), "a report with the level unchanged (mute, state, latency)"
assert not levels.report(speakers, 20000), "a level change on another output"
levels.follow(speakers)
assert not levels.report(earbuds, 9000), "the earbuds, once the tick left them"
assert levels.report(speakers, 21000), "the first press on an output already known when it became the default"
levels.removed(earbuds)
assert not levels.report(earbuds, 9000), "earbuds reconnecting: their first report"
levels.follow(earbuds)
assert levels.report(earbuds, 9500), "the first press after they reconnected and became the default"
levels.follow(dock)
assert not levels.report(dock, 100), "an output the tick moved to before its first report"
assert levels.report(dock, 200), "and a press on it"
print("ok: the volume tick sounds for level changes on its own output only")

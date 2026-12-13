pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.modules.common.utils
import "combineStream.js" as Combine

/**
 * A nice wrapper for default Pipewire audio sink and source.
 */
Singleton {
    id: root

    // Misc props
    property bool ready: Pipewire.defaultAudioSink?.ready ?? false
    property PwNode sink: Pipewire.defaultAudioSink
    property PwNode source: Pipewire.defaultAudioSource
    readonly property real hardMaxValue: 2.00 // People keep joking about setting volume to 5172% so...

    // The output's level, as shown and stepped from. Quickshell reports a level the moment
    // it is set, and again when PipeWire acknowledges it on the device; a level set before
    // that waits, and the acknowledgement of the one before lands after it, as a change
    // back. On the earbuds the acknowledgement took ~30ms, and a held key repeats every
    // 29ms (measured 2026-12-13): stepping from that report lost a step now and then, and
    // the OSD bar jumped back. For a moment after a set, and while a level waits for the
    // earbuds (below), the level is the one asked for.
    property real askedVolume: 0
    property bool settling: false
    readonly property real value: (root.settling || !isNaN(root._queuedLevel)) ? root.askedVolume : (root.sink?.audio.volume ?? 0)
    Timer {
        id: settleTimer
        interval: 250
        onTriggered: root.settling = false
    }

    // Bluetooth earbuds that set their own volume (AVRCP) take one level at a time. PipeWire
    // reports a level as set at once and hands it straight to BlueZ, which sends the earbuds
    // one level and holds the rest until they answer (PipeWire 1.6 bluez5-dbus.c
    // transport_set_volume, BlueZ 5.88 avctp.c process_queue). A held key repeats every
    // 29ms, and whenever the earbuds answer slower than that the levels queue up: through a
    // hold the earbuds fell further behind the bar, and the tick, played on PipeWire's
    // report, kept the loudness the hold started at (2026-12-13). So a level goes to them
    // once they have answered the one before, and it is the latest one asked for. BlueZ
    // reports an answer as the transport's Volume; earbuds that never answer (PipeWire's
    // software volume) and lost answers cost at most the timeout per level.
    readonly property string _bluetoothAddress: root.sink?.properties?.["api.bluez5.address"] ?? ""
    property bool _awaitingAnswer: false
    property real _queuedLevel: NaN // asked for while the earbuds had a level in hand
    property int _deviceStep: -1 // their AVRCP level (0-127), as last sent or answered
    property real _sentAt: 0
    property real _answerTime: -1 // the slowest answer seen from this output, in ms
    Timer {
        id: answerTimeout
        interval: root._answerTime < 0 ? 150 : Math.min(1000, Math.max(150, 2 * root._answerTime))
        onTriggered: root._answered(-1)
    }

    // PipeWire's AVRCP level for a node: its loudest channel, on Quickshell's scale, 0-127
    function _avrcpStep(audio) {
        const volumes = audio.volumes ?? [audio.volume];
        let loudest = 0;
        for (let i = 0; i < volumes.length; i++)
            loudest = Math.max(loudest, volumes[i]);
        return Math.round(Math.min(1, loudest) * 127);
    }

    function _send(target) {
        const audio = root.sink.audio;
        const before = root._deviceStep >= 0 ? root._deviceStep : root._avrcpStep(audio);
        audio.volume = target;
        if (root._bluetoothAddress === "") return;
        const step = root._avrcpStep(audio);
        if (step === before) return; // the earbuds' level stays, so PipeWire sends them nothing
        root._deviceStep = step;
        root._awaitingAnswer = true;
        root._sentAt = Date.now();
        answerTimeout.restart();
    }

    // The earbuds' answer (their level, 0-127), or -1 when none came in time
    function _answered(step) {
        if (step >= 0) {
            root._deviceStep = step;
            if (root._sentAt > 0) root._answerTime = Math.max(root._answerTime, Date.now() - root._sentAt);
            root._sentAt = 0;
        }
        if (!root._awaitingAnswer) return;
        answerTimeout.stop();
        root._awaitingAnswer = false;
        if (isNaN(root._queuedLevel) || !root.sink?.audio) return;
        const next = root._queuedLevel;
        root._queuedLevel = NaN;
        root.settling = true; // through Quickshell's acknowledgement of it, as for any set
        settleTimer.restart();
        root._send(next);
    }

    // gdbus monitor's line for an answer:
    // /org/bluez/hci0/dev_2C_00_00_00_00_06/sep2/fd0: org.freedesktop.DBus.Properties.PropertiesChanged ('org.bluez.MediaTransport1', {'Volume': <uint16 7>}, @as [])
    function _bluezSignal(line) {
        const found = line.match(/\/dev_((?:[0-9A-F]{2}_){5}[0-9A-F]{2})\/\S*: org\.freedesktop\.DBus\.Properties\.PropertiesChanged \('org\.bluez\.MediaTransport1', .*'Volume': <uint16 (\d+)>/);
        if (found && found[1].replace(/_/g, ":") === root._bluetoothAddress)
            root._answered(Number(found[2]));
    }

    KeepAliveProcess {
        wanted: root._bluetoothAddress !== ""
        args: ["gdbus", "monitor", "--system", "--dest", "org.bluez"]
        stdout: SplitParser {
            onRead: line => root._bluezSignal(line)
        }
    }

    function friendlyDeviceName(node) {
        return (node.nickname || node.description || Translation.tr("Unknown"));
    }
    function appNodeDisplayName(node) {
        return (node.properties["application.name"] || node.description || node.name)
    }

    // Lists
    function correctType(node, isSink) {
        // Our own combined device and its per-member streams are plumbing, not
        // something to pick or show a slider for.
        return (node.isSink === isSink) && node.audio && !root.isCombineNode(node)
    }
    // The shell's own streams: SoundService's clicks and chimes showed in every
    // mixer as rows of "quickshell - QtmPulseStream-<pid>-<n>". Their loudness is
    // the system volume.
    function isOwnStream(node) {
        return Number(node.properties?.["application.process.id"] ?? 0) === Quickshell.processId
    }
    function appNodes(isSink) {
        return Pipewire.nodes.values.filter((node) => { // Should be list<PwNode> but it breaks ScriptModel
            return root.correctType(node, isSink) && node.isStream && !root.isOwnStream(node)
        })
    }
    function devices(isSink) {
        return Pipewire.nodes.values.filter(node => {
            return root.correctType(node, isSink) && !node.isStream
        })
    }
    readonly property list<var> outputAppNodes: root.appNodes(true)
    readonly property list<var> inputAppNodes: root.appNodes(false)
    readonly property list<var> outputDevices: root.devices(true)
    readonly property list<var> inputDevices: root.devices(false)

    // Signals
    signal sinkProtectionTriggered(string reason);

    // Controls
    function setVolume(v) {
        if (!sink?.audio) return;
        const maxAllowed = (Config.options.audio?.protection?.enable ? Config.options.audio.protection.maxAllowed / 100 : root.hardMaxValue);
        const target = Math.max(0, Math.min(maxAllowed, v));
        volumeProtection.lastUserSetTime = Date.now();
        volumeProtection.lastVolume = target;
        root.askedVolume = target;
        root.settling = true;
        settleTimer.restart();
        if (root._awaitingAnswer)
            root._queuedLevel = target; // goes when the earbuds answer
        else
            root._send(target);
        if (sink.audio.muted && target > 0) {
            sink.audio.muted = false;
        }
    }

    function setSourceVolume(v) {
        if (!source?.audio) return;
        const target = Math.max(0, Math.min(1, v));
        source.audio.volume = target;
        if (source.audio.muted && target > 0) {
            source.audio.muted = false;
        }
    }

    function toggleMute() {
        if (!sink?.audio) return;
        sink.audio.muted = !sink.audio.muted;
    }

    function toggleMicMute() {
        if (!source?.audio) return;
        source.audio.muted = !source.audio.muted;
    }

    function incrementVolume() {
        const currentVolume = root.value;
        const step = currentVolume < 0.1 ? 0.01 : 0.02 || 0.2;
        root.setVolume(currentVolume + step);
    }

    function decrementVolume() {
        const currentVolume = root.value;
        const step = currentVolume < 0.1 ? 0.01 : 0.02 || 0.2;
        root.setVolume(currentVolume - step);
    }

    function setDefaultSink(node) {
        Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultSource(node) {
        Pipewire.preferredDefaultAudioSource = node;
    }

    IpcHandler {
        target: "audio"

        function setVolume(v: real): void {
            root.setVolume(v);
        }

        function setSourceVolume(v: real): void {
            root.setSourceVolume(v);
        }

        function toggleMute(): void {
            root.toggleMute();
        }

        function toggleMicMute(): void {
            root.toggleMicMute();
        }

        function incrementVolume(): void {
            root.incrementVolume();
        }

        function decrementVolume(): void {
            root.decrementVolume();
        }
    }

    // Playing to (or recording from) several devices at once. The member list is
    // the whole state: none is a plain default device, one is multi-device mode
    // with a single member, two or more get a combined virtual device.
    readonly property list<string> combinedSinkNames: Config.options.audio.combinedSinks
    readonly property list<string> combinedSourceNames: Config.options.audio.combinedSources
    readonly property PwNode combineSink: Pipewire.nodes.values.find(node => node.name === Combine.nodeName(true)) ?? null
    readonly property PwNode combineSource: Pipewire.nodes.values.find(node => node.name === Combine.nodeName(false)) ?? null

    function isCombineNode(node) {
        return (node?.name ?? "").includes(Combine.NODE_PREFIX);
    }
    function combinedNames(isSink) {
        return isSink ? root.combinedSinkNames : root.combinedSourceNames;
    }
    function multiDeviceEnabled(isSink) {
        return root.combinedNames(isSink).length > 0;
    }
    function isActiveDevice(node, isSink) {
        if (root.multiDeviceEnabled(isSink)) return root.combinedNames(isSink).includes(node.name);
        return node.id === (isSink ? Pipewire.defaultAudioSink?.id : Pipewire.defaultAudioSource?.id);
    }
    function deviceByName(isSink, name) {
        return root.devices(isSink).find(device => device.name === name) ?? null;
    }
    function setDefaultDevice(node, isSink) {
        if (!node) return; // a null default is a metadata write quickshell chokes on
        if (isSink) root.setDefaultSink(node);
        else root.setDefaultSource(node);
    }
    // One master for the lot: a device joining the set starts at unity and the combined
    // device carries the level, so none has to be cranked up by hand before switching this
    // on. After that each member's own volume is its balance against the others, and is
    // left alone -- a reload for a new member must not flatten it. A device dropping out
    // of the set keeps the level it was last playing at.
    function combineProcess(isSink) {
        return isSink ? combineSinkProcess : combineSourceProcess;
    }
    function setNodeVolume(node, volume) {
        // wpctl rather than node.audio, which is only writable for a tracked node
        if (node) Quickshell.execDetached(["wpctl", "set-volume", `${node.id}`, `${Math.max(0, Math.min(1, volume))}`]);
    }
    function levelToCarry(isSink) {
        const current = isSink ? root.sink : root.source;
        return root.isCombineNode(current) ? (current.audio?.volume ?? 1) : root.combineProcess(isSink).seedVolume;
    }

    // ponytail: quickshell 0.2.1 (PwDefaultTracker) drops its "node destroyed" watch on a
    // default change and then segfaults on the stale pointer, so the default has to move
    // onto a real device while the combined one is still alive. Drop the dance once fixed.
    function setCombinedNames(isSink, names) {
        const previous = root.combinedNames(isSink);
        const level = root.levelToCarry(isSink);
        const stream = root.combineProcess(isSink);
        if (previous.length < 2 && names.length > 1) // the level in use becomes the master
            stream.seedVolume = (isSink ? root.sink : root.source)?.audio?.volume ?? 1;
        // Going combined levels everyone, the device in use included; later, only newcomers.
        const joining = previous.length < 2 ? names : names.filter(name => !previous.includes(name));
        stream.joining = names.length < 2 ? [] : stream.joining.filter(name => names.includes(name)).concat(joining);
        const leaving = names.length < 2 ? previous : previous.filter(name => !names.includes(name));
        leaving.forEach(name => root.setNodeVolume(root.deviceByName(isSink, name), level));
        if (names.length < 2) {
            const keep = root.deviceByName(isSink, names[0] ?? root.combinedNames(isSink)[0] ?? "");
            if (keep) root.setDefaultDevice(keep, isSink);
        }
        if (isSink) Config.options.audio.combinedSinks = names;
        else Config.options.audio.combinedSources = names;
    }

    // A click picks one device, or adds/drops a member while multi-device mode is on.
    function pickDevice(node, isSink) {
        if (!node) return;
        if (!root.multiDeviceEnabled(isSink)) {
            root.setDefaultDevice(node, isSink);
            return;
        }
        const names = Combine.toggleMember(root.combinedNames(isSink), node.name);
        if (names) root.setCombinedNames(isSink, names);
    }

    function setMultiDeviceEnabled(isSink, enabled) {
        if (enabled) {
            const current = isSink ? root.sink : root.source;
            // Seed with the device in use, never with a leftover combined one
            root.setCombinedNames(isSink, (current && !root.isCombineNode(current)) ? [current.name] : []);
            return;
        }
        root.setCombinedNames(isSink, []);
    }

    onCombinedSinkNamesChanged: combineSinkProcess.sync()
    onCombinedSourceNamesChanged: combineSourceProcess.sync()
    onCombineSinkChanged: if (root.combineSink) Pipewire.preferredDefaultAudioSink = root.combineSink;
    onCombineSourceChanged: if (root.combineSource) Pipewire.preferredDefaultAudioSource = root.combineSource;

    // Internals
    component CombineStream: Process {
        id: stream
        required property bool isSink
        property list<string> loadedNames: [] // what the running module was started with
        property real seedVolume: 1 // the master level to hand the combined device
        property bool restarting: false
        property list<string> joining: [] // members still to be brought to unity
        readonly property PwNode node: stream.isSink ? root.combineSink : root.combineSource

        // Held off a moment: a fresh node drops a volume set that lands too early, and a
        // member raised while it is still the default gets reverted by the protection.
        property Timer levelTimer: Timer {
            interval: 300
            onTriggered: {
                root.setNodeVolume(stream.node, stream.seedVolume);
                stream.joining.forEach(name => root.setNodeVolume(root.deviceByName(stream.isSink, name), 1));
                stream.joining = [];
            }
        }

        onNodeChanged: if (stream.node) stream.levelTimer.restart();

        function sync() {
            const names = root.combinedNames(isSink);
            if (running && names.join() === loadedNames.join()) return; // already as asked
            if (running) {
                // Stopping while the default still points at the combined node crashes
                // quickshell, so hold until onSinkChanged brings us back here.
                if (names.length < 2 && root.isCombineNode(isSink ? root.sink : root.source)
                    && root.devices(isSink).length > 0) return;
                restarting = names.length > 1; // a new member list needs a fresh load
                if (restarting) seedVolume = root.levelToCarry(isSink); // keep the level across the reload
                running = false;
                return;
            }
            if (names.length < 2) return;
            loadedNames = names;
            command = Combine.command(isSink, names,
                isSink ? Translation.tr("Multiple devices") : Translation.tr("Multiple microphones"));
            running = true;
        }

        onExited: {
            loadedNames = [];
            if (!restarting) return;
            restarting = false;
            sync();
        }
    }
    CombineStream {
        id: combineSinkProcess
        isSink: true
    }
    CombineStream {
        id: combineSourceProcess
        isSink: false
    }
    PwObjectTracker {
        objects: [sink, source]
    }

    // An unbound node has empty properties, so isOwnStream() cannot see whose a
    // stream is until something binds it. Streams are a handful of nodes.
    PwObjectTracker {
        objects: Pipewire.nodes.values.filter(node => node.isStream)
    }

    onSinkChanged: {
        volumeProtection.lastReady = false; // another device, another volume
        root.settling = false; // the level asked for was the last output's
        settleTimer.stop();
        answerTimeout.stop(); // and so was a level waiting for its answer
        root._awaitingAnswer = false;
        root._queuedLevel = NaN;
        root._deviceStep = -1;
        root._sentAt = 0;
        root._answerTime = -1;
        combineSinkProcess.sync(); // the default may just have left the combined node
    }
    onSourceChanged: combineSourceProcess.sync()

    Connections { // Protection against sudden volume changes
        id: volumeProtection
        target: sink?.audio ?? null
        property bool lastReady: false
        property real lastVolume: 0
        property real lastUserSetTime: 0
        function onVolumeChanged() {
            if (!Config.options.audio.protection.enable) return;
            const newVolume = sink.audio.volume;
            // when resuming from suspend, we should not write volume to avoid pipewire volume reset issues
            if (isNaN(newVolume) || newVolume === undefined || newVolume === null) {
                lastReady = false;
                lastVolume = 0;
                return;
            }
            if (!lastReady) {
                lastVolume = newVolume;
                lastReady = true;
                return;
            }
            const maxAllowedIncrease = Config.options.audio.protection.maxAllowedIncrease / 100; 
            const maxAllowed = Config.options.audio.protection.maxAllowed / 100;

            const isRecentUserChange = (Date.now() - lastUserSetTime < 600);

            if (!isRecentUserChange && (newVolume - lastVolume > maxAllowedIncrease)) {
                sink.audio.volume = lastVolume;
                root.sinkProtectionTriggered(Translation.tr("Illegal increment"));
            } else if (newVolume > maxAllowed || newVolume > root.hardMaxValue) {
                root.sinkProtectionTriggered(Translation.tr("Exceeded max allowed"));
                sink.audio.volume = Math.min(lastVolume, maxAllowed);
            }
            lastVolume = sink.audio.volume;
        }
    }

    // The volume tick is the sound helper's (scripts/sounds/player.py): it plays it when
    // the output reports a new level, the one just set, which earbuds are sent at the same
    // moment (see the pacing above).
}

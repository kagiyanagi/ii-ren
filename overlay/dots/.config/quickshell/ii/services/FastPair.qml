pragma Singleton
pragma ComponentBehavior: Bound

import "fastPairAdverts.js" as Adverts
import qs
import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

/**
 * Offers a nearby unpaired Bluetooth device for one-tap pairing, as Android's
 * Fast Pair does, and drives modules/ii/fastPair/FastPairPopup.qml. Pairing
 * goes through BluetoothAgent, so a device that asks for a code is answered by
 * the shell's own pairing card. Off by default: looking for devices costs radio
 * and battery, even at one scan round per `scanRest` seconds.
 */
Singleton {
    id: root

    readonly property var options: Config.options.bluetooth.fastPair
    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter

    property BluetoothDevice candidate: null
    property bool popupShown: false
    // Independent of popupShown: closing the card does not abort a connect.
    property bool busy: false
    property bool failed: false
    // Nothing can pair without the agent; Connect says so instead of failing.
    readonly property bool agentUnavailable: !BluetoothAgent.ready

    // The link held: the connected card takes over from here.
    signal connected(BluetoothDevice device)

    // address -> advert, straight from BlueZ (fastPairAdverts.js).
    property var adverts: ({})
    // key -> ms before which a device is not offered again. In memory: a
    // dismissal means "not now", and ignoredDevices is the permanent list.
    property var suppressedUntil: ({})

    // Address and name both: during discovery one pair of earbuds is a classic
    // and an LE object with different addresses, and the LE one rotates.
    function identityKeys(device) {
        return [device?.address, device?.name].filter(key => !!key);
    }

    function suppressed(device) {
        const now = Date.now();
        return root.identityKeys(device).some(key => (root.suppressedUntil[key] ?? 0) > now);
    }

    function ignored(device) {
        return root.identityKeys(device).some(key => root.options.ignoredDevices.includes(key));
    }

    // Wall-clock, kept in Config: "not for six hours" outlives a reload.
    readonly property real mutedUntil: root.options.mutedUntil
    readonly property bool muted: root.mutedUntil > 0
    // The pointer is on the card or its options are open: the timeout waits.
    property bool interacting: false

    // An unresolved name is just the MAC, which is nothing worth offering.
    readonly property var macNameRegex: /^([0-9A-Fa-f]{2}[-:]){5}[0-9A-Fa-f]{2}$/

    function pickCandidate() {
        // busy: discovery is shared, and a dump landing mid-attempt must not
        // replace the device being paired.
        if (root.popupShown || root.busy || root.muted)
            return;
        let best = null;
        let bestRssi = -999;
        for (const device of (Bluetooth.devices?.values ?? [])) {
            if (!root.worthOffering(device))
                continue;
            const advert = root.adverts[device.address];
            if (!advert || advert.rssi < root.options.rssiThreshold)
                continue;
            if (root.options.audioOnly && !advert.audio)
                continue;
            if (advert.rssi > bestRssi) {
                best = device;
                bestRssi = advert.rssi;
            }
        }
        if (!best)
            return;
        root.candidate = best;
        root.busy = false;
        root.failed = false;
        root.popupShown = true;
    }

    function connectCandidate() {
        const device = root.candidate;
        if (!device || root.agentUnavailable)
            return;
        // busy drops shouldScan: pairing during an inquiry is unreliable.
        root.busy = true;
        root.failed = false;
        connectTimeout.restart();
        // Trusted up front: no service authorisation prompt, and the device
        // reconnects on its own next time.
        device.trusted = true;
    }

    function finishConnect() {
        const device = root.candidate;
        root.busy = false;
        connectTimeout.stop();
        root.dismiss(0);
        root.connected(device);
    }

    function abandon() {
        if (!root.busy)
            return;
        root.busy = false;
        connectTimeout.stop();
        settle.stop();
        root.failed = true;
    }

    // Hides the card; an attempt in flight keeps running.
    function dismiss(suppressMs) {
        const keys = suppressMs > 0 ? root.identityKeys(root.candidate) : [];
        if (keys.length > 0) {
            // Expired entries go as new ones come in. No Object.fromEntries in
            // the shell's JS engine.
            const now = Date.now();
            const next = {};
            for (const [key, until] of Object.entries(root.suppressedUntil)) {
                if (until > now)
                    next[key] = until;
            }
            for (const key of keys)
                next[key] = now + suppressMs;
            root.suppressedUntil = next;
        }
        root.popupShown = false;
    }

    function muteAll(ms) {
        root.options.mutedUntil = Date.now() + ms;
        root.dismiss(0);
    }

    function unmute() {
        root.options.mutedUntil = 0;
    }

    // By name, since the address it was offered under may rotate away.
    function ignoreCandidate() {
        const key = root.candidate?.name || root.candidate?.address;
        if (key && !root.options.ignoredDevices.includes(key))
            root.options.ignoredDevices = [...root.options.ignoredDevices, key];
        root.dismiss(0);
    }

    // Polled: a Qt interval is not the wall clock across a suspend.
    Timer {
        running: root.muted
        repeat: true
        triggeredOnStart: true
        interval: 30000
        onTriggered: {
            if (Date.now() >= root.mutedUntil)
                root.unmute();
        }
    }

    Connections {
        target: BluetoothAgent
        function onReadyChanged() {
            if (!BluetoothAgent.ready)
                root.abandon();
        }
    }

    Connections {
        target: root.candidate
        enabled: root.candidate !== null

        // BlueZ raises the link during pairing and drops it seconds later, so
        // the first "connected" is not the real one: wait for it to hold.
        function onConnectedChanged() {
            if (!root.busy)
                return;
            if (!root.candidate?.connected) {
                settle.stop();
                return;
            }
            settle.restart();
        }
    }

    Timer {
        id: settle
        interval: 9000
        onTriggered: {
            if (root.candidate?.connected)
                root.finishConnect();
        }
    }

    // Pair() fails with "Page Timeout" while earbuds settle into pairing mode.
    Timer {
        running: root.busy && BluetoothAgent.ready && root.candidate && !root.candidate.paired
        repeat: true
        interval: 5000
        triggeredOnStart: true
        onTriggered: root.candidate.pair()
    }

    // The link drops once more after bonding, and Quickshell has no
    // ServicesResolved, so one Connect() is never enough.
    Timer {
        running: root.busy && root.candidate && root.candidate.paired && !root.candidate.connected
        repeat: true
        interval: 2000
        triggeredOnStart: true
        onTriggered: root.candidate.connect()
    }

    Timer {
        id: connectTimeout
        interval: 60000
        onTriggered: {
            if (!root.busy)
                return;
            console.warn("FastPair: gave up on", root.candidate?.name ?? "device", "- paired =", root.candidate?.paired ?? false, "connected =", root.candidate?.connected ?? false);
            root.abandon();
        }
    }

    Timer {
        running: root.popupShown && !root.busy && !root.interacting && root.options.popupTimeout > 0
        interval: 1000 * root.options.popupTimeout
        onTriggered: root.dismiss(root.options.snoozeSeconds * 1000)
    }

    // Off the moment anything connects, as scanning stutters A2DP, and while the screen is
    // locked, where no card shows. A scan a surface asked for is that surface's to end.
    readonly property bool canScan: Config.ready && root.options.enable && !root.muted && (root.adapter?.enabled ?? false) && !BluetoothStatus.connected && !root.busy && !BluetoothStatus.scanRequested && !GlobalStates.screenLocked
    // Discovery back to back draws ~0.45 W, a tenth of an idle laptop. One BlueZ round takes
    // ~10 s and sees whatever is in pairing mode, so a rest between rounds costs only delay.
    readonly property int roundMs: 11000
    property bool resting: false
    readonly property bool shouldScan: root.canScan && !root.resting

    onCanScanChanged: root.resting = false

    // The card on screen keeps the round going: BlueZ forgets an unseen device after 30 s.
    Timer {
        running: root.shouldScan && (root.adapter?.discovering ?? false) && !root.popupShown && root.options.scanRest > 0
        interval: root.roundMs
        onTriggered: root.resting = true
    }
    Timer {
        running: root.canScan && root.resting
        interval: 1000 * root.options.scanRest
        onTriggered: root.resting = false
    }

    // The two things that end anyone's scan: a pairing attempt and a live link.
    readonly property bool mustStop: root.options.enable && (root.busy || BluetoothStatus.connected)

    function applyScanState() {
        if (!root.adapter || (BluetoothStatus.scanRequested && !root.mustStop))
            return;
        if (root.shouldScan)
            BluetoothStatus.backgroundScan = true;
        if (root.adapter.discovering !== root.shouldScan)
            root.adapter.discovering = root.shouldScan;
    }

    // Cleared by the adapter, not by the request to stop: until BlueZ answers, the scan
    // still running is ours.
    Connections {
        target: root.adapter
        function onDiscoveringChanged() {
            if (!root.adapter.discovering)
                BluetoothStatus.backgroundScan = false;
        }
    }

    // callLater: all three fire in one tick at startup, and BlueZ refuses a
    // second StartDiscovery before the first lands.
    onShouldScanChanged: Qt.callLater(root.applyScanState)
    onMustStopChanged: Qt.callLater(root.applyScanState)
    onAdapterChanged: Qt.callLater(root.applyScanState)
    Component.onCompleted: Qt.callLater(root.applyScanState)

    // The setter is fire-and-forget and BlueZ says "Resource Not Ready" while
    // the adapter comes up, so re-assert until it sticks.
    Timer {
        running: root.shouldScan && !(root.adapter?.discovering ?? false)
        repeat: true
        interval: 3000
        onTriggered: root.applyScanState()
    }

    function worthOffering(device): bool {
        return device && !device.paired && !device.connected && !device.pairing && !root.macNameRegex.test(device.name ?? "") && !root.suppressed(device) && !root.ignored(device);
    }

    // Quickshell exposes no RSSI or service data, so read them off BlueZ - but only while
    // something nearby could be offered; most rounds find nothing new.
    Timer {
        running: root.options.enable && !root.muted && !root.busy && (root.adapter?.discovering ?? false) && !root.popupShown
        repeat: true
        interval: 2000
        triggeredOnStart: true
        onTriggered: {
            if ((Bluetooth.devices?.values ?? []).some(root.worthOffering))
                busctlDump.running = true;
        }
    }

    Process {
        id: busctlDump
        command: ["busctl", "--system", "--json=short", "call", "org.bluez", "/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects"]
        stdout: StdioCollector {
            id: dumpCollector
            onStreamFinished: {
                const parsed = Adverts.parseAdverts(dumpCollector.text);
                if (!parsed)
                    return; // busctl raced or failed; keep the previous map
                root.adverts = parsed;
                root.pickCandidate();
            }
        }
    }
}

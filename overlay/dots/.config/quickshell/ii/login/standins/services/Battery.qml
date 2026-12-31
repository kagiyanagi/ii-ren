pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

/** services/Battery.qml from the kernel's own files: SDDM's greeter has no UPower. */
Singleton {
    id: root

    readonly property string folder: Config.given.power?.battery ?? ""
    readonly property var chargers: Config.given.power?.chargers ?? []

    property bool available: false
    property real percentage: 1
    readonly property int percent: Math.round(root.percentage * 100)
    property string status: ""
    property bool isPluggedIn: false
    property int limit: 100
    property real minutesToFull: 0
    readonly property bool isCharging: root.status === "Charging"
    readonly property bool isFull: root.percent >= 100 || root.status === "Full"
    readonly property bool chargeLimitReached: root.available && root.isPluggedIn && !root.isCharging && root.limit < 100 && root.percent >= root.limit - 1

    readonly property string chargeNote: {
        if (!root.available || !root.isPluggedIn)
            return "";
        if (root.chargeLimitReached)
            return Translation.tr("Held at %1%").arg(root.limit);
        if (root.isFull)
            return Translation.tr("Charged");
        if (!root.isCharging)
            return Translation.tr("Plugged in");
        const minutes = Math.round(root.minutesToFull);
        if (minutes <= 0)
            return Translation.tr("Charging");
        const time = minutes >= 60 ? Translation.tr("%1h %2m").arg(Math.floor(minutes / 60)).arg(minutes % 60) : Translation.tr("%1m").arg(minutes);
        return root.limit < 100 ? Translation.tr("%1% in %2").arg(root.limit).arg(time) : Translation.tr("Full in %1").arg(time);
    }

    readonly property list<string> names: ["capacity", "status", "charge_control_end_threshold", "energy_full", "energy_now", "power_now", "charge_full", "charge_now", "current_now"]
    function look(): void {
        if (root.folder !== "")
            Files.read(root.names.map(name => `${root.folder}/${name}`).concat(root.chargers.map(charger => `${charger}/online`)), root.take);
    }
    function take(texts: var): void {
        const text = name => texts[`${root.folder}/${name}`] ?? "";
        const number = name => Number(text(name)) || 0;
        root.available = text("capacity") !== "";
        if (!root.available)
            return;
        root.percentage = Math.max(0, Math.min(1, number("capacity") / 100));
        root.status = text("status");
        root.isPluggedIn = root.isCharging || root.chargers.some(charger => texts[`${charger}/online`] === "1");
        root.limit = number("charge_control_end_threshold") || 100;
        // A battery counts in energy or in charge.
        const energy = number("energy_full") > 0;
        const full = number(energy ? "energy_full" : "charge_full") * root.limit / 100;
        const now = number(energy ? "energy_now" : "charge_now");
        const rate = number(energy ? "power_now" : "current_now");
        root.minutesToFull = root.isCharging && rate > 0 ? Math.max(0, full - now) / rate * 60 : 0;
    }
    onFolderChanged: root.look()
    // Nothing tells a greeter that the charger was plugged in: it has to look.
    readonly property Timer poll: Timer {
        interval: 4000
        repeat: true
        running: root.folder !== ""
        onTriggered: root.look()
    }
    Component.onCompleted: root.look()
}

pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

Singleton {
    id: root
    readonly property SystemClock clock: SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
    readonly property bool use12HourClock: /a/i.test(Config.options.time.format)
    readonly property string dayOfMonth: Qt.locale().toString(clock.date, "d")
    readonly property string monthNameLong: Qt.locale().toString(clock.date, "MMMM")
    readonly property string dayNameLong: Qt.locale().toString(clock.date, "dddd")
    property int seconds: 0
    readonly property string uptime: {
        const parts = [[Math.floor(root.seconds / 86400), "d"], [Math.floor(root.seconds % 86400 / 3600), "h"], [Math.floor(root.seconds % 3600 / 60), "m"]];
        return parts.filter(part => part[0] > 0).map(part => part.join("")).join(", ") || "0m";
    }
    readonly property Connections ticking: Connections {
        target: clock
        function onDateChanged(): void {
            root.look();
        }
    }
    function look(): void {
        Files.read(["/proc/uptime"], texts => root.seconds = Number(texts["/proc/uptime"].split(" ")[0]) || 0);
    }
    Component.onCompleted: root.look()
}

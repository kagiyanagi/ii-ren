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
    readonly property string time: Qt.locale().toString(clock.date, Config.options.time.format)
    readonly property string hours: root.use12HourClock ? ("0" + (clock.date.getHours() % 12 || 12)).slice(-2) : Qt.locale().toString(clock.date, "HH")
    readonly property string minutes: Qt.locale().toString(clock.date, "mm")
    readonly property string meridiem: root.use12HourClock ? Qt.locale().toString(clock.date, Config.options.time.format.includes("AP") ? "AP" : "ap").trim() : ""
    readonly property real minuteProgress: clock.date.getMinutes() / 60
    readonly property real hourProgress: ((clock.date.getHours() % 12) + clock.date.getMinutes() / 60) / 12
    readonly property int dayNumber: clock.date.getDate()
    readonly property int daysInMonth: new Date(clock.date.getFullYear(), clock.date.getMonth() + 1, 0).getDate()
    readonly property string longDate: Qt.locale().toString(clock.date, Config.options.time.dateFormat)
    readonly property string dayNameShort: Qt.locale().toString(clock.date, "ddd")
    readonly property string monthNameShort: Qt.locale().toString(clock.date, "MMM")
    readonly property string yearLong: Qt.locale().toString(clock.date, "yyyy")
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

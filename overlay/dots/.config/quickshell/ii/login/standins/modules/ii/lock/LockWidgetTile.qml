import QtQuick
import qs.services

/** The tiles marked `login` in LockWidgetCatalog.js: the ones that say something with nobody logged in. */
LockTile {
    id: root

    required property string widgetId
    property bool usable: false
    property string alarmText: ""

    face: {
        const make = (icon, title, status, level = -1) => ({ icon, title, status, level, "on": false });
        switch (root.widgetId) {
        case "battery":
            return make(Battery.isCharging ? "battery_charging_full" : "battery_full", Battery.available ? `${Battery.percent}%` : "–",
                Battery.isCharging ? Translation.tr("Charging") : Battery.isPluggedIn ? Translation.tr("Plugged in") : Translation.tr("Battery"),
                Battery.available ? Battery.percentage : -1);
        case "weather":
            return make("partly_cloudy_day", Weather.data?.wDesc ? Weather.data.temp : "–", Weather.data?.wDesc || Translation.tr("No weather yet"));
        case "uptime":
            return make("schedule", DateTime.uptime, Translation.tr("Uptime"));
        }
        return make("computer", SystemInfo.username, SystemInfo.distroName);
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import "LockWidgetCatalog.js" as Catalog

/** One tile under the lock's clock: what it says, and what a press on it does. */
LockTile {
    id: root

    required property string widgetId
    // False in a preview, and when the user wants the tiles only to show.
    property bool usable: true
    property string alarmText: ""

    readonly property var entry: Catalog.byId(root.widgetId)
    readonly property var toggle: toggleLoader.item
    readonly property var countdown: Array.from(TimerService.countdowns ?? []).find(one => one.running) ?? TimerService.countdowns?.[0] ?? null
    readonly property var player: MprisController.activePlayer

    // The quick toggle's own model, made here so that it goes with the lock.
    Loader {
        id: toggleLoader
        source: root.entry?.toggle ? Qt.resolvedUrl(`../../common/models/quickToggles/${root.entry.toggle}.qml`) : ""
    }

    face: {
        const make = (icon, title, status, level = -1, on = false) => ({ icon, title, status, level, on });
        if (root.toggle)
            return make(root.toggle.icon, root.toggle.name,
                root.toggle.hasStatusText && root.toggle.statusText ? root.toggle.statusText
                    : root.toggle.toggled ? Translation.tr("On") : Translation.tr("Off"),
                -1, root.toggle.toggled);
        switch (root.widgetId) {
        case "battery":
            return make(Battery.isCharging ? "battery_charging_full" : "battery_full", `${Battery.percent}%`,
                Battery.isCharging ? Translation.tr("Charging") : Battery.isPluggedIn ? Translation.tr("Plugged in") : Translation.tr("Battery"),
                Battery.percentage);
        case "weather":
            return make("partly_cloudy_day", Weather.data?.wDesc ? Weather.data.temp : "–", Weather.data?.wDesc || Translation.tr("No weather yet"));
        case "media":
            return make(root.player?.isPlaying ? "pause" : "play_arrow", (root.player && MprisController.activeTrack?.title) || Translation.tr("Nothing playing"),
                (root.player && MprisController.activeTrack?.artist) || Translation.tr("Media"), -1, root.player?.isPlaying ?? false);
        case "timer": {
            if (root.countdown) {
                // The service ticks this while a timer runs.
                TimerService.countdownTick;
                return make("timer", TimerService.formatCountdownDuration(TimerService.countdownSecondsLeft(root.countdown)),
                    root.countdown.label || Translation.tr("Timer"), TimerService.countdownProgress(root.countdown), root.countdown.running);
            }
            if (TimerService.pomodoroRunning)
                return make("timer", TimerService.formatCountdownDuration(TimerService.pomodoroSecondsLeft),
                    TimerService.pomodoroBreak ? Translation.tr("Break") : Translation.tr("Focus"), TimerService.pomodoroProgress, true);
            return make("timer", Translation.tr("No timer"), Translation.tr("Timer"));
        }
        case "alarm":
            return make("alarm", root.alarmText || Translation.tr("No alarm"), Translation.tr("Next alarm"));
        case "cpu":
            return make("memory", `${Math.round(ResourceUsage.cpuUsage * 100)}%`, Translation.tr("Processor"), ResourceUsage.cpuUsage);
        case "memory":
            return make("memory_alt", `${Math.round(ResourceUsage.memoryUsedPercentage * 100)}%`, Translation.tr("Memory"), ResourceUsage.memoryUsedPercentage);
        case "uptime":
            return make("schedule", DateTime.uptime, Translation.tr("Uptime"));
        case "device":
            return make("computer", SystemInfo.username, SystemInfo.distroName);
        }
        return make("widgets", root.widgetId, "");
    }
    acts: root.usable && root.conf.interactive
        && ((root.toggle?.available ?? false) || (root.entry?.buttons === true && (root.widgetId === "media" ? (root.player?.canTogglePlaying ?? false) : root.countdown !== null)))
    onClicked: {
        if (!root.acts)
            return;
        if (root.toggle)
            root.toggle.mainAction();
        else if (root.widgetId === "media")
            MprisController.togglePlaying();
        else if (root.countdown)
            TimerService.toggleCountdown(root.countdown.id);
    }
}

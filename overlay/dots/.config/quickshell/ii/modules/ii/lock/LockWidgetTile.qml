pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import "LockWidgetCatalog.js" as Catalog

/**
 * One tile under the lock's clock: a pill with an icon and two lines ("large"), or a round
 * icon ("mini"). A tile with a level is filled up to it.
 */
RippleButton {
    id: root

    required property string widgetId
    property bool large: true
    property real zoom: 1
    // False in a preview, and when the user wants the tiles only to show.
    property bool usable: true
    property string alarmText: ""

    readonly property var conf: Config.options.lock.widgets
    readonly property var entry: Catalog.byId(root.widgetId)
    readonly property var toggle: toggleLoader.item
    readonly property var countdown: Array.from(TimerService.countdowns ?? []).find(one => one.running) ?? TimerService.countdowns?.[0] ?? null
    readonly property var player: MprisController.activePlayer

    // The quick toggle's own model, made here so that it goes with the lock.
    Loader {
        id: toggleLoader
        source: root.entry?.toggle ? Qt.resolvedUrl(`../../common/models/quickToggles/${root.entry.toggle}.qml`) : ""
    }

    // { icon, title, status, level (-1 = none), on }
    readonly property var face: {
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
    readonly property bool acts: root.usable && root.conf.interactive
        && ((root.toggle?.available ?? false) || (root.entry?.buttons === true && (root.widgetId === "media" ? (root.player?.canTogglePlaying ?? false) : root.countdown !== null)))

    readonly property color colTile: root.face.on
        ? LockTheme.resolve(root.conf.colorOn, Appearance.colors.colSecondaryContainer)
        : LockTheme.resolve(root.conf.colorOff, Appearance.colors.colBackgroundSurfaceContainer)
    readonly property bool chosen: (root.face.on ? root.conf.colorOn : root.conf.colorOff) !== ""
    readonly property color colContent: root.chosen ? LockTheme.on(root.colTile)
        : root.face.on ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface

    implicitWidth: (root.large ? 172 : 64) * root.zoom
    implicitHeight: 64 * root.zoom
    // A percent of the pill's radius; the shell's own card corner when nobody chose.
    buttonRadius: root.conf.radius < 0 ? (root.large ? Appearance.rounding.large * root.zoom : height / 2)
        : height / 2 * root.conf.radius / 100
    colBackground: Qt.alpha(root.colTile, root.colTile.a * root.conf.opacity)
    colStateLayer: root.colContent
    padding: 0
    rippleEnabled: root.acts
    pointingHandCursor: root.acts
    hoverEnabled: root.acts
    // A press must not take the keyboard from the password: the next letter would be lost.
    focusPolicy: root.acts ? Qt.TabFocus : Qt.NoFocus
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

    contentItem: Item {
        // The level, as the tile filled up to it; cut straight, so a low one stays narrow.
        Item {
            visible: root.face.level >= 0 && root.large
            width: parent.width * Math.max(0, Math.min(1, root.face.level))
            height: parent.height
            clip: true
            Rectangle {
                width: root.width
                height: root.height
                radius: root.buttonRadius
                color: Qt.alpha(root.colContent, 0.12)
            }
        }
        CircularProgress {
            anchors.centerIn: parent
            visible: root.face.level >= 0 && !root.large
            implicitSize: Math.round(root.height - 8 * root.zoom)
            lineWidth: Math.max(2, Math.round(4 * root.zoom))
            value: Math.max(0, root.face.level)
            enableAnimation: false
            colPrimary: root.colContent
            colSecondary: Qt.alpha(root.colContent, 0.2)
        }
        Row {
            anchors {
                verticalCenter: parent.verticalCenter
                left: root.large ? parent.left : undefined
                leftMargin: 16 * root.zoom
                horizontalCenter: root.large ? undefined : parent.horizontalCenter
            }
            spacing: 12 * root.zoom

            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: root.face.icon
                fill: root.face.on ? 1 : 0
                iconSize: Math.round((root.large ? 24 : 26) * root.zoom)
                color: root.colContent
            }
            Column {
                visible: root.large
                anchors.verticalCenter: parent.verticalCenter
                width: root.width - (24 + 12 + 32) * root.zoom

                StyledText {
                    width: parent.width
                    text: root.face.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Math.round(Appearance.font.pixelSize.small * root.zoom)
                    font.variableAxes: Appearance.font.variableAxes.title
                    color: root.colContent
                }
                StyledText {
                    width: parent.width
                    text: root.face.status
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Math.round(Appearance.font.pixelSize.smaller * root.zoom)
                    color: root.colContent
                    opacity: 0.8
                }
            }
        }
    }
}

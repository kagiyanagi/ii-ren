import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.configs.bar
import qs.modules.settings.configs.lockscreen

/**
 * Settings → Lock screen → Login screen → Always On Display: the lock's (LockOledCard.qml), less
 * what a greeter has none of: a shortcut, the backlight, notifications, alarms and music.
 */
LoginPageFrame {
    id: root
    title: Translation.tr("Login Always On Display")

    readonly property var aod: LoginScreen.conf.aod
    function minutes(count: int): string {
        return count === 1 ? Translation.tr("1 minute") : Translation.tr("%1 minutes").arg(count);
    }

    stage: Component {
        LoginStage {
            resting: true
        }
    }

    ContentSection {
        visible: root.own
        icon: "brightness_empty"
        title: Translation.tr("When nobody is there")
        ConfigSwitch {
            buttonIcon: "dark_mode"
            text: Translation.tr("Always On Display before login")
            checked: root.aod.enable
            onCheckedChanged: root.aod.enable = checked
            StyledToolTip {
                text: Translation.tr("A key, a click or a moving mouse brings the login back, on every screen")
            }
        }
        ConfigSlider {
            enabled: root.aod.enable
            opacity: enabled ? 1 : 0.4
            buttonIcon: "timer"
            text: Translation.tr("Login screen goes dark after")
            from: 1
            to: 30
            stepSize: 1
            // The lock's 0, never, is the switch here.
            value: Math.max(1, root.aod.lockTimeout)
            tooltipContent: root.minutes(Math.round(value))
            badgeText: tooltipContent
            onMoved: root.aod.lockTimeout = Math.round(value)
        }
        ConfigSlider {
            enabled: root.aod.enable
            opacity: enabled ? 1 : 0.4
            buttonIcon: "mouse"
            text: Translation.tr("Login pointer hides after")
            from: 1
            to: 30
            stepSize: 1
            value: root.aod.cursorHideDelay
            tooltipContent: Translation.tr("%1 seconds").arg(Math.round(value))
            badgeText: tooltipContent
            onMoved: root.aod.cursorHideDelay = Math.round(value)
        }
    }

    ContentSection {
        visible: root.own
        enabled: root.aod.enable
        opacity: enabled ? 1 : 0.4
        icon: "schedule"
        title: Translation.tr("What stays on")
        BarChoiceCards {
            Layout.fillWidth: true
            currentValue: root.aod.clockStyle
            onSelected: value => root.aod.clockStyle = value
            options: [
                { "value": "widgets", "label": Translation.tr("Login clock"), "description": Translation.tr("The one above, where it stands"), "icon": "login", "shape": MaterialShape.Shape.Cookie4Sided },
                { "value": "flip", "label": Translation.tr("Flip"), "description": Translation.tr("Big split-flap cards"), "icon": "view_agenda", "shape": MaterialShape.Shape.Cookie6Sided },
                { "value": "dial", "label": Translation.tr("Dial"), "description": Translation.tr("Turning dials on the left edge"), "icon": "timelapse", "shape": MaterialShape.Shape.Cookie12Sided },
                { "value": "expressive", "label": Translation.tr("Expressive"), "description": Translation.tr("Time and date on one line"), "icon": "match_case", "shape": MaterialShape.Shape.Flower },
                { "value": "dots", "label": Translation.tr("Dot matrix"), "description": Translation.tr("Time in lit dots, seconds walking"), "icon": "grid_on", "shape": MaterialShape.Shape.Cookie7Sided },
                { "value": "analog", "label": Translation.tr("Analog"), "description": Translation.tr("Hands on a shape that changes hourly"), "icon": "schedule", "shape": MaterialShape.Shape.Sunny },
                { "value": "info", "label": Translation.tr("Info"), "description": Translation.tr("With battery and weather"), "icon": "battery_full", "shape": MaterialShape.Shape.Clover4Leaf },
                { "value": "almanac", "label": Translation.tr("Almanac"), "description": Translation.tr("With the month, battery and weather"), "icon": "calendar_month", "shape": MaterialShape.Shape.Arch },
                { "value": "petal", "label": Translation.tr("Petal"), "description": Translation.tr("Stacked time with a floral date"), "icon": "local_florist", "shape": MaterialShape.Shape.Cookie9Sided }
            ]
        }
        ConfigSwitch {
            buttonIcon: "lens_blur"
            text: Translation.tr("Login wallpaper as a turning glass ball")
            checked: root.aod.wallpaperLens
            onCheckedChanged: root.aod.wallpaperLens = checked
        }
        ConfigSwitch {
            buttonIcon: "motion_photos_on"
            text: Translation.tr("Login clock moves a little every minute")
            checked: root.aod.antiBurnIn
            onCheckedChanged: root.aod.antiBurnIn = checked
            StyledToolTip {
                text: Translation.tr("Against burn-in on OLED screens")
            }
        }
    }
}

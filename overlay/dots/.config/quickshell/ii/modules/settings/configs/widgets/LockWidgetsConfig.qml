import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.settings.configs.lockscreen

/** Settings → Lock screen → Widgets: the tiles between the clock and the field. */
LockPageFrame {
    id: pageRoot
    title: Translation.tr("Lock widgets")

    ContentSection {
        icon: "widgets"
        title: Translation.tr("Widgets")
        LockWidgetsEditor {
            flick: pageRoot.flickable
        }
    }

    ContentSection {
        icon: "tune"
        title: Translation.tr("Look & touch")
        ConfigSwitch {
            buttonIcon: "touch_app"
            text: Translation.tr("Lock widgets work while locked")
            checked: Config.options.lock.widgets.interactive
            onCheckedChanged: Config.options.lock.widgets.interactive = checked
            StyledToolTip {
                text: Translation.tr("Anyone at the computer can press them without the password. Off, they only show.")
            }
        }
        ConfigSlider {
            buttonIcon: "format_size"
            text: Translation.tr("Lock widget size")
            from: 0.7
            to: 1.6
            stepSize: 0.05
            value: Config.options.lock.widgets.scale
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: Config.options.lock.widgets.scale = Math.round(value * 100) / 100
        }
        ConfigSlider {
            buttonIcon: "rounded_corner"
            text: Translation.tr("Lock widget corners")
            from: -10
            to: 100
            stepSize: 10
            value: Config.options.lock.widgets.radius < 0 ? -10 : Config.options.lock.widgets.radius
            tooltipContent: value < 0 ? Translation.tr("Automatic") : `${Math.round(value)}%`
            badgeText: tooltipContent
            onMoved: Config.options.lock.widgets.radius = value < 0 ? -1 : Math.round(value)
        }
        ConfigSlider {
            buttonIcon: "opacity"
            text: Translation.tr("Lock widget background")
            from: 0
            to: 1
            stepSize: 0.05
            value: Config.options.lock.widgets.opacity
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: Config.options.lock.widgets.opacity = Math.round(value * 100) / 100
        }
        ContentSubsection {
            title: Translation.tr("Lock widget colors")
            icon: "palette"
            Layout.fillWidth: true
            LockColorRow {
                label: Translation.tr("On")
                value: Config.options.lock.widgets.colorOn
                onPicked: value => Config.options.lock.widgets.colorOn = value
            }
            LockColorRow {
                label: Translation.tr("Off")
                value: Config.options.lock.widgets.colorOff
                onPicked: value => Config.options.lock.widgets.colorOff = value
            }
        }
    }
}

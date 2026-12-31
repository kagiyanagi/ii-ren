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
    title: !LockTarget.login ? Translation.tr("Lock widgets") : Translation.tr("Login widgets")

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
            visible: !LockTarget.login
            buttonIcon: "touch_app"
            text: Translation.tr("Lock widgets work while locked")
            checked: LockTarget.lock.widgets.interactive
            onCheckedChanged: LockTarget.lock.widgets.interactive = checked
            StyledToolTip {
                text: Translation.tr("Anyone at the computer can press them without the password. Off, they only show.")
            }
        }
        ConfigSlider {
            buttonIcon: "format_size"
            text: !LockTarget.login ? Translation.tr("Lock widget size") : Translation.tr("Login widget size")
            from: 0.7
            to: 1.6
            stepSize: 0.05
            value: LockTarget.lock.widgets.scale
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: LockTarget.lock.widgets.scale = Math.round(value * 100) / 100
        }
        ConfigSlider {
            buttonIcon: "rounded_corner"
            text: !LockTarget.login ? Translation.tr("Lock widget corners") : Translation.tr("Login widget corners")
            from: -10
            to: 100
            stepSize: 10
            value: LockTarget.lock.widgets.radius < 0 ? -10 : LockTarget.lock.widgets.radius
            tooltipContent: value < 0 ? Translation.tr("Automatic") : `${Math.round(value)}%`
            badgeText: tooltipContent
            onMoved: LockTarget.lock.widgets.radius = value < 0 ? -1 : Math.round(value)
        }
        ConfigSlider {
            buttonIcon: "opacity"
            text: !LockTarget.login ? Translation.tr("Lock widget background") : Translation.tr("Login widget background")
            from: 0
            to: 1
            stepSize: 0.05
            value: LockTarget.lock.widgets.opacity
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: LockTarget.lock.widgets.opacity = Math.round(value * 100) / 100
        }
        ContentSubsection {
            title: !LockTarget.login ? Translation.tr("Lock widget colors") : Translation.tr("Login widget colors")
            icon: "palette"
            Layout.fillWidth: true
            LockColorRow {
                visible: !LockTarget.login
                label: Translation.tr("On")
                value: LockTarget.lock.widgets.colorOn
                onPicked: value => LockTarget.lock.widgets.colorOn = value
            }
            LockColorRow {
                label: Translation.tr("Off")
                value: LockTarget.lock.widgets.colorOff
                onPicked: value => LockTarget.lock.widgets.colorOff = value
            }
        }
    }
}

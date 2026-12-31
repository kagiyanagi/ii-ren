import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.settings.configs.lockscreen

/** Settings → Lock screen → Layout: where the clock, the field and the cards stand. */
LockPageFrame {
    title: Translation.tr("Lock layout")

    ContentSection {
        icon: "dashboard"
        title: Translation.tr("Places")
        ConfigRow {
            Layout.fillWidth: true
            RippleButtonWithIcon {
                materialIcon: "dashboard_customize"
                mainText: Translation.tr("Move everything by hand")
                onClicked: {
                    GlobalStates.openEditMode();
                    if (GlobalStates.editMode)
                        GlobalStates.editTab = EditModeLogic.lockscreenTab;
                }
            }
            RippleButtonWithIcon {
                visible: Config.options.lock.layout.places.length > 0
                materialIcon: "undo"
                mainText: Translation.tr("Put everything back")
                onClicked: Config.clearLockPlaces()
            }
        }
        ContentSubsection {
            title: Translation.tr("Lock clock place")
            icon: "align_horizontal_center"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: Config.options.lock.layout.clock
                onSelected: value => Config.options.lock.layout.clock = value
                options: [
                    { displayName: Translation.tr("Automatic"), icon: "hdr_auto", value: "auto",
                        tooltip: Translation.tr("In the middle, and beside the cards when there are some") },
                    { displayName: Translation.tr("Always in the middle"), icon: "align_horizontal_center", value: "center" },
                    { displayName: Translation.tr("Always at the side"), icon: "view_sidebar", value: "side" }
                ]
            }
        }
        ContentSubsection {
            title: Translation.tr("Cards on the lock screen")
            icon: "notifications"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: Config.options.lock.notifications.position.endsWith("left") ? "top_left" : "top_right"
                onSelected: value => Config.options.lock.notifications.position = value
                options: [
                    { displayName: Translation.tr("Left"), icon: "align_horizontal_left", value: "top_left" },
                    { displayName: Translation.tr("Right"), icon: "align_horizontal_right", value: "top_right" }
                ]
            }
        }
        ConfigSlider {
            buttonIcon: "swap_vert"
            text: Translation.tr("Lock clock height on the screen")
            from: -1
            to: 1
            stepSize: 0.05
            value: Config.options.lock.layout.vertical
            tooltipContent: Math.abs(value) < 0.03 ? Translation.tr("Middle") : value < 0 ? Translation.tr("%1% up").arg(Math.round(-value * 100)) : Translation.tr("%1% down").arg(Math.round(value * 100))
            badgeText: tooltipContent
            onMoved: Config.options.lock.layout.vertical = Math.round(value * 100) / 100
        }
    }
    ContentSection {
        icon: "password"
        title: Translation.tr("Password field")
        ContentSubsection {
            title: Translation.tr("Password field place")
            icon: "vertical_align_bottom"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: Config.options.lock.layout.field
                onSelected: value => Config.options.lock.layout.field = value
                options: [
                    { displayName: Translation.tr("Under the clock"), icon: "vertical_align_center", value: "clock" },
                    { displayName: Translation.tr("At the bottom"), icon: "vertical_align_bottom", value: "bottom" }
                ]
            }
        }
        ConfigSlider {
            buttonIcon: "width"
            text: Translation.tr("Password field width")
            from: 240
            to: 640
            stepSize: 20
            value: Config.options.lock.layout.fieldWidth
            tooltipContent: `${Math.round(value)} px`
            badgeText: tooltipContent
            onMoved: Config.options.lock.layout.fieldWidth = Math.round(value)
        }
        ConfigTextField {
            text: Translation.tr("Words in the empty field")
            icon: "edit"
            placeholderText: Translation.tr("Enter password")
            inputText: Config.options.lock.layout.placeholder
            textField.onTextEdited: Config.options.lock.layout.placeholder = textField.text
        }
    }
}

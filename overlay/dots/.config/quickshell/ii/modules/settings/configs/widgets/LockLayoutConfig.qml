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
    id: root
    title: Translation.tr("Lock layout")
    Component.onDestruction: Config.lockLayoutBefore = null

    function openEditor(): void {
        GlobalStates.openEditMode();
        if (GlobalStates.editMode)
            GlobalStates.editTab = EditModeLogic.lockscreenTab;
    }
    function choose(piece: string, value: string): void {
        if (value !== "hand")
            Config.chooseLockPlace(piece, value);
        else if (!Config.lockPlace(piece))
            root.openEditor();
    }

    ContentSection {
        icon: "dashboard"
        title: Translation.tr("Places")
        ConfigRow {
            Layout.fillWidth: true
            RippleButtonWithIcon {
                materialIcon: "dashboard_customize"
                mainText: Translation.tr("Move everything by hand")
                onClicked: root.openEditor()
            }
            RippleButtonWithIcon {
                enabled: Config.options.lock.layout.places.length > 0
                materialIcon: "restart_alt"
                mainText: Translation.tr("Put everything back")
                onClicked: Config.clearLockPlaces()
            }
            RippleButtonWithIcon {
                visible: Config.lockLayoutBefore !== null
                materialIcon: "undo"
                mainText: Translation.tr("Undo")
                onClicked: Config.undoLockLayout()
            }
        }
        ContentSubsection {
            title: Translation.tr("Lock clock place")
            icon: "align_horizontal_center"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: Config.lockPlace("clock") ? "hand" : Config.options.lock.layout.clock
                onSelected: value => root.choose("clock", value)
                options: [
                    { displayName: Translation.tr("Automatic"), icon: "hdr_auto", value: "auto",
                        tooltip: Translation.tr("In the middle, and beside the cards when there are some") },
                    { displayName: Translation.tr("Always in the middle"), icon: "align_horizontal_center", value: "center" },
                    { displayName: Translation.tr("Always at the side"), icon: "view_sidebar", value: "side" },
                    { displayName: Translation.tr("By hand"), icon: "pan_tool", value: "hand",
                        tooltip: Translation.tr("Where you put it in Edit Mode") }
                ]
            }
        }
        ContentSubsection {
            title: Translation.tr("Cards on the lock screen")
            icon: "notifications"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: Config.lockPlace("cards") ? "hand" : Config.options.lock.notifications.position.endsWith("left") ? "top_left" : "top_right"
                onSelected: value => root.choose("cards", value)
                options: [
                    { displayName: Translation.tr("Left"), icon: "align_horizontal_left", value: "top_left" },
                    { displayName: Translation.tr("Right"), icon: "align_horizontal_right", value: "top_right" },
                    { displayName: Translation.tr("By hand"), icon: "pan_tool", value: "hand",
                        tooltip: Translation.tr("Where you put it in Edit Mode") }
                ]
            }
        }
        ConfigSlider {
            buttonIcon: "swap_vert"
            text: Translation.tr("Lock clock height on the screen")
            from: -1
            to: 1
            stepSize: 0.05
            value: Config.lockClockHeight()
            tooltipContent: Math.abs(value) < 0.03 ? Translation.tr("Middle") : value < 0 ? Translation.tr("%1% up").arg(Math.round(-value * 100)) : Translation.tr("%1% down").arg(Math.round(value * 100))
            badgeText: tooltipContent
            onMoved: Config.setLockClockHeight(value)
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
                currentValue: Config.lockPlace("field") ? "hand" : Config.options.lock.layout.field
                onSelected: value => root.choose("field", value)
                options: [
                    { displayName: Translation.tr("Under the clock"), icon: "vertical_align_center", value: "clock" },
                    { displayName: Translation.tr("At the bottom"), icon: "vertical_align_bottom", value: "bottom" },
                    { displayName: Translation.tr("By hand"), icon: "pan_tool", value: "hand",
                        tooltip: Translation.tr("Where you put it in Edit Mode") }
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

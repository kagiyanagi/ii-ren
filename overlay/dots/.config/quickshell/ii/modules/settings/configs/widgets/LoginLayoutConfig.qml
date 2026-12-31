import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.settings.configs.colors
import qs.modules.settings.configs.lockscreen
import "../../../common/functions/lock_islands.js" as LockIslands

/** Settings → Lock screen → Login screen → Layout: dragged in the preview, or chosen here. */
LoginPageFrame {
    id: root
    title: Translation.tr("Login layout")

    readonly property var look: LoginScreen.conf.look
    readonly property var layout: root.look.layout
    readonly property var places: Array.from(root.layout.places)
    // The places as they were before the last "put back", for its Undo.
    property var before: null

    function placed(id: string): bool {
        return root.places.some(place => place.id === id);
    }
    function free(ids: var): void {
        if (!root.places.some(place => ids.includes(place.id)))
            return;
        root.before = root.places.map(place => Object.assign({}, place));
        root.layout.places = root.places.filter(place => !ids.includes(place.id));
    }
    function setShown(id: string, shown: bool): void {
        const hidden = Array.from(root.look.islands.hidden).filter(entry => entry !== id);
        root.look.islands.hidden = shown ? hidden : hidden.concat([id]);
    }

    stage: Component {
        LoginStage {
            arranging: root.own
            onPlaced: (id, x, y) => {
                root.before = null;
                root.layout.places = root.places.filter(place => place.id !== id).concat([{ "id": id, "x": x, "y": y }]);
            }
        }
    }

    ContentSection {
        visible: root.own
        icon: "dashboard"
        title: Translation.tr("Places")
        StyledText {
            Layout.fillWidth: true
            text: Translation.tr("Drag any piece in the picture above. The arrow keys move the chosen one, Space chooses the next.")
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
        RowLayout {
            Layout.topMargin: 4
            Layout.bottomMargin: 8
            spacing: 8
            AppRowButton {
                enabled: root.places.length > 0
                symbol: "restart_alt"
                label: Translation.tr("Put everything back")
                onClicked: root.free(["clock", "tiles", "field", "left", "right"])
            }
            AppRowButton {
                visible: root.before !== null
                symbol: "undo"
                label: Translation.tr("Undo")
                onClicked: {
                    root.layout.places = root.before;
                    root.before = null;
                }
            }
        }
        ContentSubsection {
            title: Translation.tr("Login clock place")
            icon: "align_horizontal_center"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: root.placed("clock") ? "hand" : root.layout.clock === "side" ? "side" : "center"
                onSelected: value => {
                    if (value === "hand")
                        return;
                    root.free(["clock", "tiles"].concat(root.layout.field === "clock" ? ["field"] : []));
                    root.layout.clock = value;
                }
                options: [
                    { displayName: Translation.tr("In the middle"), icon: "align_horizontal_center", value: "center" },
                    { displayName: Translation.tr("At the side"), icon: "view_sidebar", value: "side" }
                ].concat(root.placed("clock") ? [{ displayName: Translation.tr("By hand"), icon: "pan_tool", value: "hand" }] : [])
            }
        }
        ContentSubsection {
            visible: root.layout.clock === "side" && !root.placed("clock")
            title: Translation.tr("Side of the clock")
            icon: "view_sidebar"
            Layout.fillWidth: true
            ConfigSelectionArray {
                // Stored as the lock's cards are, which take the other side.
                currentValue: root.look.notifications.position.endsWith("left") ? "right" : "left"
                onSelected: value => root.look.notifications.position = value === "left" ? "top_right" : "top_left"
                options: [
                    { displayName: Translation.tr("Left"), icon: "align_horizontal_left", value: "left" },
                    { displayName: Translation.tr("Right"), icon: "align_horizontal_right", value: "right" }
                ]
            }
        }
        ConfigSlider {
            visible: !root.placed("clock")
            buttonIcon: "swap_vert"
            text: Translation.tr("Login clock height on the screen")
            from: -1
            to: 1
            stepSize: 0.05
            value: root.layout.vertical
            tooltipContent: Math.abs(value) < 0.03 ? Translation.tr("Middle") : value < 0 ? Translation.tr("%1% up").arg(Math.round(-value * 100)) : Translation.tr("%1% down").arg(Math.round(value * 100))
            badgeText: tooltipContent
            onMoved: root.layout.vertical = Math.round(value * 100) / 100
        }
    }

    ContentSection {
        visible: root.own
        icon: "password"
        title: Translation.tr("Password field")
        ContentSubsection {
            title: Translation.tr("Login field place")
            icon: "vertical_align_bottom"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: root.placed("field") ? "hand" : root.layout.field
                onSelected: value => {
                    if (value === "hand")
                        return;
                    root.free(["field"]);
                    root.layout.field = value;
                }
                options: [
                    { displayName: Translation.tr("Under the clock"), icon: "vertical_align_center", value: "clock" },
                    { displayName: Translation.tr("At the bottom"), icon: "vertical_align_bottom", value: "bottom" }
                ].concat(root.placed("field") ? [{ displayName: Translation.tr("By hand"), icon: "pan_tool", value: "hand" }] : [])
            }
        }
        ContentSubsection {
            title: Translation.tr("Login button")
            icon: "arrow_right_alt"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: LockIslands.orderedItems(root.look.islands.main, LockIslands.MAIN_DEFAULT)[0] === "confirm" ? "first" : "last"
                onSelected: value => {
                    const others = LockIslands.orderedItems(root.look.islands.main, LockIslands.MAIN_DEFAULT).filter(id => id !== "confirm");
                    root.look.islands.main = value === "first" ? ["confirm"].concat(others) : others.concat(["confirm"]);
                }
                options: [
                    { displayName: Translation.tr("Before the password"), icon: "first_page", value: "first" },
                    { displayName: Translation.tr("After it"), icon: "last_page", value: "last" }
                ]
            }
        }
        ConfigSlider {
            buttonIcon: "width"
            text: Translation.tr("Login field width")
            from: 240
            to: 640
            stepSize: 20
            value: root.layout.fieldWidth
            tooltipContent: `${Math.round(value)} px`
            badgeText: tooltipContent
            onMoved: root.layout.fieldWidth = Math.round(value)
        }
        ConfigTextField {
            text: Translation.tr("Words in the empty login field")
            icon: "edit"
            placeholderText: Translation.tr("Password for %1").arg(LoginScreen.username)
            inputText: root.layout.placeholder
            textField.onTextEdited: root.layout.placeholder = textField.text
        }
        ConfigSwitch {
            buttonIcon: "category"
            text: Translation.tr("Shaped characters in the login password")
            checked: root.look.materialShapeChars
            onCheckedChanged: root.look.materialShapeChars = checked
        }
    }

    ContentSection {
        visible: root.own
        icon: "toolbar"
        title: Translation.tr("In the corners")
        Flow {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: [
                    { "id": "battery", "symbol": "battery_full", "label": Translation.tr("Battery") },
                    { "id": "capsLock", "symbol": "keyboard_capslock", "label": Translation.tr("Caps Lock") },
                    { "id": "keyboardLayout", "symbol": "keyboard", "label": Translation.tr("Keyboard layout") },
                    { "id": "session", "symbol": "desktop_windows", "label": Translation.tr("Session") },
                    { "id": "sleep", "symbol": "dark_mode", "label": Translation.tr("Sleep") },
                    { "id": "power", "symbol": "power_settings_new", "label": Translation.tr("Shutdown") },
                    { "id": "reboot", "symbol": "restart_alt", "label": Translation.tr("Reboot") }
                ]
                ColorsChip {
                    required property var modelData
                    symbol: modelData.symbol
                    label: modelData.label
                    chosen: !Array.from(root.look.islands.hidden).includes(modelData.id)
                    onClicked: root.setShown(modelData.id, !chosen)
                }
            }
        }
        ConfigSwitch {
            buttonIcon: "bolt"
            text: Translation.tr("Charging time on the login screen")
            checked: root.look.showChargingInfo
            onCheckedChanged: root.look.showChargingInfo = checked
        }
        ContentSubsection {
            title: Translation.tr("Login touch keyboard")
            icon: "keyboard"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: root.look.touchKeyboard.show === "always" ? root.look.touchKeyboard.mode : root.look.touchKeyboard.show
                onSelected: value => {
                    const keyboard = root.look.touchKeyboard;
                    keyboard.show = value === "text" || value === "pin" ? "always" : value;
                    if (keyboard.show === "always")
                        keyboard.mode = value;
                }
                options: [
                    { displayName: Translation.tr("Auto"), icon: "auto_mode", value: "auto" },
                    { displayName: Translation.tr("Letters"), icon: "abc", value: "text" },
                    { displayName: Translation.tr("PIN"), icon: "dialpad", value: "pin" },
                    { displayName: Translation.tr("Never"), icon: "keyboard_hide", value: "never" }
                ]
            }
        }
    }
}

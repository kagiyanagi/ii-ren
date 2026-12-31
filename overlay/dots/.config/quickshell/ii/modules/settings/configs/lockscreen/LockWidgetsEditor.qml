pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.configs.colors
import qs.services
import "../../../ii/lock/LockWidgetCatalog.js" as Catalog

/** The tiles under the lock's clock: dragged into order, wide or round, removed, added. */
ColumnLayout {
    id: root

    property Flickable flick: null
    readonly property var conf: LockTarget.lock.widgets
    readonly property var offered: LockTarget.login ? Catalog.ALL.filter(entry => entry.login) : Catalog.ALL
    readonly property var items: Array.from(root.conf.items ?? []).filter(item => root.offered.some(entry => entry.id === item?.id))
    readonly property var names: ({
        "battery": Translation.tr("Battery"), "weather": Translation.tr("Weather"), "media": Translation.tr("Now playing"),
        "timer": Translation.tr("Timer"), "alarm": Translation.tr("Next alarm"), "cpu": Translation.tr("Processor"),
        "memory": Translation.tr("Memory"), "uptime": Translation.tr("Uptime"), "device": Translation.tr("This device"),
        "network": Translation.tr("Wi-Fi"), "bluetooth": Translation.tr("Bluetooth"), "hotspot": Translation.tr("Hotspot"),
        "audio": Translation.tr("Sound"), "mic": Translation.tr("Microphone"), "notifications": Translation.tr("Notifications"),
        "nightLight": Translation.tr("Night light"), "darkMode": Translation.tr("Dark mode"), "idleInhibitor": Translation.tr("Keep awake"),
        "keyboardBacklight": Translation.tr("Keyboard light"), "powerProfile": Translation.tr("Power mode")
    })

    function save(items): void {
        root.conf.items = items;
    }

    Layout.fillWidth: true
    spacing: 2

    ContentSubsection {
        title: root.items.length > 0 ? (!LockTarget.login ? Translation.tr("On the lock screen") : Translation.tr("On the login screen")) : Translation.tr("No widgets yet. Add one below.")
        icon: "widgets"
        Layout.fillWidth: true

        DragOrderList {
            id: list
            Layout.fillWidth: true
            visible: root.items.length > 0
            count: root.items.length
            flick: root.flick
            onMoved: (from, to) => {
                const items = root.items.slice();
                items.splice(to, 0, items.splice(from, 1)[0]);
                root.save(items);
            }
            delegate: TileRow {
                required index
                opacity: list.dragFrom === index ? 0 : 1
                transform: Translate {
                    y: list.shiftFor(index)
                    Behavior on y {
                        enabled: list.dragging
                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                    }
                }
            }
            ghostDelegate: TileRow {
                index: list.dragFrom
                lifted: true
            }
        }
    }
    ContentSubsection {
        title: Translation.tr("Add")
        icon: "add"
        Layout.fillWidth: true
        visible: choices.count > 0

        Flow {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                id: choices
                model: root.offered.filter(entry => !root.items.some(item => item.id === entry.id))
                ColorsChip {
                    required property var modelData
                    symbol: modelData.icon
                    label: root.names[modelData.id] ?? modelData.id
                    onClicked: root.save(root.items.concat([{ "id": modelData.id, "size": "large" }]))
                }
            }
        }
    }

    component TileRow: Rectangle {
        id: row
        property int index: -1
        property bool lifted: false
        readonly property var item: root.items[row.index] ?? null
        Layout.fillWidth: true
        implicitHeight: 48
        radius: Appearance.rounding.small
        color: row.lifted ? Appearance.colors.colLayer3Active : handle.containsMouse ? Appearance.colors.colLayer3Hover : Appearance.colors.colLayer3

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 8
                rightMargin: 8
            }
            spacing: 12
            MaterialSymbol {
                text: "drag_indicator"
                iconSize: 20
                color: Appearance.colors.colSubtext
                MouseArea {
                    id: handle
                    anchors.fill: parent
                    anchors.margins: -8
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: handle.pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: mouse => {
                        list.beginDrag(row.index, handle.mapToItem(row, mouse.x, mouse.y).y);
                        list.pointerMoved(row, handle.mapToItem(row, mouse.x, mouse.y).y);
                    }
                    onPositionChanged: mouse => {
                        if (handle.pressed)
                            list.pointerMoved(row, handle.mapToItem(row, mouse.x, mouse.y).y);
                    }
                    onReleased: list.endDrag()
                    onCanceled: list.endDrag()
                }
            }
            MaterialSymbol {
                text: Catalog.byId(row.item?.id)?.icon ?? ""
                iconSize: 20
                color: Appearance.colors.colOnLayer3
            }
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.names[row.item?.id] ?? ""
                color: Appearance.colors.colOnLayer3
                elide: Text.ElideRight
            }
            ColorsChip {
                label: Translation.tr("Round")
                chosen: row.item?.size === "mini"
                onClicked: root.save(root.items.map((item, index) => index === row.index ? { "id": item.id, "size": item.size === "mini" ? "large" : "mini" } : item))
            }
            RippleButton {
                implicitWidth: 36
                implicitHeight: 36
                padding: 0
                buttonRadius: Appearance.rounding.full
                onClicked: root.save(root.items.filter((item, index) => index !== row.index))
                contentItem: MaterialSymbol {
                    horizontalAlignment: Text.AlignHCenter
                    text: "close"
                    iconSize: 20
                    color: Appearance.colors.colOnLayer3
                }
                StyledToolTip {
                    text: Translation.tr("Remove")
                }
            }
        }
    }
}

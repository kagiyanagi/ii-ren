pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import "LockWidgetCatalog.js" as Catalog

/** The tiles between the lock's clock and its field, centred, as many to a row as fit. */
Item {
    id: root

    property real maximumWidth: 560
    property bool usable: true
    property string alarmText: ""

    property var look: Config.options.lock
    // The login screen's: no session, so no more than some of them.
    property bool login: false
    readonly property var conf: root.look.widgets
    readonly property real zoom: root.conf.scale
    readonly property real gap: 8 * root.zoom
    readonly property var items: Array.from(root.conf.items ?? []).filter(item => {
        const entry = Catalog.byId(item?.id);
        return entry !== null && (!root.login || entry.login === true);
    })

    // Rows of whole tiles: a Flow would leave the last one hanging at the left.
    readonly property var rows: {
        const rows = [];
        let used = Infinity;
        for (const item of root.items) {
            const width = (item.size === "mini" ? 64 : 172) * root.zoom;
            if (used + root.gap + width > root.maximumWidth) {
                rows.push([]);
                used = -root.gap;
            }
            rows[rows.length - 1].push(item);
            used += root.gap + width;
        }
        return rows;
    }

    implicitWidth: column.implicitWidth
    implicitHeight: column.implicitHeight

    Column {
        id: column
        spacing: root.gap
        anchors.horizontalCenter: parent.horizontalCenter

        Repeater {
            model: root.rows
            Row {
                id: line
                required property var modelData
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.gap
                Repeater {
                    model: line.modelData
                    LockWidgetTile {
                        required property var modelData
                        conf: root.conf
                        widgetId: modelData.id
                        large: modelData.size !== "mini"
                        zoom: root.zoom
                        usable: root.usable
                        alarmText: root.alarmText
                    }
                }
            }
        }
    }
}

import QtQuick
import qs.modules.common

// Style 11: Landscape Musku (Iconify Musku Modern Sleek).
Item {
    id: musku

    required property Item meter

    implicitWidth: 24
    implicitHeight: 14

    Rectangle {
        anchors.centerIn: parent
        width: 22
        height: 12
        radius: Appearance.rounding.small
        color: musku.meter.trackColor
        clip: true

        Rectangle {
            id: levelFill
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.margins: 1.5 // design-ok: fill inset on the icon glyph body, not layout spacing
            width: Math.max(0, (parent.width - 3) * musku.meter.animatedPercentage)
            radius: Appearance.rounding.small
            color: musku.meter.highlightColor
        }

        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 3
            color: musku.meter.highlightColor
            opacity: musku.meter.animatedPercentage >= 0.95 ? 1.0 : 0.4
        }

        FillAwareContent {
            anchors.fill: parent
            meter: musku.meter
            fillItem: levelFill
        }
    }
}

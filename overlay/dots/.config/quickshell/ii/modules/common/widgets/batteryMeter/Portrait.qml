import QtQuick
import qs.modules.common

// Style 6: Portrait (AOSP / LineageOS Portrait Battery).
Item {
    id: portrait

    required property Item meter

    implicitWidth: 14
    implicitHeight: 22

    Column {
        anchors.centerIn: parent
        spacing: 1 // design-ok: nub-to-body gap on the icon glyph, not layout spacing

        // Top terminal / nub
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 5
            height: 2
            radius: Appearance.rounding.small
            color: portrait.meter.animatedPercentage >= 0.98 ? portrait.meter.highlightColor : portrait.meter.trackColor
        }

        Rectangle {
            id: body
            anchors.horizontalCenter: parent.horizontalCenter
            width: 13
            height: 18
            radius: Appearance.rounding.small
            color: portrait.meter.trackColor
            clip: true

            // Bottom-anchored fill
            Rectangle {
                id: levelFill
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 1.5 // design-ok: fill inset on the icon glyph body, not layout spacing
                height: Math.max(0, (body.height - 3) * portrait.meter.animatedPercentage)
                radius: Appearance.rounding.small
                color: portrait.meter.highlightColor
            }

            FillAwareContent {
                anchors.fill: parent
                meter: portrait.meter
                fillItem: levelFill
            }
        }
    }
}

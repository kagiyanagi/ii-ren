import QtQuick
import qs.modules.common

// Styles 7 and 8: Landscape (EvoX / crDroid, nub on the right) and Landscape Left.
Item {
    id: landscape

    required property Item meter
    property bool nubOnLeft: false

    implicitWidth: 25
    implicitHeight: 14

    Row {
        anchors.centerIn: parent
        spacing: 1 // design-ok: nub-to-body gap on the icon glyph, not layout spacing
        // Right to left lays the body out rightmost, so the nub lands on its left.
        layoutDirection: landscape.nubOnLeft ? Qt.RightToLeft : Qt.LeftToRight

        Rectangle {
            id: body
            width: 21
            height: 13
            radius: Appearance.rounding.small
            color: landscape.meter.trackColor
            clip: true

            Rectangle {
                id: levelFill
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 1.5 // design-ok: fill inset on the icon glyph body, not layout spacing
                width: Math.max(0, (body.width - 3) * landscape.meter.animatedPercentage)
                radius: Appearance.rounding.small
                color: landscape.meter.highlightColor
            }

            FillAwareContent {
                anchors.fill: parent
                meter: landscape.meter
                fillItem: levelFill
            }
        }

        // Positive terminal / nub
        Rectangle {
            anchors.verticalCenter: body.verticalCenter
            width: 2.5
            height: 5.5
            radius: Appearance.rounding.small
            color: landscape.meter.animatedPercentage >= 0.98 ? landscape.meter.highlightColor : landscape.meter.trackColor
        }
    }
}

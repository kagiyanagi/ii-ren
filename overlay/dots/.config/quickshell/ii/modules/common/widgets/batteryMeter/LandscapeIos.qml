import QtQuick
import qs.modules.common

// Style 9: Landscape iOS (Iconify iOS 15/16 Style Battery).
Item {
    id: ios

    required property Item meter

    implicitWidth: 26
    implicitHeight: 14

    Row {
        anchors.centerIn: parent
        spacing: 1 // design-ok: nub-to-body gap on the icon glyph, not layout spacing

        Rectangle {
            id: body
            width: 22
            height: 13
            radius: Appearance.rounding.small
            // An outline: the body shows what it sits on, as on iOS.
            color: "transparent"
            border.color: ios.meter.highlightColor
            border.width: 1.2
            clip: true

            Rectangle {
                id: levelFill
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 2
                width: Math.max(0, (body.width - 4) * ios.meter.animatedPercentage)
                radius: Appearance.rounding.small
                color: ios.meter.highlightColor
            }

            FillAwareContent {
                anchors.fill: parent
                meter: ios.meter
                fillItem: levelFill
            }
        }

        Rectangle {
            anchors.verticalCenter: body.verticalCenter
            width: 2
            height: 4.5
            radius: Appearance.rounding.small
            color: ios.meter.highlightColor
        }
    }
}

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Style 10: Landscape Line (EvoX Minimalist Line Bar).
Item {
    id: line

    required property Item meter

    implicitWidth: 28
    implicitHeight: 14

    RowLayout {
        anchors.centerIn: parent
        spacing: 2

        Rectangle {
            id: track
            width: 24
            height: 6
            radius: Appearance.rounding.full
            color: line.meter.trackColor
            clip: true

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: track.width * line.meter.animatedPercentage
                radius: Appearance.rounding.full
                color: line.meter.highlightColor
            }
        }

        MaterialSymbol {
            visible: line.meter.isCharging && line.meter.showChargingIndicator
            fill: 1
            text: "bolt"
            iconSize: Appearance.font.pixelSize.smaller - 2
            color: line.meter.highlightColor
        }
    }
}

import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// The charging bolt, or the percentage inside, centred on a round meter.
Item {
    id: content

    required property Item meter
    required property real boltSize
    required property real textSize

    MaterialSymbol {
        anchors.centerIn: parent
        visible: content.meter.isCharging && content.meter.showChargingIndicator
        fill: 1
        text: "bolt"
        iconSize: content.boltSize
        color: content.meter.highlightColor
    }

    StyledText {
        anchors.centerIn: parent
        visible: content.meter.displayInsideText
        text: content.meter.rawPercentageText
        color: content.meter.highlightColor
        font {
            pixelSize: content.textSize
            weight: Font.Bold
        }
    }
}

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Style 15: Text Only (minimalist typography): the bolt and the percentage, no icon.
RowLayout {
    id: textOnly

    required property Item meter

    spacing: 2

    MaterialSymbol {
        Layout.alignment: Qt.AlignVCenter
        visible: textOnly.meter.isCharging && textOnly.meter.showChargingIndicator
        fill: 1
        text: "bolt"
        iconSize: Appearance.font.pixelSize.smaller
        color: textOnly.meter.highlightColor
    }

    StyledText {
        Layout.alignment: Qt.AlignVCenter
        text: textOnly.meter.percentageText
        color: textOnly.meter.contentColor
        font {
            pixelSize: Appearance.font.pixelSize.small
            weight: Font.DemiBold
        }
    }
}

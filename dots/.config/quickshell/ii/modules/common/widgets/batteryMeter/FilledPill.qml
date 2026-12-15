import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Style 14: Filled (Material 3 Expressive pill over ClippedProgressBar), also
// what landscape_pill and an unknown style draw.
ClippedProgressBar {
    id: filledBar

    required property Item meter

    vertical: filledBar.meter.vertical
    // Wider when the percentage sits inside, wider again with the bolt beside it.
    valueBarWidth: {
        if (filledBar.meter.vertical) return 20;
        if (filledBar.meter.showPercentage === 1) {
            if (filledBar.meter.isCharging && filledBar.meter.showChargingIndicator)
                return filledBar.meter.showPercentSign ? 43 : 37;
            return filledBar.meter.showPercentSign ? 36 : 30;
        }
        return filledBar.meter.isCharging ? 26 : 24;
    }
    valueBarHeight: filledBar.meter.vertical ? 36 : 18
    value: filledBar.meter.percentage
    highlightColor: filledBar.meter.highlightColor
    trackColor: filledBar.meter.trackColor

    textMask: Item {
        anchors.centerIn: parent
        width: filledBar.valueBarWidth
        height: filledBar.valueBarHeight

        RowLayout {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 0.5
            spacing: 0
            visible: !filledBar.meter.vertical

            MaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: -2
                Layout.rightMargin: -1
                fill: 1
                text: "bolt"
                iconSize: Appearance.font.pixelSize.smaller
                visible: filledBar.meter.isCharging && filledBar.meter.showChargingIndicator
            }
            StyledText {
                Layout.alignment: Qt.AlignVCenter
                // Inside only: an outside percentage is the meter's own text.
                visible: filledBar.meter.showPercentage === 1
                font: filledBar.font
                text: filledBar.meter.showPercentSign ? (filledBar.meter.percentageInt + "%") : filledBar.meter.rawPercentageText
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: -4
            visible: filledBar.meter.vertical

            MaterialSymbol {
                anchors.horizontalCenter: parent.horizontalCenter
                fill: 1
                text: {
                    if (filledBar.value == 1) return "check";
                    if (filledBar.meter.isCharging && filledBar.meter.showChargingIndicator) return "bolt";
                    return Icons.getBatteryIcon(filledBar.meter.percentageInt);
                }
                iconSize: Appearance.font.pixelSize.normal
            }
            StyledText {
                visible: filledBar.meter.showPercentage === 1 && text.length <= 3
                anchors.horizontalCenter: parent.horizontalCenter
                font: filledBar.font
                text: filledBar.meter.rawPercentageText
            }
        }
    }
}

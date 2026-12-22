import QtQuick
import qs.modules.common

// Style 13: Landscape Signal (EvoX Stepped Cellular Bars).
Item {
    id: signalBars

    required property Item meter

    implicitWidth: 26
    implicitHeight: 14

    Row {
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: 5

            delegate: Rectangle {
                id: bar
                required property int index
                readonly property bool isActive: {
                    const level = signalBars.meter.animatedPercentage;
                    if (signalBars.meter.isCharging && signalBars.meter.showChargingIndicator)
                        return bar.index <= level * 5 || Math.floor(signalBars.meter.chargingPulse % 5) === bar.index;
                    return (bar.index + 0.5) / 5 <= level || (level > 0 && bar.index === 0);
                }

                width: 3.5
                height: 4 + bar.index * 2
                anchors.bottom: parent.bottom
                radius: Appearance.rounding.small
                color: bar.isActive ? signalBars.meter.highlightColor : signalBars.meter.trackColor

                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }
        }
    }
}

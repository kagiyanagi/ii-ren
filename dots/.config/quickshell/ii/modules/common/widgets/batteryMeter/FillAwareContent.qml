import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// The bolt or the percentage inside a battery body, drawn twice: once in the
// on-track colour, once in the on-fill colour clipped to the fill, so every
// pixel inverts what sits behind it and the number reads at any level.
Item {
    id: fillAware

    required property Item meter
    property Item fillItem: null
    property rect fillRect: fillAware.fillItem ? Qt.rect(fillAware.fillItem.x, fillAware.fillItem.y, fillAware.fillItem.width, fillAware.fillItem.height) : Qt.rect(0, 0, 0, 0)
    property real boltSize: Appearance.font.pixelSize.smaller - 2
    property real textSize: Appearance.font.pixelSize.smaller - 3

    Repeater {
        model: 2

        delegate: Item {
            id: contentLayer
            required property int index
            readonly property bool overFill: index === 1
            readonly property color contentColor: overFill ? fillAware.meter.trackColor : fillAware.meter.highlightColor

            clip: overFill
            x: overFill ? fillAware.fillRect.x : 0
            y: overFill ? fillAware.fillRect.y : 0
            width: overFill ? fillAware.fillRect.width : fillAware.width
            height: overFill ? fillAware.fillRect.height : fillAware.height

            MaterialSymbol {
                x: (fillAware.width - width) / 2 - contentLayer.x
                y: (fillAware.height - height) / 2 - contentLayer.y
                visible: fillAware.meter.isCharging && fillAware.meter.showChargingIndicator
                fill: 1
                text: "bolt"
                iconSize: fillAware.boltSize
                color: contentLayer.contentColor
            }

            StyledText {
                x: (fillAware.width - width) / 2 - contentLayer.x
                y: (fillAware.height - height) / 2 - contentLayer.y
                visible: fillAware.meter.displayInsideText
                text: fillAware.meter.rawPercentageText
                color: contentLayer.contentColor
                font {
                    pixelSize: fillAware.textSize
                    weight: Font.Bold
                }
            }
        }
    }
}

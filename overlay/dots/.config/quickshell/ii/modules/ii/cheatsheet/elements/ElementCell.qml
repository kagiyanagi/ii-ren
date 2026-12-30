import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

/**
 * One tile of the periodic table. It draws and nothing else: 118 of these are built at once,
 * so the page's one MouseArea takes the pointer for all of them and says which tile is lit.
 */
Rectangle {
    id: root
    required property var element
    required property color fill
    required property color ink
    property string caption: ""
    property bool lit: false
    property bool pressed: false
    // Outside the search or the picked family: it stays where it is and recedes.
    property bool dimmed: false
    // How long the tile waits to take a new colour, so a mode sweeps over the table.
    property int sweepDelay: 0

    readonly property bool roomy: root.width >= 60 && root.height >= 52
    // One size for the tile, the preview and the detail's hero to grow the symbol from.
    readonly property int symbolSize: root.height >= 64 ? Appearance.font.pixelSize.hugeass
        : root.height >= 40 ? Appearance.font.pixelSize.large : Appearance.font.pixelSize.smallie
    readonly property int captionSize: root.width >= 84 ? Appearance.font.pixelSize.smaller : Appearance.font.pixelSize.smallest

    radius: Appearance.rounding.verysmall
    color: root.fill
    opacity: root.dimmed ? 0.2 : 1
    scale: root.pressed ? 0.94 : root.lit ? 1.08 : 1
    z: root.lit ? 1 : 0

    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    Behavior on scale {
        animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(this)
    }
    Behavior on color {
        SequentialAnimation {
            PauseAnimation {
                duration: root.sweepDelay
            }
            ColorAnimation {
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Appearance.animation.elementMoveFast.type
                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
            }
        }
    }
    // The ink is dark or light, nothing between: it turns over as the colour under it does.
    Behavior on ink {
        SequentialAnimation {
            PauseAnimation {
                duration: root.sweepDelay + Appearance.animation.elementMoveFast.duration / 4
            }
            PropertyAction {}
        }
    }

    Loader { // the state film, made for the one tile that shows it
        anchors.fill: parent
        active: root.lit
        sourceComponent: Rectangle {
            radius: root.radius
            color: root.ink
            opacity: root.pressed ? 0.10 : 0.08
        }
    }

    StyledText {
        x: 6
        y: 4
        color: root.ink
        opacity: 0.85
        font.pixelSize: root.captionSize
        text: root.element.number
    }

    StyledText {
        anchors.right: parent.right
        anchors.rightMargin: 6
        y: 4
        visible: root.roomy
        color: root.ink
        opacity: 0.85
        font.pixelSize: Appearance.font.pixelSize.smallest
        text: Math.round(root.element.mass * 100) / 100
    }

    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.roomy ? 0 : 4
        color: root.ink
        font.family: Appearance.font.family.title
        font.pixelSize: root.symbolSize
        font.variableAxes: Appearance.font.variableAxes.title
        text: root.element.symbol
    }

    StyledText {
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: 4
            rightMargin: 4
            bottomMargin: 4
        }
        visible: root.roomy
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        color: root.ink
        font.pixelSize: root.captionSize
        text: root.caption
    }
}

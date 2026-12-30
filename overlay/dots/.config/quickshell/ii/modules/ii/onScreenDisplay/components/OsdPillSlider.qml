pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import Quickshell.Widgets

/**
 * One level of the Android volume dialog: a pill that fills a pill, no handle. The fill
 * is a circle at zero and grows from there, as AOSP's RoundedCornerProgressDrawable does.
 * A press on the track goes to that level. The icon in the foot of the fill is its own
 * button (`iconClicked`), and a drag that starts on it moves the level from where it is.
 */
Item {
    id: root

    property real from: 0
    property real to: 1
    property real value: 0
    property bool muted: false
    property string name: ""
    property string materialSymbol: ""
    property string iconSource: ""
    property string valueText: `${Math.round(root.muted ? 0 : root.fraction * 100)}%`
    /** How far the number above the track has faded in. */
    property real valueOpacity: 1

    readonly property bool hovered: hoverHandler.hovered
    readonly property bool dragging: area.sliding
    readonly property bool exceeded: !root.muted && root.to > root.from && root.value > root.to + 0.001
    readonly property real fraction: Math.max(0, Math.min(1, (root.value - root.from) / (root.to - root.from)))
    readonly property color contentColor: root.exceeded ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary

    signal moved(real value)
    signal iconClicked

    implicitWidth: 48
    implicitHeight: 240

    // The level under the hand while it drags, the real one otherwise
    property real level: root.dragging ? area.fraction : root.muted ? 0 : root.fraction
    Behavior on level {
        enabled: !root.dragging
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    HoverHandler {
        id: hoverHandler
    }

    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.top
        anchors.bottomMargin: 6
        text: root.valueText
        color: Appearance.colors.colOnSurfaceVariant
        font.family: Appearance.font.family.numbers
        font.variableAxes: Appearance.font.variableAxes.numbers
        font.pixelSize: Appearance.font.pixelSize.smaller
        opacity: root.valueOpacity
        visible: opacity > 0
    }

    Rectangle {
        anchors.fill: parent
        radius: Appearance.rounding.full
        color: Appearance.colors.colSurfaceContainerHighest
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.width + (root.height - root.width) * root.level
        radius: Appearance.rounding.full
        color: {
            if (root.exceeded)
                return Appearance.colors.colError;
            if (area.pressed)
                return Appearance.colors.colPrimaryActive;
            return root.hovered ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary;
        }
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }

    Item {
        id: iconSlot
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.width
        opacity: root.muted || root.fraction <= 0 ? 0.4 : 1
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }

        MaterialSymbol {
            anchors.centerIn: parent
            visible: root.iconSource === ""
            text: root.materialSymbol
            iconSize: 24
            color: root.contentColor
        }

        Loader {
            anchors.centerIn: parent
            active: root.iconSource !== ""
            sourceComponent: IconImage {
                implicitSize: 24
                source: root.iconSource
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        cursorShape: area.sliding ? Qt.ClosedHandCursor : Qt.PointingHandCursor

        property bool sliding: false
        property real fraction: 0
        property real startY: 0
        property real startFraction: 0
        readonly property real travel: Math.max(1, root.height - root.width)

        function slideTo(y: real): void {
            area.fraction = Math.max(0, Math.min(1, area.startFraction + (area.startY - y) / area.travel));
            root.moved(root.from + area.fraction * (root.to - root.from));
        }

        onPressed: mouse => {
            area.startY = mouse.y;
            if (mouse.y >= iconSlot.y) {
                area.startFraction = root.muted ? 0 : root.fraction;
                return;
            }
            area.startFraction = Math.max(0, Math.min(1, 1 - (mouse.y - root.width / 2) / area.travel));
            area.fraction = area.startFraction;
            area.sliding = true;
            area.slideTo(mouse.y);
        }
        onPositionChanged: mouse => {
            if (!area.sliding) {
                if (Math.abs(mouse.y - area.startY) < Application.styleHints.startDragDistance)
                    return;
                area.fraction = area.startFraction;
                area.sliding = true;
            }
            area.slideTo(mouse.y);
        }
        onReleased: {
            if (area.sliding)
                area.sliding = false;
            else
                root.iconClicked();
        }
        onCanceled: area.sliding = false
    }

    // The grab holds for the whole drag, also past the track
    DragCursorArea {
        active: root.dragging
        anchors.margins: -root.height
    }
}

import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/*
 * The bottom-right corner grip that drives a widget's resize gesture on the
 * desktop. LockSurface draws a proxy of it at the same 40x40 rect, hanging 6px
 * off the corner, because the lock surface's pointer never reaches this one.
 */
Item {
    id: root

    required property Item widget

    visible: opacity > 0.001
    opacity: root.widget._scaleHandleAvailable && !root.widget._desktopPositionsLocked && !root.widget.isDragging
        && (root.widget.containsMouse || root.widget.contentHovered || resizeDragArea.dragging) ? 1 : 0
    // Grow into place instead of only fading: at this size a pure opacity ramp
    // reads as a glitch rather than as something arriving.
    scale: opacity > 0.5 ? 1 : 0.7
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(root)
    }
    Behavior on scale {
        animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(root)
    }
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    // The visual grip sits inside the bounds; the hit area around it is allowed
    // to hang off the corner, which is what makes it grabbable.
    anchors.rightMargin: -6
    anchors.bottomMargin: -6
    width: 40
    height: 40

    Rectangle {
        id: grip
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: -3
        anchors.verticalCenterOffset: -3
        width: 22
        height: 22
        // The same token as LockSurface's proxy of this grip, so the two match.
        radius: Appearance.rounding.verysmall
        color: resizeDragArea.dragging || resizeDragArea.containsMouse
            ? Appearance.colors.colPrimary
            : Appearance.colors.colSecondaryContainer

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(grip)
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: "open_in_full"
            iconSize: 13
            color: resizeDragArea.dragging || resizeDragArea.containsMouse
                ? Appearance.colors.colOnPrimary
                : Appearance.colors.colOnSecondaryContainer
        }
    }

    MouseArea {
        id: resizeDragArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.SizeFDiagCursor
        preventStealing: true

        onPressed: mouse => {
            const p = root.mapToItem(null, mouse.x, mouse.y);
            root.widget.beginResizeGesture(p.x, p.y, mouse.modifiers & Qt.ShiftModifier);
        }
        onPositionChanged: mouse => {
            const p = root.mapToItem(null, mouse.x, mouse.y);
            root.widget.updateResizeGesture(p.x, p.y, mouse.modifiers & Qt.ShiftModifier);
        }
        onReleased: root.widget.endResizeGesture()
        onCanceled: root.widget.endResizeGesture()
        onDoubleClicked: root.widget.resetScaleFromHandle()
    }
}

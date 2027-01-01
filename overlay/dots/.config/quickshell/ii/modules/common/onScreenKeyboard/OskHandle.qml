import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * The strip along the top of either keyboard that it is taken hold of by, with the
 * Material drag handle in its middle. It moves nothing itself: what a drag does is the
 * keyboard's business, and the keyboard may move under it while it is held.
 */
Item {
    id: root

    readonly property alias dragging: dragHandler.active
    /// From the press on. The window has to take input everywhere by then: a pointer that
    /// gets off its mask lets go of the drag.
    readonly property bool held: tap.pressed || dragHandler.active
    /// dp/s it was let go at. Latched, as the centroid's own is gone by then, and nothing
    /// when it was held still first.
    property vector2d velocity: Qt.vector2d(0, 0)
    property real _movedAt: 0

    signal dragStarted
    signal dragMoved(real dx, real dy)
    signal dragEnded
    signal doubleTapped

    implicitHeight: 32
    opacity: root.enabled ? 1 : 0.4

    Rectangle {
        anchors.centerIn: parent
        width: 32
        height: 4
        radius: Appearance.rounding.full
        color: root.dragging || hover.hovered ? Appearance.colors.colOnLayer0 : Appearance.colors.colOutline

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }

    HoverHandler {
        id: hover
        enabled: root.enabled
        cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    }

    TapHandler {
        id: tap
        enabled: root.enabled
        onDoubleTapped: root.doubleTapped()
    }

    DragHandler {
        id: dragHandler
        enabled: root.enabled
        target: null
        cursorShape: Qt.ClosedHandCursor

        onActiveTranslationChanged: {
            if (!dragHandler.active)
                return;
            root.velocity = dragHandler.centroid.velocity;
            root._movedAt = Date.now();
            root.dragMoved(dragHandler.activeTranslation.x, dragHandler.activeTranslation.y);
        }
        onActiveChanged: {
            if (dragHandler.active) {
                root.velocity = Qt.vector2d(0, 0);
                root.dragStarted();
            } else {
                if (Date.now() - root._movedAt > 50)
                    root.velocity = Qt.vector2d(0, 0);
                root.dragEnded();
            }
        }
    }

    DragCursorArea {
        parent: root.Window.contentItem
        z: 9999
        active: root.dragging
    }
}

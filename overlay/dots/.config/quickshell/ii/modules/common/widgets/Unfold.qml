import qs.modules.common
import QtQuick

/**
 * A section of a column that comes and goes: it unfolds from its top on default spatial
 * and folds on fast effects, its content fading with it, so the rows below slide instead
 * of jumping (DESIGN.md 2.5). Revealer's vertical fold without its scale, which suits an
 * icon, not a card. Children are laid out at its width and keep their own heights.
 */
Item {
    id: root
    property bool shown: true
    default property alias content: holder.data
    readonly property real contentHeight: holder.childrenRect.height

    // Nothing animates while the column is first laid out (2.7: no stale entrance)
    property bool ready: false
    Component.onCompleted: Qt.callLater(() => root.ready = true)

    // Each spec is set inside the binding that drives it (2.9).
    property QtObject sizeSpec: Appearance.animation.elementMove
    property QtObject fadeSpec: Appearance.animation.elementMoveFast
    implicitHeight: {
        root.sizeSpec = root.shown ? Appearance.animation.elementMove : Appearance.animation.elementMoveExit;
        return root.shown ? root.contentHeight : 0;
    }
    visible: root.shown || root.height > 0
    clip: true

    Behavior on implicitHeight {
        enabled: root.ready
        NumberAnimation {
            duration: root.sizeSpec.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.sizeSpec.bezierCurve
        }
    }

    Item {
        id: holder
        width: root.width
        height: root.contentHeight
        opacity: {
            root.fadeSpec = root.shown ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
            return root.shown ? 1 : 0;
        }
        Behavior on opacity {
            enabled: root.ready
            NumberAnimation {
                duration: root.fadeSpec.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveEffects
            }
        }
        onChildrenChanged: {
            for (let i = 0; i < children.length; i++)
                children[i].width = Qt.binding(() => holder.width);
        }
    }
}

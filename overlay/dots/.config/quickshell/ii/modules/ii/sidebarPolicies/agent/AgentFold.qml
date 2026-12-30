import QtQuick
import qs.modules.common

/**
 * A strip that opens between the transcript and the message box and closes again: height on
 * the spatial spec, opacity on the effects one, out in half the time. Its space above is its
 * own, so nothing jumps on the frame it appears. What it holds keeps its size meanwhile.
 */
Item {
    id: root

    property bool shown: false
    property real gap: 0
    default property alias content: holder.data

    property real reveal: 0
    property QtObject sizeSpec: Appearance.animation.elementMoveEnter
    property QtObject fadeSpec: Appearance.animation.elementMoveFast

    // Set here and not bound, so one already wanted when it is built opens too.
    onShownChanged: root.turn()
    Component.onCompleted: if (root.shown) root.turn()
    function turn(): void {
        root.sizeSpec = root.shown ? Appearance.animation.elementMoveEnter : Appearance.animation.elementMoveExit;
        root.fadeSpec = root.shown ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
        root.reveal = root.shown ? 1 : 0;
        root.opacity = root.shown ? 1 : 0;
    }

    implicitHeight: Math.max(0, (holder.childrenRect.height + root.gap) * root.reveal)
    opacity: 0
    visible: root.shown || root.reveal > 0
    clip: root.reveal !== 1

    Behavior on reveal {
        NumberAnimation {
            duration: root.sizeSpec.duration
            easing.type: root.sizeSpec.type
            easing.bezierCurve: root.sizeSpec.bezierCurve
        }
    }
    Behavior on opacity {
        NumberAnimation {
            duration: root.fadeSpec.duration
            easing.type: root.fadeSpec.type
            easing.bezierCurve: root.fadeSpec.bezierCurve
        }
    }

    Item {
        id: holder
        y: root.gap
        width: root.width
        height: childrenRect.height
    }
}

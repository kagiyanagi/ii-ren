import qs.modules.common
import QtQuick

/**
 * A short list laid out as one block of a scrolling page. It never scrolls itself (the
 * page does); a row that arrives slides in from the left and fades up, one that leaves
 * slides on and fades out, as BluetoothDeviceItem's rows do, and the rest close up on a
 * spatial spec instead of jumping. Delegates set `width: ListView.view.width`.
 */
ListView {
    id: root
    interactive: false
    implicitHeight: contentHeight
    // BluetoothDeviceItem's distances: enter from the left, leave to the right
    readonly property real enterShift: -36
    readonly property real exitShift: 40

    component Settle: NumberAnimation {
        duration: Appearance.animation.elementMove.duration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
    }
    component FadeIn: NumberAnimation {
        property: "opacity"
        to: 1
        duration: Appearance.animation.elementMoveFast.duration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animationCurves.expressiveEffects
    }

    add: Transition {
        ParallelAnimation {
            FadeIn { from: 0 }
            Settle { property: "x"; from: root.enterShift; to: 0 }
        }
    }
    remove: Transition {
        ParallelAnimation {
            NumberAnimation {
                property: "opacity"
                to: 0
                duration: Appearance.animation.elementMoveExit.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animation.elementMoveExit.bezierCurve
            }
            NumberAnimation {
                property: "x"
                to: root.exitShift
                duration: Appearance.animation.elementMoveExit.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animation.elementMoveExit.bezierCurve
            }
        }
    }
    // A row displaced mid-entrance must still land whole: x and opacity finish here too
    component CloseUp: Transition {
        ParallelAnimation {
            Settle { property: "y" }
            Settle { property: "x"; to: 0 }
            FadeIn {}
        }
    }
    displaced: CloseUp {}
    addDisplaced: CloseUp {}
    removeDisplaced: CloseUp {}
    move: CloseUp {}
    moveDisplaced: CloseUp {}
}

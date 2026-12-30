import QtQuick
import Qt5Compat.GraphicalEffects
import qs.modules.common

/**
 * One line of text that changes in time with a song: the old line lifts away, then the new
 * one rises into its place. With one row, a line too long for it glides along while it is
 * sung; with more rows it wraps.
 */
Item {
    id: root

    property string text: ""
    // How long the line is sung for; without it a long line is cut off instead of gliding.
    property int durationMs: 0
    property int rows: 1
    property int horizontalAlignment: Text.AlignLeft
    property int verticalAlignment: Text.AlignVCenter
    property alias font: label.font
    property alias color: label.color
    // Off while nobody can see it: the next line is then simply there.
    property bool animate: true
    readonly property bool animated: root.animate && !Appearance.reducedMotion

    readonly property real overflow: root.rows === 1 ? Math.max(0, Math.ceil(natural.advanceWidth) + 2 - root.width) : 0
    readonly property bool gliding: root.animated && root.overflow > 0 && root.shownMs > 0

    property string shown: ""
    property int shownMs: 0
    property real lift: 0
    property real glide: 0

    // Measured apart: a Text that has been cut off keeps reporting the cut width.
    TextMetrics {
        id: natural
        font: label.font
        text: root.shown
    }

    implicitHeight: label.implicitHeight
    clip: true

    function adopt(): void {
        root.glide = 0;
        root.shown = root.text;
        root.shownMs = root.durationMs;
    }
    function restartGlide(): void {
        glideAnimation.stop();
        root.glide = 0;
        if (root.gliding)
            glideAnimation.start();
    }
    onTextChanged: {
        if (root.animated && root.shown !== "") {
            glideAnimation.stop();
            change.restart();
            return;
        }
        change.stop();
        root.adopt();
        root.lift = 0;
        label.opacity = 1;
    }
    onGlidingChanged: Qt.callLater(root.restartGlide)
    onShownChanged: Qt.callLater(root.restartGlide)
    Component.onCompleted: root.adopt()

    SequentialAnimation {
        id: change
        ParallelAnimation {
            NumberAnimation {
                target: label
                property: "opacity"
                to: 0
                duration: Appearance.animation.elementMoveExit.duration
                easing.type: Appearance.animation.elementMoveExit.type
                easing.bezierCurve: Appearance.animation.elementMoveExit.bezierCurve
            }
            NumberAnimation {
                target: root
                property: "lift"
                to: -label.font.pixelSize / 2
                duration: Appearance.animation.elementMoveExit.duration
                easing.type: Appearance.animation.elementMoveExit.type
                easing.bezierCurve: Appearance.animation.elementMoveExit.bezierCurve
            }
        }
        ScriptAction {
            script: {
                root.adopt();
                root.lift = label.font.pixelSize / 2;
            }
        }
        ParallelAnimation {
            NumberAnimation {
                target: label
                property: "opacity"
                to: 1
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Appearance.animation.elementMoveFast.type
                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
            }
            NumberAnimation {
                target: root
                property: "lift"
                to: 0
                duration: Appearance.animation.elementMoveSmall.duration
                easing.type: Appearance.animation.elementMoveSmall.type
                easing.bezierCurve: Appearance.animation.elementMoveSmall.bezierCurve
            }
        }
    }

    // Rests on the line's start, glides through its middle and rests on its end.
    SequentialAnimation {
        id: glideAnimation
        PauseAnimation {
            duration: root.shownMs * 0.2
        }
        NumberAnimation {
            target: root
            property: "glide"
            to: root.overflow
            duration: root.shownMs * 0.6
            easing.type: Easing.InOutSine
        }
    }

    StyledText {
        id: label
        x: -root.glide
        y: root.lift
        width: root.width + (root.gliding ? root.overflow : 0)
        height: root.height
        text: root.shown
        horizontalAlignment: root.overflow > 0 ? Text.AlignLeft : root.horizontalAlignment
        verticalAlignment: root.verticalAlignment
        wrapMode: root.rows > 1 ? Text.Wrap : Text.NoWrap
        maximumLineCount: root.rows
        elide: root.gliding ? Text.ElideNone : Text.ElideRight
        lineHeight: root.rows > 1 ? 0.9 : 1
    }

    // Only a gliding line needs its cut ends softened.
    layer.enabled: root.gliding
    layer.effect: OpacityMask {
        maskSource: Rectangle {
            width: root.width
            height: root.height
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: 0
                    color: root.glide > 1 ? "transparent" : "black"
                }
                GradientStop {
                    position: Math.min(0.5, 12 / Math.max(1, root.width))
                    color: "black"
                }
                GradientStop {
                    position: Math.max(0.5, 1 - 12 / Math.max(1, root.width))
                    color: "black"
                }
                GradientStop {
                    position: 1
                    color: root.glide < root.overflow - 1 ? "transparent" : "black"
                }
            }
        }
    }
}

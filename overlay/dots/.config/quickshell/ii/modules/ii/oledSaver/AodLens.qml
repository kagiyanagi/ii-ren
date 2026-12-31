pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.common
import qs.services
import "../../common/functions/aod.js" as Aod

/**
 * The Always On Display's glass ball: on the way in the wallpaper shrinks into a small
 * turning lens on black, on the way out the lens grows until it is the wallpaper again.
 *
 * The look is Meizu Flyme's "Set Sail" Alive wallpaper. Every number here and in the shader
 * is that effect's own, not a motion token: the owner asked for its exact values. Lengths
 * are in units of the screen's short side, where the phone's are of its width.
 *
 * It covers everything under it while `shown`, and draws nothing once it is open again.
 */
Item {
    id: root

    property bool shown: false
    // What leaving lands on: the desktop's windows, or the lock screen.
    property bool overLock: false
    // Up at once, without the way in.
    property bool instant: false
    property string screenName: ""
    // The wallpaper as this screen shows it: an item, and the part of it that is on screen.
    property Item picture: null
    property rect pictureRect: Qt.rect(0, 0, root.width, root.height)
    property bool pictureReady: true
    // Off where it is up but not looked at: the ball stands still.
    property bool running: true
    property real shiftX: 0
    property real shiftY: 0
    Behavior on shiftX {
        animation: Appearance.animation.elementMoveSlow.numberAnimation.createObject(root)
    }
    Behavior on shiftY {
        animation: Appearance.animation.elementMoveSlow.numberAnimation.createObject(root)
    }

    readonly property bool drawing: root.closed > 0 || root.cover > 0 || closing.running || opening.running

    // 0 is the open screen, 1 the Always On Display.
    property real closed: 0   // the ball's size and place
    property real blur: 0
    property real bend: 0
    property real shade: 0
    property real tilt: 0     // the shade's turn
    property real spin: 0     // speed
    property real dim: 0
    property real cover: 0
    property real turn: 0     // degrees

    readonly property real unit: Math.min(root.width, root.height)
    property real density: (QsWindow.window as QsWindow)?.devicePixelRatio ?? 1
    readonly property real restRadius: Aod.BALL_RADIUS
    // The phone's 1.24 leaves an ultrawide's corners out.
    readonly property real openRadius: Math.max(1.24, Math.hypot(root.width, root.height) / 2 / Math.max(1, root.unit) + 0.05)

    component Track: NumberAnimation {
        property list<real> curve: [0.33, 0, 0.67, 1]
        target: root
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [...curve, 1, 1]
    }

    ParallelAnimation {
        id: closing
        Track { property: "closed"; to: 1; duration: 650; curve: [0.37, 0.04, 0.04, 1] }
        Track { property: "blur"; to: 1; duration: 650; curve: [0.17, 0, 0.83, 1] }
        Track { property: "bend"; to: 1; duration: 650 }
        Track { property: "shade"; to: 1; duration: 650 }
        Track { property: "tilt"; to: 1; duration: 650; curve: [0.37, 0.02, 0.04, 1] }
        Track { property: "dim"; to: 1; duration: 650 }
        NumberAnimation { target: root; property: "spin"; to: 1; duration: 650; easing.type: Easing.InOutSine }
        // Ours, as a phone has no windows to hide: they are gone before the ball is small.
        NumberAnimation {
            target: root
            property: "cover"
            to: 1
            duration: Appearance.animation.elementMoveFast.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
        }
    }

    ParallelAnimation {
        id: opening
        Track { property: "closed"; to: 0; duration: root.overLock ? 950 : 1000; curve: root.overLock ? [0.13, 0.04, 0, 1] : [0, 0, 0, 1] }
        Track { property: "blur"; to: 0; duration: 183 }
        Track { property: "bend"; to: 0; duration: root.overLock ? 800 : 900; curve: [0, 0.5, 0, 1] }
        Track { property: "shade"; to: 0; duration: 33 }
        Track { id: upright; property: "turn"; duration: 24; curve: [0.17, 0, 0.67, 1] }
        NumberAnimation { target: root; property: "tilt"; to: 0; duration: 1000; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "dim"; to: 0; duration: 950 }
        // A blurred lock screen shows through from the start. Windows wait until the ball
        // has filled the screen: earlier, they hid it growing.
        SequentialAnimation {
            PauseAnimation { duration: root.overLock ? 0 : 300 }
            Track { property: "cover"; to: 0; duration: root.overLock ? 950 : 300; curve: root.overLock ? [0, 0, 1, 1] : [0.33, 0, 0.67, 1] }
        }
    }

    readonly property bool wanted: root.shown && root.pictureReady && root.width > 0
    onWantedChanged: root.follow()
    Component.onCompleted: root.follow()

    function follow(): void {
        if (root.wanted) {
            const fresh = !root.drawing;
            opening.stop();
            // The other window's ball is already up: go on from it.
            if (root.instant || fresh && Aod.turnIsLive(root.screenName)) {
                for (const name of ["closed", "blur", "bend", "shade", "tilt", "spin", "dim", "cover"])
                    root[name] = 1;
                root.turn = Aod.turnAt(root.screenName);
            } else {
                closing.start();
            }
        } else if (!root.shown && root.drawing) {
            closing.stop();
            root.spin = 0;
            root.turn = root.turn > 180 ? root.turn - 360 : root.turn;
            upright.to = 0;
            opening.start();
        }
    }

    // Half the frames once it only turns: a blurred picture at 40 degrees a second.
    property real lastStep: 0
    function step(): void {
        const now = Date.now();
        root.turn = (root.turn + 40 * root.spin * Math.min(100, now - root.lastStep) / 1000) % 360;
        root.lastStep = now;
        Aod.rememberTurn(root.screenName, root.turn);
    }
    readonly property bool turning: root.wanted && root.visible && root.running && !Lid.covers(root.screenName)
    onTurningChanged: root.lastStep = Date.now()
    FrameAnimation {
        running: root.turning && closing.running
        onTriggered: root.step()
    }
    Timer {
        running: root.turning && !closing.running
        interval: 33
        repeat: true
        onTriggered: root.step()
    }

    visible: root.drawing

    ShaderEffectSource {
        id: texture
        visible: false
        sourceItem: root.drawing || root.shown ? root.picture : null
        sourceRect: root.pictureRect
        // Levels need a size of their own to be counted from.
        textureSize: Qt.size(Math.max(1, Math.round(root.width * root.density)), Math.max(1, Math.round(root.height * root.density)))
        mipmap: true
        smooth: true
    }

    ShaderEffect {
        anchors.fill: parent
        readonly property var picture: texture
        readonly property real radius: root.openRadius + (root.restRadius - root.openRadius) * root.closed
        readonly property real bend: 9 * root.bend
        readonly property real sigma: 22 / 1216 * root.unit * root.density * root.blur
        readonly property real shade: root.shade
        readonly property real shadeAngle: -149 * (1 - root.tilt) * Math.PI / 180
        readonly property real turn: root.turn * Math.PI / 180
        // Android's own dimming of an Always On wallpaper.
        readonly property real light: 1 - 0.31 * root.dim
        readonly property real cover: root.cover
        readonly property vector2d area: Qt.vector2d(root.width, root.height)
        readonly property vector2d centre: Qt.vector2d(root.width / 2 + root.shiftX * root.closed,
            root.height * (0.5 + (Aod.BALL_MIDDLE - 0.5) * root.closed) + root.shiftY * root.closed)
        readonly property vector2d pictureSize: Qt.vector2d(texture.textureSize.width, texture.textureSize.height)
        fragmentShader: "shaders/aodLens.frag.qsb"
    }
}

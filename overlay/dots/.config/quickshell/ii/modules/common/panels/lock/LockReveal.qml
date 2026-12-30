pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Wayland

/**
 * Android's fingerprint unlock for the whole change between lock and desktop: a soft circle with
 * sparkles on its edge opens from the password field, and closes into it on locking.
 *
 * One picture of each screen lies over everything while the lock or the desktop is put in place
 * under it at once (GlobalStates.lockSnap), so all that is drawn per frame is one shader.
 * cover() lays the pictures, `covered` says they are on every screen, play() moves the circle.
 * On unlocking, the lock surface shows the picture first: its dimming would fall on it twice.
 */
Scope {
    id: root
    required property LockContext context

    /// What is up: nothing, the lock's picture opening, or the desktop's closing.
    property bool up: false
    property bool closing: false
    property bool playing: false

    signal covered()

    // AOSP AuthRippleController.RIPPLE_ANIMATION_DURATION, and M3's Long 2 for the way back
    readonly property int openDuration: Math.round(800 * Appearance.animMultiplier)
    readonly property int closeDuration: Math.round(500 * Appearance.animMultiplier)

    // A panel that a closed lid covers has nothing to show and is not waited for.
    readonly property var screens: Quickshell.screens.filter(s => !Lid.covers(s.name))
    property bool waiting: false
    property var ready: []
    property var lockReady: []
    property var done: []

    function cover(closing: bool): void {
        root.drop();
        root.closing = closing;
        root.ready = [];
        root.lockReady = [];
        root.done = [];
        root.waiting = true;
        root.up = true;
        failsafe.restart();
    }

    function play(): void {
        if (!root.up || root.waiting)
            return;
        root.playing = true;
        lost.restart();
    }

    function drop(): void {
        failsafe.stop();
        lost.stop();
        root.playing = false;
        root.waiting = false;
        root.up = false;
    }

    function noteReady(name: string): void {
        if (!root.waiting || root.ready.includes(name))
            return;
        root.ready = [...root.ready, name];
        if (root.screens.every(s => root.ready.includes(s.name)))
            root.settle();
    }

    function noteLockReady(name: string): void {
        if (root.waiting && !root.lockReady.includes(name))
            root.lockReady = [...root.lockReady, name];
    }

    function settle(): void {
        failsafe.stop();
        root.waiting = false;
        root.covered();
    }

    // Neither lock nor unlock waits longer for a picture; a screen without one goes without.
    Timer {
        id: failsafe
        interval: 400
        onTriggered: {
            console.warn("[LockReveal] no picture in time from:", root.screens.map(s => s.name).filter(n => !root.ready.includes(n)).join(" "));
            root.settle();
        }
    }

    // The circle's own end, not a timer from play(): it starts when the interface thread is
    // through the change, which on a slow processor is late.
    function noteDone(name: string): void {
        if (!root.playing || root.done.includes(name))
            return;
        root.done = [...root.done, name];
        if (root.screens.every(s => root.done.includes(s.name)))
            root.drop();
    }

    // A screen that is off or unplugged draws nothing and never says it is done.
    Timer {
        id: lost
        interval: 3000
        onTriggered: root.drop()
    }

    LazyLoader {
        active: root.up

        Variants {
            model: root.screens

            PanelWindow {
                id: win
                required property ShellScreen modelData
                readonly property point origin: root.context.unlockOrigins[modelData.name] ?? Qt.point(width / 2, height * 0.715)

                screen: modelData
                color: "transparent"
                WlrLayershell.namespace: "quickshell:lockReveal"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusionMode: ExclusionMode.Ignore
                anchors {
                    left: true
                    right: true
                    top: true
                    bottom: true
                }
                mask: Region {}

                Item {
                    id: content
                    anchors.fill: parent

                    LockRevealPicture {
                        id: still
                        anchors.fill: parent
                        captureSource: win.modelData
                        waiting: root.waiting
                        shown: circle.visible
                        onReached: root.noteReady(win.modelData.name)
                    }

                    ShaderEffectSource {
                        id: picture
                        anchors.fill: parent
                        sourceItem: still
                        hideSource: true
                        visible: false
                    }

                    ShaderEffect {
                        id: circle
                        anchors.fill: parent
                        visible: still.hasContent && (root.closing || !root.waiting || root.lockReady.includes(win.modelData.name))

                        property var source: picture
                        property real t: root.closing ? 1 : 0
                        property real duration: root.openDuration
                        property real inside: root.closing ? 1 : 0
                        property real softness: height * 0.22
                        property real reach: Math.hypot(Math.max(win.origin.x, width - win.origin.x), Math.max(win.origin.y, height - win.origin.y))
                        property vector2d resolution: Qt.vector2d(width, height)
                        property vector2d center: Qt.vector2d(win.origin.x, win.origin.y)
                        property color color: Qt.alpha(Appearance.m3colors.m3primaryFixed, 62 / 255)

                        vertexShader: Qt.resolvedUrl("../../widgets/shaders/lockReveal.vert.qsb")
                        fragmentShader: Qt.resolvedUrl("../../widgets/shaders/lockReveal.frag.qsb")
                    }

                    UniformAnimator {
                        target: circle
                        uniform: "t"
                        from: root.closing ? 1 : 0
                        to: root.closing ? 0 : 1
                        duration: root.closing ? root.closeDuration : root.openDuration
                        running: root.playing
                        onFinished: root.noteDone(win.modelData.name)
                    }
                }
            }
        }
    }
}

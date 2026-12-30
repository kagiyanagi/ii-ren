import QtQuick
import Quickshell.Wayland

/** One still of a screen for LockReveal, which says when it has really been put on that screen. */
ScreencopyView {
    id: root

    /// While somebody waits for the picture.
    property bool waiting: false
    /// Set once nothing else keeps it from being drawn.
    property bool shown: false
    signal reached()

    live: false

    property int ticks: 0
    onShownChanged: root.ticks = 0

    // The first tick's frame takes the picture along; a swap after the second is that frame's.
    FrameAnimation {
        running: root.waiting
        onTriggered: root.ticks++
    }
    Connections {
        target: root.waiting ? root.Window.window : null
        function onFrameSwapped(): void {
            if (root.shown && root.ticks >= 2)
                root.reached();
        }
    }

    // On a still screen Hyprland draws no frame, and neither copies nor swaps come: they waited
    // for the caret to blink. One pixel nobody can see keeps both going.
    Rectangle {
        width: 1
        height: 1
        color: "black"
        visible: root.waiting
        opacity: root.ticks % 2 ? 0.01 : 0.02
    }
}

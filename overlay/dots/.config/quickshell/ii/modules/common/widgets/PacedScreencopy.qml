import QtQuick
import Quickshell.Wayland
import qs.services

/**
 * A live window preview that rests while nothing moves. Use it for `ScreencopyView { live: true }`.
 *
 * `live` asks for the next frame from every paint, and Hyprland answers on any change to the
 * screen, that paint included: one preview of a still window kept the shell and the compositor
 * drawing at 60 fps for as long as it was open. Here PreviewClock says when to ask.
 */
ScreencopyView {
    id: root

    /** Keep up with the window, as `live` would. Off holds the last frame. */
    property bool following: false

    live: false

    /** Take a new frame now, even if nothing else on screen is about to change. */
    function refresh(): void {
        if (!root.hasContent)
            return; // no context yet; its first frame is already on the way
        root.captureFrame();
        root.update();
    }

    property bool counted: false
    function recount(): void {
        const wanted = root.following && root.captureSource !== null;
        if (wanted === root.counted)
            return;
        root.counted = wanted;
        PreviewClock.followers += wanted ? 1 : -1;
    }
    onFollowingChanged: root.recount()
    onCaptureSourceChanged: root.recount()
    onSourceSizeChanged: PreviewClock.resized()
    Component.onCompleted: root.recount()
    Component.onDestruction: {
        if (root.counted)
            PreviewClock.followers -= 1;
    }

    Connections {
        target: root.counted ? root.Window.window : null
        function onFrameSwapped(): void {
            PreviewClock.painted();
        }
    }

    Connections {
        target: root.counted ? PreviewClock : null
        function onBeat(push: bool): void {
            if (push)
                root.refresh();
            else if (root.hasContent)
                root.captureFrame();
        }
    }
}

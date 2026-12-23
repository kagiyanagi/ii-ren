pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

/**
 * When the live window previews (modules/common/widgets/PacedScreencopy.qml) ask for their
 * next frame: all of them together, once the window they are in has stopped drawing. Hyprland
 * answers a request on the next change to the screen, so one made while our own last repaint
 * is still on its way is answered by it, and previews of still windows kept each other at
 * 60 fps. Asked afterwards, it waits for something real.
 */
Singleton {
    id: root

    /** Previews following a window right now; each counts itself in and out. */
    property int followers: 0

    /**
     * `push`: also repaint, which makes Hyprland answer at once. A window on another
     * workspace never changes the screen, so nothing else would.
     */
    signal beat(bool push)

    /** A window that holds previews has drawn a frame. */
    function painted(): void {
        settled.restart();
    }

    readonly property bool mediaPlaying: Mpris.players.values.some(player => player.isPlaying)

    // Longer than a frame: content in a Qt layer is painted once more after each change.
    Timer {
        id: settled
        interval: 24
        onTriggered: root.beat(false)
    }

    /**
     * A preview got its first picture, or one of a new size. A window resized out of sight
     * draws that size only when captured, and takes a few captures to get there.
     */
    function resized(): void {
        root.quickBeats = 4;
    }

    property int quickBeats: 0

    // Every second for the odd hidden window; at film rate while one may be showing a video.
    Timer {
        running: root.followers > 0
        repeat: true
        interval: root.mediaPlaying ? 40 : root.quickBeats > 0 ? 100 : 1000
        onTriggered: {
            if (root.quickBeats > 0)
                root.quickBeats--;
            root.beat(true);
        }
    }
}

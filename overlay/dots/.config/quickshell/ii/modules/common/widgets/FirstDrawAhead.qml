import QtQuick
import Quickshell.Wayland
import qs.services

/**
 * Has a hidden window drawn once while the hands are off. The first picture of a window loads
 * its fonts, glyphs and shaders, and the first opening of a session waited for that: 0.2 s for
 * a sidebar or the launcher.
 *
 * While `ahead` the window is mapped for `drawing` alone, whether `shown` or not, its content
 * out of sight already, and asks for no keyboard, no pointer and no focus grab.
 */
Timer {
    id: root

    required property bool shown
    property bool ahead: false
    property bool drawing: false
    property bool wanted: true

    property IdleMonitor handsOff: IdleMonitor {
        enabled: root.running
        timeout: 1
        respectInhibitors: false
    }

    interval: root.drawing ? 500 : 8000
    running: root.wanted
    repeat: true
    onShownChanged: root.finish()
    onTriggered: {
        if (root.drawing || root.shown) {
            root.finish();
        } else if (!MemoryTrim.surfaceOpen && root.handsOff.isIdle) {
            root.ahead = true;
            root.drawing = true;
        }
    }

    // Unmapped first: opened in the middle of it, the window is mapped anew, as at any opening.
    function finish(): void {
        root.wanted = false;
        root.drawing = false;
        Qt.callLater(() => root.ahead = false);
    }
}

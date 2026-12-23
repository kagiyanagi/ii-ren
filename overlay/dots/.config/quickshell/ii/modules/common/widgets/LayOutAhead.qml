import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

/**
 * Lays a hidden window out once the hands are off, after it was made and after each closing.
 * Qt leaves that to the next showing and does all of it before the first picture: 50 ms and
 * more for the launcher on a laptop's power-saver profile.
 */
Scope {
    id: root

    required property var window
    /// False while its content is still being made.
    property bool ready: true
    /// What is made in the hidden window later on: a change asks for another round.
    property var content
    property bool due: true

    onContentChanged: root.due = !root.window.visible

    Connections {
        target: root.window
        function onVisibleChanged() {
            root.due = !root.window.visible;
        }
    }

    IdleMonitor {
        enabled: root.due && root.ready && !MemoryTrim.surfaceOpen
        timeout: 1
        respectInhibitors: false
        onIsIdleChanged: if (isIdle) Qt.callLater(root.layOut)
    }

    // Only our Quickshell has the call; with another one the first showing does it, as ever.
    function layOut(): void {
        if (!root.due || root.window.visible || MemoryTrim.surfaceOpen)
            return;
        root.due = false;
        root.window.layOutHidden?.();
    }
}

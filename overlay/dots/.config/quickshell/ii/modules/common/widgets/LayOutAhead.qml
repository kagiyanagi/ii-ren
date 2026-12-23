import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

/**
 * Lays a hidden window out once the hands are off, after it was made and after each closing.
 * Qt leaves that to the next showing and does all of it before the first picture: 50 ms and
 * more for the launcher on a laptop's power-saver profile.
 *
 * With `draw` it is drawn once too, unseen. The first picture of a window loads its fonts,
 * glyphs and shaders, and everything on screen stood still for it: 0.16 s for Settings.
 */
Scope {
    id: root

    required property var window
    /// False while its content is still being made.
    property bool ready: true
    /// What is made in the hidden window later on: a change asks for another round.
    property var content
    property bool draw: false
    property bool drawn: false
    property bool due: true

    onContentChanged: root.due = !root.window.visible

    Connections {
        target: root.window
        function onVisibleChanged() {
            root.due = !root.window.visible;
            root.drawn = root.drawn || root.window.visible;
        }
    }

    IdleMonitor {
        enabled: root.due && root.ready && !MemoryTrim.surfaceOpen
        timeout: 1
        respectInhibitors: false
        onIsIdleChanged: if (isIdle) Qt.callLater(root.layOut)
    }

    // Only our Quickshell has the calls; with another one the first showing does it, as ever.
    function layOut(): void {
        if (!root.due || root.window.visible || MemoryTrim.surfaceOpen)
            return;
        if (root.draw && !root.drawn && root.window.drawHidden) {
            root.drawn = root.window.drawHidden();
            if (!root.drawn && !threadDonor.used) {
                threadDonor.used = true;
                return;
            }
        }
        root.due = false;
        root.window.layOutHidden?.();
    }

    // A window never shown has no thread to draw in, but takes over that of one that is gone.
    // Where none is waiting, a window of one empty pixel comes and goes first.
    Loader {
        id: threadDonor
        property bool used: false
        active: false
        onUsedChanged: active = true
        sourceComponent: PanelWindow {
            color: "transparent"
            implicitWidth: 1
            implicitHeight: 1
            exclusiveZone: 0
            mask: Region {}
            WlrLayershell.namespace: "quickshell:threadDonor"
            WlrLayershell.layer: WlrLayer.Background
        }
    }

    Timer {
        interval: threadDonor.active ? 300 : 100
        running: threadDonor.used && root.due
        onTriggered: {
            if (threadDonor.active) {
                threadDonor.active = false;
                restart();
            } else {
                root.layOut();
            }
        }
    }
}

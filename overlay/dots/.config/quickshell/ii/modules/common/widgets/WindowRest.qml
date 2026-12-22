import QtQuick
import Quickshell

/**
 * Lets a window whose picture stands still sit out other windows' frames: Qt redraws every
 * window of the process once each time an animation starts in any of them.
 *
 * The window's own properties and input mask are watched here, since they too reach the
 * screen with a frame. `watch` has to read whatever changes the picture: a change it does
 * not mention stays off the screen until the window next wakes.
 */
Scope {
    id: root

    required property var window
    property var watch
    // Awake for as long as this holds.
    property bool busy: false
    property bool resting: false

    function wake() {
        root.resting = false;
        settle.restart();
    }

    onWatchChanged: root.wake()
    onBusyChanged: root.wake()
    Component.onCompleted: {
        for (const name of ["visible", "backingWindowVisible", "screen", "width", "height", "implicitWidth",
                "implicitHeight", "devicePixelRatio", "color", "mask", "anchors", "margins", "exclusiveZone",
                "exclusionMode"])
            root.window[`${name}Changed`]?.connect(root.wake);
    }

    Connections {
        target: root.window.mask ?? null
        function onChanged() {
            root.wake();
        }
    }

    Binding {
        target: root.window
        property: "updatesEnabled"
        value: !root.resting
    }

    // Past the longest transition a change starts, and the frames layers repaint after it.
    Timer {
        id: settle
        interval: 1000
        running: true
        onTriggered: root.resting = !root.busy
    }
}

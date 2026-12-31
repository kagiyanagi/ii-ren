import QtQuick
import qs.modules.common

/**
 * The login screen's Always On Display: when it comes and when it goes. LoginScene draws what the
 * wallpaper becomes, LoginSurface moves its pieces away and shows the clock. The screens rest and
 * wake together: each counts for itself, from what the backend tells them all.
 */
QtObject {
    id: root

    required property LoginContext context
    // The lock's Always On Display settings, or a set of the same form.
    property var conf: Config.options.oledSaver
    // Off in a preview, which says itself whether it rests.
    property bool live: true
    // Nothing goes dark over an answer that is due.
    property bool held: false

    property bool resting: false
    property real progress: root.resting ? 1 : 0
    Behavior on progress {
        enabled: root.started
        animation: Appearance.animation.elementMoveSlow.numberAnimation.createObject(root)
    }
    // One that starts at rest is there at once.
    property bool started: false
    Component.onCompleted: Qt.callLater(() => root.started = true)

    readonly property Timer untouched: Timer {
        id: untouched
        interval: root.conf.lockTimeout * 60000
        running: root.live && root.conf.enable && root.conf.lockTimeout > 0 && !root.resting && !root.held && !root.context.busy && !root.context.accepted
        onTriggered: root.resting = true
    }
    readonly property Connections others: Connections {
        target: root.context.backend
        function onStirred(): void {
            if (!root.live)
                return;
            root.resting = false;
            if (untouched.running)
                untouched.restart();
        }
    }
    // A hand on the mouse is told once a second, not a thousand times.
    property real toldAt: 0
    function stir(): void {
        if (root.resting || !root.live || Date.now() - root.toldAt < 1000)
            return;
        root.toldAt = Date.now();
        root.context.backend.stir();
    }
    function wake(): void {
        if (!root.live)
            return;
        root.resting = false;
        root.toldAt = Date.now();
        root.context.backend.stir();
    }
    onRestingChanged: {
        if (root.resting && root.live)
            root.context.leave();
        root.shiftX = 0;
        root.shiftY = 0;
        root.watched = true;
    }

    // X11 turns the screen off by itself after ten minutes, and tells nobody.
    property bool watched: true
    readonly property Timer unwatched: Timer {
        interval: 600000
        running: root.live && root.resting
        onTriggered: root.watched = false
    }

    // Against burn-in: every minute somewhere else, near.
    property real shiftX: 0
    property real shiftY: 0
    property real shiftAngle: 0
    readonly property Timer drift: Timer {
        interval: 60000
        repeat: true
        running: root.live && root.resting && root.conf.antiBurnIn
        onTriggered: {
            root.shiftAngle += (0.5 + Math.random()) * 2 * Math.PI / 3;
            const reach = 12 + 12 * Math.random();
            root.shiftX = Math.round(Math.cos(root.shiftAngle) * reach);
            root.shiftY = Math.round(Math.sin(root.shiftAngle) * reach);
        }
    }
}

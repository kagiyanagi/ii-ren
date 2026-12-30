pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

/**
 * The laptop's lid. Closing it locks and turns the screens off, whatever Keep awake says, or
 * only turns off the laptop's own panel while another screen is in use (`Config.options.lid`).
 * Hyprland reports each flip through hypr/hyprland/lid.lua, which also does the turning off;
 * logind may be told to ignore the lid. LockScreen holds this service, does the locking and
 * says when it is `secure`.
 */
Singleton {
    id: root

    property bool available: false
    property bool closed: false
    property bool secure: false

    signal lockRequested()

    readonly property list<string> screenNames: Quickshell.screens.map(s => s.name)
    readonly property bool docked: root.screenNames.some(name => !root.isPanel(name))
    readonly property string action: Config.options.lid.action

    // "": nothing to do, "panel": the laptop's own screen goes off, "all": lock, all go off
    readonly property string plan: !root.closed || !Config.ready || root.action === "none" ? ""
        : root.docked && Config.options.lid.externalDisplay ? "panel" : "all"
    readonly property string darkScreens: JSON.stringify(root.plan === "" ? []
        : root.screenNames.filter(name => root.plan === "all" || root.isPanel(name)))

    function isPanel(name: string): bool {
        return /^(eDP|LVDS|DSI)/.test(name);
    }

    /// The lid keeps this screen from being seen: nothing on it may move.
    function covers(name: string): bool {
        return root.closed && (root.plan === "all" || root.isPanel(name));
    }

    // Opening shows the Always On Display, so it is put up before the screens go off and
    // waits there, still. Otherwise a screen that cannot be seen has none.
    readonly property bool opensToAod: root.plan === "all" && Config.options.lid.openToAod
        && Config.options.oledSaver.enable && !Config.options.lock.useHyprlock
    function placeAod(): void {
        if (root.closed)
            GlobalStates.oledSaverMonitors = root.opensToAod ? root.screenNames
                : GlobalStates.oledSaverMonitors.filter(name => !root.covers(name));
    }

    /// Reads the switch itself, for a flip that was never reported (one during sleep).
    function refresh(): void {
        if (stateFile.path !== "")
            stateFile.reload();
        else
            root.redarken();
    }

    function redarken(): void {
        if (root.plan !== "" && !darkTimer.running)
            root.darken();
    }

    function darken(): void {
        darkTimer.stop();
        const names = JSON.parse(root.darkScreens).map(name => JSON.stringify(name)).join(", ");
        Quickshell.execDetached(["hyprctl", "eval", `iiLidDark({ ${names} })`]);
    }

    onPlanChanged: {
        if (root.plan === "all")
            root.lockRequested();
        root.placeAod();
        if (root.plan !== "all")
            return;
        darkTimer.tries = 0;
        darkTimer.thenSleep = root.action === "sleep" && !Idle.inhibit;
        darkTimer.restart();
    }

    // "Do nothing" has no plan to change
    onClosedChanged: Qt.callLater(root.placeAod)

    onDarkScreensChanged: {
        if (root.plan !== "all")
            root.darken();
        else if (!darkTimer.running)
            darkTimer.restart();
    }

    // The lock and the Always On Display come in first: a screen turned off under them would
    // finish that on opening, with the desktop still in sight.
    Timer {
        id: darkTimer
        property int tries: 0
        property bool thenSleep: false
        interval: Appearance.animation.elementMoveSlow.duration * 2
        onTriggered: {
            if (!root.secure && !Config.options.lock.useHyprlock && ++darkTimer.tries < 3) {
                darkTimer.restart();
                return;
            }
            root.darken();
            if (darkTimer.thenSleep)
                Session.suspend();
            darkTimer.thenSleep = false;
        }
    }

    // Input with the lid down: either the opening was missed, or hypridle has just lit the
    // screens again. Its own command needs a moment, so the answer waits.
    IdleMonitor {
        enabled: root.plan !== ""
        respectInhibitors: false
        timeout: root.plan === "panel" ? 60 : 1
        onIsIdleChanged: {
            if (!isIdle && root.plan !== "" && !darkTimer.running)
                recheckTimer.restart();
        }
    }
    Timer {
        id: recheckTimer
        interval: 400
        onTriggered: root.refresh()
    }

    // A reload forgets what lid.lua holds back
    Connections {
        target: Hyprland
        enabled: root.plan !== ""
        function onRawEvent(event) {
            if (event.name === "configreloaded")
                recheckTimer.restart();
        }
    }

    GlobalShortcut {
        name: "lidClosed"
        description: "The laptop's lid was closed"
        onPressed: {
            root.available = true;
            root.closed = true;
        }
    }
    GlobalShortcut {
        name: "lidOpened"
        description: "The laptop's lid was opened"
        onPressed: {
            root.available = true;
            root.closed = false;
        }
    }

    // Whether there is a lid, and how it lies when the shell starts. Its folder's name differs
    // between machines.
    Process {
        running: true
        command: ["sh", "-c", "for f in /proc/acpi/button/lid/*/state; do [ -r \"$f\" ] && echo \"$f\" && break; done"]
        stdout: StdioCollector {
            onStreamFinished: stateFile.path = text.trim()
        }
    }
    FileView {
        id: stateFile
        path: ""
        printErrors: false
        onLoaded: {
            root.available = true;
            root.closed = stateFile.text().includes("closed");
            root.redarken();
        }
    }
}

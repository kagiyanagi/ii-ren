pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs

/**
 * GeoClue on or off. It is D-Bus activated, so stopping it is not enough: masking
 * is what keeps it from coming straight back on the next request, and both ask
 * polkit. GeoClue locates by Wi-Fi and IP, so it is offered wherever it is
 * installed, not only on machines with a GPS. InUse is all it tells about its
 * clients: never which app asked.
 */
Singleton {
    id: root

    property bool available: false
    property bool enabled: true
    property bool inUse: false
    readonly property bool busy: switchProc.running
    // What the switch was asked to do, for the status line while it runs or fails.
    property bool target: true
    property bool failed: false

    function setEnabled(on: bool): void {
        if (root.busy || on === root.enabled)
            return;
        root.target = on;
        root.failed = false;
        switchProc.exec(on ? ["systemctl", "unmask", "geoclue.service"] : ["systemctl", "mask", "--now", "geoclue.service"]);
    }

    function toggle(): void {
        root.setEnabled(!root.enabled);
    }

    function refresh(): void {
        if (!statusProc.running)
            statusProc.running = true;
    }

    Process {
        id: switchProc
        onExited: (exitCode, exitStatus) => {
            root.failed = exitCode !== 0;
            root.refresh();
        }
    }

    // InUse is only asked of a running GeoClue: asking a stopped one starts it.
    Process {
        id: statusProc
        running: true
        command: ["sh", "-c", `state=$(systemctl is-enabled geoclue.service 2>/dev/null)
            active=$(systemctl is-active geoclue.service 2>/dev/null)
            use=false
            [ "$active" = active ] && busctl --system get-property org.freedesktop.GeoClue2 /org/freedesktop/GeoClue2/Manager org.freedesktop.GeoClue2.Manager InUse 2>/dev/null | grep -q true && use=true
            printf '%s %s\\n' "$state" "$use"`]
        stdout: StdioCollector {
            onStreamFinished: {
                const [state, use] = text.trim().split(" ");
                root.available = !!state && state !== "not-found";
                root.enabled = !(state ?? "").startsWith("masked");
                root.inUse = use === "true";
            }
        }
    }

    // Masking changes only through this switch or an outside systemctl, so it is
    // re-read whenever the sidebar that shows it opens; there is no poll.
    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            if (!GlobalStates.sidebarRightOpen)
                return;
            // An old failure is not news on the next open.
            root.failed = false;
            root.refresh();
        }
    }
}

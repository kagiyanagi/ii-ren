pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Keeps the devices of a multi-output group in step: how long each is held back for the
 * slowest one, measured by microphone or set by hand (scripts/audio/multi-output-sync.py).
 * The numbers live in WirePlumber, per device, so a group made again is still in step.
 */
Singleton {
    id: root

    readonly property var members: Audio.multiOutputActive ? Audio.multiOutputSinks : []
    // Audio hands over a fresh list for the same group; only another group counts.
    readonly property string group: members.join("\n")
    property var waits: ({})
    // "" or why the last measurement changed nothing, and the devices it is about
    property string error: ""
    property list<string> errorNames: []
    property bool measured: false
    readonly property bool measuring: helper.running && helper.job === "measure"
    property var pendingWaits: null

    function refresh() {
        if (root.members.length >= 2 && !helper.running && !root.pendingWaits)
            helper.ask("waits", root.members);
    }

    function measure() {
        if (root.members.length < 2 || helper.running)
            return;
        root.error = "";
        root.measured = false;
        root.pendingWaits = null;
        applyDelay.stop();
        helper.ask("measure", root.members);
    }

    function stopMeasuring() {
        if (root.measuring)
            helper.running = false;
    }

    // The shown numbers stay as they were set; only their differences are heard.
    function setWait(name, ms) {
        const next = {};
        for (const member of root.members)
            next[member] = member === name ? ms : (root.waits[member] ?? 0);
        root.waits = next;
        root.pendingWaits = next;
        root.error = "";
        root.measured = false;
        root.stopMeasuring();
        applyDelay.restart();
    }

    function flush() {
        const next = root.pendingWaits;
        if (!next || helper.running)
            return;
        root.pendingWaits = null;
        helper.ask("set", Object.keys(next).map(name => `${name}=${next[name]}`));
    }

    // A device added or taken away: what was measured was another group.
    onGroupChanged: {
        applyDelay.stop();
        root.pendingWaits = null;
        root.stopMeasuring();
        root.error = "";
        root.measured = false;
        root.waits = ({});
    }

    Timer {
        id: applyDelay
        interval: 250
        onTriggered: root.flush()
    }

    Process {
        id: helper
        property string job: ""
        property string askedFor: ""
        function ask(job, args) {
            helper.job = job;
            helper.askedFor = root.group;
            helper.command = [Audio.analogOutputPython, `${Directories.scriptPath}/audio/multi-output-sync.py`, job, ...args];
            helper.running = true;
        }
        stdout: StdioCollector { id: report }
        stderr: StdioCollector { id: complaint }
        onExited: exitCode => {
            if (complaint.text.trim() !== "")
                console.warn(complaint.text.trim());
            if (root.pendingWaits) {
                if (!applyDelay.running)
                    root.flush();
                return;
            }
            if (helper.askedFor !== root.group) {
                root.refresh();
                return;
            }
            if (exitCode !== 0)
                return; // Stopped
            let answer;
            try {
                answer = JSON.parse(report.text);
            } catch (e) {
                answer = { error: "failed", names: [] };
            }
            if (answer.error) {
                if (helper.job !== "waits") {
                    root.error = answer.error;
                    root.errorNames = answer.names;
                }
                return;
            }
            if (helper.job !== "set")
                root.waits = answer.waits;
            root.measured = helper.job === "measure";
        }
    }
}

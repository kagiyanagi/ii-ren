pragma Singleton
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.utils
import qs.services.agent
import Quickshell
import Quickshell.Io
import QtQuick

/**
 * Settings > Agent's view of the three agents and of the read-aloud voices: installed,
 * signed in, and the jobs that change that (services/agent/AgentSetupAgent.qml).
 *
 * The settings page's alone, and nothing runs until it calls refresh(): the sidebar has
 * AgentService, which reads the same config.
 */
Singleton {
    id: root

    property AgentSetupAgent claude: AgentSetupAgent {
        agentId: "claude"
        label: "Claude Code"
    }
    property AgentSetupAgent codex: AgentSetupAgent {
        agentId: "codex"
        label: "Codex"
    }
    property AgentSetupAgent antigravity: AgentSetupAgent {
        agentId: "antigravity"
        label: "Antigravity"
    }
    readonly property var agents: [root.claude, root.codex, root.antigravity]

    // ── Voices ────────────────────────────────────────────────────────────
    property bool voicesChecked: false
    /** Microsoft's online voices, and the ones that run on this computer. */
    property bool edgeInstalled: false
    property bool kokoroInstalled: false
    readonly property bool installingVoices: voicesJob.running
    property string voicesError: ""

    function installVoices(): void {
        root.voicesError = "";
        voicesJob.running = true;
    }

    property RefreshProcess voicesProbe: RefreshProcess {
        command: ["python3", FileUtils.trimFileProtocol(Quickshell.shellPath("scripts/agent/setup.py")), "status", "voices"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const found = JSON.parse(line);
                    root.edgeInstalled = found.edge ?? false;
                    root.kokoroInstalled = found.kokoro ?? false;
                    root.voicesChecked = true;
                } catch (e) {} // no answer: the page offers nothing it cannot be sure of
            }
        }
    }

    property Process voicesJob: Process {
        command: ["python3", FileUtils.trimFileProtocol(Quickshell.shellPath("scripts/agent/setup.py")), "install", "voices"]
        stdout: SplitParser {
            onRead: line => root.voicesError = JSON.parse(line).error ?? ""
        }
        onExited: {
            root.voicesProbe.refresh();
            AgentService.voicesChanged();
        }
    }

    /** Ask again, as the page opens. */
    function refresh(): void {
        root.agents.forEach(agent => agent.refresh());
        root.antigravity.checkLatest();
        root.voicesProbe.refresh();
    }
}

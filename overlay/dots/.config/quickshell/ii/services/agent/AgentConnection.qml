import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.utils
import qs.services
import Quickshell
import Quickshell.Io
import QtQuick

/**
 * The agent's process: which agents are installed, scripts/agent/bridge.py running
 * the chosen one, and the JSON-RPC over its stdio. Frames are a response (`id` set),
 * an event (`{method: "event", params: {type, payload}}`), or a question for the user
 * (`approval`, `clarify`) carrying an id the answer must echo; the last two go to
 * AgentService as eventReceived and requestReceived. Restarts on a crash, on a
 * switch of agent and on new settings, the last only between replies.
 */
Scope {
    id: root

    // The session's state, for restarting only between replies and on the same chat.
    property bool busy: false
    property var pendingApproval: null
    property var pendingClarify: null
    property string storedSessionId: ""

    signal eventReceived(var params)
    signal requestReceived(var frame)
    // Another agent is about to answer: what belonged to this one goes.
    signal agentChanging
    // The bridge exited; its pending calls are dropped right after.
    signal stopped

    readonly property string bridgeScript: FileUtils.trimFileProtocol(Quickshell.shellPath("scripts/agent/bridge.py"))
    readonly property bool enabled: (Config.options?.policies?.agent ?? 0) !== 0

    // ── Connection ───────────────────────────────────────────────────────

    property bool starting: false
    property bool ready: false
    property string lastError: ""
    // Set when no agent CLI is installed: retrying cannot fix that, so the page
    // shows how to get one instead of a spinner.
    property bool missing: false

    property int consecutiveFailures: 0
    readonly property int maxRestarts: 3

    // ── Agent ────────────────────────────────────────────────────────────
    //
    // Only agents found here are offered, so the menu never lists one that cannot
    // start. Antigravity is offered on the `agy` CLI alone: the bridge downloads
    // Google's ACP server on first use, and the row says so.
    readonly property var knownBackends: [
        { id: "claude", commands: ["claude"], label: "Claude Code", plan: Translation.tr("Uses your Claude plan") },
        { id: "codex", commands: ["codex"], label: "Codex", plan: Translation.tr("Uses your ChatGPT plan") },
        { id: "antigravity", commands: ["agy", "agy_acp_server", "@installed"], label: "Antigravity", plan: Translation.tr("Uses your Google AI plan"),
          firstUse: Translation.tr("Uses your Google AI plan. First use downloads Google's agent server (about 340 MB)") }
    ]
    property var backends: []
    property bool backendsProbed: false
    readonly property var backend: root.backends.find(b => b.id === (Persistent.states?.agent?.backend ?? "")) ?? root.backends[0] ?? null
    readonly property string agentName: root.backend?.label ?? Translation.tr("Agent")
    // Every agent turned off in Settings, as opposed to none installed.
    readonly property bool allDisabled: root.knownBackends.every(b => !(Config.options?.agent?.[b.id]?.enable ?? true))
    property bool _restarting: false
    property bool _startWhenProbed: false

    function setBackend(id: string): void {
        // Before the first start nothing has looked for the agents: keep the
        // choice for when something does.
        if (!root.backendsProbed) {
            if (root.knownBackends.some(b => b.id === id))
                Persistent.states.agent.backend = id;
            return;
        }
        if (id === root.backend?.id || !root.backends.some(b => b.id === id))
            return;
        Persistent.states.agent.backend = id;
        root._forgetAgent();
        root._restart();
    }

    function _forgetAgent(): void {
        root.agentChanging();
        root.lastError = "";
        root.consecutiveFailures = 0;
        restartTimer.stop();
    }

    /** A fresh bridge on the agent and settings now in force. */
    function _restart(): void {
        // The old process has to be gone before the new one starts; onExited
        // picks the restart up rather than counting it as a crash.
        if (bridgeProc.running) {
            root._restarting = true;
            bridgeProc.running = false;
        } else if (root.enabled) {
            root.ensureStarted();
        }
    }

    // ── Settings > Agent ─────────────────────────────────────────────────

    function _expandHome(path: string): string {
        return path.replace(/^~(?=\/|$)/, FileUtils.trimFileProtocol(Directories.home));
    }

    // What the probe looks for: each agent Settings has not turned off, as the
    // program Settings points at, else its usual names on PATH. "@installed" is a
    // server the bridge or Settings downloaded.
    readonly property var _probeTargets: {
        const out = [];
        for (const b of root.knownBackends) {
            const settings = Config.options.agent[b.id];
            if (!settings.enable)
                continue;
            const custom = root._expandHome(settings.binary.trim());
            (custom.length > 0 ? [custom] : b.commands).forEach(c => out.push(`${b.id}=${c}`));
        }
        return out;
    }

    // What the bridge reads as it starts: bridge.agent_binary, desktop_tools and
    // antigravity_backend.find_server. Null unsets, so an empty field means the
    // usual program again.
    readonly property var _bridgeEnv: {
        const agent = Config.options.agent;
        const path = id => root._expandHome(agent[id].binary.trim()) || null;
        return {
            "AGENT_CLAUDE_BIN": path("claude"),
            "AGENT_CODEX_BIN": path("codex"),
            "AGENT_ANTIGRAVITY_SERVER": path("antigravity"),
            "AGENT_DESKTOP_TOOLS": agent.desktopTools ? "1" : "0"
        };
    }
    readonly property string _bridgeEnvKey: JSON.stringify(root._bridgeEnv)
    // What the running bridge was started on, to tell a change from a re-read.
    property string launchedId: ""
    property string _launchedEnv: ""
    // Settings' account changes for this agent: a restart even with nothing else new.
    property string _restartFor: ""
    property bool _restartWhenIdle: false
    // The chat to reopen once the restarted bridge is ready.
    property string resumeAfterStart: ""

    // Before the first open nothing has been looked for, and a settings change
    // starts nothing either (tools/check-agent-setup.py). After it, look again.
    readonly property string _launchSettings: JSON.stringify(root._probeTargets) + root._bridgeEnvKey
    on_LaunchSettingsChanged: {
        if (root.backendsProbed)
            backendProbe.refresh();
    }

    /** Settings signed `id` in or out, installed or removed it (the `agent refresh` IPC). */
    function refreshFromSettings(id: string): void {
        if (!root.backendsProbed)
            return;
        root._restartFor = id;
        backendProbe.refresh();
    }

    /** The probe has answered again: bring the bridge in line with it. */
    function _applySettings(): void {
        const forced = root._restartFor.length > 0 && root._restartFor === root.launchedId;
        root._restartFor = "";
        if (!bridgeProc.running) {
            // Stopped for something a restart could not fix -- not installed,
            // signed out -- and the new settings may be the fix.
            if (root.enabled && !root.missing && !root.starting) {
                root.consecutiveFailures = 0;
                restartTimer.stop();
                root.ensureStarted();
            }
            return;
        }
        if (!forced && root.backend?.id === root.launchedId && root._bridgeEnvKey === root._launchedEnv)
            return;
        root._restartForSettings();
    }

    function _restartForSettings(): void {
        // Mid-reply, or waiting on the user: the new settings wait for it to end.
        if (root.busy || root.pendingApproval || root.pendingClarify) {
            root._restartWhenIdle = true;
            return;
        }
        root._restartWhenIdle = false;
        if (root.backend?.id === root.launchedId)
            root.resumeAfterStart = root.storedSessionId;
        else
            root._forgetAgent();
        root._restart();
    }
    onBusyChanged: {
        if (!root.busy && root._restartWhenIdle)
            Qt.callLater(root._restartForSettings);
    }

    RefreshProcess {
        id: backendProbe
        running: false // ensureStarted() runs it first; a settings change, again
        // Each target is `id=program`: printed as `id program` when it runs.
        command: ["sh", "-c", 'for a in "$@"; do id=${a%%=*}; c=${a#*=}; '
            + 'if [ "$c" = @installed ]; then '
            + 'for f in "${XDG_DATA_HOME:-$HOME/.local/share}"/quickshell/agent/antigravity-acp/*/.complete; do [ -f "$f" ] && echo "$id antigravity-server" && break; done; '
            + 'elif command -v "$c" >/dev/null 2>&1; then echo "$id $c"; fi; done',
            "sh", ...root._probeTargets]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {};
                for (const line of this.text.split("\n").map(l => l.trim())) {
                    const cut = line.indexOf(" ");
                    if (cut <= 0)
                        continue;
                    const id = line.slice(0, cut);
                    found[id] = (found[id] ?? []).concat([line.slice(cut + 1)]);
                }
                const firstProbe = !root.backendsProbed;
                root.backends = root.knownBackends.filter(b => found[b.id]).map(b => {
                    // A server on PATH, one downloaded here ("antigravity-server") or
                    // one Settings points at: nothing left to download.
                    const serverHere = found[b.id].some(what => what !== "agy");
                    return Object.assign({}, b, { plan: b.firstUse && !serverHere ? b.firstUse : b.plan });
                });
                // The shell's start is the first probe: it starts on the default
                // agent, if Settings names one; the menu still switches after.
                const preferred = Config.options.agent.defaultBackend;
                if (firstProbe && root.backends.some(b => b.id === preferred))
                    Persistent.states.agent.backend = preferred;
                root.backendsProbed = true;
                root.missing = root.backends.length === 0;
                if (root._startWhenProbed) {
                    root._startWhenProbed = false;
                    root.ensureStarted();
                } else if (!firstProbe) {
                    root._applySettings();
                }
            }
        }
    }

    // ── JSON-RPC plumbing ────────────────────────────────────────────────

    property int _nextRequestId: 1
    // id -> callback(result, error). Plain object: nothing binds to it.
    property var _pendingCalls: ({})
    property var _queuedCalls: []

    function ensureStarted(): void {
        if (!root.backendsProbed) {
            root._startWhenProbed = true;
            backendProbe.running = true;
            return;
        }
        if (root.missing || !root.backend || bridgeProc.running || root.starting)
            return;
        root.starting = true;
        root.lastError = "";
        root.launchedId = root.backend.id;
        root._launchedEnv = root._bridgeEnvKey;
        bridgeProc.running = true;
    }

    /** Again, by hand: looks for the agents anew, as one may have been installed or signed in. */
    function retry(): void {
        root.lastError = "";
        root.consecutiveFailures = 0;
        restartTimer.stop();
        root._startWhenProbed = true;
        if (root.backendsProbed)
            backendProbe.refresh();
        else
            backendProbe.running = true;
    }

    /** Fire a JSON-RPC call; `callback(result, error)` runs when it answers. */
    function call(method: string, params: var, callback: var): void {
        const frame = {
            jsonrpc: "2.0",
            id: `ii-${root._nextRequestId++}`,
            method: method,
            params: params ?? {}
        };
        if (callback)
            root._pendingCalls[frame.id] = callback;

        // Before `ready` the bridge either is not up or has not finished starting
        // the agent; either way stdin writes would be lost.
        if (!root.ready) {
            root._queuedCalls.push(frame);
            root.ensureStarted();
            return;
        }
        root.send(frame);
    }

    /** A frame as is: the answer to one of the bridge's own requests. */
    function send(frame: var): void {
        bridgeProc.write(JSON.stringify(frame) + "\n");
    }

    /** The agent's `ready` event: the calls made while it started go out now. */
    function markReady(): void {
        root.ready = true;
        root.starting = false;
        root.consecutiveFailures = 0;
        const queued = root._queuedCalls;
        root._queuedCalls = [];
        queued.forEach(frame => root.send(frame));
    }

    function _handleFrame(frame: var): void {
        // The bridge asking the user something (approval, clarify): it has an id
        // like a reply, and a method like a call.
        if (frame.method && frame.method !== "event" && frame.id !== undefined && frame.id !== null) {
            root.requestReceived(frame);
            return;
        }
        if (frame.id !== undefined && frame.id !== null) {
            const callback = root._pendingCalls[frame.id];
            delete root._pendingCalls[frame.id];
            if (callback)
                callback(frame.result ?? {}, frame.error ?? null);
            return;
        }
        if (frame.method === "event")
            root.eventReceived(frame.params ?? {});
    }

    // ── Process ──────────────────────────────────────────────────────────

    Process {
        id: bridgeProc
        running: false
        stdinEnabled: true
        // Read at start, so a switch only lands on the next launch -- setBackend
        // and a settings change restart the process for exactly that.
        command: ["python3", root.bridgeScript, root.backend?.id ?? ""]
        environment: root._bridgeEnv

        stdout: SplitParser {
            onRead: line => {
                if (line.trim().length === 0)
                    return;
                let frame;
                try {
                    frame = JSON.parse(line);
                } catch (e) {
                    return;
                }
                root._handleFrame(frame);
            }
        }

        stderr: SplitParser {
            onRead: line => {
                const text = line.trim();
                if (text.length === 0)
                    return;
                // The bridge's own account of why it cannot start: not installed,
                // or signed out. Shown as is; neither is fixed by a restart.
                if (text.startsWith("[agent-missing]") || text.startsWith("[agent-error]"))
                    root.lastError = text.replace(/^\[agent-(missing|error)\]\s*/, "");
                console.log("[Agent]", text);
            }
        }

        onExited: (exitCode, exitStatus) => {
            root.ready = false;
            root.starting = false;
            root.stopped();
            root._pendingCalls = ({});
            root._queuedCalls = [];

            if (root._restarting) {
                root._restarting = false;
                if (root.enabled)
                    root.ensureStarted();
                return;
            }

            // 127: the CLI is not installed. 78: it needs the user (signed out).
            if (exitCode === 127 || exitCode === 78)
                return;

            root.consecutiveFailures++;
            if (root.consecutiveFailures <= root.maxRestarts && root.enabled) {
                restartTimer.start();
            } else if (root.lastError.length === 0) {
                root.lastError = Translation.tr("%1 stopped (exit %2)").arg(root.agentName).arg(exitCode);
            }
        }
    }

    Timer {
        id: restartTimer
        // Backs off so a bridge that dies on startup does not spin.
        interval: 1000 * root.consecutiveFailures
        onTriggered: {
            if (root.enabled && !bridgeProc.running)
                root.ensureStarted();
        }
    }

    onEnabledChanged: {
        if (!root.enabled && bridgeProc.running) {
            bridgeProc.running = false;
        }
    }
}

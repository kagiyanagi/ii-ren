pragma Singleton
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.utils
import qs.services.agent
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

/**
 * The left sidebar's agent: Claude Code, Codex or Antigravity, whichever the user has
 * signed in to.
 *
 * The agent is the vendor's own program, run unmodified under the user's own login --
 * the only way their plan's limits apply. For Antigravity that is Google's ACP
 * server, not the `agy` CLI: Google does not allow wrapping the CLI, and ships the
 * server for other apps to drive. scripts/agent/bridge.py starts it and
 * translates: one stdio process speaking line-delimited JSON-RPC, no port, and it
 * dies with the shell. Frames are a response (`id` set), an event
 * (`{method: "event", params: {type, payload}}`), or a question for the user
 * (`approval`, `clarify`) carrying an id the answer must echo.
 *
 * What a given agent can do arrives with its `ready` event as `capabilities`, and
 * the page only offers what is there (`can()`); nothing is faked for an agent that
 * lacks it.
 */
Singleton {
    id: root

    /**
     * Instantiates the singleton at shell start so the global shortcuts and the IPC
     * handler register without waiting for the page to be opened. Nothing else runs
     * then: the bridge, and even the look for which agents are installed, wait for
     * ensureStarted().
     */
    function load(): void {}

    readonly property alias interfaceRole: transcript.interfaceRole
    readonly property string bridgeScript: FileUtils.trimFileProtocol(Quickshell.shellPath("scripts/agent/bridge.py"))

    readonly property bool enabled: Config.options?.agent?.enable ?? false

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
    // Which agent answers. Only those found here are offered, so the menu never
    // lists an agent that cannot start; the probe settles a moment after the first
    // open. Settings > Agent turns agents off, points at another program, and
    // signs them in (services/AgentSetup.qml, in the settings app's own process).
    // Antigravity is offered with the `agy` CLI installed even before Google's ACP
    // server is: the bridge downloads that on first use, and the row says so.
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

    // What this agent can genuinely do, from its ready event.
    property var capabilities: ({})
    // The subscription the agent reports, when it does (Antigravity: "Google AI Pro").
    property string planName: ""
    // What the agent is doing before it can answer: a first-use download, a
    // sign-in it is waiting on. Shown in the activity line until cleared.
    property string setupText: ""
    function can(feature: string): bool {
        return root.capabilities?.[feature] === true;
    }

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
        if (root.busy)
            root.interrupt();
        root._forgetAgent();
        root._restart();
    }

    /** Everything that belonged to the agent that was answering. */
    function _forgetAgent(): void {
        root.clearMessages();
        root.sessionTitle = "";
        root.recentSessions = [];
        root.providers = [];
        root.slashCommands = [];
        root.currentModel = "";
        root.currentProvider = "";
        root.currentEffort = "";
        root.approvalMode = "";
        root.capabilities = ({});
        root.planName = "";
        root.setupText = "";
        root.usageLimits = null;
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
    property string _launchedId: ""
    property string _launchedEnv: ""
    // Settings' account changes for this agent: a restart even with nothing else new.
    property string _restartFor: ""
    property bool _restartWhenIdle: false
    // The chat to reopen once the restarted bridge is ready.
    property string _resumeAfterStart: ""

    // Before the first open nothing has been looked for, and a settings change
    // starts nothing either (tools/check-sidebar-boot.py). After it, look again.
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
        const forced = root._restartFor.length > 0 && root._restartFor === root._launchedId;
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
        if (!forced && root.backend?.id === root._launchedId && root._bridgeEnvKey === root._launchedEnv)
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
        if (root.backend?.id === root._launchedId)
            root._resumeAfterStart = root.storedSessionId;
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

    // ── Session ──────────────────────────────────────────────────────────

    property string sessionId: ""
    property string storedSessionId: ""
    property string sessionTitle: ""
    property string cwd: ""
    property bool busy: false
    // Transient one-liner from the agent ("(´･_･`) reasoning...", "Resuming…").
    property string statusText: ""

    // ── What the session is running with ─────────────────────────────────

    property string currentModel: ""
    property string currentProvider: ""
    // Reasoning effort, as the agent's own id ("high", "xhigh"...; "default" for
    // Claude Code's model default). Empty for a model that takes none.
    property string currentEffort: ""
    property string approvalMode: ""

    // ── Inventory ────────────────────────────────────────────────────────

    property var providers: []
    property bool providersLoading: false
    // The levels the current model takes, read off the same inventory as the model
    // picker; empty for a model with none, which hides the effort chip.
    readonly property var effortOptions: {
        const provider = root.providers.find(p => p.slug === root.currentProvider || p.name === root.currentProvider) ?? root.providers[0];
        return provider?.capabilities?.[root.currentModel]?.efforts ?? [];
    }
    readonly property string currentEffortLabel: root.effortOptions.find(option => option.id === root.currentEffort)?.label ?? ""
    property var slashCommands: []
    property var recentSessions: []

    // ── Plan limits ──────────────────────────────────────────────────────
    //
    // The plan's own windows (5-hour, weekly) as the agent reports them about
    // itself -- see bridge.py "Plan limits". Fetched once a chat is open and when
    // the usage button is opened; the bridge pushes changes as replies spend them.
    property var usageLimits: null
    property bool limitsLoading: false
    readonly property var limitWindows: root.usageLimits?.windows ?? []

    // ── Transcript (services/agent/AgentTranscript.qml) ──────────────────

    AgentTranscript {
        id: transcript
        model: root.currentModel
    }

    property alias messageIDs: transcript.messageIDs
    property alias messageByID: transcript.messageByID
    property alias streamingId: transcript.streamingId
    property alias streamingMessage: transcript.streamingMessage
    property alias messageComponent: transcript.messageComponent

    // ── Voice ──────────────────────────────────────────────────────
    //
    // Both ends are the shell's own: dictation records with pw-record and
    // transcribes with whisper.cpp (or, opted into, Groq's hosted Whisper),
    // read-aloud synthesizes with edge-tts. Neither is required -- each control
    // shows only when its engine is there.
    readonly property bool dictationAvailable: root.speech.available || root.speech.downloading
    // whisper.cpp is on this machine at all, or dictation is online; the mic is
    // offered only then.
    readonly property bool dictationInstalled: root.speech.online || root.speech.binary.length > 0
    readonly property string voiceState: root.speech.recording ? "listening" : root.speech.transcribing ? "transcribing" : "idle"
    readonly property bool dictating: root.voiceState !== "idle"

    // Emitted with a finished transcript so the page can put it in the input box.
    signal dictationTranscript(string text)

    // An undone turn's text, handed back to edit rather than send.
    signal composerPrefill(string text)

    // A staged file's `@file:` reference. Appended rather than prefilled: dropping
    // three files has to leave three refs in the box, and a prefill would keep
    // only the last one.
    signal composerAppend(string text)

    // An attachment's chip in the composer, placed where the caret was, and taken
    // back out if the attachment goes before sending.
    signal composerInsert(string text)
    signal composerRemove(string text)

    // ── Approvals ────────────────────────────────────────────────────────

    // Non-null while the agent is parked waiting for the user to allow a tool.
    property var pendingApproval: null

    // Non-null while the agent has stopped to ask a question.
    // Payload is either {question, choices, multi_select, request_id} or a batch
    // {questions: [{qid, question, choices, multi_select}], request_id}.
    property var pendingClarify: null

    signal transcriptCleared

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
        root._launchedId = root.backend.id;
        root._launchedEnv = root._bridgeEnvKey;
        bridgeProc.running = true;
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
        bridgeProc.write(JSON.stringify(frame) + "\n");
    }

    function _drainQueue(): void {
        const queued = root._queuedCalls;
        root._queuedCalls = [];
        queued.forEach(frame => bridgeProc.write(JSON.stringify(frame) + "\n"));
    }

    // ── Transcript helpers ───────────────────────────────────────────────

    // The attachments go with the turn that consumes them, so the bubble can show
    // them after the send has cleared the composer.
    function _newUserMessage(content: string): string {
        const id = transcript.newMessage("user", content);
        root.messageByID[id].attachments = Object.values(root.composerMarkers);
        return id;
    }

    function addMessage(content: string, role: string): void {
        transcript.addMessage(content, role);
    }

    function clearMessages(): void {
        transcript.clear();
        root.pendingApproval = null;
        root.pendingClarify = null;
        LatexRenderer.forget(); // the transcript was the only thing drawing its formulas
        root.transcriptCleared();
    }

    function removeMessagesFrom(index: int): void {
        transcript.removeFrom(index);
    }

    // ── Session lifecycle ────────────────────────────────────────────────

    function createSession(): void {
        // Settings > Agent's default model and instructions, for this chat on.
        const settings = { model: Config.options.agent[root._launchedId]?.model ?? "", instructions: Config.options.agent.instructions };
        root.call("session.create", settings, (result, error) => {
            if (error) {
                root.lastError = error.message ?? "session.create failed";
                return;
            }
            root._adoptSession(result);
            root.refreshProviders();
            root.refreshSlashCommands();
            root.refreshUsageLimits(false);
        });
    }

    function _adoptSession(result: var): void {
        root.sessionId = result.session_id ?? "";
        root.storedSessionId = result.stored_session_id ?? "";
        root._applyInfo(result.info ?? {});
        root.busy = false;
    }

    function _applyInfo(info: var): void {
        if (!info)
            return;
        if (info.model !== undefined)
            root.currentModel = info.model ?? "";
        if (info.plan !== undefined)
            root.planName = info.plan ?? "";
        if (info.provider !== undefined)
            root.currentProvider = info.provider ?? "";
        if (info.approval_mode !== undefined)
            root.approvalMode = info.approval_mode ?? "";
        if (info.effort !== undefined)
            root.currentEffort = info.effort ?? "";
        if (info.cwd !== undefined)
            root.cwd = info.cwd ?? "";
    }

    /** Fresh session, fresh transcript. */
    function newSession(): void {
        if (root.busy)
            root.interrupt();
        const previous = root.sessionId;
        root.sessionId = "";
        root.sessionTitle = "";
        root.clearMessages();
        if (previous.length > 0)
            root.call("session.close", { session_id: previous }, null);
        root.createSession();
    }

    function resumeSession(storedId: string): void {
        if (storedId.length === 0)
            return;
        if (root.busy)
            root.interrupt();
        root.clearMessages();
        root.call("session.resume", { session_id: storedId, instructions: Config.options.agent.instructions }, (result, error) => {
            if (error) {
                root.addMessage(Translation.tr("Could not resume: %1").arg(error.message ?? ""), root.interfaceRole);
                return;
            }
            root._adoptSession(result);
            transcript.restore(result, body => composer.restoredTurn(body));
            root.refreshRecentSessions();
        });
    }

    /** Drop a stored session; the live one is rolled over to a fresh chat first. */
    function deleteSession(storedId: string): void {
        if ((storedId ?? "").length === 0)
            return;
        if (storedId === root.storedSessionId)
            root.newSession();
        root.call("session.delete", { session_id: storedId }, (result, error) => {
            if (error) {
                root.addMessage(error.message ?? Translation.tr("Could not delete that chat"), root.interfaceRole);
                return;
            }
            root.refreshRecentSessions();
        });
    }

    function refreshRecentSessions(): void {
        root.call("session.list", { limit: 30 }, (result, error) => {
            if (error)
                return;
            root.recentSessions = result.sessions ?? [];
        });
    }

    function refreshUsageLimits(force: bool): void {
        if (!root.can("limits") || root.limitsLoading)
            return;
        root.limitsLoading = true;
        root.call("usage.limits", { refresh: force }, (result, error) => {
            root.limitsLoading = false;
            if (!error)
                root.usageLimits = result;
        });
    }

    // ── Settings the agent owns ───────────────────────────────────────────

    function setConfig(key: string, value: var, callback: var): void {
        root.call("config.set", { key: key, value: value, session_id: root.sessionId }, (result, error) => {
            if (error)
                root.addMessage(error.message ?? Translation.tr("%1 would not take that setting.").arg(root.agentName), root.interfaceRole);
            if (callback)
                callback(error ? null : result);
        });
    }

    /** manual | smart | off. The session info event echoes the change back. */
    function setApprovalMode(mode: string): void {
        root.setConfig("approvals.mode", mode, null);
    }

    // ── Per-message actions ────────────────────────────────────────

    /** Read one message out loud. */
    function speakMessage(id: string): void {
        const body = root.messageByID[id]?.content ?? "";
        if (body.trim().length === 0)
            return;
        root.speakingMessageId = id;
        root.speak(body);
    }

    /**
     * Re-run the last turn. The agent rewinds its own history to before that
     * request and asks it again, so what gets replayed is what the agent holds
     * rather than a guess assembled from this transcript. The local trailing
     * replies are dropped first, otherwise the old answer would sit above the new one.
     */
    function regenerate(): void {
        if (root.busy || root.sessionId.length === 0 || !root.can("retry"))
            return;
        let index = root.messageIDs.length - 1;
        while (index >= 0 && root.messageByID[root.messageIDs[index]]?.role !== "user")
            index--;
        if (index < 0)
            return;
        root.removeMessagesFrom(index + 1);
        transcript.releaseRun();
        root.busy = true;
        root.call("session.retry", { session_id: root.sessionId }, (result, error) => {
            if (error) {
                root.busy = false;
                root.addMessage(error.message ?? Translation.tr("Could not retry"), root.interfaceRole);
            }
        });
    }

    /**
     * Rewind the transcript to the user turn `messageId` names, dropping it and
     * everything after it.
     *
     * The agent rewinds its own history (session.undo), so the model forgets
     * exactly what this transcript stops showing. It counts *user turns* rather
     * than messages, which is why the turns from `messageId` on are counted
     * instead of the index being sent. Files the agent changed stay changed.
     *
     * `prefill` hands the rewound turn back to the composer to be edited and sent
     * again -- the bridge returns its text for exactly that.
     */
    function rewindTo(messageId: string, prefill: bool): void {
        const index = root.messageIDs.indexOf(messageId);
        if (index < 0 || root.busy || root.sessionId.length === 0 || !root.can("undo"))
            return;
        const turns = root.messageIDs.slice(index).filter(id => root.messageByID[id]?.role === "user").length;
        if (turns === 0)
            return;
        root.call("session.undo", { session_id: root.sessionId, turns: turns }, (result, error) => {
            if (error) {
                root.addMessage(error.message ?? Translation.tr("Could not undo that far"), root.interfaceRole);
                return;
            }
            // Only now: the agent is the authority on whether the rewind happened,
            // and a transcript trimmed ahead of a refusal would be a lie.
            root.removeMessagesFrom(index);
            if (prefill)
                root.composerPrefill((result?.message ?? "").toString());
        });
    }

    /** Rewind `count` user turns back from the end, the way `/undo N` reads. */
    function undoTurns(count: int): void {
        const userTurns = root.messageIDs.filter(id => root.messageByID[id]?.role === "user");
        if (userTurns.length === 0)
            return;
        root.rewindTo(userTurns[Math.max(0, userTurns.length - Math.max(1, count))], true);
    }

    // ── Attachments (services/agent/AgentComposer.qml) ─────────────

    AgentComposer {
        id: composer
        connection: root
        sessionId: root.sessionId
        onInserted: token => root.composerInsert(token)
        onRemoved: token => root.composerRemove(token)
        onNotice: text => root.addMessage(text, root.interfaceRole)
    }

    property alias composerMarkers: composer.markers
    property alias attachedImages: composer.attachedImages
    readonly property alias clipboardImageScript: composer.clipboardImageScript

    function dropMarker(token: string): void { composer.dropMarker(token); }
    function removeMarker(token: string): void { composer.removeMarker(token); }
    function attachImage(path: string): void { composer.attachImage(path); }
    function detachAll(): void { composer.detachAll(); }
    function attachClipboardImage(onText: var): void { composer.attachClipboardImage(onText); }

    // ── Sending ──────────────────────────────────────────────────────────

    function sendMessage(text: string): void {
        const trimmed = (text ?? "").trim();
        if (trimmed.length === 0)
            return;

        // Expanded here, while the composer's clear cannot yet have unstaged them
        const sent = composer.expand(trimmed).trim();
        root._newUserMessage(sent);
        root.composerMarkers = ({});
        if (sent.length > 0)
            router.route(sent);
    }

    property string _deferredPrompt: ""

    // A request the shell can answer by itself never reaches the model.
    AgentRouter {
        id: router
        onRouted: action => root.addMessage(Translation.tr("Done · %1").arg(action), root.interfaceRole)
        onFallThrough: text => root._sendOrDefer(text)
    }
    readonly property alias desktopScript: router.desktopScript

    function _sendOrDefer(text: string): void {
        if (root.sessionId.length === 0) {
            // Session still being created: send once it lands.
            root._deferredPrompt = text;
            root.ensureStarted();
            return;
        }
        root._submit(text);
    }

    function _submit(text: string): void {
        // The user's next request is the one unambiguous end of the previous run.
        transcript.releaseRun();
        root.busy = true;
        root.statusText = "";
        // The bridge sends whatever is staged with this turn, so the local list has
        // to clear with it or the indicator would keep showing spent images.
        root.attachedImages = [];
        root.composerMarkers = ({});
        root.speakingMessageId = "";
        root.call("prompt.submit", {
            session_id: root.sessionId,
            text: text
        }, (result, error) => {
            if (error) {
                root.busy = false;
                root._failStream(error.message ?? Translation.tr("prompt failed"));
                return;
            }
            // Sent while a reply was still running: say where it went, or it reads
            // as a message the agent ignored. Events carry the rest.
            if (result.status === "queued")
                root.statusText = Translation.tr("Queued: goes out when this reply ends");
            else if (result.status === "steered")
                root.statusText = Translation.tr("Added to the reply in progress");
        });
    }

    function interrupt(): void {
        if (root.sessionId.length === 0)
            return;
        root.call("session.interrupt", { session_id: root.sessionId }, null);
        root.statusText = Translation.tr("Interrupting…");
    }

    function _failStream(message: string): void {
        transcript.fail(message);
        root.busy = false;
        root.statusText = "";
    }

    // ── Slash commands ───────────────────────────────────────────────────

    function refreshSlashCommands(): void {
        root.call("complete.slash", { text: "/" }, (result, error) => {
            if (error)
                return;
            root.slashCommands = (result.items ?? []).map(item => ({
                name: item.text,
                displayName: item.display ?? `/${item.text}`,
                description: item.meta ?? "",
                kind: item.kind ?? "command"
            }));
        });
    }

    /** Live completions for what is typed so far, ranked by the agent itself. */
    function completeSlash(text: string, callback: var): void {
        root.call("complete.slash", { text: text }, (result, error) => {
            if (error) {
                callback([]);
                return;
            }
            callback((result.items ?? []).map(item => ({
                name: item.text,
                displayName: item.display ?? `/${item.text}`,
                description: item.meta ?? "",
                kind: item.kind ?? "command"
            })));
        });
    }

    // Handled by the shell rather than the agent: these mean something different
    // in a sidebar than they do in a terminal.
    readonly property var localCommands: ["new", "reset", "clear"]

    function runSlashCommand(commandLine: string): void {
        const line = commandLine.trim();
        const base = line.replace(/^\//, "").split(/\s+/)[0].toLowerCase();
        const arg = line.replace(/^\/\S+\s*/, "");

        if (root.localCommands.includes(base)) {
            root.newSession();
            return;
        }

        // `/undo` goes through the same rewind the message buttons drive, so the
        // transcript and the agent's history drop the same turns.
        if (base === "undo" && root.can("undo")) {
            root.undoTurns(parseInt(arg, 10) || 1);
            return;
        }

        root.call("slash.exec", {
            command: line,
            session_id: root.sessionId
        }, (result, error) => {
            if (error) {
                root.addMessage(error.message ?? Translation.tr("Command failed"), root.interfaceRole);
                return;
            }
            // Most commands are the agent's own (its skills, its custom commands)
            // and run as an ordinary turn; the bridge says which.
            if (result?.send === true) {
                root._submitPrompt(line, line);
                return;
            }
            root._reportCommandOutput(result.output);
        });
    }

    /** Send `text` to the agent while the transcript shows `display`. */
    function _submitPrompt(text: string, display: string): void {
        root._newUserMessage(display.length > 0 ? display : text);
        root._submit(text);
    }

    function _reportCommandOutput(output: var): void {
        const text = (output ?? "").toString();
        if (text.trim().length > 0)
            root.addMessage(text.replace(/\s+$/, ""), root.interfaceRole);
        root.refreshSessionInfo();
    }

    function refreshSessionInfo(): void {
        if (root.sessionId.length === 0)
            return;
        root.call("session.status", { session_id: root.sessionId }, (result, error) => {
            if (error)
                return;
            root._applyInfo(result.info ?? result);
        });
    }

    // ── Models and providers ─────────────────────────────────────────────

    function refreshProviders(): void {
        if (root.providersLoading)
            return;
        root.providersLoading = true;
        root.call("model.options", { session_id: root.sessionId }, (result, error) => {
            root.providersLoading = false;
            if (error) {
                root.lastError = error.message ?? "";
                return;
            }
            root.providers = result.providers ?? [];
            if (result.model)
                root.currentModel = result.model;
            if (result.provider)
                root.currentProvider = result.provider;
        });
    }

    /**
     * Switch the reasoning effort. Like the model, the bridge applies it to the
     * running chat, remembers it per agent, and echoes it back as session.info.
     */
    function setEffort(effort: string): void {
        if ((effort ?? "").length === 0 || effort === root.currentEffort)
            return;
        root.call("effort.set", { session_id: root.sessionId, effort: effort }, (result, error) => {
            if (error)
                root.addMessage(error.message ?? Translation.tr("Could not change the effort"), root.interfaceRole);
        });
    }

    /**
     * Switch the model. The bridge remembers the pick per agent and starts the
     * next chat on it too, so nothing about it lives here.
     */
    function setModel(model: string, providerSlug: string): void {
        if ((model ?? "").length === 0)
            return;
        root.call("model.set", { session_id: root.sessionId, model: model }, (result, error) => {
            if (error)
                root.addMessage(error.message ?? Translation.tr("Could not switch model"), root.interfaceRole);
        });
    }

    // ── Voice ──────────────────────────────────────────────────────

    /*
     * Dictation runs on the shell's own recorder (pw-record) and transcribes with
     * whisper.cpp; nothing is sent anywhere unless the user chose online
     * dictation (Groq). A recorder subprocess this service
     * owns is also what makes stop genuinely close the device -- a held mic drags a
     * Bluetooth headset from A2DP down to HSP.
     */
    function startDictation(): void {
        root.speech.startRecording();
    }

    /** Stop the capture and transcribe what was said. */
    function stopDictation(): void {
        root.speech.stopRecording();
    }

    /** Drop what is being recorded without transcribing it. */
    function cancelDictation(): void {
        root.speech.cancelRecording();
    }

    function toggleDictation(): void {
        // Mid-transcription there is nothing useful to toggle; let it land.
        if (root.voiceState === "transcribing")
            return;
        if (root.voiceState === "listening")
            root.stopDictation();
        else
            root.startDictation();
    }

    // ── Approvals ────────────────────────────────────────────────────────

    function respondToApproval(choice: string, all = false): void {
        const request = root.pendingApproval;
        root.pendingApproval = null;
        if (!request)
            return;
        root._reply(request.srq, {
            choice: choice,
            all: all
        });
    }

    // Answer a server->client request: a response frame carrying its id.
    function _reply(id: string, result: var): void {
        bridgeProc.write(JSON.stringify({
            jsonrpc: "2.0",
            id: id,
            result: result
        }) + "\n");
    }

    /**
     * Answer the agent's question. A batch asks one call per `questionId`; the turn
     * unblocks once every question has been answered.
     */
    function respondToClarify(answer: string, questionId: string): void {
        const request = root.pendingClarify;
        if (!request)
            return;
        // A single question is answered by the response frame itself.
        if ((questionId ?? "").length === 0) {
            root.pendingClarify = null;
            root._reply(request.srq, {
                answer: answer
            });
            return;
        }
        // A batch locks one answer per call; the last lock resolves the request.
        root.call("clarify.lock", {
            request_id: request.srq,
            question_id: questionId,
            answer: answer
        }, (result, error) => {
            if (error) {
                root.addMessage(error.message ?? Translation.tr("Could not send that answer"), root.interfaceRole);
                return;
            }
            if ((result?.remaining ?? []).length === 0 && root.pendingClarify === request)
                root.pendingClarify = null;
        });
    }

    // ── Event handling ───────────────────────────────────────────────────

    function _handleFrame(frame: var): void {
        // The bridge asking the user something (approval, clarify): it has an id
        // like a reply, and a method like a call.
        if (frame.method && frame.method !== "event" && frame.id !== undefined && frame.id !== null) {
            root._handleServerRequest(frame);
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
            root._handleEvent(frame.params ?? {});
    }

    function _handleServerRequest(frame: var): void {
        // `srq` is the id the answer must carry; `request_id` is approval's own.
        const request = Object.assign({}, frame.params ?? {}, {
            srq: frame.id
        });
        switch (frame.method) {
        case "approval":
            root.pendingApproval = request;
            root.statusText = Translation.tr("Waiting for your approval");
            root.notifyWaiting(request, true);
            break;
        case "clarify":
            root.pendingClarify = request;
            root.statusText = Translation.tr("Waiting for your answer");
            root.notifyWaiting(request, false);
            break;
        default:
            // Anything else has no card here. Saying so ends the agent's wait now
            // instead of at its timeout.
            bridgeProc.write(JSON.stringify({
                jsonrpc: "2.0",
                id: frame.id,
                error: {
                    code: -32601,
                    message: `${frame.method} is not supported by the sidebar`
                }
            }) + "\n");
        }
    }

    function _handleEvent(params: var): void {
        const type = params.type ?? "";
        const payload = params.payload ?? {};

        switch (type) {
        case "ready":
            root.capabilities = payload.capabilities ?? ({});
            root.ready = true;
            root.starting = false;
            root.consecutiveFailures = 0;
            root._drainQueue();
            if (root._resumeAfterStart.length > 0) {
                // Restarted on new settings: the same chat, not a fresh one.
                const stored = root._resumeAfterStart;
                root._resumeAfterStart = "";
                root.resumeSession(stored);
            } else if (root.sessionId.length === 0) {
                root.createSession();
            }
            break;

        case "message.start":
            root.speakingMessageId = "";
            root.busy = true;
            root.statusText = "";
            transcript.startTurn();
            break;

        case "message.delta":
            transcript.appendDelta(payload);
            break;

        case "thinking.delta":
            // Not model reasoning — the agent's own activity line, which the TUI
            // shows as a spinner caption. Anything real arrives as message.delta.
            if ((payload.text ?? "").trim().length > 0)
                root.statusText = payload.text.trim();
            break;

        case "message.complete": {
            const finished = transcript.completeTurn(payload);
            root.busy = false;
            root.statusText = "";
            // A turn that called tools is mid-run, and the agent is about to speak
            // again -- notifying on it would fire once per step of one answer.
            if (!transcript.turnUsedTools)
                root.notifyFinished(finished);
            break;
        }

        case "tool.generating":
            root.statusText = Translation.tr("Preparing %1…").arg(payload.name ?? "tool");
            break;

        case "tool.start":
            transcript.addToolCall(payload);
            root.statusText = payload.context ?? payload.name ?? "";
            break;

        case "tool.complete":
            transcript.completeToolCall(payload);
            root.statusText = "";
            break;

        case "request.cancel":
            // A question timed out or the turn was interrupted: take its card down.
            if (root.pendingApproval?.srq === payload.id)
                root.pendingApproval = null;
            if (root.pendingClarify?.srq === payload.id)
                root.pendingClarify = null;
            break;

        case "session.info":
            root._applyInfo(payload);
            break;


        case "session.title":
            root.sessionTitle = payload.title ?? root.sessionTitle;
            break;

        case "status.update":
            root.statusText = (payload.text ?? "").trim();
            break;

        case "status.setup":
            root.setupText = (payload.text ?? "").trim();
            break;

        case "usage.limits":
            root.usageLimits = payload;
            break;

        case "notice":
            if ((payload.message ?? "").length > 0)
                root.addMessage(payload.message, root.interfaceRole);
            break;

        case "error":
            root._failStream(payload.message ?? Translation.tr("%1 reported an error").arg(root.agentName));
            break;

        case "sessions.changed":
            root.refreshRecentSessions();
            break;
        }
    }

    // ── Dictation ──────────────────────────────────────────────────
    //
    // The mic button and Super+Shift+B record with pw-record and transcribe with
    // whisper.cpp, or online with Groq; the settings below choose which, and the
    // local model.

    readonly property var sttPresets: ({
        "fast":     { "file": "ggml-tiny.en.bin" },              //  78MB, ~2s per 11s of audio
        "balanced": { "file": "ggml-base.en.bin" },              // 148MB, ~4s
        "accurate": { "file": "ggml-small.en-q5_1.bin" },        // 190MB, ~12s
        "best":     { "file": "ggml-large-v3-turbo-q5_0.bin" }   // 574MB, slow without a GPU backend
    })
    readonly property string sttQuality: {
        const stored = Config.options.agent.sttQuality;
        return root.sttPresets[stored] ? stored : "balanced";
    }
    readonly property string sttModelDir: FileUtils.trimFileProtocol(`${Directories.home}/.local/share/vynx-conduit/models`)

    // An explicit path always wins, so a hand-picked model is never overridden.
    readonly property string sttModel: {
        const stored = Config.options.agent.sttModel;
        if (stored.length > 0) return stored.replace(/^~/, FileUtils.trimFileProtocol(Directories.home));
        return `${root.sttModelDir}/${root.sttPresets[root.sttQuality].file}`;
    }
    readonly property string sttModelUrl: {
        const stored = Config.options.agent.sttModel;
        if (stored.length > 0) return ""; // Manual path: the user owns fetching it.
        return `https://huggingface.co/ggerganov/whisper.cpp/resolve/main/${root.sttPresets[root.sttQuality].file}`;
    }

    /**
     * Shell commands the user runs themselves -- `!` in the composer, Run on a
     * code block. Separate from the agent's own tools: this is the user's hand on
     * the keyboard, not the model's.
     */
    property CommandRunner runner: CommandRunner {
        // Same directory the agent is working in, so a `!git status` answers about
        // the project being discussed rather than about wherever the shell started.
        workingDirectory: root.cwd
    }

    /**
     * Hand a finished command's output to the agent.
     *
     * `prompt.submit` is the only route into the model's history and it answers,
     * so there is no way to quietly add context to a turn that has not happened
     * yet. The output goes to the composer instead: it rides along with whatever
     * is asked next, and a `!ls` run for the user's own eyes costs no context
     * until they decide it should.
     */
    function shareCommandOutput(command: string, output: string, exitCode: int): void {
        const body = (output ?? "").trim();
        const status = exitCode === 0 ? "" : `\n(exit ${exitCode})`;
        root.composerAppend("```console\n$ " + command + "\n" + (body.length > 0 ? body : "(no output)") + status + "\n```");
    }

    property SpeechToText speech: SpeechToText {
        engine: Config.options.agent.sttEngine
        modelPath: root.sttModel
        modelUrl: root.sttModelUrl
        language: Config.options.agent.sttLanguage
        prompt: Config.options.agent.sttPrompt
        source: Config.options.agent.sttSource

        onModelDownloaded: console.log("[Agent] dictation voice model ready:", root.sttQuality)

        onTranscribed: text => {
            // Handed to the composer to review rather than sent: STT mishears and a
            // send cannot be undone.
            root.dictationTranscript(text);
        }
        onFailed: reason => {
            root.addMessage(reason, root.interfaceRole);
        }
    }

    // ── Read-aloud (services/agent/ReadAloud.qml) ────────────────────

    ReadAloud {
        id: reading
        modelDir: root.sttModelDir
        onNotice: text => root.addMessage(text, root.interfaceRole)
    }

    property alias speakingMessageId: reading.speakingMessageId
    readonly property alias selectionSpeechId: reading.selectionSpeechId
    readonly property alias ttsScript: reading.ttsScript
    readonly property alias ttsDir: reading.ttsDir
    property alias ttsAvailable: reading.ttsAvailable
    property alias ttsReady: reading.ttsReady
    readonly property alias readingDuration: reading.readingDuration
    readonly property alias readingPlaying: reading.readingPlaying
    property alias readingScrub: reading.readingScrub
    property alias speakingPaused: reading.speakingPaused
    readonly property alias speakingPassage: reading.speakingPassage
    readonly property alias speakingOffset: reading.speakingOffset

    function speakText(text: string): void { reading.speakText(text); }
    function prewarmTts(): void { reading.prewarmTts(); }
    function speak(text: string): void { reading.speak(text); }
    function readingPositionNow(): real { return reading.readingPositionNow(); }
    function beginScrub(ms: real): void { reading.beginScrub(ms); }
    function scrubTo(ms: real): void { reading.scrubTo(ms); }
    function endScrub(ms: real): void { reading.endScrub(ms); }
    function seekReading(ms: real): void { reading.seekReading(ms); }
    function pauseSpeaking(): void { reading.pauseSpeaking(); }
    function resumeSpeaking(): void { reading.resumeSpeaking(); }
    function stopSpeaking(): void { reading.stopSpeaking(); }

    // ── Notifications (services/agent/AgentNotices.qml) ─────────────
    //
    // Only worth sending when the answer is somewhere the user cannot see: the
    // panel shut, or on a different tab.

    readonly property bool viewingAgent: GlobalStates.policiesPanelOpen
        && root.agentTabIndex >= 0
        && Persistent.states.sidebar.policies.tab === root.agentTabIndex

    AgentNotices {
        id: notices
        agentName: root.agentName
        currentModel: root.currentModel
        viewingAgent: root.viewingAgent
        pendingApproval: root.pendingApproval
        pendingClarify: root.pendingClarify
        onOpenRequested: {
            GlobalStates.policiesPanelOpen = true;
            root.focusAgentTab();
        }
    }

    readonly property alias notifyIconPath: notices.notifyIconPath
    property alias notifier: notices.notifier
    property alias waitingNotice: notices.waitingNotice

    function notifyFinished(message: var): void { notices.notifyFinished(message); }
    function notifyWaiting(request: var, approval: bool): void { notices.notifyWaiting(request, approval); }

    // ── Shell entry points ─────────────────────────────────────────

    /**
     * The agent is the panel's first page when enabled, so there is nothing to
     * count. -1 when it is switched off and has no tab at all.
     */
    readonly property int agentTabIndex: root.enabled && (Config.options?.policies?.agent ?? 1) !== 0 ? 0 : -1

    function focusAgentTab(): void {
        if (root.agentTabIndex < 0)
            return;
        Persistent.states.sidebar.policies.tab = root.agentTabIndex;
    }

    /** Open the panel on the agent and start dictating; press again to transcribe. */
    function dictateToggle(): void {
        if (root.voiceState === "transcribing")
            return; // Mid-transcription; let it finish.
        if (root.voiceState === "listening") {
            root.stopDictation();
            return;
        }
        GlobalStates.policiesPanelOpen = true;
        root.focusAgentTab();
        root.startDictation();
    }

    property GlobalShortcut dictateShortcut: GlobalShortcut {
        name: "agentDictate"
        description: "Agent: open and dictate, press again to send"
        onPressed: root.dictateToggle()
    }

    property GlobalShortcut stopShortcut: GlobalShortcut {
        name: "agentStop"
        description: "Agent: stop the current response"
        onPressed: root.interrupt()
    }

    property IpcHandler ipc: IpcHandler {
        target: "agent"

        function dictate(): void {
            root.dictateToggle();
        }
        function stop(): void {
            root.interrupt();
        }
        function open(): void {
            GlobalStates.policiesPanelOpen = true;
            root.focusAgentTab();
        }
        function newSession(): void {
            root.newSession();
        }
        /** claude | codex | antigravity -- only one that is installed. */
        function backend(id: string): void {
            root.setBackend(id);
        }
        /** Settings changed `id`'s sign-in or install: look again, and restart on it if it answers. */
        function refresh(id: string): void {
            root.refreshFromSettings(id);
        }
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
            root.setupText = "";
            // Its pending callbacks are dropped below, so nothing else would clear it.
            root.limitsLoading = false;
            root.sessionId = "";
            root.streamingId = "";
            transcript.releaseRun();
            root.busy = false;
            root.statusText = "";
            root.pendingApproval = null;
            root.pendingClarify = null;
            root.speakingMessageId = "";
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

    // The prompt typed before the session existed goes out as soon as it does.
    onSessionIdChanged: {
        if (root.sessionId.length === 0 || root._deferredPrompt.length === 0)
            return;
        const prompt = root._deferredPrompt;
        root._deferredPrompt = "";
        root._submit(prompt);
    }

    onEnabledChanged: {
        if (!root.enabled && bridgeProc.running) {
            bridgeProc.running = false;
        }
    }
}

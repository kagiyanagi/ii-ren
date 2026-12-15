pragma Singleton
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.services.agent
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

/**
 * The left sidebar's agent: Claude Code, Codex or Antigravity, whichever the user has
 * signed in to, run as the vendor's own program under the user's own login -- the
 * only way their plan's limits apply. For Antigravity that is Google's ACP server:
 * Google forbids wrapping the `agy` CLI. A facade over services/agent/, which the UI
 * binds to through here. What an agent can do arrives with its `ready` event as
 * `capabilities`, and the page offers only that (`can()`).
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

    // ── Connection (services/agent/AgentConnection.qml) ──────────────────

    AgentConnection {
        id: agentConnection
        busy: root.busy
        pendingApproval: root.pendingApproval
        pendingClarify: root.pendingClarify
        storedSessionId: root.storedSessionId
        onEventReceived: params => root._handleEvent(params)
        onRequestReceived: frame => root._handleServerRequest(frame)
        onAgentChanging: {
            if (root.busy)
                root.interrupt();
            root._forgetAgent();
        }
        onStopped: {
            root.setupText = "";
            // Its pending callbacks are dropped next, so nothing else would clear it.
            root.limitsLoading = false;
            root.sessionId = "";
            root.streamingId = "";
            transcript.releaseRun();
            root.busy = false;
            root.statusText = "";
            root.pendingApproval = null;
            root.pendingClarify = null;
            root.speakingMessageId = "";
        }
    }

    readonly property alias bridgeScript: agentConnection.bridgeScript
    readonly property alias enabled: agentConnection.enabled
    property alias starting: agentConnection.starting
    property alias ready: agentConnection.ready
    property alias lastError: agentConnection.lastError
    property alias missing: agentConnection.missing
    property alias consecutiveFailures: agentConnection.consecutiveFailures
    readonly property alias maxRestarts: agentConnection.maxRestarts

    function ensureStarted(): void { agentConnection.ensureStarted(); }
    function call(method: string, params: var, callback: var): void { agentConnection.call(method, params, callback); }

    // ── Agent ────────────────────────────────────────────────────────────

    readonly property alias knownBackends: agentConnection.knownBackends
    property alias backends: agentConnection.backends
    property alias backendsProbed: agentConnection.backendsProbed
    readonly property alias backend: agentConnection.backend
    readonly property alias agentName: agentConnection.agentName
    readonly property alias allDisabled: agentConnection.allDisabled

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

    function setBackend(id: string): void { agentConnection.setBackend(id); }
    function refreshFromSettings(id: string): void { agentConnection.refreshFromSettings(id); }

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
        const settings = { model: Config.options.agent[agentConnection.launchedId]?.model ?? "", instructions: Config.options.agent.instructions };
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
        agentConnection.send({
            jsonrpc: "2.0",
            id: id,
            result: result
        });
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
            agentConnection.send({
                jsonrpc: "2.0",
                id: frame.id,
                error: {
                    code: -32601,
                    message: `${frame.method} is not supported by the sidebar`
                }
            });
        }
    }

    function _handleEvent(params: var): void {
        const type = params.type ?? "";
        const payload = params.payload ?? {};

        switch (type) {
        case "ready":
            root.capabilities = payload.capabilities ?? ({});
            agentConnection.markReady();
            if (agentConnection.resumeAfterStart.length > 0) {
                // Restarted on new settings: the same chat, not a fresh one.
                const stored = agentConnection.resumeAfterStart;
                agentConnection.resumeAfterStart = "";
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

    // The prompt typed before the session existed goes out as soon as it does.
    onSessionIdChanged: {
        if (root.sessionId.length === 0 || root._deferredPrompt.length === 0)
            return;
        const prompt = root._deferredPrompt;
        root._deferredPrompt = "";
        root._submit(prompt);
    }
}

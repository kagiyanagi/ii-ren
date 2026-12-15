import qs.services
import QtQuick
import "toolCalls.js" as ToolCalls

/**
 * The chat as message objects (AgentMessageData), and the run each reply is in.
 * A run is everything the agent does to answer one request, shown as one card.
 * The bridge's message.start/complete bracket one *model* turn, and an agentic
 * answer is several (text, tools, text): a card for each stacked one answer into
 * cards with their own copy and retry buttons. So later turns continue the run's
 * card, released when the user speaks again -- the protocol has no run event.
 */
QtObject {
    id: root

    /** The model new messages are stamped with. */
    property string model: ""
    readonly property string interfaceRole: "interface"

    property var messageIDs: []
    property var messageByID: ({})
    property string streamingId: ""
    property var streamingMessage: root.messageByID[root.streamingId] ?? null
    property Component messageComponent: AgentMessageData {}

    property string _runMessageId: ""
    // Where the current model turn's text starts inside the run's card, so a
    // message.complete carrying the turn's full text replaces only its own segment.
    property int _runSegmentStart: 0
    /** Whether the model turn in progress called tools, so the run goes on after it. */
    property bool turnUsedTools: false

    function newMessage(role: string, content: string): string {
        const message = root.messageComponent.createObject(root, {
            role: role,
            content: content ?? "",
            model: root.model,
            done: role !== "assistant",
            createdAt: Date.now()
        });
        const id = `agent-${root.messageIDs.length}-${Date.now()}`;
        root.messageByID[id] = message;
        root.messageIDs = [...root.messageIDs, id];
        return id;
    }

    function addMessage(content: string, role: string): void {
        root.newMessage(role ?? root.interfaceRole, content);
    }

    function clear(): void {
        root.messageIDs.forEach(id => root.messageByID[id]?.destroy());
        root.messageByID = ({});
        root.messageIDs = [];
        root.streamingId = "";
        root.releaseRun();
    }

    function releaseRun(): void {
        root._runMessageId = "";
        root._runSegmentStart = 0;
        root.turnUsedTools = false;
    }

    /** Drop the message at `index` and every one after it. */
    function removeFrom(index: int): void {
        if (index < 0 || index >= root.messageIDs.length)
            return;
        const dropped = root.messageIDs.slice(index);
        const kept = root.messageIDs.slice(0, index);
        const byID = Object.assign({}, root.messageByID);
        dropped.forEach(id => {
            byID[id]?.destroy();
            delete byID[id];
        });
        root.messageByID = byID;
        root.messageIDs = kept;
        if (dropped.includes(root.streamingId))
            root.streamingId = "";
        if (dropped.includes(root._runMessageId))
            root.releaseRun();
    }

    /** A turn failed: its card says so, or a line does when there is no card. */
    function fail(message: string): void {
        const streaming = root.streamingMessage;
        if (streaming) {
            streaming.error = message;
            streaming.done = true;
        } else {
            root.addMessage(message, root.interfaceRole);
        }
        root.streamingId = "";
        root.releaseRun();
    }

    /** message.start: a later turn of the same answer reopens the run's card. */
    function startTurn(): void {
        root.turnUsedTools = false;
        const continuing = root.messageByID[root._runMessageId] ?? null;
        if (continuing) {
            // A blank line keeps the resumed prose off the end of the sentence
            // that preceded the tools.
            if (continuing.content.length > 0)
                continuing.content += "\n\n";
            continuing.done = false;
            root._runSegmentStart = continuing.content.length;
            root.streamingId = root._runMessageId;
        } else {
            root.streamingId = root.newMessage("assistant", "");
            root._runMessageId = root.streamingId;
            root._runSegmentStart = 0;
        }
    }

    function appendDelta(payload: var): void {
        if (root.streamingId.length === 0)
            root.streamingId = root.newMessage("assistant", "");
        if (root.streamingMessage)
            root.streamingMessage.content += (payload.text ?? "");
    }

    /** message.complete; returns the message that finished, if any. */
    function completeTurn(payload: var): var {
        let finished = root.streamingMessage;
        if (finished) {
            // Only this turn's slice: the payload is the turn's full text, and
            // assigning it whole would erase what earlier turns of the run said.
            if ((payload.text ?? "").length > 0)
                finished.content = finished.content.slice(0, root._runSegmentStart) + payload.text;
            if (payload.status === "error")
                finished.error = payload.text ?? "";
            finished.usage = payload.usage ?? null;
            finished.done = true;
        } else if ((payload.text ?? "").length > 0) {
            const id = root.newMessage("assistant", payload.text);
            root.messageByID[id].done = true;
            finished = root.messageByID[id];
            root._runMessageId = id;
        }
        root.streamingId = "";
        return finished;
    }

    function addToolCall(payload: var): void {
        root.turnUsedTools = true;
        // A tool can fire before any assistant text, so the turn may not exist yet.
        // It still belongs to the run in progress, if there is one.
        if (root.streamingId.length === 0)
            root.streamingId = root.messageByID[root._runMessageId] ? root._runMessageId : root.newMessage("assistant", "");
        if (root._runMessageId.length === 0)
            root._runMessageId = root.streamingId;
        const message = root.streamingMessage;
        if (!message)
            return;
        // Shaped as ToolActivityRow reads it. `contentMark` is where in the reply it
        // fired: the transcript interleaves tool rows with the prose by it, so a
        // sentence stays above the command it was talking about.
        const args = payload.args ?? {};
        message.toolCalls = [...message.toolCalls, {
            contentMark: (message.content ?? "").length,
            toolId: payload.tool_id ?? "",
            toolName: payload.name ?? "tool",
            toolInput: payload.context ?? payload.preview ?? "",
            toolFullInput: ToolCalls.formatArgs(args),
            toolArgs: args,
            toolResult: "",
            toolExitCode: null,
            duration: 0,
            toolRunning: true,
            toolFailed: false
        }];
    }

    function completeToolCall(payload: var): void {
        const message = root.streamingMessage;
        if (!message)
            return;
        const result = payload.result ?? {};
        const structured = result !== null && typeof result === "object";
        const failed = structured && ((result.error ?? null) !== null || (result.exit_code ?? 0) !== 0);
        message.toolCalls = message.toolCalls.map(call => {
            if (call.toolId !== (payload.tool_id ?? ""))
                return call;
            return Object.assign({}, call, {
                toolRunning: false,
                toolFailed: failed,
                toolResult: ToolCalls.resultText(result),
                // null when the tool has no notion of one, so the row can tell
                // "exited 0" apart from "never reported a code".
                toolExitCode: structured && (result.exit_code ?? null) !== null ? result.exit_code : null,
                duration: payload.duration_s ?? 0
            });
        });
    }

    /**
     * Rebuild the transcript from a resumed session. Stored rows are not shaped
     * like the live stream: the body is `text`, and a tool call is a row of its own
     * (role "tool"), so they are folded back into run cards here. `parseTurn` turns
     * a user row's text back into { text, attachments }.
     */
    function restore(result: var, parseTurn: var): void {
        let lastAssistantId = "";

        const restored = (role, body) => {
            const id = root.newMessage(role, body);
            const message = root.messageByID[id];
            message.createdAt = 0;
            message.completedAt = 0;
            return id;
        };

        (result.messages ?? []).forEach(entry => {
            const role = entry.role ?? "";

            if (role === "tool") {
                // Attach to the turn that called it, so it renders in the same
                // ToolActivityRow the live stream produces.
                if (lastAssistantId.length === 0)
                    lastAssistantId = restored("assistant", "");
                const message = root.messageByID[lastAssistantId];
                if (!message)
                    return;
                message.toolCalls = [...message.toolCalls, {
                    // Rows arrive in order, so the end of the turn's text is where it ran.
                    contentMark: (message.content ?? "").length,
                    toolId: "",
                    toolName: entry.name ?? "tool",
                    toolInput: entry.context ?? "",
                    toolFullInput: ToolCalls.formatArgs(entry.args ?? ({})),
                    toolArgs: entry.args ?? null,
                    // A stored row is {role, name, context, args}: a resumed chat shows
                    // the call, not what it returned.
                    toolResult: "",
                    toolExitCode: null,
                    duration: 0,
                    toolRunning: false,
                    toolFailed: false
                }];
                message.done = true;
                return;
            }

            const body = (entry.text ?? entry.content ?? "").toString();
            if (body.trim().length === 0)
                return; // No empty bubbles for rows that carry no prose.

            if (role === "user") {
                const turn = parseTurn(body);
                const userId = restored("user", turn.text);
                root.messageByID[userId].attachments = turn.attachments;
                root.messageByID[userId].done = true;
                lastAssistantId = ""; // A request starts a new run.
                return;
            }

            // Consecutive assistant rows are the turns of one run, so they rebuild
            // into the single card the live stream would have produced.
            const open = root.messageByID[lastAssistantId] ?? null;
            if (open) {
                open.content += open.content.length > 0 ? `\n\n${body}` : body;
                open.done = true;
                return;
            }
            const id = restored("assistant", body);
            root.messageByID[id].done = true;
            lastAssistantId = id;
        });

        // Say so rather than silently showing a conversation that starts mid-thought.
        const omitted = result.messages_omitted ?? 0;
        if (omitted > 0)
            root.addMessage(Translation.tr("%1 earlier messages are in the agent's context but not shown here.").arg(omitted), root.interfaceRole);
    }
}

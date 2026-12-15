import qs.modules.common
import qs.modules.common.functions
import qs.services
import Quickshell
import Quickshell.Io
import QtQuick

/**
 * The agent's desktop notifications, sent only when the panel cannot show what
 * they say. A finished reply replaces the last one's popup. A turn parked on an
 * approval or a question goes nowhere until it is answered, so its notification
 * stays up until it is, or its card comes on screen; its Open action brings the
 * panel up on the agent. tools/check-agent-waiting-notice.py runs it under node.
 */
Scope {
    id: root

    property string agentName: ""
    property string currentModel: ""
    /** The agent's tab is on screen: a popup would only repeat it. */
    property bool viewingAgent: false
    property var pendingApproval: null
    property var pendingClarify: null

    /** The waiting notification's Open action was chosen. */
    signal openRequested()

    // The `image-path` hint rather than `-i`: the server reads an app icon as a
    // theme name, which a Material Symbol name never is, and draws `image-missing`.
    readonly property string notifyIconPath: FileUtils.trimFileProtocol(Qt.resolvedUrl("../../assets/icons/ii-vynx.svg").toString())

    property Process notifier: Process {}

    function notifyFinished(message: var): void {
        if (!(Config.options.agent?.notifyWhenAway ?? true))
            return;
        if (root.viewingAgent)
            return;

        const failed = (message?.error ?? "").length > 0;
        const body = failed ? message.error : (message?.content ?? "");
        const summary = body.replace(/\s+/g, " ").trim().slice(0, 140);

        notifier.command = ["notify-send",
            "-a", root.agentName,
            "-u", failed ? "critical" : "normal",
            "-h", `string:image-path:${root.notifyIconPath}`,
            // Replaces the previous reply's popup rather than stacking, on servers
            // that honour the hint.
            "-h", "string:x-canonical-private-synchronous:ii-agent",
            failed ? Translation.tr("%1 — turn failed").arg(root.agentName) : Translation.tr("%1 replied").arg(root.currentModel.length > 0 ? root.currentModel : root.agentName),
            summary.length > 0 ? summary : Translation.tr("Finished.")];
        notifier.running = true;
    }

    property var _waitingNotices: []

    property Component waitingNotice: Component {
        Process {
            id: notice
            required property var srq
            property int serverId: -1
            property bool closed: false

            // `--print-id` writes the id first; a chosen action is written as its key.
            stdout: SplitParser {
                onRead: line => {
                    if (notice.serverId < 0) {
                        const id = parseInt(line);
                        if (isNaN(id))
                            return;
                        notice.serverId = id;
                        root._closeAnsweredNotices(); // Answered before the id came back
                    } else if (line.trim() === "open") {
                        root.openRequested();
                    }
                }
            }
            onExited: notice.release()
            // With no notify-send it never starts, and Quickshell reports no `exited`
            // then: the notice would stay, listed and alive, for the session.
            property bool started: false
            onStarted: notice.started = true
            onRunningChanged: if (!notice.running && !notice.started) notice.release()

            function release(): void {
                root._waitingNotices = root._waitingNotices.filter(other => other !== notice);
                notice.destroy();
            }
        }
    }

    function notifyWaiting(request: var, approval: bool): void {
        if (!(Config.options.agent?.notifyWhenAway ?? true))
            return;
        if (root.viewingAgent)
            return;

        const question = request.questions?.[0]?.question ?? request.question ?? "";
        const body = (approval ? (request.command || request.description || "") : question).trim();
        const notice = root.waitingNotice.createObject(root, {
            srq: request.srq
        });
        notice.command = ["notify-send", "--print-id", "--wait",
            "-a", root.agentName,
            "-u", "critical",
            "-t", "0", // Up until answered, not until the popup timeout
            "-h", `string:image-path:${root.notifyIconPath}`,
            "-A", `open=${Translation.tr("Open")}`,
            "--", // A command can start with a dash
            approval ? Translation.tr("%1 needs your approval").arg(root.agentName) : Translation.tr("%1 has a question").arg(root.agentName),
            // The server renders markup, and a command is full of < > &
            body.length > 0 ? StringUtils.escapeHtml(body.slice(0, 300)) : (approval ? Translation.tr("Waiting for your approval") : Translation.tr("Waiting for your answer"))];
        root._waitingNotices = [...root._waitingNotices, notice];
        notice.running = true;
    }

    function _closeAnsweredNotices(): void {
        const waiting = [root.pendingApproval?.srq, root.pendingClarify?.srq];
        for (const notice of root._waitingNotices) {
            if (notice.closed || notice.serverId < 0)
                continue;
            if (root.viewingAgent || !waiting.includes(notice.srq)) {
                notice.closed = true;
                Notifications.discardNotification(notice.serverId + Notifications.idOffset);
            }
        }
    }

    onPendingApprovalChanged: root._closeAnsweredNotices()
    onPendingClarifyChanged: root._closeAnsweredNotices()
    onViewingAgentChanged: root._closeAnsweredNotices()
}

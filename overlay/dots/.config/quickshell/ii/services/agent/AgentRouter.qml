import qs.modules.common.functions
import Quickshell
import Quickshell.Io
import QtQuick

/**
 * The local fast path: a request the shell can answer by itself resolves here in
 * about 50ms, with no model call. The catalogue (scripts/agent/desktop.py) is
 * deliberately timid -- a question, two actions in one, or anything long falls
 * through to the agent untouched -- because a wrong instant answer is worse than a
 * slow right one. A routed action never enters the agent's history, so a later
 * "undo that" has nothing to undo: the catalogue is held to self-evident,
 * individually reversible toggles for that reason.
 */
Scope {
    id: root

    readonly property string desktopScript: FileUtils.trimFileProtocol(Quickshell.shellPath("scripts/agent/desktop.py"))
    property string _routingText: ""

    /** The helper matched the request and did what `action` says. */
    signal routed(string action)
    /** Not the fast path's: `text` goes to the agent unchanged. */
    signal fallThrough(string text)

    function route(text: string): void {
        // One at a time: a second message while the first is still routing goes
        // straight to the agent rather than queueing behind it.
        if (routeProc.running || root.desktopScript.length === 0) {
            root.fallThrough(text);
            return;
        }
        root._routingText = text;
        // `timeout` is the whole guard against a wedged helper: the process is
        // then certain to exit, and exit settles the message either way.
        routeProc.command = ["timeout", "5", root.desktopScript, "do", text];
        routeProc.running = true;
    }

    /**
     * Whichever of the two paths below arrives first decides; clearing
     * `_routingText` makes the other a no-op. Only a route the helper confirms it
     * both matched *and* ran replaces the agent's turn.
     */
    function _finishRoute(output: string): void {
        const text = root._routingText;
        if (text.length === 0)
            return;
        root._routingText = "";
        let reply = null;
        try {
            reply = JSON.parse(output);
        } catch (e) {
            reply = null;
        }
        if (reply?.routed === true && reply?.ok === true) {
            root.routed(reply.said ?? reply.action ?? "");
            return;
        }
        root.fallThrough(text);
    }

    Process {
        id: routeProc

        // The only point where the output is known to be complete.
        stdout: StdioCollector {
            onStreamFinished: root._finishRoute(this.text)
        }

        // Safety net: a helper that never starts produces no stream to finish, so
        // exit settles the message too. callLater lets a coming stream win the race.
        onExited: Qt.callLater(() => root._finishRoute(""))
    }
}

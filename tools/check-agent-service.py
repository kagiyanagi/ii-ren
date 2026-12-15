#!/usr/bin/env python3
"""AgentService builds, and still offers everything the shell uses of it, live.

It is a facade over services/agent/, and a member gone missing or an alias that
stopped notifying shows only as a dead control. So the real service is built in a
`qs -p` probe over stand-ins for the shell's singletons (qs.services needs Wayland),
checked against every `AgentService.<name>` and signal the shell uses, and driven:
a run around a tool call, a resumed chat, the bridge's frames, a stop, a switch of
agent. Nothing starts or sounds; HOME, the XDG dirs and the session bus are temporary.
"""
import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SHELL = REPO / "dots/.config/quickshell/ii"
OWN = {SHELL / "services/AgentService.qml"} | set((SHELL / "services/agent").glob("*"))

used, handled = set(), set()
for path in SHELL.rglob("*.qml"):
    if path in OWN:
        continue
    # Code, not comments: a comment naming a private helper is not a use of it.
    text = re.sub(r"/\*[\s\S]*?\*/|^\s*//.*$", "", path.read_text(errors="ignore"), flags=re.M)
    used.update(re.findall(r"\bAgentService\.(\w+)", text))
    # AssistContent holds the service as `service` and reads it through that.
    if re.search(r"property var service: AgentService\b", text):
        used.update(re.findall(r"\bservice\??\.(\w+)", text))
    for block in re.finditer(r"Connections\s*\{", text):
        depth, j = 0, block.end() - 1
        while True:
            depth += {"{": 1, "}": -1}.get(text[j], 0)
            if depth == 0:
                break
            j += 1
        body = text[block.end():j]
        if re.search(r"target:\s*AgentService\b", body):
            handled.update(m[0].lower() + m[1:] for m in re.findall(r"function on(\w+)\(", body))
used.discard("qml")  # a file name in a comment
assert len(used) > 50 and {"composerPrefill", "usageLimitsChanged"} <= handled, \
    f"the scan of the shell broke, not the service: {len(used)} used, handled {sorted(handled)}"
components = sorted(p.name for p in (SHELL / "services/agent").glob("*.qml"))

PROBE = """import QtQuick
import Quickshell
import "."

ShellRoot {
    id: shell
    property var failures: []
    property int tries: 0
    function fail(message) { shell.failures.push(message); }
    function count(signal) {
        const box = { n: 0, args: [] };
        signal.connect((...args) => { box.n++; box.args.push(args); });
        return box;
    }
    function run() {
        for (const name of COMPONENTS) {
            const component = Qt.createComponent(Quickshell.shellPath("agent/" + name), Component.PreferSynchronous);
            if (component.status !== Component.Ready)
                shell.fail(`${name} does not compile: ${component.errorString()}`);
        }
        const svc = AgentService;
        svc.load();
        for (const name of USED) {
            if (svc[name] === undefined)
                shell.fail(`AgentService.${name} is gone`);
            else if (typeof svc[name] !== "function" && typeof svc[name + "Changed"] !== "function")
                shell.fail(`AgentService.${name} has no change signal: bindings to it never update`);
        }
        for (const name of HANDLED) {
            if (typeof svc[name]?.connect !== "function")
                shell.fail(`AgentService.${name} is not a signal any more`);
        }

        // The transcript, through the facade.
        const ids = shell.count(svc.messageIDsChanged);
        svc.addMessage("hello", svc.interfaceRole);
        const id = svc.messageIDs[0];
        if (ids.n !== 1 || svc.messageIDs.length !== 1 || svc.messageByID[id]?.content !== "hello")
            shell.fail(`addMessage did not reach messageIDs/messageByID live: ${ids.n} ${JSON.stringify(svc.messageIDs)}`);
        const cleared = shell.count(svc.transcriptCleared);
        svc.clearMessages();
        if (cleared.n !== 1 || svc.messageIDs.length !== 0 || svc.streamingMessage !== null)
            shell.fail("clearMessages did not empty the transcript and say so");

        // The composer's chips: written through the facade, taken back out by it.
        const markers = shell.count(svc.composerMarkersChanged);
        const removed = shell.count(svc.composerRemove);
        svc.composerMarkers = { "\\u2063chip\\u2063": { kind: "file", name: "a.txt", send: "@file:a.txt", paths: [] } };
        svc.detachAll();
        if (markers.n !== 2 || removed.n !== 1 || removed.args[0][0] !== "\\u2063chip\\u2063" || Object.keys(svc.composerMarkers).length !== 0)
            shell.fail(`composerMarkers is not live through the facade: ${markers.n} changes, removed ${JSON.stringify(removed.args)}`);

        // The reading: nothing is read, so it ends at once.
        const speaking = shell.count(svc.speakingMessageIdChanged);
        svc.speakingMessageId = "turn";
        svc.stopSpeaking();
        if (speaking.n !== 2 || svc.speakingMessageId !== "" || svc.readingDuration !== 0 || svc.speakingPassage !== "")
            shell.fail(`speakingMessageId is not live through the facade: ${speaking.n} changes`);

        // Dictation: the recorder's state, through two layers to the mic button.
        const voice = shell.count(svc.voiceStateChanged);
        svc.speech.recording = true;
        const listening = [svc.voiceState, svc.dictating];
        svc.speech.recording = false;
        if (voice.n !== 2 || listening[0] !== "listening" || !listening[1] || svc.dictating)
            shell.fail(`the recorder's state does not reach voiceState live: ${voice.n} changes, ${listening}`);

        // A run: two model turns around a tool call are one card, through the
        // service's own event handling.
        const event = (type, payload) => svc._handleEvent({ type, payload });
        event("message.start", {});
        event("message.delta", { text: "Checking." });
        event("tool.start", { tool_id: "t1", name: "shell", context: "ls", args: { command: "ls" } });
        event("tool.complete", { tool_id: "t1", result: { output: "a\\n", exit_code: 2 }, duration_s: 0.5 });
        event("message.complete", { text: "Checking." });
        const between = [svc.busy, svc.streamingId];
        event("message.start", {});
        event("message.delta", { text: "Do" });
        event("message.complete", { text: "Done.", usage: { output_tokens: 3 } });
        const card = svc.messageByID[svc.messageIDs[0]];
        const call = card?.toolCalls[0] ?? {};
        const run = { ids: svc.messageIDs.length, content: card?.content, calls: card?.toolCalls.length, done: card?.done,
            mark: call.contentMark, input: call.toolFullInput, result: call.toolResult, failed: call.toolFailed, exit: call.toolExitCode,
            usage: card?.usage?.output_tokens, busy: svc.busy, streaming: svc.streamingId, between };
        if (JSON.stringify(run) !== JSON.stringify({ ids: 1, content: "Checking.\\n\\nDone.", calls: 1, done: true, mark: 9, input: "ls",
                result: "a\\n", failed: true, exit: 2, usage: 3, busy: false, streaming: "", between: [false, ""] }))
            shell.fail(`a run of two turns around a tool is not one card: ${JSON.stringify(run)}`);
        event("message.start", {});
        event("error", { message: "boom" });
        const failedCard = svc.messageByID[svc.messageIDs[0]];
        if (svc.messageIDs.length !== 1 || failedCard.error !== "boom" || !failedCard.done || svc.busy)
            shell.fail("an error mid-turn does not end the card it happened in");
        svc.clearMessages();
        event("error", { message: "lost" });
        if (svc.messageIDs.length !== 1 || svc.messageByID[svc.messageIDs[0]].role !== svc.interfaceRole)
            shell.fail("an error with no turn in progress is not said at all");
        svc.clearMessages();

        // A resumed chat: stored rows, tool rows on their own, folded back into cards.
        const transcript = Qt.createComponent(Quickshell.shellPath("agent/AgentTranscript.qml"), Component.PreferSynchronous)
            .createObject(shell, { model: "m" });
        transcript.restore({ messages_omitted: 4, messages: [
            { role: "user", text: "look at @file:/x/a.txt " },
            { role: "assistant", text: "Reading." },
            { role: "tool", name: "read", context: "a.txt", args: { path: "/x/a.txt" } },
            { role: "assistant", content: "It says hi." },
            { role: "assistant", text: "  " },
            { role: "user", text: "thanks" }
        ] }, body => ({ text: body.trim(), attachments: [{ send: "@file:/x/a.txt" }] }));
        const rows = transcript.messageIDs.map(id => transcript.messageByID[id]);
        const rebuilt = rows.map(m => [m.role, m.content, m.toolCalls.length, m.attachments.length, m.done]);
        const tool = rows[1]?.toolCalls[0] ?? {};
        if (JSON.stringify(rebuilt) !== JSON.stringify([["user", "look at @file:/x/a.txt", 0, 1, true],
                ["assistant", "Reading.\\n\\nIt says hi.", 1, 0, true], ["user", "thanks", 0, 1, true],
                ["interface", "4 earlier messages are in the agent's context but not shown here.", 0, 0, true]])
                || tool.contentMark !== 8 || tool.toolFullInput !== JSON.stringify({ path: "/x/a.txt" }, null, 2) || tool.toolRunning)
            shell.fail(`a resumed chat is not rebuilt into its cards: ${JSON.stringify(rebuilt)} ${JSON.stringify(tool)}`);
        transcript.destroy();

        // The agent: nothing looked for until the first open.
        if (svc.backendsProbed || svc.backend !== null || svc.ready || svc.starting || svc.can("retry") || svc.knownBackends.length !== 3)
            shell.fail("the agent was looked for, or started, before anything asked");

        // The connection's frames, through the service's own wiring. Nothing is
        // running, so whatever it writes back goes nowhere.
        const conn = svc.probeConnection;
        const answered = [];
        conn._pendingCalls["ii-probe"] = (result, error) => answered.push([result, error]);
        const frame = f => conn._handleFrame(Object.assign({ jsonrpc: "2.0" }, f));
        frame({ id: "ii-probe", result: { ok: 1 } });
        frame({ id: "ii-probe", result: { ok: 2 } });
        frame({ method: "event", params: { type: "session.title", payload: { title: "Probe" } } });
        frame({ id: "srq-1", method: "approval", params: { command: "ls" } });
        const asked = [svc.pendingApproval?.srq, svc.pendingApproval?.command, svc.statusText];
        frame({ method: "event", params: { type: "request.cancel", payload: { id: "srq-1" } } });
        frame({ id: "srq-2", method: "mystery", params: {} });
        if (JSON.stringify(answered) !== JSON.stringify([[{ ok: 1 }, null]]) || svc.sessionTitle !== "Probe"
                || JSON.stringify(asked) !== JSON.stringify(["srq-1", "ls", "Waiting for your approval"]) || svc.pendingApproval !== null)
            shell.fail(`the bridge's frames do not reach the service: ${JSON.stringify([answered, svc.sessionTitle, asked])}`);
        svc.sessionId = "open";
        frame({ method: "event", params: { type: "ready", payload: { capabilities: { retry: true } } } });
        if (!svc.ready || svc.starting || !svc.can("retry"))
            shell.fail("the agent's ready event does not make the service ready with its capabilities");
        svc.busy = true;
        conn.stopped();
        if (svc.sessionId !== "" || svc.busy)
            shell.fail("a bridge that stopped leaves its session behind");
        conn.ready = false;
        svc.addMessage("hello", svc.interfaceRole);
        svc.lastError = "gone";
        conn._forgetAgent();
        if (svc.messageIDs.length !== 0 || svc.can("retry") || svc.sessionTitle !== "" || svc.lastError !== "")
            shell.fail("a switch of agent keeps what belonged to the old one");
        console.log("PROBE " + JSON.stringify(shell.failures));
        Qt.quit();
    }
    // After the config has loaded: a quit before that is dropped.
    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            if (!Config.ready && ++shell.tries < 100)
                return;
            running = false;
            shell.run();
        }
    }
}
"""



def agent_defaults():
    """Config.qml's `agent` block as plain values: config.json keeps only what differs."""
    text = (SHELL / "modules/common/Config.qml").read_text()
    lines = text[text.index("property JsonObject agent: JsonObject {"):].splitlines()[1:]
    stack = [{}]
    for line in lines:
        line = re.sub(r"\s*//.*", "", line).strip()
        if line == "}":
            if len(stack) == 1:
                break
            stack.pop()
            continue
        m = re.match(r"property (?:\w+) (\w+): (.+)$", line)
        if not m:
            continue
        if m.group(2).startswith("JsonObject"):
            stack[-1][m.group(1)] = {}
            stack.append(stack[-1][m.group(1)])
        else:
            stack[-1][m.group(1)] = json.loads(m.group(2))
    return stack[0]


def merged(base, over):
    out = dict(base)
    for key, value in over.items():
        out[key] = merged(out[key], value) if isinstance(value, dict) and isinstance(out.get(key), dict) else value
    return out


def pointed(src, up):
    """`src` with its qs.* imports pointed at the stand-ins in `up`."""
    out, plain = [], False
    for line in src.splitlines():
        m = re.match(r"import qs(\.[\w.]+)?(?: as (\w+))?$", line)
        if not m:
            out.append(line)
        elif m.group(1) == ".services.agent":
            out.append('import "agent"')
        elif m.group(2):
            out.append(f'import "{up}" as {m.group(2)}')
        elif not plain:
            plain = True
            out.append(f'import "{up}"')
    return "\n".join(out) + "\n"


config = json.loads((REPO / "dots/.config/illogical-impulse/config.json").read_text())
config["agent"] = merged(agent_defaults(), config.get("agent", {}))
config["agent"]["ttsEngine"] = "kokoro"  # never the online voice, even by mistake
config["agent"]["notifyWhenAway"] = False  # and no notify-send
STUBS = {
    "Config": f"property bool ready: true; property var options: ({json.dumps(config)})",
    "Persistent": "property bool ready: true; property var states: ({agent: {backend: \"\"}, sidebar: {policies: {tab: 0}}})",
    "Directories": "property string home: 'file://HOME'; property string tempImages: 'file://HOME/images'",
    "Appearance": """property var animation: ({elementMoveFast: {duration: 200, bezierCurve: [0.3, 0, 0, 1, 1, 1]},
        elementMoveExit: {duration: 100, bezierCurve: [0.3, 0, 1, 1, 1, 1]}})
        property var animationCurves: ({expressiveEffects: [0.34, 0.8, 0.34, 1, 1, 1]})""",
    "Translation": "function tr(s) { return s; }",
    "GlobalStates": "property bool policiesPanelOpen: false",
    "LatexRenderer": "function forget() {}",
    "Notifications": "property int idOffset: 0; function discardNotification(id) {}",
    "Cliphist": "property string cliphistBinary: 'cliphist'",
}
REAL = {"FileUtils": "modules/common/functions/FileUtils.qml", "StringUtils": "modules/common/functions/StringUtils.qml",
        "RefreshProcess": "modules/common/utils/RefreshProcess.qml"}

with tempfile.TemporaryDirectory(prefix="ii-agent-service-") as tmp:
    tmp = Path(tmp)
    root = tmp / "shell"
    shutil.copytree(SHELL / "services/agent", root / "agent")
    for path in (root / "agent").glob("*.qml"):
        path.write_text(pointed(path.read_text(), ".."))
    # A handle on the connection for the probe, in this copy only.
    facade = pointed((SHELL / "services/AgentService.qml").read_text(), ".")
    (root / "AgentService.qml").write_text(facade.replace("    id: root\n", "    id: root\n    readonly property var probeConnection: agentConnection\n", 1))
    for name in ("speechMatch.js", "readingTimeline.js"):
        shutil.copy(SHELL / "services" / name, root / name)
    for name, body in STUBS.items():
        (root / f"{name}.qml").write_text(f"pragma Singleton\nimport QtQuick\nimport Quickshell\nSingleton {{\n{body.replace('HOME', str(tmp / 'home'))}\n}}\n")
    for name, path in REAL.items():
        (root / f"{name}.qml").write_text(pointed((SHELL / path).read_text(), "."))
    (root / "qmldir").write_text("".join(f"singleton {name} 1.0 {name}.qml\n" for name in ["AgentService", *STUBS, "FileUtils", "StringUtils"])
                                 + "RefreshProcess 1.0 RefreshProcess.qml\n")
    (root / "shell.qml").write_text(PROBE.replace("COMPONENTS", json.dumps(components))
                                    .replace("USED", json.dumps(sorted(used))).replace("HANDLED", json.dumps(sorted(handled))))
    for name in ("home/images", "config", "state", "cache", "data", "runtime"):
        (tmp / name).mkdir(parents=True, exist_ok=True)
    os.chmod(tmp / "runtime", 0o700)
    env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}
    env.update(QT_QPA_PLATFORM="offscreen", HOME=str(tmp / "home"), XDG_CONFIG_HOME=str(tmp / "config"),
               XDG_STATE_HOME=str(tmp / "state"), XDG_CACHE_HOME=str(tmp / "cache"), XDG_DATA_HOME=str(tmp / "data"),
               XDG_RUNTIME_DIR=str(tmp / "runtime"), DBUS_SESSION_BUS_ADDRESS="unix:path=/nonexistent")
    result = subprocess.run(["qs", "-p", str(root), "--no-color"], capture_output=True, text=True, env=env, timeout=60)

output = result.stdout + result.stderr
found = re.search(r"PROBE (\[.*\])", output)
assert found, f"the probe never reported:\n{output[-4000:]}"
failures = json.loads(found.group(1))
assert not failures, "\n".join(failures)
# Warnings from the service's own files: a binding that throws is a control that never updates.
own = [line for line in output.splitlines() if re.search(r"@?(AgentService\.qml|agent/\w+\.qml)", line)
       and re.search(r"Error|error|Unable to assign|undefined|not a function|Cannot", line)]
assert not own, "\n".join(own)
print(f"ok: AgentService builds over {len(components)} components and offers all {len(used)} members "
      f"and {len(handled)} signals the shell uses, live")

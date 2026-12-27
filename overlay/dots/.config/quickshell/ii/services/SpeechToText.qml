pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.services
import qs.modules.common
import qs.modules.common.functions

/**
 * Speech to text for the sidebar's Transcribe tab: idle → starting → recording →
 * transcribing → idle, or failed, where the recording is kept for another try.
 *
 * One helper (scripts/speechToText/session.py) runs per recording and holds the audio in its
 * memory; between recordings nothing runs. The models are models.py's.
 */
Singleton {
    id: root

    readonly property var options: Config.options.speechToText
    readonly property string mode: root.options.mode
    readonly property var current: root.modes.find(entry => entry.id === root.mode) ?? root.modes[0]
    readonly property string scripts: `${Directories.scriptPath}/speechToText`

    // ── Modes ─────────────────────────────────────────────────────────────
    readonly property var modes: [
        { id: "parakeet-v3", online: false, whisper: false, size: Translation.tr("%1 MB").arg(672), name: "Parakeet v3",
          summary: Translation.tr("Fast and accurate. English and 24 more European languages") },
        { id: "whisper-base", online: false, whisper: true, size: Translation.tr("%1 MB").arg(60), name: "Whisper Base",
          summary: Translation.tr("Small, 99 languages. Mishears more") },
        { id: "whisper-small", online: false, whisper: true, size: Translation.tr("%1 MB").arg(190), name: "Whisper Small",
          summary: Translation.tr("99 languages, more careful. About as slow as you speak") },
        { id: "whisper-large", online: false, whisper: true, size: Translation.tr("%1 MB").arg(574), name: "Whisper Large",
          summary: Translation.tr("Best in 99 languages. A sentence can take a minute") },
        { id: "groq-turbo", online: true, whisper: true, size: "", name: "Groq Turbo",
          summary: Translation.tr("Whisper Large on Groq's servers. 99 languages in about a second") },
        { id: "groq-large", online: true, whisper: true, size: "", name: "Groq Large",
          summary: Translation.tr("Groq's most accurate, a little slower") }
    ]

    // ── What is here ──────────────────────────────────────────────────────
    property bool known: false
    property bool hasWhisper: true
    property bool hasRecorder: true
    property var readyModels: []
    /** "saved", "missing" or "locked" (the keyring is). */
    property string groqKey: "missing"

    function modeReady(entry: var): bool {
        return entry.online ? root.groqKey === "saved"
            : root.readyModels.includes(entry.id) && (root.hasWhisper || !entry.whisper);
    }

    /** Why the chosen mode cannot run yet: "", "recorder", "keyring", "key", "whisper" or "model". */
    readonly property string problem: !root.known ? ""
        : !root.hasRecorder ? "recorder"
        : root.current.online ? (root.groqKey === "locked" ? "keyring" : root.groqKey === "saved" ? "" : "key")
        : root.current.whisper && !root.hasWhisper ? "whisper"
        : root.readyModels.includes(root.mode) ? "" : "model"

    function refresh(): void {
        statusProc.running = true;
    }

    Process {
        id: statusProc
        command: ["python3", "-B", `${root.scripts}/models.py`, "status"]
        stdout: SplitParser {
            onRead: line => {
                const status = JSON.parse(line);
                root.hasWhisper = status.whisper;
                root.hasRecorder = status.recorder;
                root.groqKey = status.groq;
                root.readyModels = status.ready;
                root.known = true;
            }
        }
    }

    // ── Downloads ─────────────────────────────────────────────────────────
    property string downloading: ""
    property real downloadProgress: 0
    property string downloadFailed: ""
    property string downloadError: ""

    function download(id: string): void {
        if (modelProc.running)
            return;
        root.downloadFailed = "";
        root.downloadProgress = 0;
        root.downloading = id;
        modelProc.command = ["python3", "-B", `${root.scripts}/models.py`, "download", id];
        modelProc.running = true;
    }

    /** What has arrived stays, and the next try goes on from there. */
    function cancelDownload(): void {
        if (root.downloading.length > 0)
            modelProc.running = false;
    }

    function removeModel(id: string): void {
        if (modelProc.running || root.busy)
            return;
        modelProc.command = ["python3", "-B", `${root.scripts}/models.py`, "remove", id];
        modelProc.running = true;
    }

    function downloadErrorText(code: string): string {
        switch (code) {
        case "full": return Translation.tr("There isn't enough free space for this model");
        case "damaged": return Translation.tr("The download arrived damaged. Try again");
        case "refused": return Translation.tr("The model's server refused the download. Try again later");
        case "no-uv": return Translation.tr("Parakeet needs uv to set itself up. Install the uv package");
        case "runtime": return Translation.tr("Couldn't set up Parakeet's engine. Check your connection");
        }
        return Translation.tr("The download stopped. Check your connection");
    }

    Process {
        id: modelProc
        stdout: SplitParser {
            onRead: line => {
                const event = JSON.parse(line);
                if (event.progress !== undefined) {
                    root.downloadProgress = event.progress;
                } else if (event.error !== undefined) {
                    root.downloadFailed = root.downloading;
                    root.downloadError = root.downloadErrorText(event.error);
                }
            }
        }
        onExited: {
            root.downloading = "";
            root.refresh();
        }
    }

    // ── Groq key ──────────────────────────────────────────────────────────
    // An entry of its own, which the helper reads at every use: the key is never on a
    // command line, and never comes back into the shell.
    readonly property var keyAttributes: ["application", "ii-ren", "secret", "groq-api-key"]
    property bool keyFailed: false

    function saveGroqKey(key: string): void {
        if (key.trim().length === 0 || keyStore.running)
            return;
        root.keyFailed = false;
        keyStore.pending = key.trim();
        keyStore.stdinEnabled = true;
        keyStore.running = true;
    }

    function removeGroqKey(): void {
        keyClear.running = true;
    }

    Process {
        id: keyStore
        property string pending: ""
        command: ["secret-tool", "store", "--label=ii-ren Groq API key", ...root.keyAttributes]
        onStarted: {
            keyStore.write(keyStore.pending);
            keyStore.pending = "";
            keyStore.stdinEnabled = false; // end of input: secret-tool stores what it read
        }
        onExited: exitCode => {
            root.keyFailed = exitCode !== 0;
            root.refresh();
        }
    }
    Process {
        id: keyClear
        command: ["secret-tool", "clear", ...root.keyAttributes]
        onExited: root.refresh()
    }

    // ── Microphone ────────────────────────────────────────────────────────
    readonly property var chosenMicrophone: root.options.microphone.length > 0
        ? Audio.inputDevices.find(node => node.name === root.options.microphone) ?? null : null
    /** The one that records: the chosen one while it is plugged in, else the system's default. */
    readonly property var microphone: root.chosenMicrophone ?? Audio.source
    readonly property bool muted: root.microphone?.audio?.muted ?? false

    function unmute(): void {
        if (root.microphone?.audio)
            root.microphone.audio.muted = false;
    }

    PwObjectTracker {
        objects: root.microphone ? [root.microphone] : []
    }

    // ── Recording ─────────────────────────────────────────────────────────
    property string state: "idle"
    readonly property bool busy: root.state !== "idle" && root.state !== "failed"
    property int seconds: 0
    property string errorCode: ""
    property string errorDetail: ""
    /** The recording that failed is still there for retry(). */
    property bool recordingKept: false

    /** How loud the last 50 ms were, 0 to 1. */
    signal level(real value)

    property int _levels: 0
    property bool _discarding: false
    property bool _startAgain: false
    property bool _paragraph: false
    /** The text without and with what the attempt under way has added. */
    property string _before: ""
    property string _after: ""

    function _request(mode: string): string {
        return JSON.stringify({
            mode: mode,
            language: root.options.language,
            vocabulary: root.options.vocabulary,
            microphone: root.chosenMicrophone?.name ?? "",
            limit: 3600
        });
    }

    function toggle(): void {
        if (root.state === "recording")
            root.stop();
        else if (root.state === "starting")
            root.cancel();
        else if (root.state !== "transcribing")
            root.start();
    }

    function start(): void {
        if (root.busy || root.problem.length > 0)
            return;
        root._forget();
        root._levels = 0;
        root.seconds = 0;
        root._after = "";
        root._paragraph = true;
        root.state = "starting";
        if (session.running) { // a failed one, still holding its recording
            root._startAgain = true;
            root._discarding = true;
            session.running = false;
            return;
        }
        session.command = ["python3", "-B", `${root.scripts}/session.py`, root._request(root.mode)];
        session.running = true;
    }

    function stop(): void {
        if (root.state === "recording")
            session.write("stop\n");
    }

    /** Throws the recording away, whatever is happening to it. */
    function cancel(): void {
        root._startAgain = false;
        root._forget();
        root.state = "idle";
        if (session.running) {
            root._discarding = true;
            session.running = false;
        }
    }

    /** Transcribes the kept recording again, in the mode that is chosen now. */
    function retry(): void {
        if (root.state !== "failed" || !root.recordingKept || root.problem.length > 0)
            return;
        root._forget();
        // It is all transcribed again: take back the part that arrived before it failed.
        if (root._after.length > 0 && root.text === root._after)
            root.text = root._before;
        root._before = root.text;
        root._after = "";
        root._paragraph = true;
        root.state = "transcribing";
        session.write(`retry ${root._request(root.mode)}\n`);
    }

    function _forget(): void {
        root.errorCode = "";
        root.errorDetail = "";
        root.recordingKept = false;
    }

    function _fail(code: string, detail: string, kept: bool): void {
        root.errorCode = code;
        root.errorDetail = detail;
        root.recordingKept = kept;
        root.state = "failed";
        if (code.startsWith("key"))
            root.refresh();
    }

    readonly property string errorText: {
        switch (root.errorCode) {
        case "": return "";
        case "nothing": return Translation.tr("That was too short to hear anything");
        case "silence": return Translation.tr("Didn't hear any speech. Try again closer to the microphone");
        case "muted": return Translation.tr("The microphone sent only silence. It may be muted or switched off");
        case "microphone": return Translation.tr("Couldn't record from this microphone");
        case "key-missing": return Translation.tr("Groq needs an API key");
        case "key-locked": return Translation.tr("Your keyring is locked, so the Groq key can't be read");
        case "key-refused": return Translation.tr("Groq didn't accept the API key");
        case "limit": return Translation.tr("Groq's free limit is used up for now");
        case "offline": return Translation.tr("Couldn't reach Groq. Check your connection");
        case "groq": return Translation.tr("Groq couldn't transcribe this: %1").arg(root.errorDetail);
        }
        return Translation.tr("%1 stopped before it was done").arg(root.current.name);
    }

    function _take(line: string): void {
        if (root._discarding)
            return;
        const event = JSON.parse(line);
        switch (event.event) {
        case "level":
            root._levels += 1;
            if (root._levels % 20 === 0)
                root.seconds = root._levels / 20;
            root.level(event.value);
            break;
        case "recording":
            root.state = "recording";
            break;
        case "transcribing":
            root.state = "transcribing";
            break;
        case "text":
            root._append(event.text);
            break;
        case "done":
            root.state = "idle";
            break;
        case "error":
            root._fail(event.code, event.detail, event.kept);
            break;
        }
    }

    Process {
        id: session
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root._take(line)
        }
        onExited: {
            root._discarding = false;
            if (root._startAgain) {
                root._startAgain = false;
                root.state = "idle";
                root.start();
            } else if (root.busy) {
                root._fail("engine", "", false);
            } else {
                root.recordingKept = false;
            }
        }
    }

    // ── The text ──────────────────────────────────────────────────────────
    /** What was said and typed so far; it outlives the sidebar and the shell. */
    property string text: ""
    /** What clear() took, until there is text again. */
    property string cleared: ""

    function _append(piece: string): void {
        if (root._after.length === 0)
            root._before = root.text;
        const before = root._paragraph ? root.text.replace(/\s+$/, "") : root.text;
        root.text = before + (root._paragraph && before.length > 0 ? "\n\n" : "") + piece;
        root._after = root.text;
        root._paragraph = false;
    }

    function clear(): void {
        const text = root.text;
        root.text = "";
        root.cleared = text;
    }

    function restore(): void {
        root.text = root.cleared;
    }

    onTextChanged: {
        if (root.text.length > 0)
            root.cleared = "";
        saveSoon.restart();
    }

    Timer {
        id: saveSoon
        interval: 1000
        onTriggered: if (textFile.asked) textFile.setText(root.text)
    }

    FileView {
        id: textFile
        /** Read once: nothing is written over a text that was not looked at yet. */
        property bool asked: false
        path: FileUtils.trimFileProtocol(`${Directories.state}/user/speech_to_text.txt`)
        printErrors: false
        onLoaded: {
            if (!textFile.asked && root.text.length === 0)
                root.text = textFile.text();
            textFile.asked = true;
        }
        onLoadFailed: textFile.asked = true
    }

    Component.onCompleted: root.refresh()
}

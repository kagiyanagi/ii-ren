pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import "../modules/ii/sidebarPolicies/transcribe/dictation.js" as Dictation

/**
 * Speech to text: idle → starting → recording (→ paused) → transcribing → idle, or failed,
 * where the recording is kept for another try. For the sidebar's Transcribe tab the text goes in
 * at its cursor, while it is spoken in the modes that are fast enough; for dictation
 * (DictationService, the shortcut) it goes to spoken() in one piece. Files (transcribeFiles)
 * wait in a line, and each adds its text at the end of the tab's.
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
        { id: "parakeet-v3", live: true, online: false, whisper: false, size: Translation.tr("%1 MB").arg(672), name: "Parakeet v3",
          summary: Translation.tr("Fast and accurate. English and 24 more European languages") },
        { id: "whisper-base", live: true, online: false, whisper: true, size: Translation.tr("%1 MB").arg(60), name: "Whisper Base",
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

    /** What is here was looked at again. */
    signal refreshed()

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
                root.refreshed();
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
    /** This recording is written along while it runs. */
    property bool live: false
    /** This recording is for spoken(), and the tab's text is left alone. */
    property bool dictating: false
    readonly property bool listening: ["starting", "recording", "paused"].includes(root.state)

    function _request(): string {
        return JSON.stringify({
            mode: root.mode,
            language: root.options.language,
            vocabulary: root.options.vocabulary,
            microphone: root.chosenMicrophone?.name ?? "",
            live: root.live,
            file: root.file,
            limit: 3600
        });
    }

    function toggle(): void {
        if (root.state === "recording" || root.state === "paused")
            root.stop();
        else if (root.state === "starting")
            root.cancel();
        else if (root.state !== "transcribing")
            root.start();
    }

    function start(): void {
        root._start(false);
    }

    function dictate(): void {
        root._start(true);
    }

    function _start(dictating: bool): void {
        if (root.busy || root.problem.length > 0)
            return;
        root._leaveFiles();
        root.state = "idle"; // a failure belongs to who recorded it, not to who records next
        root.dictating = dictating;
        root._heard = "";
        root._continues = false;
        root._forget();
        root._levels = 0;
        root.seconds = 0;
        root._settle();
        root._cuts = 0;
        root._original = root.text;
        root._typed = false;
        root.state = "starting";
        if (session.running) { // a failed one, still holding its recording
            root._startAgain = true;
            root._discarding = true;
            session.running = false;
            return;
        }
        root._run();
    }

    function _run(): void {
        root.live = root.options.live && root.current.live === true && root.file.length === 0;
        session.command = ["python3", "-B", `${root.scripts}/session.py`, root._request()];
        session.running = true;
    }

    function stop(): void {
        if (root.state === "recording" || root.state === "paused")
            // Dictation shows nothing until the end, so its mode may still change on the way.
            session.write(root.dictating ? `stop ${root._request()}\n` : "stop\n");
    }

    /** The microphone is closed while paused; the state follows once it really is. */
    function togglePause(): void {
        if (root.state === "recording")
            session.write("pause\n");
        else if (root.state === "paused")
            session.write("resume\n");
    }

    /** Throws the recording away, and what it wrote unless the text was worked on since. What a file gave stays. */
    function cancel(): void {
        const recorded = root.busy && root.file.length === 0;
        root._leaveFiles();
        root._startAgain = false;
        root._waiting = [];
        root._forget();
        if (recorded && !root._typed && !root.dictating)
            root._replace(0, root.text.length, root._original, root._original.length);
        root._from = -1;
        root._shown = "";
        root.state = "idle";
        if (session.running) {
            root._discarding = true;
            session.running = false;
        }
    }

    /** Transcribes the kept recording again, in the mode that is chosen now. */
    function retry(): void {
        if (root.state !== "failed" || !root.canRetry || root._modeProblem)
            return;
        if (root.file.length > 0) {
            if (root._fileStart >= 0 && !root._typed)
                root._replaceQuietly(root._fileStart, root._fileEnd, "");
            root._fileStart = root._fileEnd = -1;
            root.progress = -1;
        }
        if (!root.recordingKept) { // the helper is gone; the file is not
            root.waitingFiles = [root.file, ...root.waitingFiles];
            root.fileNumber -= 1;
            root._nextFile();
            return;
        }
        root._forget();
        // It all comes again: take back the part that arrived before it failed.
        if (root._from >= 0)
            root._write("", true);
        root.live = false;
        root._continues = false;
        root.state = "transcribing";
        session.write(`retry ${root._request()}\n`);
    }

    function _forget(): void {
        root.errorCode = "";
        root.errorDetail = "";
        root.recordingKept = false;
    }

    function _fail(code: string, detail: string, kept: bool): void {
        root._flush();
        root.errorCode = code;
        root.errorDetail = detail;
        root.recordingKept = kept;
        root.reading = false;
        root.state = "failed";
        if (root.file.length > 0)
            root._tellUnseen(root.errorText);
        if (code.startsWith("key"))
            root.refresh();
    }

    readonly property string errorText: {
        switch (root.errorCode) {
        case "": return "";
        case "no-file": return Translation.tr("That can't be opened from here. Choose the file instead");
        case "left-out": return Translation.tr("Nothing to transcribe in %1").arg(root.errorDetail);
        case "no-ffmpeg": return Translation.tr("Files need ffmpeg. Install the ffmpeg package");
        case "no-sound": return Translation.tr("%1 has no sound in it").arg(root.fileName);
        case "unreadable": return Translation.tr("%1 can't be read as audio or video").arg(root.fileName);
        case "too-long": return Translation.tr("%1 is longer than six hours").arg(root.fileName);
        case "nothing": return Translation.tr("That was too short to hear anything");
        case "silence": return root.file.length > 0 ? Translation.tr("Didn't hear any speech in %1").arg(root.fileName)
            : Translation.tr("Didn't hear any speech. Try again closer to the microphone");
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
        case "paused":
            root.state = event.event;
            break;
        case "live":
        case "text":
            if (root.dictating) {
                root._hear(event);
                break;
            }
            if (root.file.length > 0) {
                root._append(event.text);
                break;
            }
            // What was heard before the helper knew that the cursor moved comes again.
            if (root._cuts > 0)
                break;
            root._waiting.push(event);
            if (!typing.running)
                root._flush();
            break;
        case "cut":
            root._cuts -= 1;
            break;
        case "anew":
            root._heard = "";
            break;
        case "transcribing":
            root.state = "transcribing";
            root.reading = false;
            break;
        case "progress":
            root.progress = event.value;
            break;
        case "done":
            root._flush();
            root._settle();
            if (root.dictating)
                root.spoken(root._heard.trim());
            root.state = "idle";
            root._fileDone();
            break;
        case "error":
            if (root.file.length > 0 && root.fileCount > 1 && ["no-sound", "unreadable", "silence", "too-long"].includes(event.code)) {
                root.leftOut = [...root.leftOut, root.fileName];
                root.state = "idle";
                root._fileDone();
                break;
            }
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
                root._run();
            } else if (root.busy) {
                root._fail("engine", "", false);
            } else {
                root.recordingKept = false;
            }
        }
    }

    // ── Files ─────────────────────────────────────────────────────────────
    /** The file being transcribed, or that failed; empty for a recording. */
    property string file: ""
    readonly property string fileName: FileUtils.fileNameForPath(root.file)
    property var waitingFiles: []
    property int fileNumber: 0
    /** Those of several that hold nothing to transcribe: said at the end, the others do not wait for it. */
    property var leftOut: []
    readonly property int fileCount: root.fileNumber + root.waitingFiles.length
    /** Its sound is being taken out. */
    property bool reading: false
    /** How much of it is written, 0 to 1; -1 until that is known. */
    property real progress: -1
    readonly property bool canRetry: root.recordingKept || (root.file.length > 0 && root.errorCode === "engine")
    /** A file needs no microphone. */
    readonly property bool _modeProblem: root.problem.length > 0 && root.problem !== "recorder"

    // The text the file has given so far, which moves with what is typed in front of it.
    property int _fileStart: -1
    property int _fileEnd: -1

    /** Paths or file: urls. They start once nothing else is going on. */
    function transcribeFiles(files: var): void {
        const paths = Array.from(files).map(String).filter(file => file.startsWith("/") || file.startsWith("file:"))
            .map(file => file.startsWith("/") ? file : FileUtils.trimFileProtocol(decodeURIComponent(file)));
        root.waitingFiles = [...root.waitingFiles, ...paths];
        if (paths.length === 0 && !root.busy)
            root._fail("no-file", "", false);
        root._nextFile();
    }

    /** Leaves the one that failed and goes on with the next. */
    function skipFile(): void {
        if (root.state === "failed")
            root._nextFile();
    }

    function _nextFile(): void {
        if (root.busy || !root.known || root._modeProblem || root.waitingFiles.length === 0)
            return;
        root._forget();
        root._settle();
        root.state = "idle";
        root.dictating = false;
        root.seconds = 0;
        root._typed = false;
        root._fileStart = root._fileEnd = -1;
        root.progress = -1;
        root.reading = true;
        root.fileNumber += 1;
        root.file = root.waitingFiles[0];
        root.waitingFiles = root.waitingFiles.slice(1);
        root.state = "transcribing";
        if (session.running) { // the one before, on its way out
            root._startAgain = true;
            root._discarding = true;
            session.running = false;
            return;
        }
        root._run();
    }

    function _fileDone(): void {
        if (root.waitingFiles.length > 0) {
            root._nextFile();
        } else if (root.file.length > 0) {
            const done = root.fileNumber - root.leftOut.length;
            const leftOut = root.leftOut.join(", ");
            if (done > 0)
                root._tellUnseen(root.fileNumber > 1 ? Translation.tr("%1 of %2 files are transcribed").arg(done).arg(root.fileNumber)
                    : Translation.tr("%1 is transcribed").arg(root.fileName));
            root._leaveFiles();
            if (leftOut.length > 0)
                root._fail("left-out", leftOut, false);
        }
    }

    function _leaveFiles(): void {
        root.file = "";
        root.waitingFiles = [];
        root.fileNumber = 0;
        root.leftOut = [];
        root.reading = false;
        root._fileStart = root._fileEnd = -1;
    }

    /** A long file is left alone with it: say so when nobody is looking. */
    function _tellUnseen(message: string): void {
        if (!GlobalStates.sidebarLeftOpen)
            Quickshell.execDetached(["notify-send", Translation.tr("Transcribe"), message, "-a", "Shell", "-i", "mic"]);
    }

    /** The file's next words, after its last ones; the first start a paragraph of their own. */
    function _append(words: string): void {
        if (root._fileEnd < 0) {
            const before = root.text;
            const gap = before.trim().length === 0 || before.endsWith("\n\n") ? "" : before.endsWith("\n") ? "\n" : "\n\n";
            root._fileStart = root._fileEnd = before.length;
            words = gap + (root.fileCount > 1 ? `${root.fileName}\n` : "") + words.replace(/^\s+/, "");
        }
        const end = root._fileEnd + words.length;
        root._replaceQuietly(root._fileEnd, root._fileEnd, words);
        root._fileEnd = end;
    }

    /** A change that leaves the user's cursor and selection on the text they are on. */
    function _replaceQuietly(start: int, end: int, piece: string): void {
        const moved = at => at < start ? at : at >= end ? at + piece.length - (end - start) : start;
        // A selection that ends where words arrive does not take them in: the next key would erase them.
        const selection = root.selectionEnd > root.cursor && root.selectionEnd === start ? start : moved(root.selectionEnd);
        root.cursor = moved(root.cursor);
        root.selectionEnd = selection;
        root._change(start, end, piece);
    }

    onKnownChanged: root._nextFile()
    onProblemChanged: Qt.callLater(root._nextFile)

    // ── Dictation ─────────────────────────────────────────────────────────
    /** The Transcribe tab has the keyboard: the shortcut is for its own text then. */
    property bool tabFocused: false

    /** All that was said, once it is complete. */
    signal spoken(string text)

    property string _heard: ""
    /** The next piece goes on where the last one stopped, maybe inside a word. */
    property bool _continues: false

    function _hear(event: var): void {
        if (event.event === "live" && !event.final)
            return;
        root._heard += root._continues ? event.text : Dictation.fit(event.text, root._heard, "").text;
        root._continues = event.event === "text";
    }

    // ── Music ─────────────────────────────────────────────────────────────
    property var _hushed: []

    onListeningChanged: {
        if (root.listening) {
            if (!Config.options.dictation.pauseMedia)
                return;
            root._hushed = Array.from(MprisController.players).filter(player => player.isPlaying && player.canPause);
            root._hushed.forEach(player => player.pause());
        } else {
            const here = Array.from(MprisController.players);
            root._hushed.filter(player => here.includes(player) && !player.isPlaying && player.canPlay)
                .forEach(player => player.play());
            root._hushed = [];
        }
    }

    // ── The text ──────────────────────────────────────────────────────────
    /** What was said and typed so far; it outlives the sidebar and the shell. */
    property string text: ""
    /** What clear() took, until there is text again. */
    property string cleared: ""
    /** Where the next words go: the editor's selection, or its cursor when both are the same. */
    property int cursor: 0
    property int selectionEnd: 0
    /** The change under way is the speech's own, not the user's. */
    property bool writing: false

    /** For the editor, which makes the same change in place and keeps its undo history; the cursor
     *  is its own to keep while a file is written. */
    signal replaced(int start, int end, string piece)

    // The phrase that may still change: where it is, as it stands, and its event's number.
    property int _from: -1
    property string _shown: ""
    property string _raw: "" // as heard, without the spaces around it
    property int _seq: 0
    /** Cuts the helper has not answered yet. */
    property int _cuts: 0
    property var _waiting: []
    /** The text when the recording began, and whether the user has changed it since. */
    property string _original: ""
    property bool _typed: false

    /** The user moved the cursor or typed: what is said from here on goes where they are now. */
    function touched(start: int, end: int, typed: bool): void {
        root.cursor = start;
        root.selectionEnd = end;
        root._typed = root._typed || typed;
        root._settle();
        if (root.busy)
            typing.restart();
    }

    function _settle(): void {
        if (root._from >= 0 && root._shown.length > 0 && root.live && root.busy) {
            session.write(`cut ${root._seq}\n`);
            root._cuts += 1;
            root._waiting = [];
        }
        root._from = -1;
        root._shown = "";
    }

    // Words that arrive between two keystrokes would land inside the word being typed.
    Timer {
        id: typing
        interval: 700
        onTriggered: root._flush()
    }

    function _flush(): void {
        typing.stop();
        const events = root._waiting;
        root._waiting = [];
        for (const event of events) {
            root._seq = event.seq ?? 0;
            if (event.event === "live")
                root._write(event.text, event.final);
            else
                root._write(root._from < 0 ? event.text.replace(/^\s+/, "") : root._raw + event.text, false);
        }
    }

    function _write(heard: string, final: bool): void {
        if (root._from < 0) {
            if (heard.length > 0) {
                if (root.selectionEnd > root.cursor)
                    root._replace(root.cursor, root.selectionEnd, "", root.cursor);
                root._from = root.cursor;
                root._shown = "";
            } else {
                return;
            }
        }
        const end = root._from + root._shown.length;
        const fitted = Dictation.fit(heard, root.text.slice(0, root._from), root.text.slice(end));
        root._replace(root._from, end, fitted.text, root._from + fitted.length);
        root._shown = final ? "" : fitted.text;
        root._raw = final ? "" : heard;
        if (final)
            root._from = -1;
    }

    function _replace(start: int, end: int, piece: string, cursor: int): void {
        const change = Dictation.change(root.text.slice(start, end), piece);
        root.cursor = cursor;
        root.selectionEnd = cursor;
        root._change(start, end, piece, change);
    }

    function _change(start: int, end: int, piece: string, smallest: var): void {
        const change = smallest ?? { start: 0, end: end - start, text: piece };
        root.writing = true;
        root.replaced(start + change.start, start + change.end, change.text);
        root.text = root.text.slice(0, start) + piece + root.text.slice(end);
        root.writing = false;
    }

    function clear(): void {
        const text = root.text;
        root.touched(0, 0, true);
        root._replace(0, text.length, "", 0);
        root._fileStart = root._fileEnd = root._fileEnd < 0 ? -1 : 0;
        root.cleared = text;
    }

    function restore(): void {
        root._typed = true;
        root._replace(0, root.text.length, root.cleared, root.cleared.length);
        if (root._fileEnd >= 0)
            root._fileEnd = root.text.length;
    }

    property int _length: 0

    onTextChanged: {
        // cursor is still where it was before the edit.
        if (!root.writing && root._fileEnd >= 0 && root.cursor <= root._fileEnd)
            root._fileEnd = Math.max(0, root._fileEnd + root.text.length - root._length);
        root._length = root.text.length;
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
            const text = textFile.text();
            if (!textFile.asked && root.text.length === 0)
                root._replace(0, 0, text, text.length);
            textFile.asked = true;
        }
        onLoadFailed: textFile.asked = true
    }

    Component.onCompleted: root.refresh()
}

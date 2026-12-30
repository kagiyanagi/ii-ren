import qs.modules.common
import qs.modules.common.functions
import qs.services
import Quickshell
import Quickshell.Io
import QtQuick
import QtMultimedia
import "speechChunks.js" as SpeechChunks
import "../speechMatch.js" as SpeechMatch
import "../readingTimeline.js" as Timeline

/**
 * Reading a reply out loud. scripts/agent/tts.py only synthesizes -- online with
 * edge-tts, or on this computer with Kokoro, both timing every word -- and the
 * shell plays the clips itself (ReadingPlayer). A reading is its parts
 * (speechChunks.js), each made into a clip when the reading nears it and kept
 * until the reading ends, so it can be moved back as well as on; the bar is the
 * whole reply, parts not made yet estimated from their length (readingTimeline.js).
 * tools/check-read-aloud-queue.py runs the logic under node.
 */
Scope {
    id: root

    /** Where Kokoro's models are fetched on first use, beside dictation's. */
    property string modelDir: ""

    /** A line for the transcript: what the server is doing, or why nothing is read. */
    signal notice(string text)

    // Which turn we asked to be read out. There is no "speech finished" event, so
    // this is what we asked for rather than what is provably still playing.
    property string speakingMessageId: ""

    // A reading of no particular turn. `speakingMessageId` doubles as the "a reading
    // is still wanted" flag, so a selection sets it too, to an id no turn can have.
    readonly property string selectionSpeechId: "__selection__"

    readonly property string ttsScript: FileUtils.trimFileProtocol(Quickshell.shellPath("scripts/agent/tts.sh"))
    readonly property string ttsDir: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/quickshell/agent/tts`

    // Optimistic until the server says otherwise: it exits 127 without edge-tts,
    // and the read-aloud buttons go away rather than failing on every press.
    property bool ttsAvailable: true
    property bool ttsReady: false
    property int _ttsNextId: 1
    property var _ttsPending: ({})       // id -> callback(reply)
    property var _ttsQueuedRequests: []  // {id, frame}, written once the server says ready

    /** Read an arbitrary passage out loud -- a selection rather than a whole turn. */
    function speakText(text: string): void {
        if ((text ?? "").trim().length === 0)
            return;
        root.speakingMessageId = root.selectionSpeechId;
        root.speak(text);
    }

    /** Start the synth server early so the first read-aloud does not pay the model load. */
    function prewarmTts(): void {
        if (!ttsProc.running)
            ttsProc.running = true;
    }

    /** Let the synth server go; the next reading starts it again. */
    function release(): void {
        root.stopSpeaking();
        ttsProc.running = false;
    }

    Timer { // The voice on this computer keeps its model in memory: not for a day of silence
        interval: 5 * 60 * 1000
        running: ttsProc.running && root.speakingMessageId.length === 0
        onTriggered: root.release()
    }

    /** Ask the server for `text` as a clip; `callback(reply)` when it is made. Returns its id. */
    function _ttsRequest(text: string, callback: var): string {
        const id = `tts-${root._ttsNextId++}`;
        const out = `${root.ttsDir}/${id}-${Date.now()}.mp3`;
        const local = Config.options.agent.ttsEngine === "kokoro";
        const frame = JSON.stringify({
            id: id,
            text: text,
            out: out,
            engine: local ? "kokoro" : "edge",
            voice: local ? Config.options.agent.ttsLocalVoice : Config.options.agent.ttsVoice,
            modelDir: root.modelDir
        }) + "\n";
        root._ttsPending[id] = callback;
        if (!root.ttsReady) {
            root._ttsQueuedRequests.push({ id: id, frame: frame });
            root.prewarmTts();
            return id;
        }
        ttsProc.write(frame);
        return id;
    }

    /**
     * Forget requests the server has not started on. Each is still answered,
     * `dropped`, so whoever asked hears back either way; one already being made
     * comes back made.
     */
    function _ttsDrop(ids: var): void {
        const unsent = root._ttsQueuedRequests.filter(request => ids.includes(request.id));
        root._ttsQueuedRequests = root._ttsQueuedRequests.filter(request => !ids.includes(request.id));
        for (const request of unsent) {
            const callback = root._ttsPending[request.id];
            delete root._ttsPending[request.id];
            if (callback)
                callback({ id: request.id, ok: false, dropped: true, paths: [] });
        }
        const sent = ids.filter(id => !unsent.some(request => request.id === id));
        if (sent.length > 0 && root.ttsReady)
            ttsProc.write(JSON.stringify({ drop: sent }) + "\n");
    }

    Process {
        id: ttsProc
        running: false
        stdinEnabled: true
        command: [root.ttsScript]

        stdout: SplitParser {
            onRead: line => {
                if (line.trim().length === 0)
                    return;
                let reply;
                try {
                    reply = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (reply.event === "status") {
                    root.notice(reply.text ?? "");
                    return;
                }
                if (reply.event === "ready") {
                    root.ttsReady = true;
                    const queued = root._ttsQueuedRequests;
                    root._ttsQueuedRequests = [];
                    queued.forEach(request => ttsProc.write(request.frame));
                    return;
                }
                const callback = root._ttsPending[reply.id];
                delete root._ttsPending[reply.id];
                if (callback)
                    callback(reply);
            }
        }

        stderr: SplitParser {
            onRead: line => {
                if (line.trim().length > 0)
                    console.log("[Agent/tts]", line.trim());
            }
        }

        onExited: (exitCode, exitStatus) => {
            root.ttsReady = false;
            root._ttsPending = ({});
            root._ttsQueuedRequests = [];
            if (exitCode === 127)
                root.ttsAvailable = false;
            root._serverGone();
        }
    }

    Loader {
        id: readerLoader
        active: false
        sourceComponent: ReadingPlayer {
            clips: root._speakClips
            onPartEnded: index => root._partEnded(index)
        }
    }

    // Bumped by every reading, and when one ends, so replies meant for a reading
    // that is over are thrown away rather than played over the top of the next.
    property int _speakEpoch: 0
    /** The reading's parts, in order: slices of the message. */
    property var _speakParts: []
    // Per part: {path, marks, duration} once made, "failed", or undefined.
    property var _speakClips: []
    // Part index -> request id, for the parts being made.
    property var _speakAsked: ({})
    // Ids already dropped, so a drop is not sent twice.
    property var _speakDropped: ({})
    /** The part the reading is at: playing, held in, or waiting for. */
    property int _speakIndex: 0
    // Where in that part the reading is while its clip is not playing: ms, and,
    // for a part not made yet, the character whose word it starts on (else -1).
    property real _speakStartMs: 0
    property int _speakStartChar: -1
    // Parts are made the one the reading is at and two after, two at a time, as a
    // video player buffers: made as far as they would go, the local voice went on
    // making a long reply for minutes after it was stopped or paused.
    readonly property int _speakAhead: 2

    readonly property var _speakDurations: Timeline.durations(root._speakParts, root._speakClips)
    /** The whole reading in ms, the parts not made yet estimated. 0 until one is made. */
    readonly property real readingDuration: Timeline.total(root._speakDurations)
    /** Whether the reading is coming out of the speakers right now. */
    readonly property bool readingPlaying: (readerLoader.item?.player.playbackState ?? MediaPlayer.StoppedState) === MediaPlayer.PlayingState
    /** While the bar is dragged, where it is in ms; -1 otherwise. */
    property real readingScrub: -1
    // Whether to play on when the drag lets go: it was playing, or about to.
    property bool _scrubResume: false

    /**
     * Whether the reading is held where it was. Its parts still being made keep
     * arriving, and wait until it goes on.
     */
    property bool speakingPaused: false

    /**
     * Where the reading is, in ms from its start: to the frame while it plays,
     * for the bar to be drawn from every frame (MarkClock.now()).
     */
    function readingPositionNow(): real {
        const start = Timeline.startOf(root._speakDurations, root._speakIndex);
        const reader = readerLoader.item;
        if (reader && reader.loadedIndex === root._speakIndex && !reader.loading)
            return start + reader.markClock.now();
        return start + root._speakStartMs;
    }

    /** The part being read, or dragged to: the passage the transcript marks in. */
    readonly property string speakingPassage: {
        const parts = root._speakParts;
        if (root.speakingMessageId.length === 0 || parts.length === 0)
            return "";
        const index = root.readingScrub >= 0 ? Timeline.locate(root._speakDurations, root.readingScrub).index : root._speakIndex;
        return parts[index] ?? "";
    }

    /**
     * Where in that passage the word being said starts, or the word the bar is
     * dragged to: off the clip's word timings while it plays (MarkClock), else the
     * same share of its characters as of its estimated length.
     */
    readonly property int speakingOffset: {
        if (root.speakingPassage.length === 0)
            return -1;
        const parts = root._speakParts;
        const durs = root._speakDurations;
        if (root.readingScrub >= 0) {
            const at = Timeline.locate(durs, root.readingScrub);
            return Timeline.charAt(parts[at.index], root._speakClips[at.index], at.offset, durs[at.index]);
        }
        const index = root._speakIndex;
        const clip = root._speakClips[index];
        const reader = readerLoader.item;
        if (reader && reader.loadedIndex === index && !reader.loading) {
            const offset = reader.markClock.offset;
            return offset >= 0 ? offset : Timeline.charAt(parts[index], clip, reader.markClock.position, durs[index]);
        }
        if (root._speakStartChar >= 0)
            return root._speakStartChar;
        return Timeline.charAt(parts[index], clip, root._speakStartMs, durs[index]);
    }

    /** Read `text` out loud through the shell's own player. */
    function speak(text: string): void {
        if ((text ?? "").trim().length === 0)
            return;
        // A new reading replaces one in progress, silently.
        root._clearReading();
        root._speakParts = SpeechChunks.split(text, Config.options.agent.ttsEngine === "kokoro", SpeechMatch.formulaPattern());
        root._askForParts(root._speakEpoch);
    }

    /**
     * Ask for the parts the reading needs next: those not made from where it is
     * to `_speakAhead` parts after. Ones queued for parts it has moved away from
     * are dropped; the one being made finishes, and is kept.
     */
    function _askForParts(epoch: int): void {
        if (epoch !== root._speakEpoch || root.speakingMessageId.length === 0)
            return;
        const parts = root._speakParts;
        const clips = root._speakClips;
        const wanted = [];
        const last = Math.min(parts.length - 1, root._speakIndex + root._speakAhead);
        for (let k = root._speakIndex; k <= last && wanted.length < root._speakAhead; k++) {
            if (clips[k] === undefined)
                wanted.push(k);
        }
        const asked = Object.assign({}, root._speakAsked);
        const dropped = Object.assign({}, root._speakDropped);
        const drop = [];
        for (const k of Object.keys(asked)) {
            if (!wanted.includes(Number(k)) && !dropped[asked[k]]) {
                drop.push(asked[k]);
                dropped[asked[k]] = true;
            }
        }
        root._speakDropped = dropped;
        for (const k of wanted) {
            if (asked[k] === undefined)
                asked[k] = root._ttsRequest(parts[k], reply => root._onSpoken(reply, epoch, k));
        }
        root._speakAsked = asked;
        if (drop.length > 0)
            root._ttsDrop(drop);
    }

    function _onSpoken(reply: var, epoch: int, index: int): void {
        // A reading that is over: its clips have nowhere to go.
        if (epoch !== root._speakEpoch) {
            root._removeFiles(reply.paths ?? []);
            return;
        }
        const asked = Object.assign({}, root._speakAsked);
        delete asked[index];
        root._speakAsked = asked;
        if (reply.dropped ?? false)
            return;
        const clips = root._speakClips.slice();
        if (!(reply.ok ?? false) || (reply.paths ?? []).length === 0) {
            clips[index] = "failed";
            root._speakClips = clips;
            // Only the opening part reports: a failure later on is a gap in the
            // reading, not a reason to replace it with an error bubble.
            if (index === 0 && root._speakIndex === 0) {
                root.notice(reply.error?.length > 0 ? reply.error : Translation.tr("Could not synthesize speech"));
                root._endReading();
            } else if (index === root._speakIndex) {
                root._goTo(index + 1, 0, -1, root._playing());
            } else {
                root._askForParts(epoch);
            }
            return;
        }
        clips[index] = { path: reply.paths[0], marks: reply.marks ?? [], duration: reply.duration ?? 0 };
        root._speakClips = clips;
        // The part the reading was waiting on: it starts now, where it was meant to.
        if (index === root._speakIndex && (readerLoader.item?.loadedIndex ?? -1) !== index)
            root._goTo(index, root._speakStartMs, root._speakStartChar, root._playing());
        else
            root._askForParts(epoch);
    }

    // Whether the reading should be coming out now: not held, not being dragged.
    function _playing(): bool {
        return !root.speakingPaused && root.readingScrub < 0;
    }

    /**
     * Put the reading at part `index`, `startMs` into it -- or, for a part not
     * made yet, at the word holding character `startChar` -- playing or held.
     * A part that could not be made is passed over.
     */
    function _goTo(index: int, startMs: real, startChar: int, play: bool): void {
        const parts = root._speakParts;
        while (index < parts.length && root._speakClips[index] === "failed") {
            index++;
            startMs = 0;
            startChar = -1;
        }
        if (index >= parts.length) {
            root._endReading();
            return;
        }
        root._speakIndex = index;
        root._speakStartMs = startMs;
        root._speakStartChar = startChar;
        const clip = root._speakClips[index];
        if (clip !== undefined) {
            const ms = startChar >= 0 ? Timeline.startForChar(clip, startChar) : startMs;
            root._speakStartMs = ms;
            root._speakStartChar = -1;
            readerLoader.active = true;
            const reader = readerLoader.item;
            if (reader.loadedIndex === index && reader.player.playbackState !== MediaPlayer.StoppedState)
                reader.seekWithin(ms, play);
            else
                reader.load(index, clip.path, ms, play);
        } else if (readerLoader.item && readerLoader.item.loadedIndex >= 0) {
            // Waiting on a part still being made: whatever is in the player is
            // not where the reading is.
            readerLoader.item.fadeAndStop();
        }
        root._askForParts(root._speakEpoch);
    }

    /** A clip played to its end: on to the next part, or the reading is done. */
    function _partEnded(index: int): void {
        if (index < 0 || index !== root._speakIndex)
            return;
        if (index + 1 >= root._speakParts.length) {
            root._endReading();
            return;
        }
        root._goTo(index + 1, 0, -1, root._playing());
    }

    /** Move the reading to `ms` from its start: the start of the word there. */
    function _seek(ms: real, play: bool): void {
        const durs = root._speakDurations;
        if (root._speakParts.length === 0 || Timeline.total(durs) <= 0)
            return;
        const at = Timeline.locate(durs, ms);
        const clip = root._speakClips[at.index];
        if (clip !== undefined && clip !== "failed")
            root._goTo(at.index, Timeline.wordStart(clip, at.offset), -1, play);
        else
            root._goTo(at.index, at.offset, Timeline.charAt(root._speakParts[at.index], null, at.offset, durs[at.index]), play);
    }

    /** The bar was pressed: the audio holds while it is dragged. */
    function beginScrub(ms: real): void {
        if (root.speakingMessageId.length === 0 || root.readingScrub >= 0)
            return;
        root._scrubResume = !root.speakingPaused;
        root.readingScrub = Math.max(0, Math.min(ms, root.readingDuration));
        readerLoader.item?.hold();
    }

    /** The bar is being dragged: the transcript marks the word it is at. */
    function scrubTo(ms: real): void {
        if (root.readingScrub >= 0)
            root.readingScrub = Math.max(0, Math.min(ms, root.readingDuration));
    }

    /** The bar was let go: the reading goes on from the word it was left at. */
    function endScrub(ms: real): void {
        if (root.readingScrub < 0)
            return;
        root.readingScrub = -1;
        root._seek(ms, root._scrubResume);
    }

    /** Move the reading without a drag -- the keyboard's arrows on the bar. */
    function seekReading(ms: real): void {
        if (root.speakingMessageId.length > 0)
            root._seek(ms, root._playing());
    }

    /** Hold a read-aloud at the word it is on: fade to zero, then pause. */
    function pauseSpeaking(): void {
        if (root.speakingMessageId.length === 0 || root.speakingPaused)
            return;
        root.speakingPaused = true;
        readerLoader.item?.hold();
    }

    /** Go on from where it was held, fading back in. */
    function resumeSpeaking(): void {
        if (!root.speakingPaused)
            return;
        root.speakingPaused = false;
        const reader = readerLoader.item;
        if (reader && reader.loadedIndex === root._speakIndex)
            reader.release();
        else if (root._speakClips[root._speakIndex] !== undefined)
            root._goTo(root._speakIndex, root._speakStartMs, root._speakStartChar, true);
        // Otherwise the part is still being made, and plays when it comes.
    }

    /** Silence a read-aloud: fade to zero, then a graceful stop. Nothing is killed. */
    function stopSpeaking(): void {
        root._endReading();
    }

    /** The reading is over: its clips go, and the UI is told. */
    function _endReading(): void {
        root._clearReading();
        root.speakingMessageId = "";
    }

    // Everything of the reading but which message it was, for a new one to start
    // on: what is playing fades out, what is being made is dropped.
    function _clearReading(): void {
        root._speakEpoch++;
        const asked = Object.values(root._speakAsked);
        const paths = root._speakClips.filter(clip => clip && clip.path).map(clip => clip.path);
        if (asked.length > 0)
            root._ttsDrop(asked);
        // A clip still fading out keeps playing from its open file.
        root._removeFiles(paths);
        root._speakParts = [];
        root._speakClips = [];
        root._speakAsked = ({});
        root._speakDropped = ({});
        root._speakIndex = 0;
        root._speakStartMs = 0;
        root._speakStartChar = -1;
        root.readingScrub = -1;
        root.speakingPaused = false;
        readerLoader.item?.fadeAndStop();
    }

    // The server died: nothing asked of it will come. The reading plays what was
    // made and ends there, rather than waiting on the rest.
    function _serverGone(): void {
        if (root._speakParts.length === 0)
            return;
        const clips = root._speakClips.slice();
        for (let k = 0; k < root._speakParts.length; k++) {
            if (clips[k] === undefined)
                clips[k] = "failed";
        }
        root._speakClips = clips;
        root._speakAsked = ({});
        const reader = readerLoader.item;
        if (!reader || reader.loadedIndex !== root._speakIndex)
            root._goTo(root._speakIndex, 0, -1, root._playing());
    }

    // Clip files to delete. A removal asked for while one runs waits its turn:
    // `running = true` on a running Process does nothing, and the files stayed.
    property var _filesToRemove: []

    function _removeFiles(paths: var): void {
        if (paths.length === 0)
            return;
        root._filesToRemove = [...root._filesToRemove, ...paths];
        if (!cleanupOrphan.running)
            cleanupOrphan.next();
    }

    Process {
        id: cleanupOrphan
        function next(): void {
            if (root._filesToRemove.length === 0)
                return;
            cleanupOrphan.command = ["rm", "-f", ...root._filesToRemove];
            root._filesToRemove = [];
            cleanupOrphan.running = true;
        }
        onExited: cleanupOrphan.next()
    }
}

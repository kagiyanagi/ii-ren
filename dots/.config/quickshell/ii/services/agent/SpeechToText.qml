import qs.modules.common
import qs.modules.common.functions as CF
import Quickshell
import Quickshell.Io
import QtQuick

/**
 * Speech-to-text for dictation: pw-record captures 16 kHz mono s16 WAV (what
 * whisper.cpp wants, so no resampling step is needed) and, by default, the local
 * whisper.cpp binary reads it. Nothing is uploaded.
 *
 * `engine: "groq"` is the opt-in exception: the same recording goes to Groq's
 * hosted Whisper (scripts/agent/stt_groq.py) with the user's own key, and no local
 * binary or model is needed. Recording, cancelling and deleting the audio are
 * the same on both paths; only the transcription step differs.
 *
 * Optional: locally, without a whisper.cpp binary `available` stays false and the
 * sidebar hides the mic rather than offering a button that can only fail.
 *
 * The whisper binary name is detected rather than assumed: whisper.cpp renamed
 * `main` to `whisper-cli` in 1.7, and distributions also ship it as `whisper-cpp`.
 */
QtObject {
    id: root

    // "local" (whisper.cpp) or "groq" (online).
    property string engine: "local"
    readonly property bool online: root.engine === "groq"
    readonly property string groqScript: CF.FileUtils.trimFileProtocol(Quickshell.shellPath("scripts/agent/stt_groq.py"))

    property string modelPath: ""
    // Fetched on demand when modelPath is missing, so picking a higher accuracy level
    // does not require the user to go and find a file first.
    property string modelUrl: ""
    // A legacyModelDir is renamed to modelDir, once, before the model is looked for:
    // models fetched under an old name stay in use and are never fetched twice.
    property string modelDir: ""
    property string legacyModelDir: ""
    property bool downloading: false
    signal modelDownloaded()
    property string language: "auto"
    property int threads: 6
    // Vocabulary bias. Whisper conditions on this text, which is the cheapest way to stop
    // it mangling domain words (names, jargon) — far more effective per millisecond than
    // moving to a bigger model.
    property string prompt: ""
    /**
     * Which input to record from.
     *   ""        pick a non-Bluetooth hardware input automatically (default)
     *   "default" use whatever the system default is
     *   <name>    an explicit PipeWire node name
     *
     * This exists because the system default here is often a Bluetooth headset mic, and
     * opening it makes PipeWire switch the card from A2DP to HSP/HFP — which stops music
     * mid-track and renegotiates the link. Recording from the built-in mic instead leaves
     * the Bluetooth card alone entirely.
     */
    property string source: ""

    readonly property string workDir: "/tmp/quickshell/agent/stt"
    readonly property string wavPath: `${root.workDir}/dictation.wav`

    property string binary: ""
    property bool modelReady: false
    // Online, whether a key is saved is only known at the first use, which says so.
    readonly property bool available: root.online || (root.binary.length > 0 && root.modelReady)

    property bool recording: false
    property bool transcribing: false

    signal transcribed(string text)
    signal failed(string reason)

    function toggle() {
        if (root.recording) {
            root.stopRecording();
        } else {
            root.startRecording();
        }
    }

    function startRecording() {
        if (root.recording || root.transcribing) return;
        if (!root.online && root.downloading) {
            root.failed("Still downloading the voice model — try again in a moment.");
            return;
        }
        if (!root.online && root.binary.length > 0 && !root.modelReady && root.modelUrl.length > 0) {
            root.downloadModel();
            return;
        }
        if (!root.available) {
            root.failed(root.setupHint());
            return;
        }
        // The target is resolved inside the same command so this stays one process launch.
        // An empty TARGET expands to nothing, leaving pw-record on the system default.
        let pickTarget;
        if (root.source === "default") {
            pickTarget = `TARGET=""`;
        } else if (root.source.length > 0) {
            pickTarget = `TARGET='${CF.StringUtils.shellSingleQuoteEscape(root.source)}'`;
        } else {
            // First real capture device that is neither a monitor nor Bluetooth.
            pickTarget = `TARGET="$(pactl list short sources 2>/dev/null | awk '$2 ~ /^alsa_input\./ && $2 !~ /\.monitor$/ {print $2; exit}')"`;
        }

        recorder.command = ["bash", "-c",
            `mkdir -p '${root.workDir}' && ${pickTarget} && exec pw-record \${TARGET:+--target "\$TARGET"} --rate 16000 --channels 1 --format s16 '${root.wavPath}'`];
        recorder.running = true;
        root.recording = true;
    }

    function stopRecording() {
        if (!root.recording) return;
        root.recording = false;
        // SIGINT, so pw-record finalises the WAV header instead of leaving a stub.
        recorder.signal(2);
    }

    /*
     * Throw the capture away instead of transcribing it.
     *
     * Stopping and cancelling are the same signal to pw-record, so which one
     * happened is remembered here and read back in onExited -- there is no way to
     * ask the process after the fact.
     */
    property bool cancelled: false

    function cancelRecording() {
        if (!root.recording) return;
        root.cancelled = true;
        root.stopRecording();
    }

    /**
     * Turns whisper's stderr into something actionable. The common one is worth
     * special-casing: distributions split the ggml compute backends into their own
     * packages, and whisper-cpp depends only on base ggml, so a stock install has no
     * device to run on and aborts inside backend registration.
     */
    function explainFailure(fallback) {
        const errors = transcriberErrors.text ?? "";
        if (/\/usr\/lib\/ggml does not exist|GGML_ASSERT\(device\)|ggml_backend_load_best/.test(errors)) {
            return "whisper.cpp has no compute backend installed:\n\n```\nsudo pacman -S ggml-cpu\n```\n\n`whisper-cpp` depends only on base `ggml`, which ships no backend of its own.";
        }
        if (/failed to load model|invalid model file|not a ggml file/i.test(errors)) {
            return `The model at \`${root.modelPath}\` could not be loaded — it may be incomplete. Re-download it.`;
        }
        const tail = errors.trim().split("\n").slice(-3).join("\n");
        return tail.length > 0 ? `${fallback}\n\n\`\`\`\n${tail}\n\`\`\`` : fallback;
    }

    /** What went wrong online, from stt_groq.py's exit code. */
    function explainOnlineFailure(exitCode) {
        switch (exitCode) {
        case 4:
            return "Online dictation needs a Groq API key. Add one in Settings > Agent > Voice — it's free at console.groq.com/keys.";
        case 5:
            return "Your keyring is locked, so the Groq key can't be read. Unlock it and try again.";
        case 6:
            return "Groq refused the API key. Paste a new one in Settings > Agent > Voice.";
        case 7:
            return "Groq's free limit is used up for now. Try again in a minute, or switch dictation to this computer.";
        }
        const reason = (transcriberErrors.text ?? "").trim().split("\n").slice(-1)[0] ?? "";
        return reason.length > 0 ? `Online dictation failed: ${reason}` : `Online dictation failed (exit ${exitCode}).`;
    }

    /** Strips whisper's own markers, and anything that is plainly not speech. */
    function cleanTranscript(raw) {
        return raw
            .split("\n")
            .map(line => line.trim())
            .filter(line => line.length > 0
                // whisper markers such as [BLANK_AUDIO]
                && !/^[\[(].*[\])]$/.test(line)
                // Crash output must never be mistaken for dictation
                && !/^#\d+\s|0x[0-9a-f]{8,}|GGML_ASSERT|ggml_backend|libggml|in \?\? \(\)/.test(line))
            .join(" ")
            .trim();
    }

    function downloadModel() {
        if (root.downloading || root.modelUrl.length === 0) return;
        root.downloading = true;
        const dest = CF.FileUtils.trimFileProtocol(root.modelPath);
        // Downloaded to .part and moved into place, so an interrupted transfer can never
        // leave a truncated file that whisper would fail to load.
        downloader.command = ["bash", "-c",
            'mkdir -p "$(dirname "$1")" && curl -sSL --fail -C - -o "$1.part" "$2" && mv -f "$1.part" "$1"',
            "bash", dest, root.modelUrl];
        downloader.running = true;
        root.failed(`Downloading the voice model once (${root.modelUrl.split("/").pop()}). You'll get a message when it's ready.`);
    }

    property Process downloader: Process {
        id: downloader
        onExited: exitCode => {
            root.downloading = false;
            if (exitCode === 0) {
                root.modelReady = true;
                root.modelDownloaded();
            } else {
                root.failed(`Could not download the voice model (exit ${exitCode}). Check the connection, or set a model path manually.`);
            }
        }
    }

    function setupHint() {
        if (root.binary.length === 0) {
            return "Voice input needs whisper.cpp:\n\n```\nsudo pacman -S whisper-cpp\n```";
        }
        if (!root.modelReady) {
            return `No Whisper model at \`${root.modelPath}\`.\n\nDownload one:\n\n\`\`\`\ncurl -L --create-dirs -o '${root.modelPath}' https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny.bin\n\`\`\``;
        }
        return "Voice input is unavailable.";
    }

    /* ---------- Capability detection --------------------------------------- */

    property Process binaryProbe: Process {
        command: ["bash", "-c", "command -v whisper-cli || command -v whisper-cpp || command -v whisper || true"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.binary = this.text.trim().split("\n")[0] ?? ""
        }
    }

    property Process modelProbe: Process {
        command: ["sh", "-c",
            '[ -z "$1" ] || [ -z "$2" ] || [ -e "$2" ] || [ ! -d "$1" ] || { mkdir -p "${2%/*}" && mv "$1" "$2" && rmdir "${1%/*}" 2>/dev/null; }; test -s "$3"',
            "sh", root.legacyModelDir, root.modelDir, CF.FileUtils.trimFileProtocol(root.modelPath)]
        onExited: exitCode => root.modelReady = (exitCode === 0)
    }

    onModelPathChanged: if (root.modelPath.length > 0) modelProbe.running = true

    /* ---------- Record, then transcribe ------------------------------------ */

    property Process recorder: Process {
        id: recorder

        // pw-record exits non-zero when stopped by a signal, which is the normal path
        // here, so the recording is judged by whether a usable file exists.
        onExited: {
            if (root.cancelled) {
                root.cancelled = false;
                root.discardAudio(root.wavPath);
                return;
            }
            root.transcribeRecording();
        }
    }

    function transcribeRecording(path) {
        transcriber.start((path && path.length > 0) ? path : root.wavPath);
    }

    /*
     * The recording has served its purpose the moment it has been read. Deleted on
     * every path, including the failures - a transcript that could not be read is
     * not a reason to keep the audio lying in /tmp until the next reboot, and
     * re-recording costs a sentence.
     */
    function discardAudio(path) {
        if (!path || path.length === 0) return;
        Quickshell.execDetached(["rm", "-f", path]);
    }

    property Process transcriber: Process {
        id: transcriber

        // Which file this run is reading, so it can be shredded afterwards.
        property string audioPath: ""

        function start(path) {
            root.transcribing = true;
            const audio = (path && path.length > 0) ? path : root.wavPath;
            transcriber.audioPath = audio;
            const model = CF.FileUtils.trimFileProtocol(root.modelPath);
            // -nt drops timestamps, -np drops progress chatter, so stdout is just text.
            // Whisper continues the prompt's style, so a prompt ending mid-sentence
            // returns a lowercase, unpunctuated transcript.
            const hint = root.prompt.trim();
            const terminated = hint.length === 0 || /[.!?]$/.test(hint) ? hint : `${hint}.`;
            if (root.online) {
                // Groq's Whisper takes the same prompt, so the vocabulary carries over.
                transcriber.command = ["python3", root.groqScript, audio, root.language, terminated];
                transcriber.running = true;
                return;
            }
            let bias = "";
            if (terminated.length > 0) {
                bias = ` --prompt '${CF.StringUtils.shellSingleQuoteEscape(terminated)}' --carry-initial-prompt`;
            }
            /*
             * No --audio-ctx here, deliberately.
             *
             * Shrinking the context does cut encoder time proportionally - the
             * encoder always runs over a padded 30s window, so most of a short
             * clip's cost is silence. But it is not a lossless crop: the encoder
             * was only ever trained at the full 1500-position context, and running
             * it shorter hands the decoder an off-distribution embedding. Whisper's
             * failure mode there is not garbled text, it is fluent invented text -
             * a 2.5s "Hello sir, what are you doing today?" came back as a
             * confident unrelated sentence, and did so identically on every model
             * size, because the damage is upstream of the decoder.
             *
             * Latency is worth less than a transcript that says what was said.
             */
            transcriber.command = ["bash", "-c",
                `[ -s '${audio}' ] || exit 3; ` +
                `'${root.binary}' -m '${model}' -f '${audio}' -l '${root.language}' -t ${root.threads}${bias} -nt -np`];
            transcriber.running = true;
        }

        stderr: StdioCollector {
            id: transcriberErrors
        }

        stdout: StdioCollector {
            id: transcriptCollector
        }

        // The result is decided here, not in onStreamFinished, because only here is the
        // exit status known. ggml_abort prints a GDB backtrace to STDOUT before dying, so
        // treating stdout as a transcript regardless of success typed a stack trace into
        // the message box.
        onExited: exitCode => {
            root.transcribing = false;

            root.discardAudio(transcriber.audioPath);
            transcriber.audioPath = "";

            if (exitCode === 3) {
                root.failed("Nothing was recorded. Is an input device active?");
                return;
            }
            if (exitCode !== 0) {
                root.failed(root.online ? root.explainOnlineFailure(exitCode) : root.explainFailure(`Transcription failed (exit ${exitCode}).`));
                return;
            }

            const text = root.cleanTranscript(transcriptCollector.text ?? "");
            if (text.length === 0) {
                const quiet = "Didn't catch anything — try again a bit closer to the mic.";
                root.failed(root.online ? quiet : root.explainFailure(quiet));
                return;
            }
            root.transcribed(text);
        }
    }
}

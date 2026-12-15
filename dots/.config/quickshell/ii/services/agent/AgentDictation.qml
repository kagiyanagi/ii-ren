import qs.modules.common
import qs.modules.common.functions
import Quickshell
import QtQuick

/**
 * Dictation: the mic button and Super+Shift+B record with pw-record and transcribe
 * with whisper.cpp, or online with Groq if the user chose that. Settings > Agent
 * picks which, and the local model. A recorder subprocess owned here is what makes
 * stop really close the device: a held mic drags a Bluetooth headset down to HSP.
 */
Scope {
    id: root

    signal transcribed(string text)
    signal failed(string reason)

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
    readonly property string sttModelDir: FileUtils.trimFileProtocol(`${Directories.home}/.local/share/ii-ren/models`)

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

    property SpeechToText speech: SpeechToText {
        engine: Config.options.agent.sttEngine
        modelPath: root.sttModel
        modelUrl: root.sttModelUrl
        // Where models were fetched while the agent was called Conduit.
        legacyModelDir: FileUtils.trimFileProtocol(`${Directories.home}/.local/share/vynx-conduit/models`)
        modelDir: root.sttModelDir
        language: Config.options.agent.sttLanguage
        prompt: Config.options.agent.sttPrompt
        source: Config.options.agent.sttSource

        onModelDownloaded: console.log("[Agent] dictation voice model ready:", root.sttQuality)
        onTranscribed: text => root.transcribed(text)
        onFailed: reason => root.failed(reason)
    }

    readonly property bool available: root.speech.available || root.speech.downloading
    // whisper.cpp is on this machine at all, or dictation is online; the mic is
    // offered only then.
    readonly property bool installed: root.speech.online || root.speech.binary.length > 0
    readonly property string voiceState: root.speech.recording ? "listening" : root.speech.transcribing ? "transcribing" : "idle"
    readonly property bool dictating: root.voiceState !== "idle"

    function start(): void {
        root.speech.startRecording();
    }

    /** Stop the capture and transcribe what was said. */
    function stop(): void {
        root.speech.stopRecording();
    }

    /** Drop what is being recorded without transcribing it. */
    function cancel(): void {
        root.speech.cancelRecording();
    }

    function toggle(): void {
        // Mid-transcription there is nothing useful to toggle; let it land.
        if (root.voiceState === "transcribing")
            return;
        if (root.voiceState === "listening")
            root.stop();
        else
            root.start();
    }
}

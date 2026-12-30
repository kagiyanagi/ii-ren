import QtQuick
import qs
import qs.services
import qs.modules.common

/**
 * What stands between the user and their text, and what fixes it: a model to download, a key
 * to add, a muted microphone, a recording that could not be transcribed. Shown by the tab's
 * SpeechNotice and by the dictation pill.
 */
QtObject {
    id: root

    readonly property var mode: SpeechToText.current
    readonly property string code: SpeechToText.errorCode
    readonly property bool downloading: SpeechToText.downloading === SpeechToText.mode
    readonly property bool downloadFailed: SpeechToText.downloadFailed === SpeechToText.mode
    /** The first mode that would work right now without the internet. */
    readonly property var localMode: SpeechToText.modes.find(entry => !entry.online && SpeechToText.modeReady(entry)) ?? null

    /** { symbol, title, detail, actions: [{ symbol, label, run }], serious } or null. */
    readonly property var notice: {
        const again = { symbol: "refresh", label: Translation.tr("Check again"), run: () => SpeechToText.refresh() };
        if (SpeechToText.busy)
            return null;
        if (root.downloading)
            return {
                symbol: "download", title: Translation.tr("Downloading %1").arg(root.mode.name),
                detail: Translation.tr("It goes on when you close this"),
                actions: [{ symbol: "close", label: Translation.tr("Cancel"), run: () => SpeechToText.cancelDownload() }]
            };
        switch (SpeechToText.problem) {
        case "recorder":
            return { symbol: "mic_off", title: Translation.tr("There is nothing to record with"),
                detail: Translation.tr("Install PipeWire's tools (pw-record)"), actions: [again] };
        case "whisper":
            return { symbol: "deployed_code", title: Translation.tr("%1 needs whisper.cpp").arg(root.mode.name),
                detail: Translation.tr("Install the whisper-cpp package, or choose another mode"), actions: [again] };
        case "keyring":
            return { symbol: "lock", title: Translation.tr("Your keyring is locked"),
                detail: Translation.tr("The Groq key is in it. Unlock it, then check again"), actions: [again] };
        case "key":
            return { symbol: "key", title: Translation.tr("Groq needs an API key"),
                detail: Translation.tr("A free one from console.groq.com is enough"),
                actions: [{ symbol: "add", label: Translation.tr("Add key"), run: () => GlobalStates.openSettingsPage("speechToText") }] };
        case "model":
            return {
                symbol: root.downloadFailed ? "error" : "download",
                title: root.downloadFailed ? SpeechToText.downloadError : Translation.tr("%1 isn't on this computer yet").arg(root.mode.name),
                detail: root.downloadFailed ? Translation.tr("It continues where it stopped")
                    : Translation.tr("%1, once. After that it works without the internet").arg(root.mode.size),
                actions: SpeechToText.downloading.length > 0 ? [] : [{
                    symbol: "download", label: root.downloadFailed ? Translation.tr("Try again") : Translation.tr("Download"),
                    run: () => SpeechToText.download(SpeechToText.mode)
                }]
            };
        }
        if (root.code.length > 0) {
            const actions = [];
            const isFile = SpeechToText.file.length > 0;
            const waiting = SpeechToText.waitingFiles.length;
            if (SpeechToText.canRetry)
                actions.push({ symbol: "refresh", label: Translation.tr("Try again"), run: () => SpeechToText.retry() });
            if (SpeechToText.recordingKept && root.mode.online && root.localMode)
                actions.push({ symbol: "computer", label: Translation.tr("Use %1").arg(root.localMode.name), run: () => {
                    Config.options.speechToText.mode = root.localMode.id;
                    SpeechToText.retry();
                } });
            if (isFile && waiting > 0)
                actions.push({ symbol: "skip_next", label: Translation.tr("Next file"), run: () => SpeechToText.skipFile() });
            if (root.code === "key-refused")
                actions.push({ symbol: "key", label: Translation.tr("Change key"), run: () => GlobalStates.openSettingsPage("speechToText") });
            if (SpeechToText.muted && !isFile)
                actions.push({ symbol: "mic", label: Translation.tr("Unmute"), run: () => SpeechToText.unmute() });
            return {
                symbol: root.code === "muted" || root.code === "microphone" ? "mic_off" : root.code === "offline" ? "cloud_off" : "info",
                title: SpeechToText.errorText,
                detail: isFile ? (waiting === 1 ? Translation.tr("1 more file is waiting") : waiting > 1 ? Translation.tr("%1 more files are waiting").arg(waiting) : "")
                    : SpeechToText.recordingKept ? Translation.tr("Your recording is kept until you record again") : "",
                actions: actions,
                serious: ["microphone", "engine", "key-refused"].includes(root.code)
            };
        }
        if (SpeechToText.muted)
            return { symbol: "mic_off", title: Translation.tr("%1 is muted").arg(Audio.friendlyDeviceName(SpeechToText.microphone)),
                detail: "", actions: [{ symbol: "mic", label: Translation.tr("Unmute"), run: () => SpeechToText.unmute() }] };
        return null;
    }
}

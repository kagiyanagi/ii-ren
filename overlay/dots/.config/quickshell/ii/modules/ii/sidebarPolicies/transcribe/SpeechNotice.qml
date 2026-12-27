pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.usage.limits

/**
 * What stands between the user and their text, and the button that fixes it: a model to
 * download, a key to add, a muted microphone, a recording that could not be transcribed.
 */
Rectangle {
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
                detail: Translation.tr("You can close the sidebar, it goes on"),
                actions: [{ symbol: "close", label: Translation.tr("Cancel"), run: () => SpeechToText.cancelDownload() }]
            };
        switch (SpeechToText.problem) {
        case "recorder":
            return { symbol: "mic_off", title: Translation.tr("There is nothing to record with"),
                detail: Translation.tr("Install PipeWire's tools (pw-record)"), actions: [again] };
        case "whisper":
            return { symbol: "deployed_code", title: Translation.tr("%1 needs whisper.cpp").arg(root.mode.name),
                detail: Translation.tr("Install the whisper-cpp package, or choose another mode above"), actions: [again] };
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
            if (SpeechToText.recordingKept)
                actions.push({ symbol: "refresh", label: Translation.tr("Try again"), run: () => SpeechToText.retry() });
            if (SpeechToText.recordingKept && root.mode.online && root.localMode)
                actions.push({ symbol: "computer", label: Translation.tr("Use %1").arg(root.localMode.name), run: () => {
                    Config.options.speechToText.mode = root.localMode.id;
                    SpeechToText.retry();
                } });
            if (root.code === "key-refused")
                actions.push({ symbol: "key", label: Translation.tr("Change key"), run: () => GlobalStates.openSettingsPage("speechToText") });
            if (SpeechToText.muted)
                actions.push({ symbol: "mic", label: Translation.tr("Unmute"), run: () => SpeechToText.unmute() });
            return {
                symbol: root.code === "muted" || root.code === "microphone" ? "mic_off" : root.code === "offline" ? "cloud_off" : "info",
                title: SpeechToText.errorText,
                detail: SpeechToText.recordingKept ? Translation.tr("Your recording is kept until you record again") : "",
                actions: actions,
                serious: ["microphone", "engine", "key-refused"].includes(root.code)
            };
        }
        if (SpeechToText.muted)
            return { symbol: "mic_off", title: Translation.tr("%1 is muted").arg(Audio.friendlyDeviceName(SpeechToText.microphone)),
                detail: "", actions: [{ symbol: "mic", label: Translation.tr("Unmute"), run: () => SpeechToText.unmute() }] };
        return null;
    }

    readonly property bool wanted: root.notice !== null
    readonly property color colContent: root.shownNotice?.serious ? ClockStyle.colOnErrorContainer : ClockStyle.colOnSecondaryContainer

    // The last notice stays readable while the card leaves.
    property var shownNotice: null
    onNoticeChanged: if (root.notice) root.shownNotice = root.notice

    visible: opacity > 0
    opacity: root.wanted ? 1 : 0
    Behavior on opacity {
        enabled: !ClockStyle.reducedMotion
        animation: ClockStyle.motionFast.numberAnimation.createObject(this)
    }

    implicitHeight: column.implicitHeight + ClockStyle.gapLarge * 2
    radius: ClockStyle.radiusCard
    color: root.shownNotice?.serious ? ClockStyle.colErrorContainer : ClockStyle.colSecondaryContainer

    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: ClockStyle.cardPadding
            rightMargin: ClockStyle.cardPadding
        }
        spacing: ClockStyle.gap

        RowLayout {
            Layout.fillWidth: true
            spacing: ClockStyle.gap

            MaterialSymbol {
                Layout.alignment: Qt.AlignTop
                text: root.shownNotice?.symbol ?? ""
                iconSize: ClockStyle.iconNormal
                fill: 1
                color: root.colContent
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: root.shownNotice?.title ?? ""
                    font.pixelSize: ClockStyle.textNormal
                    font.weight: Font.DemiBold
                    color: root.colContent
                    wrapMode: Text.Wrap
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.shownNotice?.detail ?? ""
                    font.pixelSize: ClockStyle.textSmall
                    color: root.colContent
                    opacity: 0.8
                    wrapMode: Text.Wrap
                }
            }
        }

        StyledProgressBar {
            Layout.fillWidth: true
            visible: root.downloading
            value: SpeechToText.downloadProgress
            trackColor: Qt.alpha(root.colContent, 0.16)
        }

        Flow {
            Layout.fillWidth: true
            visible: (root.shownNotice?.actions.length ?? 0) > 0
            spacing: ClockStyle.gapSmall

            Repeater {
                model: root.shownNotice?.actions ?? []

                LimitsTintButton {
                    required property var modelData
                    height_: ClockStyle.chipHeight
                    symbol: modelData.symbol
                    label: modelData.label
                    colContent: root.colContent
                    onClicked: modelData.run()
                }
            }
        }
    }
}

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * The recorder at the bottom of the tab: the level tape, the microphone button, and one line
 * that says what is going on. Beside the button are the two choices, which microphone and
 * which mode; while it records, "discard" and "pause" take their places.
 */
Rectangle {
    id: root

    property alias button: micButton
    property bool shown: true

    signal microphoneRequested()
    signal modeRequested()

    readonly property bool active: SpeechToText.busy
    /** A file is being transcribed: its progress stands where the tape is. */
    readonly property bool onFile: root.active && SpeechToText.file.length > 0
    readonly property bool recording: SpeechToText.state === "recording"
    readonly property bool paused: SpeechToText.state === "paused"
    readonly property color colContent: root.active ? ClockStyle.colOnSecondaryContainer : ClockStyle.colOnSurface

    function clock(seconds: int): string {
        const pad = value => String(value).padStart(2, "0");
        return `${Math.floor(seconds / 60)}:${pad(seconds % 60)}`;
    }

    readonly property string status: {
        if (root.onFile)
            return SpeechToText.reading ? Translation.tr("Taking the sound out…")
                : SpeechToText.current.online ? Translation.tr("Groq is writing it down…") : Translation.tr("Writing it down…");
        if (SpeechToText.state === "idle" && SpeechToText.waitingFiles.length > 0)
            return Translation.tr("Your file starts once this is set up");
        switch (SpeechToText.state) {
        case "starting": return Translation.tr("Getting the microphone…");
        case "recording": return SpeechToText.dictating ? Translation.tr("Dictating into the window you're in") : SpeechToText.live ? Translation.tr("Writing where your cursor is") : Translation.tr("Listening. Press again when you're done");
        case "paused": return Translation.tr("Paused. The microphone is off");
        case "transcribing": return SpeechToText.current.online ? Translation.tr("Groq is writing it down…") : Translation.tr("Writing it down…");
        }
        return SpeechToText.problem.length > 0 ? Translation.tr("One thing to set up first") : Translation.tr("Press and start talking");
    }

    implicitHeight: column.implicitHeight + ClockStyle.gapLarge * 2
    radius: ClockStyle.radiusCard
    color: root.active ? ClockStyle.colSecondaryContainer : ClockStyle.colSurfaceHigh
    Behavior on color {
        animation: ClockStyle.motionFast.colorAnimation.createObject(this)
    }

    onActiveChanged: tape.rest()

    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: ClockStyle.gapLarge
        }
        spacing: ClockStyle.gap

        LevelTape {
            id: tape
            Layout.fillWidth: true
            live: root.recording && root.shown
            color: root.colContent
            colBehind: root.color
            covered: root.onFile
            inset: root.active ? time.width + ClockStyle.gapSmall : 0

            StyledText {
                id: time
                anchors.verticalCenter: parent.verticalCenter
                text: root.clock(SpeechToText.seconds)
                font.family: ClockStyle.fontNumbers
                font.variableAxes: ClockStyle.axesDigits
                font.pixelSize: ClockStyle.textTitle
                color: root.colContent
                visible: !root.onFile
                opacity: root.active ? 1 : 0
                Behavior on opacity {
                    animation: ClockStyle.motionFast.numberAnimation.createObject(this)
                }
            }

            Loader {
                anchors.fill: parent
                active: root.onFile
                sourceComponent: FileProgress {
                    colContent: root.colContent
                    shown: root.shown
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 0

            Item {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: left.implicitHeight

                DockControl {
                    id: left
                    anchors.centerIn: parent
                    width: Math.min(parent.width - ClockStyle.gapSmall, implicitWidth)
                    colContent: root.colContent
                    symbol: root.onFile ? "close" : root.active ? "delete" : "settings_voice"
                    label: root.onFile ? Translation.tr("Stop") : root.active ? Translation.tr("Discard")
                        : SpeechToText.microphone ? Audio.friendlyDeviceName(SpeechToText.microphone) : Translation.tr("No microphone")
                    tip: root.onFile ? Translation.tr("Stop, and keep what is written (Esc)") : root.active ? Translation.tr("Discard (Esc)") : Translation.tr("Choose the microphone")
                    onClicked: root.active ? SpeechToText.cancel() : root.microphoneRequested()
                }
            }

            MicButton {
                id: micButton
                shown: root.shown
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: mode.implicitHeight

                DockControl {
                    id: mode
                    anchors.centerIn: parent
                    width: Math.min(parent.width - ClockStyle.gapSmall, implicitWidth)
                    colContent: root.colContent
                    symbol: root.paused ? "mic" : root.active && !root.onFile ? "pause" : SpeechToText.current.online ? "cloud" : "computer"
                    label: root.paused ? Translation.tr("Resume") : root.active && !root.onFile ? Translation.tr("Pause") : SpeechToText.current.name
                    tip: root.paused ? Translation.tr("Go on recording") : root.active ? Translation.tr("Turn the microphone off for now")
                        : Translation.tr("Choose how it is transcribed")
                    enabled: SpeechToText.state !== "transcribing"
                    onClicked: root.active ? SpeechToText.togglePause() : root.modeRequested()
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.status
            font.pixelSize: ClockStyle.textNormal
            color: root.colContent
            opacity: 0.8
            elide: Text.ElideRight
        }
    }
}

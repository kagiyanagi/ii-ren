import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * The recorder at the bottom of the tab: the level tape, the microphone button, and one line
 * that says what is going on. Beside the button are the two choices, which microphone and
 * which mode; while it records, "discard" and the time take their places.
 */
Rectangle {
    id: root

    property alias button: micButton
    property bool shown: true
    readonly property int controlWidth: 136

    signal microphoneRequested()
    signal modeRequested()

    readonly property bool active: SpeechToText.busy
    readonly property bool recording: SpeechToText.state === "recording"
    readonly property color colContent: root.active ? ClockStyle.colOnSecondaryContainer : ClockStyle.colOnSurface

    function clock(seconds: int): string {
        const pad = value => String(value).padStart(2, "0");
        return `${Math.floor(seconds / 60)}:${pad(seconds % 60)}`;
    }

    readonly property string status: {
        switch (SpeechToText.state) {
        case "starting": return Translation.tr("Getting the microphone…");
        case "recording": return Translation.tr("Listening. Press again when you're done");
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

    onRecordingChanged: if (root.recording) tape.rest()
    Connections {
        target: SpeechToText
        function onBusyChanged(): void {
            if (!SpeechToText.busy)
                tape.rest();
        }
    }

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
            opacity: SpeechToText.state === "transcribing" ? 0.4 : 1
            Behavior on opacity {
                animation: ClockStyle.motionFast.numberAnimation.createObject(this)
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
                    width: Math.min(parent.width - ClockStyle.gapSmall, root.controlWidth)
                    colContent: root.colContent
                    symbol: root.active ? "delete" : "settings_voice"
                    label: root.active ? Translation.tr("Discard")
                        : SpeechToText.microphone ? Audio.friendlyDeviceName(SpeechToText.microphone) : Translation.tr("No microphone")
                    tip: root.active ? Translation.tr("Discard (Esc)") : Translation.tr("Choose the microphone")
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
                    width: Math.min(parent.width - ClockStyle.gapSmall, root.controlWidth)
                    colContent: root.colContent
                    symbol: SpeechToText.current.online ? "cloud" : "computer"
                    label: SpeechToText.current.name
                    tip: Translation.tr("Choose how it is transcribed")
                    enabled: !root.active
                    visible: opacity > 0
                    opacity: root.active ? 0 : 1
                    onClicked: root.modeRequested()
                }

                StyledText {
                    id: time
                    anchors.centerIn: parent
                    text: root.clock(SpeechToText.seconds)
                    font.family: ClockStyle.fontNumbers
                    font.variableAxes: ClockStyle.axesDigits
                    font.pixelSize: ClockStyle.textTitle
                    color: root.colContent
                    opacity: root.active ? 1 : 0
                    Behavior on opacity {
                        animation: ClockStyle.motionFast.numberAnimation.createObject(this)
                    }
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

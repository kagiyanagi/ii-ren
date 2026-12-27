import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * The recorder at the bottom of the tab: the level tape, the microphone button between
 * "discard" and the time, and one line that says what is going on. Everything keeps its
 * place in every state, so nothing moves under the pointer.
 */
Rectangle {
    id: root

    property alias button: micButton
    property bool shown: true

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
                implicitHeight: discard.implicitHeight

                ClockCardAction {
                    id: discard
                    anchors.centerIn: parent
                    implicitWidth: ClockStyle.buttonHeight
                    implicitHeight: ClockStyle.buttonHeight
                    buttonRadius: ClockStyle.pill(ClockStyle.buttonHeight)
                    buttonRadiusPressed: ClockStyle.radiusSmall
                    symbol: "delete"
                    tip: Translation.tr("Discard (Esc)")
                    colContent: root.colContent
                    enabled: root.active
                    visible: opacity > 0
                    opacity: root.active ? 1 : 0
                    onClicked: SpeechToText.cancel()
                }
            }

            MicButton {
                id: micButton
                shown: root.shown
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: time.implicitHeight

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

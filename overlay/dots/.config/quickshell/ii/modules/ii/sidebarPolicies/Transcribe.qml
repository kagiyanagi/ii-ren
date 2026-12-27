pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.transcribe
import qs.modules.ii.sidebarPolicies.translator

/**
 * Transcribe tab: press the microphone, talk, press again, and the text is there to correct
 * and copy. SpeechToText does the work, and goes on with it while the sidebar is closed.
 */
Item {
    id: root

    /** "", "microphone" or "mode": the list that is open. */
    property string sheet: ""
    readonly property bool shown: root.visible && GlobalStates.sidebarLeftOpen

    onFocusChanged: focus => {
        if (focus)
            dock.button.forceActiveFocus();
    }

    // A key saved or a model removed elsewhere shows when the tab is looked at again.
    onShownChanged: if (root.shown) SpeechToText.refresh()

    Keys.onEscapePressed: event => {
        event.accepted = SpeechToText.busy;
        if (SpeechToText.busy)
            SpeechToText.cancel();
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: Appearance.rounding.small
        }
        spacing: ClockStyle.gapSmall

        RowLayout {
            id: tiles
            Layout.fillWidth: true
            Layout.fillHeight: false
            spacing: ClockStyle.gapSmall
            // The recording under way keeps the microphone it was started with.
            enabled: !SpeechToText.busy

            TranslatorLanguageTile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.minimumWidth: 0
                caption: Translation.tr("Microphone")
                language: SpeechToText.microphone ? Audio.friendlyDeviceName(SpeechToText.microphone) : Translation.tr("None connected")
                onClicked: root.sheet = "microphone"
            }
            TranslatorLanguageTile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.minimumWidth: 0
                caption: SpeechToText.current.online ? Translation.tr("Online") : Translation.tr("On this computer")
                language: SpeechToText.current.name
                onClicked: root.sheet = "mode"
            }
        }

        TranscriptCard {
            id: transcript
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        SpeechNotice {
            Layout.fillWidth: true
        }

        RecorderDock {
            id: dock
            Layout.fillWidth: true
            shown: root.shown
        }
    }

    StaggeredEntrance { target: tiles; index: 0; step: ClockStyle.staggerStep }
    StaggeredEntrance { target: transcript; index: 1; step: ClockStyle.staggerStep }
    StaggeredEntrance { target: dock; index: 2; step: ClockStyle.staggerStep }

    Loader {
        anchors.fill: parent
        active: root.sheet.length > 0
        sourceComponent: root.sheet === "microphone" ? microphones : modes
    }

    function closed(): void {
        root.sheet = "";
        dock.button.forceActiveFocus();
    }

    Component {
        id: microphones
        TranscribeSheet {
            id: microphoneSheet
            title: Translation.tr("Microphone")
            onDismissed: root.closed()

            SpeechMicrophoneList {
                Layout.fillWidth: true
                onPicked: name => {
                    Config.options.speechToText.microphone = name;
                    microphoneSheet.leave();
                }
            }
        }
    }

    Component {
        id: modes
        TranscribeSheet {
            id: modeSheet
            title: Translation.tr("Mode")
            onDismissed: root.closed()

            SpeechModeList {
                Layout.fillWidth: true
                onPicked: id => {
                    Config.options.speechToText.mode = id;
                    modeSheet.leave();
                }
            }
        }
    }
}

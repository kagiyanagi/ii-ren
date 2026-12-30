pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.transcribe

/**
 * Transcribe tab: press the microphone and talk, and the text goes in where the cursor is, to
 * correct and copy at any time. SpeechToText does the work, and goes on with it while the sidebar is closed.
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

    Binding {
        target: SpeechToText
        property: "tabFocused"
        value: root.shown && Qt.application.state === Qt.ApplicationActive
    }
    Component.onDestruction: SpeechToText.tabFocused = false

    // From the text Esc only leaves the text: there it must not throw a recording away.
    Keys.onEscapePressed: event => {
        event.accepted = SpeechToText.busy;
        if (!SpeechToText.busy)
            return;
        if (transcript.textArea.activeFocus)
            dock.button.forceActiveFocus();
        else
            SpeechToText.cancel();
    }

    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Space || !(event.modifiers & Qt.ControlModifier))
            return;
        SpeechToText.toggle();
        event.accepted = true;
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: Appearance.rounding.small
        }
        spacing: ClockStyle.gapSmall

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
            onMicrophoneRequested: root.sheet = "microphone"
            onModeRequested: root.sheet = "mode"
        }
    }

    StaggeredEntrance { target: transcript; index: 0; step: ClockStyle.staggerStep }
    StaggeredEntrance { target: dock; index: 1; step: ClockStyle.staggerStep }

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

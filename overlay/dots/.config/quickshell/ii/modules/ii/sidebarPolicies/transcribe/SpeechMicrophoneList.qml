pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.ii.clock.components

/** Which microphone records: the system's default, whichever that is at the time, or one. */
ColumnLayout {
    id: root

    readonly property string chosen: Config.options.speechToText.microphone
    readonly property bool absent: root.chosen.length > 0 && !SpeechToText.chosenMicrophone

    signal picked(string name)

    spacing: ClockStyle.gapTiny / 2

    SpeechChoiceRow {
        first: true
        symbol: "settings_voice"
        title: Translation.tr("System default")
        summary: Audio.source ? Audio.friendlyDeviceName(Audio.source) : Translation.tr("No microphone is connected")
        chosen: root.chosen.length === 0
        onClicked: root.picked("")
    }

    Repeater {
        id: devices
        model: Audio.inputDevices

        SpeechChoiceRow {
            required property var modelData
            required property int index
            last: index === devices.count - 1 && !root.absent
            symbol: "mic"
            title: Audio.friendlyDeviceName(modelData)
            summary: modelData.description !== title ? modelData.description : ""
            chosen: root.chosen === modelData.name
            onClicked: root.picked(modelData.name)
        }
    }

    SpeechChoiceRow {
        visible: root.absent
        last: true
        symbol: "mic_off"
        title: Translation.tr("Your chosen microphone")
        summary: Translation.tr("Not connected. The system default records until it is back")
        chosen: true
        onClicked: root.picked(root.chosen)
    }
}

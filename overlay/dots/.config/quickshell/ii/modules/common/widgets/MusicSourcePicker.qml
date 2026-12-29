import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common

/** What music recognition listens to, as the settings pages show it. */
ContentSubsection {
    title: Translation.tr("Recognize music from")
    icon: "hearing"
    Layout.fillWidth: true

    ConfigSelectionArray {
        currentValue: Config.options.musicRecognition.source
        onSelected: newValue => SongRec.toggleMonitorSource(newValue === "input"
            ? SongRec.MonitorSource.Input : SongRec.MonitorSource.Monitor)
        options: [
            { displayName: Translation.tr("System sound"), icon: "computer", value: "monitor" },
            { displayName: Translation.tr("Microphone"), icon: "mic", value: "input" }
        ]
    }
}

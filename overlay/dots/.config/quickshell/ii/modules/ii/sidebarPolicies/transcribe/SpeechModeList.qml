pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * The ways to transcribe, in two groups: on this computer and online. Shared by the tab's
 * sheet and the settings page, where `manage` adds downloading and removing the models.
 */
ColumnLayout {
    id: root

    property bool manage: false

    signal picked(string id)

    spacing: ClockStyle.gapTiny / 2

    component Heading: StyledText {
        Layout.leftMargin: ClockStyle.gapLarge
        Layout.topMargin: ClockStyle.gapSmall
        Layout.bottomMargin: ClockStyle.gapTiny
        font.pixelSize: ClockStyle.textNormal
        font.weight: Font.DemiBold
        color: ClockStyle.colPrimary
    }

    component Modes: Repeater {
        id: group
        required property bool online
        model: SpeechToText.modes.filter(entry => entry.online === group.online)

        SpeechChoiceRow {
            id: row
            required property var modelData
            required property int index
            readonly property bool here: SpeechToText.readyModels.includes(row.modelData.id)
            readonly property bool loading: SpeechToText.downloading === row.modelData.id
            readonly property bool failed: SpeechToText.downloadFailed === row.modelData.id

            first: row.index === 0
            last: row.index === group.count - 1
            symbol: row.modelData.online ? "cloud" : "computer"
            title: row.modelData.name
            summary: row.failed ? SpeechToText.downloadError : row.modelData.summary
            note: row.modelData.online ? (SpeechToText.groqKey === "saved" ? "" : Translation.tr("Needs a key"))
                : row.loading ? Translation.tr("%1%").arg(Math.floor(SpeechToText.downloadProgress * 100))
                : row.here ? (root.manage ? row.modelData.size : "") : row.modelData.size
            chosen: SpeechToText.mode === row.modelData.id
            onClicked: root.picked(row.modelData.id)

            ClockCardAction {
                visible: root.manage && !row.modelData.online
                enabled: row.loading || SpeechToText.downloading.length === 0 && !(row.here && SpeechToText.busy)
                // Removing asks for a second press; leaving the button takes the question back.
                property bool sure: false
                onHoveredChanged: if (!hovered) sure = false
                danger: sure && row.here
                symbol: row.loading ? "close" : row.here ? (sure ? "delete_forever" : "delete") : "download"
                tip: row.loading ? Translation.tr("Cancel the download")
                    : row.here && sure ? Translation.tr("Press again to remove")
                    : row.here ? Translation.tr("Remove from this computer") : Translation.tr("Download")
                colContent: row.colContent
                onClicked: {
                    if (row.loading)
                        SpeechToText.cancelDownload();
                    else if (row.here && !sure)
                        sure = true;
                    else if (row.here)
                        SpeechToText.removeModel(row.modelData.id);
                    else
                        SpeechToText.download(row.modelData.id);
                }
            }

            below: StyledProgressBar {
                Layout.fillWidth: true
                visible: row.loading
                value: SpeechToText.downloadProgress
                trackColor: Qt.alpha(row.colContent, 0.16)
            }
        }
    }

    Heading {
        text: Translation.tr("On this computer")
    }
    Modes {
        online: false
    }
    Heading {
        text: Translation.tr("Online, with your Groq key")
    }
    Modes {
        online: true
    }
}

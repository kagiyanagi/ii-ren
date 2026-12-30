pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/** The dock's line for a file: its name, how far it is, and its place among several. */
ColumnLayout {
    id: root

    property color colContent: ClockStyle.colOnSecondaryContainer
    property bool shown: true
    readonly property bool measured: SpeechToText.progress >= 0

    spacing: ClockStyle.gapSmall

    RowLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        spacing: ClockStyle.gapSmall

        MaterialSymbol {
            text: /\.(mp4|m4v|mkv|webm|mov|avi|mpe?g|3gp|ts|wmv|flv)$/i.test(SpeechToText.file) ? "movie" : "audio_file"
            iconSize: ClockStyle.iconNormal
            fill: 1
            color: root.colContent
        }
        StyledText {
            Layout.fillWidth: true
            text: SpeechToText.fileName
            font.pixelSize: ClockStyle.textNormal
            font.weight: Font.DemiBold
            color: root.colContent
            elide: Text.ElideMiddle
        }
        StyledText {
            text: SpeechToText.fileCount > 1 ? Translation.tr("%1 of %2").arg(SpeechToText.fileNumber).arg(SpeechToText.fileCount)
                : root.measured ? `${Math.round(SpeechToText.progress * 100)}%` : ""
            font.pixelSize: ClockStyle.textSmall
            color: root.colContent
            opacity: 0.8
        }
    }

    Loader {
        Layout.fillWidth: true
        Layout.preferredHeight: ClockStyle.gap
        sourceComponent: root.measured ? known : unknown
    }

    Component {
        id: known
        Item {
            StyledProgressBar {
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                value: SpeechToText.progress
                trackColor: Qt.alpha(root.colContent, 0.16)
            }
        }
    }
    Component {
        id: unknown
        Item {
            StyledIndeterminateProgressBar {
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                visible: root.shown
                trackColor: Qt.alpha(root.colContent, 0.16)
            }
        }
    }
}

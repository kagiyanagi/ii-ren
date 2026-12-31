pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/** One text, whole: the original over its translation, each to copy or to listen to. */
ColumnLayout {
    id: root

    property var block: null
    /** The language most of the screen is in, for engines that do not say it for each text. */
    property string spoken: ""
    readonly property string from: root.block?.language || root.spoken

    spacing: ClockStyle.gapLarge

    component Side: ColumnLayout {
        id: side
        property string text: ""
        property string language: ""
        property bool main: false
        readonly property string speechKey: `screenTranslator:${side.main}`

        Layout.fillWidth: true
        spacing: ClockStyle.gapTiny

        RowLayout {
            Layout.fillWidth: true
            spacing: ClockStyle.gapTiny
            StyledText {
                Layout.fillWidth: true
                text: side.language.length > 0 ? TranslatorService.displayName(side.language) : Translation.tr("Original")
                font.pixelSize: ClockStyle.textSmall
                font.weight: Font.DemiBold
                color: side.main ? ClockStyle.colPrimary : ClockStyle.colOnSurfaceVariant
                elide: Text.ElideRight
            }
            ClockIconButton {
                size: ClockStyle.chipHeight
                visible: side.language.length > 0
                symbol: TranslatorService.failedSpeakKey === side.speechKey ? "volume_off" : TranslatorService.isSpeaking(side.speechKey) ? "stop" : "volume_up"
                tooltip: TranslatorService.failedSpeakKey === side.speechKey ? Translation.tr("It couldn't be read aloud")
                    : TranslatorService.isSpeaking(side.speechKey) ? Translation.tr("Stop") : Translation.tr("Listen")
                onClicked: TranslatorService.speak(side.speechKey, side.text, side.language)
            }
            ClockIconButton {
                size: ClockStyle.chipHeight
                symbol: copied.running ? "check" : "content_copy"
                tooltip: Translation.tr("Copy")
                onClicked: {
                    Quickshell.clipboardText = side.text;
                    copied.restart();
                }
                Timer {
                    id: copied
                    interval: 1500
                }
            }
        }
        StyledTextArea {
            Layout.fillWidth: true
            leftPadding: 0
            rightPadding: 0
            topPadding: 0
            bottomPadding: 0
            background: null
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.Wrap
            text: side.text
            color: ClockStyle.colOnSurface
            font.pixelSize: side.main ? ClockStyle.textLarge : ClockStyle.textNormal
        }
    }

    Side {
        text: root.block?.text ?? ""
        language: root.from
    }
    Side {
        main: true
        text: root.block?.translated ?? ""
        language: ScreenTranslation.target
    }
}

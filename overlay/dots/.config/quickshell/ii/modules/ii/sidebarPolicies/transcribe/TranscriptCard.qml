import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.usage.limits

/**
 * What was said, as text that can be corrected in place. Each recording is added under the
 * one before; Clear can be undone until there is new text.
 */
Rectangle {
    id: root

    property alias textArea: area

    readonly property bool hasText: area.text.trim().length > 0
    readonly property int words: root.hasText ? area.text.trim().split(/\s+/).length : 0
    property bool copied: false

    function copy(): void {
        Quickshell.clipboardText = area.text.trim();
        root.copied = true;
        copiedTimer.restart();
    }

    color: ClockStyle.colSurfaceHigh
    radius: ClockStyle.radiusCard

    Timer {
        id: copiedTimer
        interval: 1600
        onTriggered: root.copied = false
    }

    Connections {
        target: SpeechToText
        function onTextChanged(): void {
            if (area.text === SpeechToText.text)
                return;
            area.text = SpeechToText.text;
            area.cursorPosition = area.length;
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: ClockStyle.cardPadding
            topMargin: ClockStyle.gapLarge
            bottomMargin: ClockStyle.gapLarge
        }
        spacing: ClockStyle.gap

        RowLayout {
            Layout.fillWidth: true
            spacing: ClockStyle.gap

            MaterialShapeWrappedMaterialSymbol {
                text: "notes"
                iconSize: ClockStyle.iconNormal
                padding: ClockStyle.gapSmall
                shape: MaterialShape.Shape.Circle
                color: ClockStyle.colSecondaryContainer
                colSymbol: ClockStyle.colOnSecondaryContainer
                fill: 1
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Transcript")
                    font.pixelSize: ClockStyle.textNormal
                    font.weight: Font.DemiBold
                    color: ClockStyle.colOnSurface
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    text: SpeechToText.current.online ? Translation.tr("Recordings are sent to Groq") : Translation.tr("Recordings stay on this computer")
                    font.pixelSize: ClockStyle.textSmall
                    color: ClockStyle.colSubtext
                    elide: Text.ElideRight
                }
            }

            ClockCardAction {
                symbol: "settings"
                tip: Translation.tr("Speech to text settings")
                onClicked: GlobalStates.openSettingsPage("speechToText")
            }
        }

        StyledFlickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: area.implicitHeight

            StyledTextArea {
                id: area
                width: flick.width
                height: Math.max(implicitHeight, flick.height) // a click anywhere lands in the text
                padding: 0
                leftPadding: 0 // the style sets the sides on their own
                rightPadding: 0
                text: ""
                placeholderText: Translation.tr("What you say appears here")
                placeholderTextColor: ColorUtils.applyAlpha(ClockStyle.colOnSurface, 0.45)
                wrapMode: TextEdit.Wrap
                font.pixelSize: ClockStyle.textLarge
                color: ClockStyle.colOnSurface
                background: null
                Component.onCompleted: area.text = SpeechToText.text
                onTextChanged: if (area.text !== SpeechToText.text) SpeechToText.text = area.text
                onCursorRectangleChanged: {
                    const caret = area.cursorRectangle;
                    if (caret.y < flick.contentY)
                        flick.contentY = caret.y;
                    else if (caret.y + caret.height > flick.contentY + flick.height)
                        flick.contentY = caret.y + caret.height - flick.height;
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: ClockStyle.gapSmall

            StyledText {
                Layout.fillWidth: true
                text: root.words === 1 ? Translation.tr("1 word") : root.words > 0 ? Translation.tr("%1 words").arg(root.words) : ""
                font.pixelSize: ClockStyle.textSmall
                font.weight: Font.DemiBold
                color: ClockStyle.colSubtext
                elide: Text.ElideRight
            }

            // One button in one place: what it cleared, it brings back.
            LimitsTintButton {
                readonly property bool undoes: !root.hasText && SpeechToText.cleared.length > 0
                height_: ClockStyle.chipHeight
                symbol: undoes ? "undo" : "close"
                label: undoes ? Translation.tr("Undo") : Translation.tr("Clear")
                enabled: undoes || root.hasText
                onClicked: undoes ? SpeechToText.restore() : SpeechToText.clear()
            }

            LimitsTintButton {
                height_: ClockStyle.chipHeight
                symbol: root.copied ? "check" : "content_copy"
                label: root.copied ? Translation.tr("Copied") : Translation.tr("Copy")
                enabled: root.hasText
                onClicked: root.copy()
            }
        }
    }
}

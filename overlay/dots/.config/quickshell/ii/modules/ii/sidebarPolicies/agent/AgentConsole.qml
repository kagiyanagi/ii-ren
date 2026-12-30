pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.usage.limits

/**
 * Where a `!` command runs. It has its own place and not a turn in the chat: a command that asks
 * something needs a box that stays put. The agent sees none of it unless you say so.
 */
AgentFold {
    id: root

    readonly property var runner: AgentService.runner
    readonly property bool failed: root.runner.finished && !root.runner.running && root.runner.exitCode !== 0 && !root.runner.interrupted
    property real maxOutputHeight: 220

    shown: root.runner.running || root.runner.finished
    gap: ClockStyle.gapSmall

    // A new run takes the caret: the command is usually asking something.
    readonly property bool running: root.runner.running
    onRunningChanged: {
        if (root.running)
            Qt.callLater(() => stdinField.forceActiveFocus());
        else if (stdinField.activeFocus)
            root.handBack();
    }
    signal handBack()

    Rectangle {
        width: root.width
        height: column.implicitHeight + ClockStyle.gap * 2
        radius: ClockStyle.radiusCard
        color: Appearance.colors.colLayer1

        ColumnLayout {
            id: column
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: ClockStyle.gap
            }
            spacing: ClockStyle.gapSmall

            RowLayout {
                Layout.fillWidth: true
                spacing: ClockStyle.gapSmall

                Item {
                    Layout.leftMargin: ClockStyle.gapTiny
                    implicitWidth: ClockStyle.iconNormal
                    implicitHeight: ClockStyle.iconNormal

                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: !root.running
                        text: root.failed ? "error" : "terminal"
                        iconSize: ClockStyle.iconNormal
                        color: root.failed ? ClockStyle.colError : ClockStyle.colOnSurfaceVariant
                    }
                    Loader {
                        anchors.centerIn: parent
                        active: root.running
                        sourceComponent: MaterialLoadingIndicator {
                            implicitSize: 24
                            loading: true
                        }
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideMiddle
                    textFormat: Text.PlainText
                    text: root.runner.command
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: ClockStyle.textSmall + 1
                    color: ClockStyle.colOnSurface
                }
                StyledText {
                    visible: !root.running
                    text: root.runner.interrupted ? Translation.tr("Stopped") : root.failed ? Translation.tr("Failed (%1)").arg(root.runner.exitCode) : Translation.tr("Done")
                    font.pixelSize: ClockStyle.textSmall
                    color: root.failed ? ClockStyle.colError : ClockStyle.colSubtext
                }
                AgentActionButton {
                    // Ctrl+C and not a kill, so a command that traps it can clean up.
                    glyph: root.running ? "stop" : "close"
                    tip: root.running ? Translation.tr("Stop (Ctrl+C)") : Translation.tr("Close")
                    onClicked: root.running ? root.runner.interrupt() : root.runner.clear()
                }
            }

            StyledFlickable {
                id: output
                Layout.fillWidth: true
                Layout.leftMargin: ClockStyle.gapTiny
                Layout.rightMargin: ClockStyle.gapTiny
                Layout.preferredHeight: Math.min(root.maxOutputHeight, outputText.implicitHeight)
                visible: root.runner.output.length > 0
                contentHeight: outputText.implicitHeight
                clip: true

                // Follows the newest line, and lets go once the reader has scrolled off it.
                property bool following: true
                readonly property bool atEnd: output.contentY >= output.contentHeight - output.height - ClockStyle.gapSmall
                onMovementEnded: output.following = output.atEnd
                onWheelScrolled: step => output.following = step < 0 && output.atEnd
                onContentHeightChanged: if (output.following)
                    output.contentY = Math.max(0, output.contentHeight - output.height)

                TextEdit {
                    id: outputText
                    width: output.width
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    renderType: Text.NativeRendering
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: ClockStyle.textSmall
                    font.hintingPreference: Font.PreferNoHinting
                    color: ClockStyle.colOnSurfaceVariant
                    selectedTextColor: ClockStyle.colOnSecondaryContainer
                    selectionColor: ClockStyle.colSecondaryContainer
                    text: root.runner.output
                }
            }

            ToolbarTextField { // Answers whatever it is asking
                id: stdinField
                Layout.fillWidth: true
                Layout.fillHeight: false
                visible: root.running
                implicitHeight: ClockStyle.buttonHeight
                leftPadding: ClockStyle.gapLarge
                rightPadding: ClockStyle.gapLarge
                colBackground: Appearance.colors.colLayer2
                font.family: Appearance.font.family.monospace
                placeholderText: stdinField.askingForSecret ? Translation.tr("Type the password") : Translation.tr("Answer the command")

                // sudo and ssh turn echo off, so a password never comes back in the
                // output, but it would still show here. Only the prompt says one is asked for.
                readonly property bool askingForSecret: /(password|passphrase)\s*(for [^:]*)?:\s*$/i.test(root.runner.output)
                echoMode: stdinField.askingForSecret ? TextInput.Password : TextInput.Normal

                onAccepted: {
                    root.runner.send(stdinField.text);
                    stdinField.text = "";
                }
                Keys.onPressed: event => {
                    // As in a terminal, unless something is selected to copy.
                    if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_C && stdinField.selectedText.length === 0) {
                        root.runner.interrupt();
                        event.accepted = true;
                    }
                }
                Keys.onEscapePressed: root.handBack()
            }

            LimitsTintButton {
                Layout.alignment: Qt.AlignRight
                visible: !root.running && root.runner.finished
                height_: ClockStyle.chipHeight
                symbol: "chat_add_on"
                label: Translation.tr("Ask about this")
                colContent: ClockStyle.colOnSurfaceVariant
                onClicked: {
                    AgentService.shareCommandOutput(root.runner.command, root.runner.output, root.runner.exitCode);
                    root.runner.clear();
                }
            }
        }
    }
}

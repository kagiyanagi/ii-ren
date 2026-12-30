pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * The message box: what is going on, the commands that fit, what is attached, the text, and
 * under it the chat's settings with Send. The text stays in AgentService
 * as a draft, so a closed sidebar keeps it.
 */
Rectangle {
    id: root

    property alias field: field
    property string commandPrefix: "/"
    property real maxFieldHeight: 240
    required property AgentUsage usage
    required property AgentApprovalPopover approval

    // Which of their popovers is open.
    property bool modelOpen: false
    property bool effortOpen: false
    property bool usageOpen: false

    signal submitted(string text)
    signal searchRequested()
    signal modelRequested(Item from)
    signal effortRequested(Item from)
    signal approvalRequested(Item from)
    signal usageRequested(Item from)

    readonly property bool blocked: Boolean(AgentService.pendingApproval || AgentService.pendingClarify)
    property var suggestionList: []

    implicitHeight: column.implicitHeight + ClockStyle.gapSmall * 2
    radius: ClockStyle.radiusCard
    color: ClockStyle.colSurfaceHigh

    /** Replaces the text, chips and all, and puts the caret in it. */
    function write(text: string): void {
        chips.setText(text, text.length);
        field.forceActiveFocus();
    }

    /** A passage to answer under, as a Markdown quote: the opening of a message, not one. */
    function quote(text: string): void {
        const quoted = text.trim();
        if (quoted.length === 0)
            return;
        const block = quoted.split("\n").map(line => `> ${line}`).join("\n");
        const existing = field.text.replace(/\s+$/, "");
        root.write(existing.length > 0 ? `${existing}\n\n${block}\n\n` : `${block}\n\n`);
    }

    function send(): void {
        const text = field.text;
        if (text.trim().length === 0)
            return;
        field.clear();
        root.suggestionList = [];
        root.submitted(text);
    }

    function acceptSuggestion(name: string): void {
        root.write(`${root.commandPrefix}${name} `);
    }

    Component.onCompleted: chips.setText(AgentService.draft, AgentService.draft.length)

    Connections {
        target: AgentService
        // Handed back to edit, not to send (/undo).
        function onComposerPrefill(text: string): void {
            root.write(text);
        }
        function onComposerAppend(text: string): void {
            // A block, such as a command's output, starts its own line, or a fence is none.
            const existing = field.text.replace(/\s+$/, "");
            const block = text.includes("\n");
            root.write((existing.length > 0 ? `${existing}${block ? "\n\n" : " "}${text}` : text) + (block ? "\n" : " "));
        }
        // At the caret, spaced off whatever touches it.
        function onComposerInsert(text: string): void {
            const before = field.text.slice(0, field.cursorPosition);
            const after = field.text.slice(field.cursorPosition);
            const put = (before.length > 0 && !/\s$/.test(before) ? " " : "") + text + (/^\s/.test(after) ? "" : " ");
            chips.setText(before + put + after, (before + put).length);
            field.forceActiveFocus();
        }
        function onComposerRemove(text: string): void {
            const at = field.text.indexOf(text);
            if (at < 0)
                return;
            const end = at + text.length + (field.text[at + text.length] === " " ? 1 : 0);
            chips.setText(field.text.slice(0, at) + field.text.slice(end), at);
        }
    }

    // The agent ranks the completions itself; held so typing does not ask for every letter.
    Timer {
        id: suggestionWait
        interval: 120
        onTriggered: {
            const asked = field.text;
            AgentService.completeSlash(asked, items => {
                // An answer that lands once the box has moved on is stale.
                if (field.text === asked)
                    root.suggestionList = items.slice(0, Config.options.agent.maxSuggestions);
            });
        }
    }

    // Esc undoes one thing at a time, the nearest first. What is not the box's is the page's.
    Keys.onEscapePressed: event => {
        event.accepted = true;
        if (root.suggestionList.length > 0)
            root.suggestionList = [];
        else if (AgentService.speakingMessageId.length > 0)
            AgentService.stopSpeaking();
        else if (Object.keys(AgentService.composerMarkers).length > 0)
            AgentService.detachAll();
        else
            event.accepted = false;
    }

    MouseArea { // The card is the text field's to press
        anchors.fill: parent
        cursorShape: Qt.IBeamCursor
        onPressed: field.forceActiveFocus()
    }

    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: ClockStyle.gapSmall
        }
        spacing: 0

        AgentActivityLine {
            Layout.fillWidth: true
        }

        AgentSuggestions {
            id: suggestions
            Layout.fillWidth: true
            suggestions: root.suggestionList
            onAccepted: name => root.acceptSuggestion(name)
        }

        AgentFold {
            id: attachments
            readonly property var held: Object.keys(AgentService.composerMarkers)
                .map(token => Object.assign({ token: token }, AgentService.composerMarkers[token]))
            // The tiles stay while the strip leaves.
            property var kept: []
            onHeldChanged: if (attachments.held.length > 0) attachments.kept = attachments.held
            Component.onCompleted: attachments.kept = attachments.held

            Layout.fillWidth: true
            shown: attachments.held.length > 0

            AgentAttachmentStrip {
                x: ClockStyle.gapTiny
                width: attachments.width - ClockStyle.gapTiny * 2
                height: implicitHeight
                removable: attachments.shown
                attachments: attachments.kept
                onRemoveRequested: attachment => AgentService.removeMarker(attachment.token)
            }
        }

        ScrollView {
            id: scroller
            Layout.fillWidth: true
            Layout.preferredHeight: scroller.grown
            clip: true
            ScrollBar.vertical.policy: ScrollBar.AsNeeded
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            property real grown: Math.min(root.maxFieldHeight, field.implicitHeight)
            Behavior on grown {
                enabled: !ClockStyle.reducedMotion
                animation: ClockStyle.motionFast.numberAnimation.createObject(this)
            }

            StyledTextArea {
                id: field
                wrapMode: TextArea.Wrap
                padding: ClockStyle.gapSmall
                topPadding: ClockStyle.gapSmall
                bottomPadding: ClockStyle.gapSmall
                background: null
                color: ClockStyle.colOnSurface
                placeholderTextColor: ClockStyle.colSubtext
                font.pixelSize: ClockStyle.textNormal
                placeholderText: AgentService.busy ? Translation.tr("Add to the reply in progress")
                    : Translation.tr("Message %1, or / for commands").arg(AgentService.agentName)

                AgentAttachmentChips {
                    id: chips
                    target: field
                }

                onTextChanged: {
                    AgentService.draft = field.text;
                    if (field.text.startsWith(root.commandPrefix)) {
                        suggestionWait.restart();
                    } else {
                        suggestionWait.stop();
                        root.suggestionList = [];
                    }
                }

                Keys.onPressed: event => {
                    const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                    const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
                    const listing = root.suggestionList.length > 0;
                    if (listing && event.key === Qt.Key_Tab) {
                        suggestions.accept();
                    } else if (listing && event.key === Qt.Key_Up) {
                        suggestions.move(-1);
                    } else if (listing && event.key === Qt.Key_Down) {
                        suggestions.move(1);
                    } else if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) {
                        if (shift)
                            field.insert(field.cursorPosition, "\n");
                        else
                            root.send();
                    } else if (ctrl && !shift && event.key === Qt.Key_Z && field.text.length === 0 && AgentService.can("undo")) {
                        // An empty box has nothing of its own to undo, so it is the last turn.
                        AgentService.undoTurns(1);
                    } else if (ctrl && !shift && event.key === Qt.Key_V && root.copiedFile()) {
                        // Read again there, as the clipboard may have moved on; text comes back.
                        AgentService.attachClipboardImage(() => field.paste());
                    } else {
                        return;
                    }
                    event.accepted = true;
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: ClockStyle.gapTiny
            spacing: 2

            AgentChip {
                id: modelChip
                Layout.maximumWidth: implicitWidth
                Layout.fillWidth: true
                Layout.minimumWidth: 32
                visible: AgentService.currentModel.length > 0
                label: AgentService.currentModel
                tip: Translation.tr("Model")
                open: root.modelOpen
                onClicked: root.modelRequested(modelChip)
            }
            AgentChip {
                id: effortChip
                visible: AgentService.effortOptions.length > 0
                symbol: "neurology"
                label: AgentService.currentEffortLabel
                tip: Translation.tr("How hard it thinks")
                open: root.effortOpen
                onClicked: root.effortRequested(effortChip)
            }
            AgentChip {
                id: approvalChip
                visible: AgentService.approvalMode.length > 0
                symbol: root.approval.symbol
                tip: root.approval.tip
                critical: AgentService.approvalMode === "off"
                open: root.approval.shown
                onClicked: root.approvalRequested(approvalChip)
            }

            Item {
                Layout.fillWidth: true
            }

            AgentChip {
                id: usageChip
                visible: root.usage.known
                label: `${root.usage.percent}%`
                tip: root.usage.summary
                critical: root.usage.high(root.usage.percent)
                open: root.usageOpen
                onClicked: root.usageRequested(usageChip)

                CircularProgress {
                    implicitSize: 16
                    lineWidth: 2
                    value: root.usage.percent / 100
                    colPrimary: root.usage.high(root.usage.percent) ? ClockStyle.colOnErrorContainer : ClockStyle.colPrimary
                }
            }
            AgentSendButton {
                Layout.leftMargin: ClockStyle.gapTiny
                hasText: field.text.trim().length > 0
                blocked: root.blocked
                onClicked: stops ? AgentService.interrupt() : root.send()
            }
        }
    }

    /** An image or files were copied last, going by the clipboard history. */
    function copiedFile(): bool {
        const entry = Cliphist.entries[0] ?? "";
        return /^\d+\t\[\[.*binary data.*\d+x\d+.*\]\]$/.test(entry)
            || StringUtils.cleanCliphistEntry(entry).startsWith("file://");
    }
}

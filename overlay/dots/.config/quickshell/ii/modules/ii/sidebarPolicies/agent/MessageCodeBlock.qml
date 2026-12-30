pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.clock.components
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import org.kde.syntaxhighlighting

/**
 * A fenced block of a reply: what it is written in, what can be done with it, then the code
 * with its line numbers, scrolling sideways on its own.
 */
Rectangle {
    id: root
    // These are needed on the parent loader
    property bool editing: false
    property bool renderMarkdown: true
    // On by default: no call site ever set this, so nothing in a reply was
    // selectable and the only way to copy anything was the whole-block button.
    property bool enableMouseSelection: true
    property var segmentContent: ({})
    property var segmentLang: "txt"
    // `{}` parses as an empty block, not an empty object, so this was undefined
    // and every read of it threw -- same fix as MessageTextBlock.qml.
    property var messageData: null
    // Running a block executes what a model wrote, so it is offered only where a
    // console exists to run it in and to show what it did. Off for every other caller.
    property bool enableRunActions: false
    /** What a transcript search is looking for. A match in code counts like any other. */
    property string searchQuery: ""
    property bool searchCurrent: false
    property bool isCommandRequest: segmentLang === "command"
    property var displayLang: (isCommandRequest ? "bash" : segmentLang)

    property real codeBlockBackgroundRounding: Appearance.rounding.normal
    property real codeBlockPadding: 4

    /*
     * What is drawn, not what is copied. Past this the block shows its start and
     * says so: it is one TextArea under a highlighter, re-set on every streamed
     * token, and a runaway million-character block took the shell to 1.3 GB.
     * Copy, Save, Open and Run all take the whole of it. Same ceiling idea as
     * ToolActivityRow's maxShownChars.
     */
    readonly property int maxShownChars: 20000
    readonly property string fullText: `${root.segmentContent ?? ""}`.replace(/\n$/, "")
    readonly property bool clipped: !root.editing && root.fullText.length > root.maxShownChars
    // Only whitespace looks like an empty box, so it is named rather than left to
    // read as a block that failed to render.
    readonly property bool blank: root.fullText.length > 0 && root.fullText.trim().length === 0

    // One card, on whitespace: the header, the line numbers and the code used to
    // be three separately rounded rectangles 2px apart, and the seams showed the
    // turn's card through as divider lines (DESIGN.md 11).
    Layout.fillWidth: true
    // A user's turn is a bubble that hugs its text, so the block reports how wide
    // its code is rather than nothing.
    implicitWidth: codeColumn.implicitWidth + root.codeBlockPadding * 2
    implicitHeight: codeColumn.implicitHeight + root.codeBlockPadding * 2
    radius: root.codeBlockBackgroundRounding
    color: Appearance.colors.colLayer2

    ColumnLayout {
        id: codeColumn
        anchors.fill: parent
        anchors.margins: root.codeBlockPadding
        spacing: 0

        RowLayout { // Language and buttons
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.leftMargin: ClockStyle.gapSmall
                elide: Text.ElideRight
                font.pixelSize: ClockStyle.textSmall
                font.weight: Font.DemiBold
                color: ClockStyle.colSubtext
                text: root.displayLang ? Repository.definitionForName(root.displayLang).name || root.displayLang : Translation.tr("Text")
            }

            AgentActionButton {
                // Hidden, not greyed, when nothing here can run this language:
                // a button that could only ever fail is worse than no button.
                visible: root.enableRunActions && AgentService.runner.canRun(root.segmentLang)
                enabled: !AgentService.runner.running
                glyph: "play_arrow"
                tip: Translation.tr("Run this")
                onClicked: AgentService.runner.runCode(root.fullText, root.segmentLang)
            }
            AgentActionButton {
                glyph: "open_in_new"
                tip: Translation.tr("Open in editor")
                onClicked: AgentService.runner.openInEditor(root.fullText, root.segmentLang)
            }
            AgentActionButton {
                id: saveButton
                glyph: "download"
                tip: Translation.tr("Save to Downloads")
                confirmedTip: Translation.tr("Saved")
                onClicked: {
                    AgentService.runner.saveToFile(root.fullText, root.segmentLang, FileUtils.trimFileProtocol(Directories.downloads));
                    saveButton.confirm();
                }
            }
            AgentActionButton {
                id: copyButton
                glyph: "content_copy"
                tip: Translation.tr("Copy code")
                confirmedTip: Translation.tr("Copied")
                onClicked: {
                    Quickshell.clipboardText = root.fullText;
                    copyButton.confirm();
                }
            }
        }

        RowLayout { // Line numbers and code
            Layout.fillWidth: true
            spacing: 0

            // One text holding every number, set in the code's own font and
            // padding so the lines stay level with it. It was a Repeater of a
            // Text per line: a 1,600-line block laid out 1,600 items.
            StyledText {
                Layout.alignment: Qt.AlignTop
                Layout.leftMargin: 8
                topPadding: codeTextArea.topPadding
                elide: Text.ElideNone
                horizontalAlignment: Text.AlignRight
                renderType: codeTextArea.renderType
                font.family: Appearance.font.family.monospace
                font.hintingPreference: codeTextArea.font.hintingPreference
                font.pixelSize: codeTextArea.font.pixelSize
                font.variableAxes: ({})
                color: Appearance.colors.colSubtext
                text: Array.from({ length: codeTextArea.text.split("\n").length }, (_, i) => i + 1).join("\n")
            }

            // Deliberately a bare Flickable and not a ScrollView. ScrollView is a
            // Control, and QQuickControl::wheelEvent accepts every wheel event that
            // lands on it whenever `wheelEnabled` is set -- which ScrollView does in
            // its own constructor -- whether or not it has anywhere to scroll. A code
            // block therefore ate the entire scroll gesture and the transcript behind
            // it never moved. Measured on a 41-line block: a two-finger scroll that
            // moves the message list 324px anywhere else moved it 0px over the block.
            //
            // A Flickable is not a Control, and one locked to a single axis ignores a
            // wheel on the other axis, so the vertical scroll reaches the list. Neither
            // `interactive: false`, `flickableDirection` nor `wheelEnabled: false` on
            // the ScrollView fixes it; only not being a Control does.
            Flickable {
                id: codeFlickable
                Layout.fillWidth: true
                implicitWidth: codeTextArea.implicitWidth
                // The bar lies under the last line, not over it.
                implicitHeight: codeTextArea.implicitHeight + (codeTextArea.implicitWidth > width ? ClockStyle.gapSmall : 0)
                contentWidth: codeTextArea.width
                contentHeight: codeTextArea.implicitHeight
                flickableDirection: Flickable.HorizontalFlick
                clip: true

                // No anchors: attached to a Flickable directly, the bar lays itself
                // out along the bottom edge, and anchoring it fights that.
                ScrollBar.horizontal: ScrollBar {
                    padding: 4
                    policy: ScrollBar.AsNeeded
                    opacity: visualSize == 1 ? 0 : 1
                    visible: opacity > 0

                    Behavior on opacity {
                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                    }

                    contentItem: Rectangle {
                        implicitHeight: 6
                        radius: Appearance.rounding.small
                        color: Appearance.colors.colLayer2Active
                    }
                }

                TextArea { // Code
                    id: codeTextArea
                    readOnly: !editing
                    selectByMouse: enableMouseSelection || editing
                    renderType: Text.NativeRendering
                    font.family: Appearance.font.family.monospace
                    font.hintingPreference: Font.PreferNoHinting // Prevent weird bold text
                    font.pixelSize: Appearance.font.pixelSize.small
                    selectedTextColor: Appearance.m3colors.m3onSecondaryContainer
                    selectionColor: Appearance.colors.colSecondaryContainer
                    color: root.messageData?.thinking ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer2

                    text: root.clipped ? root.fullText.slice(0, root.maxShownChars) : root.fullText
                    // Written back only while editing, as MessageTextBlock does. Unguarded,
                    // the first streamed chunk replaced the caller's
                    // `segmentContent: modelData.content` binding with a value, and a
                    // block that opened mid-reply froze at whatever had arrived.
                    onTextChanged: {
                        if (!root.editing) return
                        segmentContent = text
                    }

                    // See MessageTextBlock: the transcript offers actions on
                    // whatever is selected, and only this delegate knows.
                    onSelectedTextChanged: TextSelectionService.report(codeTextArea)
                    Component.onDestruction: TextSelectionService.release(codeTextArea)

                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Tab) {
                            // Insert 4 spaces at cursor
                            const cursor = codeTextArea.cursorPosition;
                            codeTextArea.insert(cursor, "    ");
                            codeTextArea.cursorPosition = cursor + 4;
                            event.accepted = true;
                        } else if ((event.key === Qt.Key_C) && event.modifiers == Qt.ControlModifier) {
                            codeTextArea.copy();
                            event.accepted = true;
                        }
                    }

                    MouseArea { // Cursor, and the right button; the rest passes through
                        // Spelled out rather than left to TextEdit, which sets the
                        // cursor itself from `readOnly && !selectByMouse` and so was
                        // actively forcing an arrow over the code.
                        // The right button is taken so Qt 6.9+'s stock editing menu
                        // does not open over a read-only block -- the header already
                        // has Copy and Save buttons for what it would offer.
                        anchors.fill: parent
                        acceptedButtons: root.editing ? Qt.NoButton : Qt.RightButton
                        hoverEnabled: true
                        cursorShape: (root.enableMouseSelection || root.editing) ? Qt.IBeamCursor : Qt.ArrowCursor
                    }

                    SpeechHighlight { // Search hits inside the code
                        target: codeTextArea
                        query: root.searchQuery
                        // Both translucent: the stepped-to hit is stronger, not solid.
                        markColor: ColorUtils.applyAlpha(Appearance.colors.colPrimaryContainer, root.searchCurrent ? 0.4 : 0.18)
                    }

                    SyntaxHighlighter {
                        id: highlighter
                        textEdit: codeTextArea
                        repository: Repository
                        definition: Repository.definitionForName(root.displayLang || "plaintext")
                        theme: Appearance.syntaxHighlightingTheme
                    }
                }
            }
        }

        StyledText { // What the block holds that the box cannot show
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            visible: root.clipped || root.blank
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            readonly property string total: root.fullText.length.toLocaleString(Qt.locale())
            readonly property string shown: root.maxShownChars.toLocaleString(Qt.locale())
            text: root.blank
                ? (root.clipped ? Translation.tr("Only whitespace: %1 characters, the first %2 shown").arg(total).arg(shown)
                                : Translation.tr("Only whitespace: %1 characters").arg(total))
                : Translation.tr("Showing the first %1 of %2 characters — Copy takes all of it").arg(shown).arg(total)
        }
    }
}

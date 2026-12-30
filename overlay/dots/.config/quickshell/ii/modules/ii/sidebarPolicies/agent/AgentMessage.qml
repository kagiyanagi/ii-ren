pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.clock.components
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * One turn. What the agent says sits straight on the pane, its prose, tools and code in the
 * order they happened; what you said is a tonal bubble at the right, hugging its text; what
 * only this shell says is a card marked as such. A turn that has just been made rises in.
 */
Item {
    id: root

    required property var messageData
    property string messageId: ""

    // Retry replays from the last user message onward, so it only makes sense on
    // the reply that is actually last.
    readonly property bool isLastMessage: AgentService.messageIDs.length > 0
        && AgentService.messageIDs[AgentService.messageIDs.length - 1] === root.messageId

    property real messagePadding: 12
    property real contentSpacing: 8

    property bool enableMouseSelection: true
    /** Where it is shown has the console a run reports into. */
    property bool canRun: true
    /** Where it is shown has the message box an edited turn goes back to. */
    property bool canEdit: true

    readonly property bool isUser: root.messageData?.role === "user"
    readonly property bool isInterface: root.messageData?.role === "interface"
    readonly property bool isDone: root.messageData?.done ?? true
    /** Only a card pads what is in it: a reply has the pane, a bubble its own inside. */
    readonly property real outerPadding: root.isInterface ? root.messagePadding : 0
    readonly property color colText: root.isUser ? ClockStyle.colOnSecondaryContainer : root.isInterface ? Appearance.colors.colOnLayer2 : Appearance.colors.colOnLayer1

    // splitMarkdownBlocks() returns a fresh array each call, so binding it
    // straight to `content` would rebuild every segment delegate per streamed
    // token. Re-split on a throttle instead.
    property list<var> messageBlocks: []

    /*
     * The passage to mark, when this turn is the one being read.
     *
     * Reading a selection belongs to no particular turn -- the service only has
     * the text -- so every message offers the passage and the one whose own text
     * holds it is the one that finds anything to mark. Two turns with the same
     * sentence in them would both mark it; a transcript where that happens is
     * one where either answer is the right place to look.
     */
    readonly property string speakingPhrase: (AgentService.speakingMessageId === root.messageId
        || AgentService.speakingMessageId === AgentService.selectionSpeechId)
        ? AgentService.speakingPassage : ""
    // Only bound while this turn is the one being read: otherwise every message in
    // the transcript re-checks itself on every word, and every step of a drag
    // along the reading's bar, for a mark it cannot hold.
    readonly property int speakingOffset: root.speakingPhrase.length > 0 ? AgentService.speakingOffset : -1

    /** What a transcript search is looking for, passed down to every block. */
    property string searchQuery: ""
    /** Whether this turn is the hit the search has stepped to. */
    property bool searchCurrent: false

    readonly property bool showToolCalls: Config.options.agent?.showToolCalls ?? true

    /*
     * Tool ids that have already played their entrance.
     *
     * resplit() runs on a 60ms throttle while text streams, and hands the model a
     * freshly built array each pass. Tying the fade to delegate creation alone
     * would replay it on every rebuild -- sixteen times a second -- so a row that
     * has been seen once comes back already at full opacity. Mutated in place: this
     * must not re-evaluate the bindings that read it.
     */
    property var seenTools: ({})

    function toolSeen(key: string): bool {
        return root.seenTools[key] ?? false;
    }

    function markToolSeen(key: string): void {
        root.seenTools[key] = true;
    }

    /**
     * A mark that would land inside a fenced code block is moved past the fence.
     * Cutting there would hand the splitter an unterminated ``` on one side and an
     * orphaned closer on the other, and render both halves as broken text.
     */
    function safeMark(content: string, mark: int): int {
        const at = Math.max(0, Math.min(mark, content.length));
        const fences = (content.slice(0, at).match(/```/g) ?? []).length;
        if (fences % 2 === 0)
            return at;
        const close = content.indexOf("```", at);
        return close === -1 ? content.length : close + 3;
    }

    /**
     * The turn as one timeline, in the order it actually happened: prose, then the
     * tools that prose led to, then the prose that followed them.
     *
     * Tool calls carry the content offset they fired at, so the text is cut at
     * those offsets and the runs dropped into the gaps. Consecutive calls with no
     * text between them stay one expandable group -- a sidebar is too narrow to
     * spend nine rows on nine `read_file`s -- but a group only ever covers calls
     * that really did run back to back.
     */
    /**
     * Your turn with each attachment's reference drawn as the chip the composer
     * showed: its icon, then the name, bracketed with U+2063 for InlineCode's pill
     * and spaced on its last character the way styleCodeSpans spaces a code span.
     * An icon, even for an image, whose picture is in the tile above: Qt breaks a
     * line after any inline `<img>`, whatever joins it to the name, so a picture
     * split its chip at a wrap. tools/check-agent-composer.py runs this.
     */
    function withChips(content: string, attachments: var): string {
        const escape = text => text.replace(/([!"#$%'()*+,\-./:;=?@\[\\\]^_`{|}~])/g, "\\$1")
            .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        const px = Appearance.font.pixelSize.normal;
        return (attachments ?? []).reduce((text, item) => {
            if (!item.send || !text.includes(item.send))
                return text;
            const icon = `<span style="font-family:'${Appearance.font.family.iconMaterial}'; font-size:${px}px;">${item.icon}</span>`;
            const name = item.name || "file";
            // Led by a no-break space, which InlineCode takes as the pill's own left
            // padding, so a chip starting a line lines up with the text under it.
            // The word before gets letter-spacing for the gap, as styleCodeSpans
            // gives a code span's; at a wrap it ends the line above instead.
            const chip = `\u2063&nbsp;${icon}&nbsp;${escape(name.slice(0, -1))}<span style="letter-spacing:${root.chipGap}px;">${escape(name.slice(-1))}</span>\u2063`;
            const ref = item.send.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
            return text.replace(new RegExp(`([A-Za-z0-9\\u00C0-\\u2062\\u2064-\\uFFFF.,;:!?'")\\]])?(\\s*)${ref}`, "g"),
                (match, before, gap) => (before ? `<span style="letter-spacing:${root.chipGap / 2}px;">${escape(before)}</span>` : "") + gap + chip);
        }, content);
    }
    // InlineCode's gap: its pad on either side of the text
    readonly property real chipGap: 8

    function resplit(): void {
        const content = root.isUser ? root.withChips(root.messageData?.content ?? "", root.messageData?.attachments) : (root.messageData?.content ?? "");
        const calls = root.showToolCalls ? (root.messageData?.toolCalls ?? []) : [];
        if (calls.length === 0) {
            root.messageBlocks = StringUtils.splitMarkdownBlocks(content);
            return;
        }

        const groups = [];
        calls.forEach(call => {
            const at = root.safeMark(content, call.contentMark ?? content.length);
            const last = groups[groups.length - 1];
            if (last && last.at === at)
                last.calls.push(call);
            else
                groups.push({ at: at, calls: [call] });
        });

        let timeline = [];
        let cursor = 0;
        groups.forEach(group => {
            // Never walks backwards: an out-of-order mark would otherwise reprint
            // text that has already been laid down.
            const at = Math.max(cursor, group.at);
            if (at > cursor)
                timeline = timeline.concat(StringUtils.splitMarkdownBlocks(content.slice(cursor, at)));
            // One type for one call and for several: see the "tools" delegate.
            timeline.push({ type: "tools", calls: group.calls });
            cursor = at;
        });
        if (cursor < content.length)
            timeline = timeline.concat(StringUtils.splitMarkdownBlocks(content.slice(cursor)));

        // splitMarkdownBlocks() keys each slice from zero and tool rows carry no
        // key at all, so the assembled timeline is keyed as a whole.
        timeline.forEach((block, i) => block.key = block.type + "-" + i);
        root.messageBlocks = timeline;
    }

    onMessageDataChanged: root.resplit()
    onShowToolCallsChanged: root.resplit()

    Timer {
        id: resplitThrottle
        interval: 60
        onTriggered: root.resplit()
    }

    Connections {
        target: root.messageData ?? null
        function onContentChanged() {
            if (!resplitThrottle.running)
                resplitThrottle.start();
        }
        // A tool starting or finishing changes the timeline, not just the text, and
        // is rare enough to redraw at once rather than wait out the throttle.
        function onToolCallsChanged() {
            resplitThrottle.stop();
            root.resplit();
        }
        // The last delta and `done` can arrive in either order, so a finished
        // message always gets one final split at the full text.
        function onDoneChanged() {
            if (root.messageData?.done) {
                resplitThrottle.stop();
                root.resplit();
            }
        }
    }

    anchors.left: parent?.left
    anchors.right: parent?.right
    implicitHeight: columnLayout.implicitHeight + root.outerPadding * 2

    /*
     * The bubble's width: the text's own, capped at a share of the transcript.
     * TextEdit reports its unwrapped width as implicitWidth, so a two-word prompt
     * asks for two words and a long one asks for the cap and wraps inside it.
     */
    FontMetrics {
        id: userLineMetrics
        font.family: Appearance.font.family.reading
        font.pixelSize: Appearance.font.pixelSize.small
    }

    TextMetrics {
        id: userTextMetrics
        font.family: Appearance.font.family.reading
        font.pixelSize: Appearance.font.pixelSize.small
        // A chip measures as its name after two and a half em spaces, about its icon
        // and padding, whatever the reference it stands for spells
        text: root.isUser ? (root.messageData?.attachments ?? []).reduce((text, item) => item.send ? text.split(item.send).join(`\u2003\u2003\u2002${item.name}`) : text, root.messageData?.content ?? "") : ""
    }

    readonly property real bubbleMaxWidth: root.width * 0.85
    readonly property real bubbleWidth: Math.min(root.bubbleMaxWidth, messageContentColumnLayout.implicitWidth + root.messagePadding * 2)

    /** How long the reply took, once it is finished. */
    readonly property real elapsedSeconds: {
        const started = root.messageData?.createdAt ?? 0;
        const finished = root.messageData?.completedAt ?? 0;
        return started > 0 && finished > started ? (finished - started) / 1000 : -1;
    }

    // Same scale ToolActivityRow reports a call's cost on, so a turn and the
    // tools inside it read in the same units.
    readonly property string elapsedText: {
        const seconds = root.elapsedSeconds;
        if (seconds < 0)
            return "";
        if (seconds < 1)
            return Translation.tr("%1 ms").arg(Math.round(seconds * 1000));
        if (seconds < 60)
            return Translation.tr("%1 s").arg(seconds.toFixed(1));
        return Translation.tr("%1m %2s").arg(Math.floor(seconds / 60)).arg(Math.round(seconds % 60));
    }

    // A turn made this moment arrives; one scrolled back to, or read from history, is
    // simply there. Opacity and a transform: neither moves the turns around it.
    transform: Translate {
        id: rise
    }
    Component.onCompleted: {
        root.resplit();
        const age = Date.now() - (root.messageData?.createdAt ?? 0);
        if (age > 600 || ClockStyle.reducedMotion)
            return;
        root.opacity = 0;
        rise.y = ClockStyle.gapLarge;
        arrival.start();
    }
    ParallelAnimation {
        id: arrival
        NumberAnimation {
            target: root
            property: "opacity"
            to: 1
            duration: ClockStyle.motionFast.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: ClockStyle.motionFast.bezierCurve
        }
        NumberAnimation {
            target: rise
            property: "y"
            to: 0
            duration: ClockStyle.motionEnter.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: ClockStyle.motionEnter.bezierCurve
        }
    }

    Rectangle { // Your bubble, or the shell's own card
        visible: root.isUser || root.isInterface
        x: root.isUser ? root.width - width : 0
        y: root.isUser ? body.y - root.messagePadding : 0
        width: root.isUser ? root.bubbleWidth : root.width
        height: root.isUser ? body.height + root.messagePadding * 2 : root.height
        radius: ClockStyle.radiusNormal + ClockStyle.gapTiny
        // Points at who said it
        bottomRightRadius: root.isUser ? Appearance.rounding.unsharpenmore : radius
        color: root.isUser ? ClockStyle.colSecondaryContainer : Appearance.colors.colLayer2
    }

    ColumnLayout {
        id: columnLayout
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: root.outerPadding
        }
        spacing: root.contentSpacing

        RowLayout { // Said by the shell, and never sent on
            visible: root.isInterface
            Layout.fillWidth: true
            spacing: ClockStyle.gapSmall

            MaterialSymbol {
                text: "visibility_off"
                iconSize: ClockStyle.iconSmall
                color: ClockStyle.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: Translation.tr("Only you see this")
                font.pixelSize: ClockStyle.textSmall
                color: ClockStyle.colSubtext
            }
        }

        AgentAttachmentStrip { // What went with your turn, over its bubble
            Layout.alignment: Qt.AlignRight
            Layout.preferredWidth: Math.min(implicitWidth, root.bubbleMaxWidth)
            visible: root.isUser && attachments.length > 0
            attachments: root.isUser ? (root.messageData?.attachments ?? []) : []
            tileColor: Appearance.colors.colLayer2
        }

        ColumnLayout {
            id: body
            Layout.fillWidth: !root.isUser
            Layout.alignment: Qt.AlignRight
            Layout.preferredWidth: root.isUser ? root.bubbleWidth - root.messagePadding * 2 : -1
            Layout.topMargin: root.isUser ? root.messagePadding : 0
            Layout.bottomMargin: root.isUser ? root.messagePadding : 0
            Layout.rightMargin: root.isUser ? root.messagePadding : 0
            spacing: root.contentSpacing

            Item {
                id: messageContentColumnLayout
                Layout.fillWidth: true
                visible: root.messageBlocks.length > 0
                // advanceWidth, not width, which rounds 56.6 down and wrapped "prove it";
                // 16 is the text area's own left and right padding (10 + 6)
                implicitWidth: root.isUser ? Math.max(20, Math.ceil(userTextMetrics.advanceWidth) + 16) : contentColumnLayout.implicitWidth
                implicitHeight: userClamp.implicitHeight

                // ClampBox has no motion of its own; on your turns the bubble is
                // the fold, so Show more opens it on the spatial spec
                Behavior on implicitHeight {
                    enabled: root.isUser
                    animation: ClockStyle.motionDefault.numberAnimation.createObject(this)
                }

                // A long turn of yours stops at ten lines, with Show more under it
                ClampBox {
                    id: userClamp
                    width: parent.width
                    maxHeight: root.isUser ? userLineMetrics.lineSpacing * 10 : Number.MAX_VALUE
                    colBase: ClockStyle.colSecondaryContainer
                    colHover: ClockStyle.colSecondaryContainerHover
                    colActive: ClockStyle.colSecondaryContainerActive

                    ColumnLayout {
                        id: contentColumnLayout
                        width: parent.width
                        spacing: 0

                        Repeater {
                            model: ScriptModel {
                                objectProp: "key"
                                values: root.messageBlocks
                            }
                            /*
                             * One delegate for every kind of block: ScriptModel hands a row's
                             * delegate to whatever lands in its place, and a DelegateChooser
                             * never re-chooses. The pick happens in here, by kind, and a block
                             * that keeps its kind keeps its item.
                             */
                            delegate: Loader {
                                id: block
                                required property var modelData
                                required property int index
                                readonly property string kind: block.modelData.type ?? ""
                                readonly property var calls: block.modelData.calls ?? []
                                readonly property bool card: block.kind === "code" || block.kind === "think"
                                Layout.fillWidth: true
                                Layout.topMargin: block.card && block.index > 0 ? ClockStyle.gapTiny : 0
                                Layout.bottomMargin: block.card ? ClockStyle.gapTiny : 0
                                sourceComponent: ({ tools: block.toolsBlock, code: block.codeBlock, think: block.thinkBlock, text: block.textBlock })[block.kind] ?? null

                                // A lone call is its own row; several at one spot fold into a
                                // summary, swapped as the second one lands.
                                property Component toolsBlock: Loader {
                                    sourceComponent: block.calls.length === 1 ? singleCall : callGroup

                                    property Component singleCall: ToolActivityRow {
                                        part: block.calls[0] ?? null
                                        searchQuery: root.searchQuery
                                    }
                                    property Component callGroup: AgentToolSummary {
                                        toolCalls: block.calls
                                        searchQuery: root.searchQuery
                                    }

                                    readonly property string entranceKey: block.calls[0]?.toolId ?? ""
                                    opacity: root.toolSeen(entranceKey) ? 1 : 0
                                    Component.onCompleted: {
                                        opacity = 1;
                                        root.markToolSeen(entranceKey);
                                    }
                                    Behavior on opacity {
                                        animation: ClockStyle.motionFast.numberAnimation.createObject(this)
                                    }
                                }

                                property Component codeBlock: MessageCodeBlock {
                                    enableMouseSelection: root.enableMouseSelection
                                    segmentContent: block.modelData.content ?? ""
                                    segmentLang: block.modelData.lang ?? ""
                                    messageData: root.messageData
                                    enableRunActions: root.canRun
                                    searchQuery: root.searchQuery
                                    searchCurrent: root.searchCurrent
                                }

                                property Component thinkBlock: MessageThinkBlock {
                                    enableMouseSelection: root.enableMouseSelection
                                    segmentContent: block.modelData.content ?? ""
                                    messageData: root.messageData
                                    done: root.isDone
                                    completed: block.modelData.completed ?? false
                                }

                                property Component textBlock: MessageTextBlock {
                                    enableMouseSelection: root.enableMouseSelection
                                    segmentContent: block.modelData.content ?? ""
                                    messageData: root.messageData
                                    done: root.isDone
                                    textColor: root.colText
                                    codeSpanColor: root.isUser ? ClockStyle.colSecondaryContainerActive : Appearance.colors.colLayer3Base
                                    searchQuery: root.searchQuery
                                    searchCurrent: root.searchCurrent
                                    speakingPhrase: root.speakingPhrase
                                    speakingOffset: root.speakingOffset
                                    forceDisableChunkSplitting: root.messageData?.content.includes("```") ?? true
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { // What went wrong
                Layout.fillWidth: true
                visible: (root.messageData?.error ?? "").length > 0
                implicitHeight: errorRow.implicitHeight + ClockStyle.gap * 2
                radius: ClockStyle.radiusNormal
                color: ClockStyle.colErrorContainer

                RowLayout {
                    id: errorRow
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: ClockStyle.gap
                    }
                    spacing: ClockStyle.gap

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignTop
                        iconSize: ClockStyle.iconNormal
                        color: ClockStyle.colOnErrorContainer
                        text: "error"
                    }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        wrapMode: Text.Wrap
                        font.pixelSize: ClockStyle.textNormal
                        color: ClockStyle.colOnErrorContainer
                        text: root.messageData?.error ?? ""
                    }
                }
            }
        }

        RowLayout { // What can be done with it, once it is all there
            visible: root.isDone
            Layout.fillWidth: true
            Layout.topMargin: root.isUser ? -ClockStyle.gapTiny : 0
            // The buttons' icons under the text's edge, not their round grounds
            Layout.leftMargin: root.isUser || root.isInterface ? 0 : ClockStyle.gapTiny
            spacing: 0

            StyledText { // When you said it
                Layout.fillWidth: root.isUser
                Layout.rightMargin: ClockStyle.gapSmall
                visible: root.isUser
                horizontalAlignment: Text.AlignRight
                font.pixelSize: ClockStyle.textSmall
                font.family: ClockStyle.fontNumbers
                color: ClockStyle.colSubtext
                text: (root.messageData?.createdAt ?? 0) > 0 ? Qt.formatDateTime(new Date(root.messageData.createdAt), "HH:mm") : ""
            }
            AgentActionButton {
                // Editing a sent turn is rewinding to it: the agent drops it and everything
                // after, and its text comes back to the message box.
                visible: root.isUser && root.canEdit && AgentService.can("undo")
                enabled: !AgentService.busy
                glyph: "edit"
                tip: Translation.tr("Edit and send again from here")
                onClicked: AgentService.rewindTo(root.messageId, true)
            }
            AgentActionButton {
                id: copyButton
                visible: (root.messageData?.content ?? "").length > 0
                glyph: "content_copy"
                tip: Translation.tr("Copy")
                confirmedTip: Translation.tr("Copied")
                onClicked: {
                    Quickshell.clipboardText = root.messageData?.content ?? "";
                    copyButton.confirm();
                }
            }
            AgentActionButton {
                // Only with a voice behind it: without one every press would fail.
                visible: !root.isUser && AgentService.ttsAvailable && (root.messageData?.content ?? "").length > 0
                toggled: AgentService.speakingMessageId === root.messageId
                glyph: toggled ? "stop" : "volume_up"
                tip: toggled ? Translation.tr("Stop reading") : Translation.tr("Read out loud")
                onClicked: toggled ? AgentService.stopSpeaking() : AgentService.speakMessage(root.messageId)
            }
            AgentActionButton {
                visible: !root.isUser && !root.isInterface && root.isLastMessage && AgentService.can("retry")
                enabled: !AgentService.busy
                glyph: "refresh"
                tip: Translation.tr("Try again")
                onClicked: AgentService.regenerate()
            }
            StyledText { // Who answered, and how long it took
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.leftMargin: ClockStyle.gapSmall
                Layout.rightMargin: ClockStyle.gapTiny
                visible: !root.isUser && !root.isInterface
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideMiddle
                font.pixelSize: ClockStyle.textSmall
                color: ClockStyle.colSubtext
                text: [root.messageData?.model ?? "", root.elapsedText].filter(part => part.length > 0).join("   ")
            }
        }
    }
}

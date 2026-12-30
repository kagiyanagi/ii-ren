pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.agent
import qs.modules.ii.sidebarPolicies.transcribe
import qs.modules.ii.usage.limits

/**
 * The agent tab: Claude Code, Codex or Antigravity on your own plan. Commands, skills and models
 * come from the running agent, so what is added to it shows up here by itself, and a control an
 * agent cannot back is not shown for it (AgentService.can). `!` runs a command here instead.
 */
Item {
    id: root

    readonly property string commandPrefix: "/"
    readonly property bool shown: root.visible && GlobalStates.sidebarLeftOpen
    property bool historyShown: false

    onFocusChanged: focus => {
        if (focus)
            dock.field.forceActiveFocus();
    }

    // The bridge, the agent's program and a voice start when the tab is first looked at, not
    // when it is built: a sidebar kept loaded builds it with nobody there.
    onShownChanged: root.wake()
    Component.onCompleted: root.wake()
    function wake(): void {
        if (!root.shown)
            return;
        root.latchWindow();
        AgentService.ensureStarted();
        AgentService.prewarmTts();
    }

    Binding {
        target: AgentService
        property: "tabShown"
        value: root.visible
    }
    Component.onDestruction: AgentService.tabShown = false

    // ── Finding something said earlier ───────────────────────────────

    property bool searchShown: false
    property int searchIndex: 0
    readonly property string searchQuery: root.searchShown ? topBar.query.trim() : ""
    // Past this the count is no use and the scan starts to cost: "500+", not a wrong total.
    readonly property int searchLimit: 500

    /** A turn's words and what its tools ran and returned. A tool row that matches opens itself. */
    function haystack(id: string): string {
        const message = AgentService.messageByID[id];
        if (!message)
            return "";
        const tools = (message.toolCalls ?? []).map(call =>
            `${call.toolName ?? ""} ${call.toolInput ?? ""} ${call.toolFullInput ?? ""} ${call.toolResult ?? ""}`);
        return [message.content ?? ""].concat(tools).join("\n").toLowerCase();
    }

    // The row of every occurrence, so the count is what a reader would count.
    readonly property var searchHits: {
        const needle = root.searchQuery.toLowerCase();
        const hits = [];
        if (needle.length === 0)
            return hits;
        list.visibleIds.forEach((id, row) => {
            const hay = root.haystack(id);
            for (let at = hay.indexOf(needle); at !== -1 && hits.length < root.searchLimit; at = hay.indexOf(needle, at + needle.length))
                hits.push(row);
        });
        return hits;
    }
    // Clamped: another letter can shrink the hits under a step already taken.
    readonly property int searchPosition: Math.min(root.searchIndex, root.searchHits.length - 1)
    readonly property int searchRow: root.searchHits[root.searchPosition] ?? -1

    onSearchQueryChanged: {
        root.searchIndex = 0;
        if (root.searchHits.length > 0)
            list.showRow(root.searchHits[0]);
    }

    property bool wasAtEnd: false
    function openSearch(): void {
        if (AgentService.messageIDs.length === 0)
            return;
        if (!root.searchShown)
            root.wasAtEnd = list.followingEnd;
        root.searchShown = true;
        topBar.begin();
    }
    function closeSearch(): void {
        // Closed on a hit, you went there to read it; closed without, the end comes back.
        const found = root.searchRow >= 0;
        root.searchShown = false;
        dock.field.forceActiveFocus();
        if (root.wasAtEnd && !found)
            list.jumpToEnd();
    }
    function stepSearch(by: int): void {
        const count = root.searchHits.length;
        if (count === 0)
            return;
        root.searchIndex = (root.searchPosition + by + count) % count;
        list.showRow(root.searchHits[root.searchIndex]);
    }

    // ── The window a question is about ───────────────────────────────

    // Opening the sidebar takes the focus from it, so the last one is kept.
    property string lastWindow: ""
    readonly property var activeWindow: ToplevelManager.activeToplevel
    onActiveWindowChanged: root.latchWindow()
    function latchWindow(): void {
        const window = root.activeWindow;
        if (window?.appId)
            root.lastWindow = `${window.appId} — ${window.title}`;
    }

    // ── Sending ──────────────────────────────────────────────────────

    function handleInput(input: string): void {
        const text = input.trim();
        if (text.startsWith("!"))
            AgentService.runner.run(text.slice(1).trim(), AgentService.cwd);
        else if (text.startsWith(root.commandPrefix))
            AgentService.runSlashCommand(text);
        else // Left as typed with no window: naming the wrong one is worse than none
            AgentService.sendMessage(root.lastWindow.length === 0 ? text
                : text.replace(/@window\b/g, () => `the focused window (${root.lastWindow})`));
        list.jumpToEnd();
    }

    function newChat(): void {
        AgentService.newSession();
        dock.field.forceActiveFocus();
    }

    Keys.onEscapePressed: event => {
        event.accepted = true;
        if (root.searchShown)
            root.closeSearch();
        else if (AgentService.busy)
            AgentService.interrupt();
        else // Nothing left to undo here: the sidebar closes
            event.accepted = false;
    }

    Keys.onPressed: event => {
        const ctrl = event.modifiers === Qt.ControlModifier;
        if (ctrl && event.key === Qt.Key_F) {
            root.openSearch();
        } else if (ctrl && event.key === Qt.Key_N) {
            root.newChat();
        } else if (event.key === Qt.Key_PageUp && event.modifiers === Qt.NoModifier) {
            list.scrollPage(-1);
        } else if (event.key === Qt.Key_PageDown && event.modifiers === Qt.NoModifier) {
            list.scrollPage(1);
        } else if ((event.modifiers & ~Qt.ShiftModifier & ~Qt.KeypadModifier) === 0 && /^[^\x00-\x1f\x7f]$/.test(event.text)) {
            // Typed at nothing in particular: it was meant for the message box.
            dock.field.forceActiveFocus();
            dock.field.insert(dock.field.cursorPosition, event.text);
        } else {
            return;
        }
        event.accepted = true;
    }

    AgentUsage {
        id: usageState
        watching: root.shown && AgentService.ready
    }

    ColumnLayout {
        id: layout
        anchors {
            fill: parent
            margins: Appearance.rounding.small
        }
        spacing: 0

        Rectangle {
            id: pane
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 120
            radius: ClockStyle.radiusCard
            color: Appearance.colors.colLayer1

            AgentTopBar {
                id: topBar
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: ClockStyle.gapSmall
                }
                searching: root.searchShown
                agentOpen: agentPopover.shown
                hits: root.searchHits.length
                hit: root.searchPosition
                capped: root.searchHits.length >= root.searchLimit
                onAgentRequested: from => agentPopover.toggle(from)
                onHistoryRequested: root.historyShown = true
                onSearchRequested: root.openSearch()
                onSearchClosed: root.closeSearch()
                onStepped: by => root.stepSearch(by)
            }

            Item {
                id: transcript
                anchors {
                    left: parent.left
                    right: parent.right
                    top: topBar.bottom
                    bottom: parent.bottom
                    topMargin: ClockStyle.gapTiny
                    leftMargin: ClockStyle.gap
                    rightMargin: ClockStyle.gap
                    bottomMargin: ClockStyle.gapTiny
                }

                AgentMessageList {
                    id: list
                    anchors.fill: parent
                    searchQuery: root.searchQuery
                    searchRow: root.searchRow
                }
                ScrollEdgeFade {
                    target: list
                    color: Appearance.colors.colLayer1Base
                    fadeSize: ClockStyle.gapHuge
                }

                AgentGreeting {
                    anchors.fill: parent
                    shown: AgentService.messageIDs.length === 0 && !setup.shown
                    windowName: root.lastWindow
                    commandPrefix: root.commandPrefix
                    onCompose: text => dock.write(text)
                    onQuote: text => dock.quote(text)
                }

                AgentSetupNotice {
                    id: setup
                    anchors.fill: parent
                }

                ClockIconButton { // Tonal and round: Send stays the page's loud one
                    id: toEnd
                    readonly property bool wanted: !list.followingEnd && !list.atYEnd && list.count > 0
                    anchors {
                        horizontalCenter: parent.horizontalCenter
                        bottom: parent.bottom
                        bottomMargin: toEnd.wanted ? ClockStyle.gapSmall : -ClockStyle.gapSmall
                    }
                    enabled: toEnd.wanted
                    symbol: "arrow_downward"
                    tooltip: Translation.tr("Go to the newest message")
                    colIcon: ClockStyle.colOnSecondaryContainer
                    colBackground: ClockStyle.colSecondaryContainer
                    colBackgroundHover: ClockStyle.colSecondaryContainerHover
                    colRipple: ClockStyle.colSecondaryContainerActive
                    opacity: toEnd.wanted ? 1 : 0
                    visible: opacity > 0
                    onClicked: list.jumpToEnd()
                    Behavior on opacity {
                        animation: ClockStyle.motionFast.numberAnimation.createObject(this)
                    }
                    Behavior on anchors.bottomMargin {
                        enabled: !ClockStyle.reducedMotion
                        animation: ClockStyle.motionSpatial.numberAnimation.createObject(this)
                    }
                }

                AgentSelectionActions {
                    anchorItem: transcript
                    // Only a selection made in this list raises it.
                    scopeItem: list
                    repositionTrigger: list.contentY
                    onQuoteRequested: text => dock.quote(text)
                }
            }
        }

        AgentApprovalCard {
            Layout.fillWidth: true
            request: AgentService.pendingApproval
        }
        AgentClarifyCard {
            Layout.fillWidth: true
            request: AgentService.pendingClarify
        }
        AgentConsole { // A `!` command, while it runs and once it has
            Layout.fillWidth: true
            maxOutputHeight: root.height / 3
            onHandBack: dock.field.forceActiveFocus()
        }

        AgentComposerDock {
            id: dock
            Layout.fillWidth: true
            Layout.topMargin: ClockStyle.gapSmall
            commandPrefix: root.commandPrefix
            maxFieldHeight: root.height * 0.4
            usage: usageState
            approval: approvalPopover
            modelOpen: modelPopover.shown
            effortOpen: effortPopover.shown
            usageOpen: usagePopover.shown
            onSubmitted: text => root.handleInput(text)
            onModelRequested: from => modelPopover.toggle(from)
            onEffortRequested: from => effortPopover.toggle(from)
            onApprovalRequested: from => approvalPopover.toggle(from)
            onUsageRequested: from => usagePopover.toggle(from)
        }
    }

    StaggeredEntrance { target: pane; index: 0; step: ClockStyle.staggerStep }
    StaggeredEntrance { target: dock; index: 1; step: ClockStyle.staggerStep }

    AgentBackendPopover { id: agentPopover; onDismissed: dock.field.forceActiveFocus() }
    AgentModelPopover { id: modelPopover; onDismissed: dock.field.forceActiveFocus() }
    AgentEffortPopover { id: effortPopover; onDismissed: dock.field.forceActiveFocus() }
    AgentApprovalPopover { id: approvalPopover; onDismissed: dock.field.forceActiveFocus() }
    AgentUsagePopover { id: usagePopover; usage: usageState; onDismissed: dock.field.forceActiveFocus() }

    Loader {
        anchors.fill: parent
        z: 11
        active: root.historyShown
        sourceComponent: AgentHistory {
            onDismissed: {
                root.historyShown = false;
                dock.field.forceActiveFocus();
            }
        }
    }

    FileDropTarget {
        anchors.fill: parent
        z: 12
        symbol: "attach_file"
        title: Translation.tr("Drop to attach")
        hint: Translation.tr("Images, files and folders")
        severalText: Translation.tr("%1 files, all of them")
        onDropped: urls => {
            const local = Array.from(urls).map(url => String(url)).filter(url => url.startsWith("file://"));
            // A page's picture comes as its address, which is not a file to hand over.
            if (local.length === 0)
                AgentService.addMessage(Translation.tr("Only files on this computer can be attached."), AgentService.interfaceRole);
            for (const url of local)
                AgentService.attachImage(decodeURIComponent(FileUtils.trimFileProtocol(url)));
            dock.field.forceActiveFocus();
        }
    }
}

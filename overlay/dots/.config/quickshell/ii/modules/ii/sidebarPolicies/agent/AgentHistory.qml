pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.transcribe

/**
 * The chats so far, to go back to or delete. They are the agent's own, so the ones started in a
 * terminal in the home folder are here too.
 */
TranscribeSheet {
    id: root

    title: Translation.tr("Chats")

    readonly property var sessions: AgentService.recentSessions ?? []
    // Until the list has come once, an empty one means "not asked yet".
    property bool answered: root.sessions.length > 0
    onSessionsChanged: root.answered = true
    property bool waitedLong: false
    readonly property bool loading: !root.answered && !root.waitedLong

    // The source is worth a word only once there is more than one.
    readonly property bool mixedSources: new Set(root.sessions.map(session => session.source ?? "")).size > 1

    Component.onCompleted: {
        AgentService.refreshRecentSessions();
        Qt.callLater(() => field.forceActiveFocus());
    }
    Timer { // An agent that never answers is not a list that is still loading
        interval: 8000
        running: !root.answered
        onTriggered: root.waitedLong = true
    }

    /** Headers and chats in one flat list. `key` is what a refresh is matched on. */
    readonly property var rows: {
        const needle = field.text.trim().toLowerCase();
        // The headers and the times are when a chat began, so that is the order too.
        const matched = root.sessions.filter(session => needle.length === 0
            || (session.title ?? "").toLowerCase().includes(needle)
            || (session.preview ?? "").toLowerCase().includes(needle))
            .sort((a, b) => (b.started_at ?? 0) - (a.started_at ?? 0));
        const out = [];
        let group = "";
        for (const session of matched) {
            const label = root.groupFor((session.started_at ?? 0) * 1000);
            const opens = label !== group;
            if (opens) {
                if (out.length > 0)
                    out[out.length - 1].last = true;
                group = label;
                out.push({ "kind": "header", "key": `header:${label}`, "label": label });
            }
            out.push({ "kind": "session", "key": `session:${session.id}`, "session": session, "first": opens, "last": false });
        }
        if (out.length > 0)
            out[out.length - 1].last = true;
        return out;
    }

    function groupFor(stamp: real): string {
        const now = new Date();
        const midnight = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
        const day = 86400000;
        return stamp >= midnight ? Translation.tr("Today")
            : stamp >= midnight - day ? Translation.tr("Yesterday")
            : stamp >= midnight - 7 * day ? Translation.tr("Earlier this week")
            : stamp >= midnight - 30 * day ? Translation.tr("Earlier this month") : Translation.tr("Older");
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: root.viewHeight
        spacing: ClockStyle.gapSmall

        ToolbarTextField {
            id: field
            Layout.fillWidth: true
            Layout.fillHeight: false
            implicitHeight: ClockStyle.buttonHeight
            leftPadding: ClockStyle.gapLarge + ClockStyle.iconNormal + ClockStyle.gapSmall
            colBackground: Appearance.colors.colLayer2
            placeholderText: Translation.tr("Search your chats")
            // Esc backs out of the search before it backs out of the page.
            Keys.onEscapePressed: {
                if (field.text.length > 0)
                    field.text = "";
                else
                    root.leave();
            }

            MaterialSymbol {
                anchors {
                    left: parent.left
                    leftMargin: ClockStyle.gapLarge
                    verticalCenter: parent.verticalCenter
                }
                text: "search"
                iconSize: ClockStyle.iconNormal
                color: ClockStyle.colSubtext
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            StyledListView {
                id: list
                anchors.fill: parent
                clip: true
                spacing: 2
                popin: false
                model: ScriptModel {
                    objectProp: "key"
                    values: root.rows
                }
                /*
                 * One delegate for headers and chats alike: ScriptModel hands a row's delegate
                 * to whatever lands in its place, and a DelegateChooser never re-chooses.
                 */
                delegate: Loader {
                    id: row
                    required property var modelData
                    width: list.width
                    sourceComponent: row.modelData.kind === "session" ? row.chat : row.header

                    property Component header: StyledText {
                        topPadding: ClockStyle.gap
                        bottomPadding: ClockStyle.gapTiny
                        leftPadding: ClockStyle.gapLarge
                        text: row.modelData.label ?? ""
                        color: ClockStyle.colSubtext
                        font.pixelSize: ClockStyle.textSmall
                        font.weight: Font.DemiBold
                    }
                    property Component chat: AgentHistoryRow {
                        session: row.modelData.session ?? null
                        first: row.modelData.first ?? false
                        last: row.modelData.last ?? false
                        chosen: (row.modelData.session?.id ?? "") === AgentService.storedSessionId
                        showSource: root.mixedSources
                        onOpenRequested: {
                            AgentService.resumeSession(row.modelData.session?.id ?? "");
                            root.leave();
                        }
                    }
                }
            }
            ScrollEdgeFade {
                target: list
                color: root.color
                fadeSize: ClockStyle.gapHuge
            }

            RowLayout {
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    top: parent.top
                    topMargin: ClockStyle.gapHuge
                }
                visible: root.loading
                spacing: ClockStyle.gapSmall

                MaterialLoadingIndicator {
                    implicitSize: 24
                    loading: root.loading
                }
                StyledText {
                    text: Translation.tr("Loading your chats")
                    color: ClockStyle.colSubtext
                    font.pixelSize: ClockStyle.textNormal
                }
            }

            PagePlaceholder { // Nothing to show, for one of two quite different reasons
                readonly property bool none: root.sessions.length === 0
                shown: !root.loading && root.rows.length === 0
                descriptionHorizontalAlignment: Text.AlignHCenter
                icon: none ? "forum" : "search_off"
                title: none ? Translation.tr("No chats yet") : Translation.tr("No matches")
                description: none ? Translation.tr("A chat is kept as soon as you send a message") : Translation.tr("No chat matches “%1”").arg(field.text.trim())
            }
        }
    }
}

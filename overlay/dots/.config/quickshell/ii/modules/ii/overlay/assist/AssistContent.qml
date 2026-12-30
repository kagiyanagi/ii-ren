pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.overlay
import qs.modules.ii.sidebarPolicies.agent

/**
 * The same chat as the sidebar's, without leaving what you are looking at. Nothing here takes a
 * picture: looking is the agent's own move, with its desktop tools, so the eye is one line added
 * to what you ask, and not there for an agent that cannot look.
 */
OverlayBackground {
    id: root

    property bool onScreen: true
    readonly property bool canLook: AgentService.can("screen")
    property bool looks: true
    readonly property bool blocked: Boolean(AgentService.pendingApproval || AgentService.pendingClarify)

    color: Appearance.colors.colLayer1Base

    function send(): void {
        if (field.text.trim().length === 0)
            return;
        // Whether a look is worth it is a coin flip when left to the agent; naming the tool settles it.
        AgentService.sendMessage(field.text, root.canLook && root.looks
            ? "[Use the desktop screenshot tool first — the question is about what is on my screen.]" : "");
        field.clear();
        list.jumpToEnd();
    }

    onOnScreenChanged: root.wake()
    Component.onCompleted: {
        root.wake();
        if (OverlayContext.summonedLast === "assist")
            Qt.callLater(() => field.forceActiveFocus());
    }
    function wake(): void {
        if (root.onScreen)
            AgentService.ensureStarted();
    }

    Binding {
        target: AgentService
        property: "assistShown"
        value: root.onScreen
    }
    Component.onDestruction: AgentService.assistShown = false

    Connections {
        target: OverlayContext
        function onSummoned(identifier: string): void {
            if (identifier === "assist")
                field.forceActiveFocus();
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: ClockStyle.gapSmall
        }
        spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            AgentMessageList {
                id: list
                anchors {
                    fill: parent
                    leftMargin: ClockStyle.gapTiny
                    rightMargin: ClockStyle.gapTiny
                }
                // Reading and copying here; running and rewriting are the tab's.
                canRun: false
                canEdit: false
            }
            ScrollEdgeFade {
                target: list
                color: root.color
                fadeSize: ClockStyle.gapHuge
            }
            StyledText {
                anchors.centerIn: parent
                width: parent.width - ClockStyle.gapHuge * 2
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: list.count === 0
                color: AgentService.lastError.length > 0 ? ClockStyle.colError : ClockStyle.colSubtext
                font.pixelSize: ClockStyle.textNormal
                text: AgentService.missing ? Translation.tr("No agent can answer. Settings, Agent has the way to get one")
                    : AgentService.lastError.length > 0 ? AgentService.lastError
                    : root.canLook ? Translation.tr("Ask about what is on your screen") : Translation.tr("Ask anything")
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

        Rectangle {
            id: box
            Layout.fillWidth: true
            Layout.topMargin: ClockStyle.gapSmall
            implicitHeight: column.implicitHeight + ClockStyle.gapTiny * 2
            radius: ClockStyle.radiusLarge
            color: ClockStyle.colSurfaceHigh

            ColumnLayout {
                id: column
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: ClockStyle.gapTiny
                }
                spacing: 0

                AgentActivityLine {
                    Layout.fillWidth: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    AgentActionButton {
                        Layout.alignment: Qt.AlignBottom
                        visible: root.canLook
                        size: ClockStyle.buttonHeight
                        iconSize: ClockStyle.iconNormal
                        glyph: root.looks ? "visibility" : "visibility_off"
                        toggled: root.looks
                        tip: root.looks ? Translation.tr("It looks at your screen first") : Translation.tr("It answers without looking at your screen")
                        onClicked: root.looks = !root.looks
                    }

                    // The height is the text's own and not the field's: in a ScrollView a field is
                    // stretched to the view, and would report that back.
                    ScrollView {
                        id: scroller
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(root.height * 0.4, Math.max(ClockStyle.buttonHeight, field.contentHeight + field.topPadding + field.bottomPadding))
                        clip: true
                        ScrollBar.vertical.policy: ScrollBar.AsNeeded

                        StyledTextArea {
                            id: field
                            width: scroller.availableWidth
                            wrapMode: TextArea.Wrap
                            padding: ClockStyle.gap
                            background: null
                            color: ClockStyle.colOnSurface
                            placeholderTextColor: ClockStyle.colSubtext
                            placeholderText: Translation.tr("Ask %1").arg(AgentService.agentName)

                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Escape && AgentService.busy)
                                    AgentService.interrupt();
                                else if (event.key !== Qt.Key_Enter && event.key !== Qt.Key_Return)
                                    return;
                                else if (event.modifiers & Qt.ShiftModifier)
                                    field.insert(field.cursorPosition, "\n");
                                else
                                    root.send();
                                event.accepted = true;
                            }
                        }
                    }

                    AgentSendButton {
                        Layout.alignment: Qt.AlignBottom
                        hasText: field.text.trim().length > 0
                        blocked: root.blocked
                        onClicked: stops ? AgentService.interrupt() : root.send()
                    }
                }
            }
        }
    }
}

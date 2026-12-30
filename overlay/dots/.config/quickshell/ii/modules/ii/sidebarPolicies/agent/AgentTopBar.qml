pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * Over the transcript: who answers and what about, the chats so far, a new one. While you look
 * for something said earlier the same row is the search field instead.
 */
Item {
    id: root

    property bool searching: false
    /** The agent's popover is open. */
    property bool agentOpen: false
    property int hits: 0
    property int hit: -1
    /** There are more hits than are counted. */
    property bool capped: false
    readonly property alias query: field.text

    signal agentRequested(Item from)
    signal historyRequested()
    signal searchRequested()
    signal searchClosed()
    signal stepped(int by)

    implicitHeight: 48

    function begin(): void {
        field.forceActiveFocus();
        field.selectAll();
    }
    onSearchingChanged: if (!root.searching) field.text = ""

    readonly property bool troubled: AgentService.lastError.length > 0 && !AgentService.ready
    readonly property string line: root.troubled ? Translation.tr("Could not start")
        : AgentService.starting ? Translation.tr("Starting")
        : AgentService.sessionTitle.length > 0 ? AgentService.sessionTitle
        : AgentService.planName.length > 0 ? AgentService.planName : AgentService.backend?.plan ?? ""

    // The two rows change places: the one leaving is gone in half the other's time.
    component Swapped: RowLayout {
        id: swapped
        property bool shown: false
        property QtObject fadeSpec: Appearance.animation.elementMoveFast
        anchors.fill: parent
        spacing: ClockStyle.gapTiny
        enabled: swapped.shown
        // `shown` first: a field takes the focus before its row has begun to fade in.
        visible: swapped.shown || opacity > 0
        opacity: {
            swapped.fadeSpec = swapped.shown ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
            return swapped.shown ? 1 : 0;
        }
        Behavior on opacity {
            NumberAnimation {
                duration: swapped.fadeSpec.duration
                easing.type: swapped.fadeSpec.type
                easing.bezierCurve: swapped.fadeSpec.bezierCurve
            }
        }
    }

    Swapped {
        shown: !root.searching

        RippleButton {
            id: agent
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0
            padding: 0
            buttonRadius: ClockStyle.pill(height)
            buttonRadiusPressed: ClockStyle.radiusSmall
            colBackground: root.agentOpen ? ClockStyle.colSecondaryContainer : "transparent"
            colBackgroundHover: root.agentOpen ? ClockStyle.colSecondaryContainerHover : Appearance.colors.colLayer1Hover
            colRipple: Appearance.colors.colLayer1Active
            onClicked: root.agentRequested(agent)

            readonly property color colContent: root.agentOpen ? ClockStyle.colOnSecondaryContainer : ClockStyle.colOnSurface

            contentItem: Item {
                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: ClockStyle.gap
                        rightMargin: ClockStyle.gap
                    }
                    spacing: ClockStyle.gap

                    AgentBrandIcon {
                        agentId: AgentService.backend?.id ?? ""
                        size: 24
                        color: agent.colContent
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            StyledText {
                                Layout.maximumWidth: agent.width - 100
                                elide: Text.ElideRight
                                text: AgentService.agentName
                                font.pixelSize: ClockStyle.textNormal
                                font.weight: Font.DemiBold
                                color: agent.colContent
                            }
                            MaterialSymbol {
                                text: "keyboard_arrow_down"
                                iconSize: ClockStyle.iconSmall + 2
                                color: agent.colContent
                                rotation: root.agentOpen ? 180 : 0
                                Behavior on rotation {
                                    animation: ClockStyle.motionSpatial.numberAnimation.createObject(this)
                                }
                            }
                        }
                        StyledText {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            elide: Text.ElideRight
                            text: root.line
                            font.pixelSize: ClockStyle.textSmall
                            color: root.troubled ? ClockStyle.colError : root.agentOpen ? agent.colContent : ClockStyle.colSubtext
                        }
                    }
                }
            }
        }

        AgentActionButton {
            visible: AgentService.messageIDs.length > 0
            size: ClockStyle.iconButton
            iconSize: ClockStyle.iconNormal
            glyph: "search"
            tip: Translation.tr("Find in this chat (Ctrl+F)")
            onClicked: root.searchRequested()
        }
        AgentActionButton {
            size: ClockStyle.iconButton
            iconSize: ClockStyle.iconNormal
            glyph: "forum"
            tip: Translation.tr("Chats")
            onClicked: root.historyRequested()
        }
        AgentActionButton {
            size: ClockStyle.iconButton
            iconSize: ClockStyle.iconNormal
            glyph: "edit_square"
            tip: Translation.tr("New chat (Ctrl+N)")
            onClicked: AgentService.newSession()
        }
    }

    Swapped {
        shown: root.searching

        ToolbarTextField {
            id: field
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: ClockStyle.buttonHeight
            leftPadding: ClockStyle.gapLarge + ClockStyle.iconNormal + ClockStyle.gapSmall
            rightPadding: count.visible ? count.implicitWidth + ClockStyle.gapLarge + ClockStyle.gapSmall : ClockStyle.gapLarge
            colBackground: Appearance.colors.colLayer2
            placeholderText: Translation.tr("Find in this chat")
            // One line: Enter is "next", never a newline.
            Keys.onReturnPressed: event => root.stepped((event.modifiers & Qt.ShiftModifier) ? -1 : 1)
            Keys.onEnterPressed: event => root.stepped((event.modifiers & Qt.ShiftModifier) ? -1 : 1)
            Keys.onEscapePressed: root.searchClosed()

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
            StyledText {
                id: count
                anchors {
                    right: parent.right
                    rightMargin: ClockStyle.gapLarge
                    verticalCenter: parent.verticalCenter
                }
                visible: field.text.trim().length > 0
                text: root.hits === 0 ? Translation.tr("No matches")
                    : Translation.tr("%1 of %2").arg(root.hit + 1).arg(`${root.hits}${root.capped ? "+" : ""}`)
                font.family: root.hits > 0 ? ClockStyle.fontNumbers : ClockStyle.fontMain
                font.pixelSize: ClockStyle.textSmall
                color: ClockStyle.colSubtext
            }
        }
        AgentActionButton {
            size: ClockStyle.iconButton
            iconSize: ClockStyle.iconNormal
            enabled: root.hits > 0
            glyph: "keyboard_arrow_up"
            tip: Translation.tr("Previous match (Shift+Enter)")
            onClicked: root.stepped(-1)
        }
        AgentActionButton {
            size: ClockStyle.iconButton
            iconSize: ClockStyle.iconNormal
            enabled: root.hits > 0
            glyph: "keyboard_arrow_down"
            tip: Translation.tr("Next match (Enter)")
            onClicked: root.stepped(1)
        }
        AgentActionButton {
            size: ClockStyle.iconButton
            iconSize: ClockStyle.iconNormal
            glyph: "close"
            tip: Translation.tr("Close the search (Esc)")
            onClicked: root.searchClosed()
        }
    }
}

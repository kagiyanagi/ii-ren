pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * Which agent answers. Each is a program of its own, signed in on its own, and its chats stay
 * with it; only those installed here and turned on are listed.
 */
AgentPopover {
    id: root

    cardWidth: 340

    body: ColumnLayout {
        spacing: 2

        AgentPopoverTitle {
            text: Translation.tr("Who should answer?")
        }
        Repeater {
            model: AgentService.backends

            AgentChoiceRow {
                id: agentRow
                required property var modelData
                required property int index
                title: modelData.label
                summary: modelData.plan
                chosen: AgentService.backend?.id === modelData.id
                first: index === 0
                last: index === AgentService.backends.length - 1
                onClicked: {
                    AgentService.setBackend(modelData.id);
                    root.close();
                }

                leading: AgentBrandIcon {
                    agentId: agentRow.modelData.id
                    size: ClockStyle.iconNormal
                    color: agentRow.colContent
                }
                MaterialSymbol {
                    visible: agentRow.chosen
                    text: "check"
                    iconSize: ClockStyle.iconNormal
                    color: agentRow.colContent
                }
            }
        }
        AgentChoiceRow {
            Layout.topMargin: ClockStyle.gapSmall
            symbol: "settings"
            title: Translation.tr("Agent settings")
            summary: Translation.tr("Install, sign in or turn off an agent")
            first: true
            last: true
            onClicked: {
                root.close();
                GlobalStates.openSettingsPage("agent");
            }
        }
    }
}

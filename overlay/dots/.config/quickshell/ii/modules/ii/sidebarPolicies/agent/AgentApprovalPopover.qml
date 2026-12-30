pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.ii.clock.components

/**
 * How much the agent may do before it asks. Nothing here keeps state: the choice goes through
 * the bridge and comes back with the session, and each agent maps the three onto its own modes.
 */
AgentPopover {
    id: root

    readonly property var modes: [
        { id: "manual", symbol: "back_hand", title: Translation.tr("Ask every time"), summary: Translation.tr("Checks with you before every action") },
        { id: "smart", symbol: "shield", title: Translation.tr("Ask when it matters"), summary: Translation.tr("Checks with you only when something looks risky") },
        { id: "off", symbol: "gpp_maybe", title: Translation.tr("Never ask"), summary: Translation.tr("Full access to this computer. Only for when you are watching closely") }
    ]
    readonly property var mode: root.modes.find(m => m.id === AgentService.approvalMode) ?? null
    /** What the button that opens this shows, and says. */
    readonly property string symbol: root.mode?.symbol ?? "shield"
    readonly property string tip: root.mode ? `${root.mode.title}\n${root.mode.summary}`
        : Translation.tr("This chat is set to “%1”, which has no setting here").arg(AgentService.approvalMode)

    opensUp: true
    cardWidth: 320

    body: ColumnLayout {
        spacing: 2

        AgentPopoverTitle {
            text: Translation.tr("When should it ask first?")
        }
        Repeater {
            model: root.modes

            AgentChoiceRow {
                required property var modelData
                required property int index
                symbol: modelData.symbol
                title: modelData.title
                summary: modelData.summary
                critical: modelData.id === "off"
                chosen: modelData.id === AgentService.approvalMode
                first: index === 0
                last: index === root.modes.length - 1
                onClicked: {
                    AgentService.setApprovalMode(modelData.id);
                    root.close();
                }
            }
        }
    }
}

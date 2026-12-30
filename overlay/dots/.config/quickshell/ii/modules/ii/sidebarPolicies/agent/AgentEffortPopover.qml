pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * How hard the model thinks. The levels are the current model's own, so one that takes fewer
 * shows fewer. Applies to the running chat; the bridge remembers it per agent.
 */
AgentPopover {
    id: root

    opensUp: true
    cardWidth: 300

    body: ColumnLayout {
        spacing: 2

        AgentPopoverTitle {
            text: Translation.tr("How hard should it think?")
        }
        Repeater {
            model: AgentService.effortOptions

            AgentChoiceRow {
                required property var modelData
                required property int index
                symbol: "neurology"
                title: modelData.label
                summary: modelData.description ?? ""
                chosen: modelData.id === AgentService.currentEffort
                first: index === 0
                last: index === AgentService.effortOptions.length - 1
                onClicked: {
                    AgentService.setEffort(modelData.id);
                    root.close();
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            Layout.margins: ClockStyle.gapTiny
            Layout.topMargin: ClockStyle.gapSmall
            wrapMode: Text.Wrap
            text: Translation.tr("More effort does better on hard problems, but is slower and uses more of your plan.")
            font.pixelSize: ClockStyle.textSmall
            color: ClockStyle.colSubtext
        }
    }
}

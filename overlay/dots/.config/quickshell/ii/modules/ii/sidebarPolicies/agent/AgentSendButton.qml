import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * Send, and the page's one loud control. While a reply runs and the box is empty it is Stop,
 * squared off; while the agent waits on you it steps back to tonal, as the card is loud then.
 */
RippleButton {
    id: root

    property bool hasText: false
    property bool blocked: false
    property real size: ClockStyle.buttonHeight
    readonly property bool stops: AgentService.busy && !root.hasText

    padding: 0
    implicitWidth: root.size
    implicitHeight: root.size
    enabled: root.hasText || root.stops
    buttonRadius: root.stops ? ClockStyle.radiusSmall : root.height / 2
    buttonRadiusPressed: ClockStyle.radiusSmall
    colBackground: root.blocked ? ClockStyle.colSecondaryContainer : ClockStyle.colPrimary
    colBackgroundHover: root.blocked ? ClockStyle.colSecondaryContainerHover : ClockStyle.colPrimaryHover
    colRipple: root.blocked ? ClockStyle.colSecondaryContainerActive : ClockStyle.colPrimaryActive
    colStateLayer: root.colContent
    readonly property color colContent: root.blocked ? ClockStyle.colOnSecondaryContainer : ClockStyle.colOnPrimary

    contentItem: Item {
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.stops ? "stop" : "arrow_upward"
            iconSize: ClockStyle.iconNormal + 2
            fill: 1
            color: root.colContent
        }
    }

    StyledToolTip {
        text: root.stops ? Translation.tr("Stop the reply (Esc)")
            : AgentService.busy ? Translation.tr("Add it to the reply in progress (Enter)") : Translation.tr("Send (Enter)")
    }
}

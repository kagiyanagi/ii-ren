import QtQuick
import qs.modules.common
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.transcribe

/** A choice in one of the agent's popovers: SpeechChoiceRow on a floating card's colours. */
SpeechChoiceRow {
    id: root

    /** The choice that gives something away: said in the error family when it is the one in force. */
    property bool critical: false
    /** Where the arrow keys are, in a list driven from a search field. */
    property bool current: false

    readonly property bool alarmed: root.critical && root.chosen

    colContent: root.alarmed ? ClockStyle.colOnErrorContainer : root.chosen ? ClockStyle.colOnSecondaryContainer : ClockStyle.colOnSurface
    colBackground: root.alarmed ? ClockStyle.colErrorContainer : root.chosen ? ClockStyle.colSecondaryContainer
        : root.current ? ClockStyle.colFieldHover : ClockStyle.colField
    colBackgroundHover: root.alarmed ? ClockStyle.colErrorContainerHover : root.chosen ? ClockStyle.colSecondaryContainerHover : ClockStyle.colFieldHover
    colRipple: root.alarmed ? ClockStyle.colErrorContainerHover : root.chosen ? ClockStyle.colSecondaryContainerActive : Appearance.colors.colSurfaceContainerHighestActive
    colStateLayer: root.colContent
}

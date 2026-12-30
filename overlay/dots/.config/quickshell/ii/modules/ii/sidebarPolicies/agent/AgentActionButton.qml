import QtQuick
import qs.modules.common
import qs.modules.ii.clock.components

/**
 * The small icon button that acts on something said: copy, read, retry, run. `confirm()`
 * shows a check for a moment, for an action that leaves nothing else to see.
 */
ClockIconButton {
    id: root

    property string glyph: ""
    property string tip: ""
    property string confirmedTip: ""
    property bool confirmed: false

    function confirm(): void {
        root.confirmed = true;
        confirmTimer.restart();
    }

    symbol: root.confirmed ? "check" : root.glyph
    tooltip: root.confirmed && root.confirmedTip.length > 0 ? root.confirmedTip : root.tip
    size: 32
    iconSize: ClockStyle.iconSmall + 2
    colBackgroundHover: Appearance.colors.colLayer1Hover
    colRipple: Appearance.colors.colLayer1Active
    // On, it is tonal: the one filled control of the page is Send.
    colBackgroundToggled: ClockStyle.colSecondaryContainer
    colBackgroundToggledHover: ClockStyle.colSecondaryContainerHover
    colRippleToggled: ClockStyle.colSecondaryContainerActive
    colStateLayer: root.colIcon
    colIcon: root.toggled ? ClockStyle.colOnSecondaryContainer : ClockStyle.colSubtext

    Timer {
        id: confirmTimer
        interval: 1500
        onTriggered: root.confirmed = false
    }
}

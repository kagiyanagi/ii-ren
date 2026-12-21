import QtQuick
import qs.services
import qs.modules.common

// One of the user's own tiles, by id. A tile with no off command only runs,
// so it never shows as on and has no state to tell.
QuickToggleModel {
    id: root
    property string toggleId: ""
    readonly property var entry: CustomToggles.get(root.toggleId)
    readonly property bool switches: CustomToggles.switches(root.toggleId)

    name: root.entry?.name || Translation.tr("Custom toggle")
    icon: root.entry?.icon || "terminal"
    hasStatusText: root.switches
    statusText: root.toggled ? Translation.tr("On") : Translation.tr("Off")
    tooltipText: Translation.tr("%1 | Right-click to edit").arg(root.name)

    available: root.entry !== null
    toggled: CustomToggles.isToggled(root.toggleId)
    mainAction: () => CustomToggles.toggle(root.toggleId)
    hasMenu: true
}

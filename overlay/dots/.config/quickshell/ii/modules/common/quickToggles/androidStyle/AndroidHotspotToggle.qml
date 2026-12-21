import qs.services
import qs.modules.common.models.quickToggles

AndroidQuickToggleButton {
    id: root
    toggleModel: HotspotToggle {
        id: hotspotModel
    }
    // A tap that cannot start it yet (no name and password, or dnsmasq missing)
    // opens the dialog, which says what is missing, rather than doing nothing.
    mainAction: () => (Hotspot.active || hotspotModel.canStart) ? hotspotModel.mainAction() : root.openMenu()
}

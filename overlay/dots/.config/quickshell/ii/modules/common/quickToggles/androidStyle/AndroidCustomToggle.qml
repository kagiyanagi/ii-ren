import qs.modules.common.models.quickToggles

AndroidQuickToggleButton {
    id: root
    toggleModel: CustomToggle {
        toggleId: root.buttonData?.id ?? ""
    }
    onOpenMenu: root.panel?.openCustomToggleDialog(root.buttonData?.id ?? "")
}

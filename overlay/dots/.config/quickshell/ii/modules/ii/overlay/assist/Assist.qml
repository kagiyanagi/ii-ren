import qs.services
import qs.modules.ii.overlay

/** The sidebar's agent over whatever is on screen. Pinned, it stays there. */
StyledOverlayWidget {
    id: root
    title: Translation.tr("Assist")
    minimumWidth: 380
    minimumHeight: 240
    showCenterButton: true

    contentItem: AssistContent {
        radius: root.contentRadius
        onScreen: root.visible
    }
}

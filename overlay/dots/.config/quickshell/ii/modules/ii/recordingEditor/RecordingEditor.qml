import qs
import qs.modules.common
import qs.services
import QtQuick
import Quickshell

/**
 * The video editor's window. Its 1200 × 760 opening size gives way to the screen,
 * and the content rearranges from 420px up (RecordingEditorContent).
 */
FloatingWindow {
    id: root

    title: Translation.tr("Video editor")
    visible: GlobalStates.videoEditorOpen
    color: Appearance.colors.colLayer0
    implicitWidth: Math.round(Math.min(1200, (root.screen?.width ?? 1920) * 0.9))
    implicitHeight: Math.round(Math.min(760, (root.screen?.height ?? 1080) * 0.85))
    minimumSize: Qt.size(420, 640)

    onVisibleChanged: {
        if (root.visible)
            return;
        // Closed by the compositor (Super+Q) rather than through the flag:
        // without this every later open writes the value the flag already has.
        if (GlobalStates.videoEditorOpen)
            GlobalStates.videoEditorOpen = false;
        GlobalStates.videoEditorRenderPageOpen = false;
    }

    RecordingEditorContent {
        anchors.fill: parent
        shown: root.visible
    }
}

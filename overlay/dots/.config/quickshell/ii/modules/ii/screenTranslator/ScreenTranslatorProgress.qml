import QtQuick
import qs.services
import qs.modules.common.widgets

/** How far the download is; a sweep while the helper cannot tell. */
Item {
    id: root

    property color colContent
    readonly property bool measured: ScreenTranslation.progress >= 0

    implicitHeight: bar.implicitHeight

    StyledProgressBar {
        id: bar
        width: parent.width
        visible: root.measured
        value: Math.max(0, ScreenTranslation.progress)
        trackColor: Qt.alpha(root.colContent, 0.16)
    }
    Loader {
        width: parent.width
        active: root.visible && !root.measured
        sourceComponent: StyledIndeterminateProgressBar {}
    }
}

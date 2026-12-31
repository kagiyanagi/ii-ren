import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/** The lock options' part about the picture's subject: whether it is there, and what it covers. */
ColumnLayout {
    id: root

    property string screenName: ""
    readonly property var depth: Config.options.lock.depth
    readonly property var background: Config.options.background
    readonly property string path: root.background.useSeparateLockscreenWallpaper && (root.background.lockscreenWallpaperPath ?? "") !== ""
        ? FileUtils.trimFileProtocol(root.background.lockscreenWallpaperPath) : WallpaperLayout.sourcePathFor(root.screenName)

    spacing: 3

    EditPanelSectionLabel {
        text: Translation.tr("Wallpaper subject")
    }
    EditPanelRow {
        Layout.fillWidth: true
        first: true
        last: !root.depth.enable
        symbol: "layers"
        title: Translation.tr("Subject in front of the clock")
        subtitle: root.depth.enable && !DepthEffect.active && root.depth.image === ""
            ? Translation.tr("Nothing to show yet: use a cutout of your own, or turn on the Depth effect in Settings") : ""
        subtitleWrap: true
        trailingKind: "switch"
        switchChecked: root.depth.enable
        onActivated: Config.options.lock.depth.enable = !root.depth.enable
    }
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.depth.enable
        first: false
        last: false
        symbol: "schedule"
        title: Translation.tr("Keep the clock in front")
        trailingKind: "switch"
        switchChecked: root.depth.clockInFront
        onActivated: Config.options.lock.depth.clockInFront = !root.depth.clockInFront
    }
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.depth.enable
        first: false
        last: true
        symbol: "widgets"
        title: Translation.tr("Keep the tiles in front")
        subtitle: Translation.tr("Those under the clock. A desktop widget has this in its own menu")
        subtitleWrap: true
        trailingKind: "switch"
        switchChecked: root.depth.widgetsInFront
        onActivated: Config.options.lock.depth.widgetsInFront = !root.depth.widgetsInFront
    }
    EditSubjectRows {
        Layout.fillWidth: true
        path: root.path
        ownKey: OwnCutout.lockKey
    }
}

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
        title: Translation.tr("Subject in front")
        subtitle: root.depth.enable && !DepthEffect.active && root.depth.image === ""
            ? Translation.tr("Nothing to show yet: use a cutout of your own, or turn on the Depth effect in Settings") : ""
        subtitleWrap: true
        trailingKind: "switch"
        switchChecked: root.depth.enable
        onActivated: Config.options.lock.depth.enable = !root.depth.enable
    }
    Repeater {
        model: [
            { "piece": "clock", "symbol": "schedule", "title": Translation.tr("Clock behind it") },
            { "piece": "tiles", "symbol": "widgets", "title": Translation.tr("Lock widgets behind it") },
            { "piece": "cards", "symbol": "notifications", "title": Translation.tr("Notifications behind it") }
        ]
        EditPanelRow {
            required property var modelData
            required property int index
            Layout.fillWidth: true
            visible: root.depth.enable
            first: false
            last: index === 2
            symbol: modelData.symbol
            title: modelData.title
            subtitle: index === 2 ? Translation.tr("A desktop widget has this in its own menu") : ""
            subtitleWrap: true
            trailingKind: "switch"
            switchChecked: Config.lockPieceBehind(modelData.piece)
            onActivated: Config.setLockPieceBehind(modelData.piece, !Config.lockPieceBehind(modelData.piece))
        }
    }
    EditSubjectRows {
        Layout.fillWidth: true
        path: root.path
        ownKey: OwnCutout.lockKey
    }
}

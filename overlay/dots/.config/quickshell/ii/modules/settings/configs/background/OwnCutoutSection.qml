import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * A cut-out of the user's own in Settings: choosing it, and the way to Edit Mode, where it is
 * put in its place on the picture itself. Without a `key` it is the wallpaper's on the screen
 * in use; OwnCutout.lockKey is the lock screen's.
 */
ContentSubsection {
    id: root

    property string key: ""
    readonly property string monitor: Hyprland.focusedMonitor?.name ?? ""
    readonly property string target: root.key !== "" ? root.key : WallpaperLayout.sourcePathFor(root.monitor)
    // Read again on each write.
    readonly property var own: OwnCutout.savedFor(root.target)
    readonly property string file: root.own?.image ?? ""

    title: Translation.tr("Your own cutout")
    icon: "add_photo_alternate"
    Layout.fillWidth: true

    StyledText {
        Layout.fillWidth: true
        text: OwnCutout.noPicker ? Translation.tr("Install kdialog or zenity to choose a file.")
            : root.file === "" ? Translation.tr("Any picture with a see-through background can be the subject, such as a PNG of a person. It needs no model.")
            : OwnCutout.broken[root.file] === true ? Translation.tr("%1 would not open. It may have been moved or deleted.").arg(root.file.split("/").pop())
            : root.key !== "" ? Translation.tr("%1 is on the lock screen.").arg(root.file.split("/").pop())
            : Translation.tr("%1 is on this wallpaper.").arg(root.file.split("/").pop())
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: OwnCutout.noPicker || OwnCutout.broken[root.file] === true ? Appearance.colors.colError : Appearance.colors.colSubtext
    }
    Flow {
        Layout.fillWidth: true
        spacing: 8
        AppRowButton {
            symbol: "image"
            enabled: root.target !== ""
            label: root.file === "" ? Translation.tr("Choose a picture") : Translation.tr("Change")
            onClicked: OwnCutout.pick(root.target)
        }
        AppRowButton {
            visible: root.file !== "" && OwnCutout.broken[root.file] !== true
            symbol: "open_with"
            label: Translation.tr("Move and resize")
            onClicked: OwnCutout.openPlacing(root.target, root.monitor)
        }
        AppRowButton {
            visible: root.file !== ""
            danger: true
            symbol: "delete"
            label: Translation.tr("Remove")
            onClicked: OwnCutout.remove(root.target)
        }
    }
}

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/** Where the lock's cut-out comes from: the Depth effect's own, or a picture of one's own. */
ContentSubsection {
    id: root

    readonly property var conf: Config.options.lock.depth
    readonly property bool own: root.conf.image !== ""

    title: Translation.tr("Subject picture")
    icon: "person"
    Layout.fillWidth: true

    StyledText {
        Layout.fillWidth: true
        text: root.own ? root.conf.image.split("/").pop()
            : DepthEffect.active ? Translation.tr("Cut out of the lock screen's wallpaper by the Depth effect.")
            : Translation.tr("Nothing to show yet: turn on the Depth effect in Settings, Wallpaper, or choose a see-through picture the size of the wallpaper.")
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
    RowLayout {
        spacing: 8
        AppRowButton {
            symbol: "image"
            label: Translation.tr("Choose a picture")
            onClicked: file.open()
        }
        AppRowButton {
            visible: root.own
            symbol: "restart_alt"
            label: Translation.tr("Use the Depth effect")
            onClicked: root.conf.image = ""
        }
    }
    // Not a visible child: the card lays out what it is given.
    property LockFilePicker file: LockFilePicker {
        id: file
        patterns: "*.png *.webp"
        onPicked: path => root.conf.image = path
    }
}

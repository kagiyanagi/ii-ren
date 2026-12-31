import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.configs.background
import qs.services

/** The lock's cut-out: where it comes from, and what it stands in front of. */
ColumnLayout {
    id: root

    readonly property var conf: Config.options.lock.depth
    readonly property bool own: root.conf.image !== ""

    Layout.fillWidth: true
    spacing: 4

    ConfigSwitch {
        buttonIcon: "schedule"
        text: Translation.tr("Clock behind the subject")
        checked: Config.lockPieceBehind("clock")
        onCheckedChanged: Config.setLockPieceBehind("clock", checked)
    }
    ConfigSwitch {
        buttonIcon: "widgets"
        text: Translation.tr("Lock widgets behind the subject")
        checked: Config.lockPieceBehind("tiles")
        onCheckedChanged: Config.setLockPieceBehind("tiles", checked)
        StyledToolTip {
            text: Translation.tr("Those under the clock. For a desktop widget kept on the lock screen, choose it in the widget's own menu in Edit Mode.")
        }
    }
    ConfigSwitch {
        buttonIcon: "notifications"
        text: Translation.tr("Notifications behind the subject")
        checked: Config.lockPieceBehind("cards")
        onCheckedChanged: Config.setLockPieceBehind("cards", checked)
    }
    StyledText {
        Layout.fillWidth: true
        Layout.topMargin: 8
        text: root.own ? Translation.tr("Your own cutout takes the place of the wallpaper's subject.")
            : DepthEffect.active ? Translation.tr("The Depth effect cuts the subject out of the lock screen's wallpaper, a picture or a video.")
            : Translation.tr("Nothing to show yet: turn on the Depth effect in Settings, Wallpaper, or use a cutout of your own.")
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
    OwnCutoutSection {
        key: OwnCutout.lockKey
    }
}

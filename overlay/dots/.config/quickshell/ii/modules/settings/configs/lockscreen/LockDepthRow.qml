import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.configs.background
import qs.services

/** The lock's cut-out: where it comes from, and what it stands in front of. */
ColumnLayout {
    id: root

    readonly property var conf: LockTarget.lock.depth
    readonly property bool own: (root.conf.image ?? "") !== ""

    Layout.fillWidth: true
    spacing: 4

    ConfigSwitch {
        buttonIcon: "schedule"
        text: Translation.tr("Clock behind the subject")
        checked: LockTarget.behind("clock")
        onCheckedChanged: LockTarget.setBehind("clock", checked)
    }
    ConfigSwitch {
        buttonIcon: "widgets"
        text: !LockTarget.login ? Translation.tr("Lock widgets behind the subject") : Translation.tr("Login widgets behind the subject")
        checked: LockTarget.behind("tiles")
        onCheckedChanged: LockTarget.setBehind("tiles", checked)
        StyledToolTip {
            extraVisibleCondition: !LockTarget.login
            text: Translation.tr("Those under the clock. For a desktop widget kept on the lock screen, choose it in the widget's own menu in Edit Mode.")
        }
    }
    ConfigSwitch {
        visible: !LockTarget.login
        buttonIcon: "notifications"
        text: Translation.tr("Notifications behind the subject")
        checked: Config.lockPieceBehind("cards")
        onCheckedChanged: Config.setLockPieceBehind("cards", checked)
    }
    StyledText {
        Layout.fillWidth: true
        Layout.topMargin: 8
        text: LockTarget.login ? Translation.tr("The subject comes from the wallpaper: its own cutout, or the Depth effect's.")
            : root.own ? Translation.tr("Your own cutout takes the place of the wallpaper's subject.")
            : DepthEffect.active ? Translation.tr("The Depth effect cuts the subject out of the lock screen's wallpaper, a picture or a video.")
            : Translation.tr("Nothing to show yet: turn on the Depth effect in Settings, Wallpaper, or use a cutout of your own.")
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
    OwnCutoutSection {
        visible: !LockTarget.login
        key: OwnCutout.lockKey
    }
}

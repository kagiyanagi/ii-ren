import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * A page of the login screen's own look, the login live on top. Search opens one by itself,
 * so it says when the look it edits is not the one worn.
 */
LockPageFrame {
    id: root

    readonly property bool own: !LoginScreen.conf.follow
    stage: Component {
        LoginStage {}
    }

    NoticeBox {
        visible: !root.own
        Layout.fillWidth: true
        materialIcon: "sync"
        text: Translation.tr("The login screen looks like the lock screen. These wait until it has a look of its own.")
        AppRowButton {
            symbol: "tune"
            label: Translation.tr("Give it one")
            onClicked: LoginScreen.setFollow(false)
        }
    }
    LoginTarget {
        parent: root
    }
}

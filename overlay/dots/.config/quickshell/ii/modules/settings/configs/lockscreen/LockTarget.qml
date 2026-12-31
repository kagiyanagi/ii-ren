pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common
import qs.services

/**
 * Whose look the clock, weather, widgets and background pages edit: the lock screen's, or
 * the login screen's own of the same form while its page (LoginConfig.qml) is in front.
 */
Singleton {
    id: root

    // Pages of the login screen that show (LoginTarget.qml counts them).
    property int pages: 0
    readonly property bool login: root.pages > 0
    readonly property var lock: root.login ? LoginScreen.conf.look : Config.options.lock

    // The lock's go through Edit Mode's history, which the login screen has no part in.
    function behind(piece: string): bool {
        return root.login ? Array.from(root.lock.depth.behindSubject).includes(piece) : Config.lockPieceBehind(piece);
    }
    function setBehind(piece: string, behind: bool): void {
        if (!root.login)
            Config.setLockPieceBehind(piece, behind);
        else if (root.behind(piece) !== behind)
            root.lock.depth.behindSubject = Array.from(root.lock.depth.behindSubject).filter(entry => entry !== piece).concat(behind ? [piece] : []);
    }
}

import QtQuick
import qs.services

/** The login screen's backend in a preview: who and what SDDM will offer, and nothing happens. */
QtObject {
    id: root

    readonly property var users: (LoginScreen.status?.users ?? [{ "name": LoginScreen.username, "realName": "" }]).map(user => ({
        "name": user.name,
        "realName": user.realName,
        "icon": user.name === LoginScreen.username ? LoginScreen.avatar : ""
    }))
    readonly property string lastUser: LoginScreen.username
    readonly property bool allUsers: true
    readonly property var sessions: LoginScreen.status?.sessions ?? []
    property int session: Math.max(0, root.sessions.indexOf("Hyprland"))
    readonly property var layouts: (LoginScreen.status?.layouts ?? []).map(layout => ({ "short": layout, "long": "" }))
    property int layout: 0
    readonly property bool capsLock: false
    readonly property bool canSleep: true
    readonly property bool canPowerOff: true
    readonly property bool canReboot: true

    signal accepted
    signal refused
    signal said(message: string)
    signal stirred

    function login(user: string, password: string, session: int): void {}
    function sleep(): void {}
    function powerOff(): void {}
    function reboot(): void {}
    function stir(): void {}
}

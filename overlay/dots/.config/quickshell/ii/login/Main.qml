pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import qs.modules.common
import qs.modules.ii.login
import qs.services

/**
 * SDDM's side of the login screen (modules/ii/login): its users, sessions and answers as the
 * `backend` LoginContext asks for. `sddm`, `userModel`, `sessionModel`, `keyboard`, `config`
 * and `primaryScreen` are SDDM's. Each screen has a greeter window, and an engine, of its own.
 */
Rectangle {
    id: root

    color: "black"
    width: Screen.width
    height: Screen.height
    focus: true

    // The settings come before anything that reads them.
    property bool told: false
    Component.onCompleted: {
        Config.load(String(config.look ?? ""));
        Translation.words = Config.given.words ?? ({});
        if (Config.given.palette)
            Appearance.applyPalette(JSON.stringify(Config.given.palette));
        root.told = true;
    }

    Instantiator {
        model: root.told ? Config.given.fonts ?? [] : []
        FontLoader {
            required property string modelData
            source: LockTheme.fileUrl(modelData)
        }
    }

    // SDDM's lists are models: read once, as a greeter lives for one login.
    Instantiator {
        id: people
        model: userModel
        QtObject {
            required property string name
            required property string realName
            required property string icon
        }
    }
    Instantiator {
        id: desktops
        model: sessionModel
        QtObject {
            required property string name
            required property int type
        }
    }
    function read(list: Instantiator, make: var): var {
        const items = [];
        for (let i = 0; i < list.count; i++)
            items.push(make(list.objectAt(i)));
        return items;
    }

    Loader {
        anchors.fill: parent
        active: root.told
        focus: true
        sourceComponent: LoginScene {
            onOpened: if (!root.stays)
                root.Window.window.close()
            picture: (Config.given.pictures ?? ({}))[Screen.name] ?? (Config.given.pictures ?? ({}))[""] ?? null
            // One screen has the field; the others show the time.
            withForm: primaryScreen || Qt.application.screens.length === 1
            context: LoginContext {
                id: context
                backend: backend
                onUserChanged: SystemInfo.username = context.user.realName || context.user.name
                Component.onCompleted: SystemInfo.username = context.user.realName || context.user.name
            }
        }
    }

    // SDDM closes the window the moment the password is right, and the way in is not drawn yet.
    // Only that close is refused: quitting asks again, and SDDM stops the greeter 5 s in.
    property bool closeRefused: false
    // The wallpaper then stands until the session has its own screen. An X11 session comes up on
    // this very one, so there the window goes.
    readonly property bool stays: Qt.platform.pluginName === "xcb" && desktops.objectAt(backend.session)?.type === 2
    Connections {
        target: root.Window.window
        function onClosing(close): void {
            if (root.closeRefused || !root.told)
                return;
            root.closeRefused = true;
            close.accepted = false;
        }
    }

    QtObject {
        id: backend

        readonly property var person: Config.given.person ?? null
        readonly property var users: root.read(people, user => ({
            "name": user.name,
            "realName": user.realName,
            // The shell's own picture of who set this up; SDDM's stand-in for none is no picture.
            "icon": backend.person?.name === user.name ? backend.person.image ?? ""
                : /\/\.face\.icon$/.test(user.icon) && !user.icon.includes(user.name) ? "" : user.icon
        }))
        readonly property string lastUser: userModel.lastUser
        readonly property bool allUsers: userModel.containsAllUsers
        readonly property var sessions: root.read(desktops, session => session.name)
        property int session: Math.max(0, sessionModel.lastIndex)
        readonly property var layouts: keyboard.enabled ? Array.from(keyboard.layouts).map(layout => ({ "short": layout.shortName, "long": layout.longName })) : []
        property int layout: keyboard.currentLayout
        onLayoutChanged: if (keyboard.currentLayout !== backend.layout)
            keyboard.currentLayout = backend.layout
        readonly property bool capsLock: keyboard.capsLock
        readonly property bool canSleep: sddm.canSuspend
        readonly property bool canPowerOff: sddm.canPowerOff
        readonly property bool canReboot: sddm.canReboot

        signal accepted
        signal refused
        signal said(message: string)

        function login(user: string, password: string, session: int): void {
            sddm.login(user, password, session);
        }
        function sleep(): void {
            sddm.suspend();
        }
        function powerOff(): void {
            sddm.powerOff();
        }
        function reboot(): void {
            sddm.reboot();
        }
    }
    Connections {
        target: sddm
        function onLoginSucceeded(): void {
            backend.accepted();
        }
        function onLoginFailed(): void {
            backend.refused();
        }
        function onInformationMessage(message: string): void {
            backend.said(message);
        }
    }
    Connections {
        target: keyboard
        function onCurrentLayoutChanged(): void {
            backend.layout = keyboard.currentLayout;
        }
    }
}

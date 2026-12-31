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

    readonly property bool hasForm: primaryScreen || Qt.application.screens.length === 1
    Loader {
        anchors.fill: parent
        active: root.told
        focus: true
        sourceComponent: LoginScene {
            onOpened: root.Window.window.close()
            playing: !root.closed
            picture: (Config.given.pictures ?? ({}))[Screen.name] ?? (Config.given.pictures ?? ({}))[""] ?? null
            // One screen has the field; the others show the time.
            withForm: root.hasForm
            context: LoginContext {
                id: context
                backend: backend
                onUserChanged: SystemInfo.username = context.user.realName || context.user.name
                Component.onCompleted: SystemInfo.username = context.user.realName || context.user.name
            }
        }
    }

    // SDDM closes the window the moment the password is right, and the way in is not drawn yet:
    // that one close is refused. Not on X11 before a Wayland session, which has a VT of its own:
    // a frame begun once X has lost the screen never ends, and the greeter with it.
    property bool closeRefused: false
    property bool closed: false
    Connections {
        target: root.Window.window
        function onClosing(close): void {
            const leavesX = Qt.platform.pluginName === "xcb" && desktops.objectAt(backend.session)?.type !== 1;
            if (root.closeRefused || !root.told || leavesX) {
                root.closed = true;
                return;
            }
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
        signal stirred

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
        // Each screen has an engine of its own, and SDDM's object is the one thing they share.
        function stir(): void {
            sddm.objectName = `stirred ${Date.now()}`;
        }
    }
    Connections {
        target: sddm
        function onObjectNameChanged(): void {
            backend.stirred();
            // A click on another screen took the keyboard there, where nothing can be typed.
            if (root.hasForm && !root.Window.active)
                root.Window.window?.requestActivate();
        }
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

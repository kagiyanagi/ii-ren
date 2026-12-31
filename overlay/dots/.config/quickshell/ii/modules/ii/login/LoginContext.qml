import QtQuick
import qs.services

/**
 * Who is logging in and how far they are: what LockContext is to the lock. It knows no
 * SDDM, only a `backend` (login/Main.qml's, or LoginPreviewBackend) with
 *   users [{ name, realName, icon }], lastUser, allUsers, sessions [name], session, layouts
 *   [{ short, long }], layout, capsLock, canSleep, canPowerOff, canReboot,
 *   login(user, password, session), sleep(), powerOff(), reboot(), stir(),
 *   and the signals accepted(), refused(), said(message) and stirred(), which every screen
 *   gets after a stir() on any of them.
 */
QtObject {
    id: root

    required property QtObject backend

    // What is in the field: the password, or a name while one is asked for.
    property string currentText: ""
    property bool busy: false
    property bool accepted: false
    // PAM's own words, a lockout for one. They stay until the next try: they are the reason
    // nothing typed works.
    property string words: ""
    property bool wrong: false
    readonly property string message: root.words !== "" ? root.words : root.wrong ? Translation.tr("Incorrect password") : ""

    signal refused
    signal shouldFocus

    // ── Who ─────────────────────────────────────────────────────────────────
    readonly property var users: root.backend.users
    // A name typed by hand: for one SDDM does not list, or where it lists nobody.
    property bool byName: root.users.length === 0
    property string typedName: ""
    property string chosenName: ""
    readonly property bool askingName: root.byName && root.typedName === ""
    readonly property var user: {
        if (root.byName)
            return { "name": root.typedName, "realName": root.typedName, "icon": "" };
        return root.users.find(user => user.name === (root.chosenName || root.backend.lastUser)) ?? root.users[0];
    }
    readonly property bool canChoose: root.users.length > 1 || (root.users.length > 0 && !root.backend.allUsers)

    function choose(name: string): void {
        root.clear();
        root.byName = false;
        root.typedName = "";
        root.chosenName = name;
        root.shouldFocus();
    }
    function chooseByName(): void {
        root.clear();
        root.typedName = "";
        root.byName = true;
        root.shouldFocus();
    }
    // Esc: what is typed goes first, then the name typed before it, then the asking itself.
    function back(): void {
        if (root.currentText !== "")
            root.currentText = "";
        else if (root.byName && root.typedName !== "")
            root.chooseByName();
        else if (root.byName && root.users.length > 0)
            root.choose("");
    }

    // ── In ──────────────────────────────────────────────────────────────────
    function submit(): void {
        if (root.busy || root.accepted)
            return;
        if (root.askingName) {
            const name = root.currentText.trim();
            root.currentText = "";
            root.typedName = name;
            return;
        }
        root.words = "";
        root.wrong = false;
        root.busy = true;
        root.backend.login(root.user.name, root.currentText, root.backend.session);
    }
    function clear(): void {
        root.currentText = "";
        root.words = "";
        root.wrong = false;
    }
    // The screen goes dark. What PAM said stays: it is still why nothing works.
    function leave(): void {
        root.currentText = "";
        root.wrong = false;
    }
    function resetClearTimer(): void {
        forget.restart();
    }
    onCurrentTextChanged: {
        if (root.currentText !== "" && !root.busy)
            root.wrong = false;
        forget.restart();
    }

    readonly property Connections answers: Connections {
        target: root.backend
        function onAccepted(): void {
            root.words = "";
            root.accepted = true;
            root.busy = false;
        }
        function onRefused(): void {
            root.busy = false;
            root.currentText = "";
            root.wrong = true;
            root.refused();
            root.shouldFocus();
        }
        function onSaid(message: string): void {
            root.words = message.trim();
        }
    }
    // Half a password is not left standing for the next person: the lock's own ten seconds.
    readonly property Timer forgetting: Timer {
        id: forget
        interval: 10000
        onTriggered: if (!root.askingName && !root.busy)
            root.currentText = ""
    }
    // SDDM's own service may be gone: never a field that stays shut.
    readonly property Timer waiting: Timer {
        interval: 60000
        running: root.busy
        onTriggered: {
            root.busy = false;
            root.words = Translation.tr("No answer from the login service. Try again.");
            root.refused();
            root.shouldFocus();
        }
    }
}

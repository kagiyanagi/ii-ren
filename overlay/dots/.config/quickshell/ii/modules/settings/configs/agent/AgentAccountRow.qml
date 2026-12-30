pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.services.agent
import qs.modules.common
import qs.modules.common.widgets

/**
 * One agent's account: installed or not, signed in as whom, and the one thing to do about it.
 * Signing in is the agent's own: its program opens the browser and finishes there; this only
 * watches. What a job adds (progress, a code to paste) goes under its button, never over it.
 */
AppSettingRow {
    id: root

    required property AgentSetupAgent agent
    /** The vendor's own installer, for a terminal: those agents are not installed from here. */
    property string installCommand: ""

    readonly property var status: root.agent.status ?? ({})
    readonly property bool busy: root.agent.job.length > 0
    property bool copied: false
    /** Sign out was pressed once: the row says what it does, and the next press does it. */
    property bool armed: false

    readonly property string link: root.agent.link
    onLinkChanged: root.copied = false
    onBusyChanged: root.armed = false

    Timer {
        running: root.copied
        interval: 1500
        onTriggered: root.copied = false
    }
    Timer {
        running: root.armed
        interval: 5000
        onTriggered: root.armed = false
    }

    symbol: root.agent.signedIn === true ? "account_circle" : root.agent.checked && !root.agent.installed ? "deployed_code" : "login"

    title: {
        const a = root.agent;
        switch (a.job) {
        case "login":
            return Translation.tr("Waiting for you in the browser");
        case "logout":
            return Translation.tr("Signing out");
        case "install":
            return Translation.tr("Downloading Google's agent server");
        case "remove":
            return Translation.tr("Removing Google's agent server");
        }
        if (!a.checked)
            return Translation.tr("Looking for it");
        if (!a.installed)
            return a.customPath.length > 0 ? Translation.tr("Not found") : Translation.tr("Not installed");
        if (a.signedIn === true)
            return root.status.account || Translation.tr("Signed in");
        return a.signedIn === false ? Translation.tr("Signed out") : Translation.tr("Couldn't tell who is signed in");
    }

    description: {
        const a = root.agent;
        if (a.job === "login")
            return a.needsCode ? Translation.tr("Paste the code the browser shows to finish")
                : a.link.length > 0 ? Translation.tr("Finish on the page that opened. This goes on by itself")
                : Translation.tr("The sign-in page is opening");
        if (a.job === "install")
            return a.progress >= 0 ? Translation.tr("%1% of about 340 MB").arg(Math.round(a.progress * 100)) : Translation.tr("Asking Google for the newest version");
        if (root.busy || !a.checked)
            return "";
        if (a.jobError.length > 0)
            return a.jobError;
        if (root.armed)
            return Translation.tr("This signs %1 out in a terminal too. Your chats are kept").arg(a.label);
        if (!a.installed) {
            if (a.customPath.length > 0)
                return Translation.tr("There is nothing to run at %1").arg(a.customPath);
            return a.agentId === "antigravity" ? Translation.tr("Google's agent server for apps like this one, about 340 MB from Google")
                : Translation.tr("Install it in a terminal, then sign in here");
        }
        if (a.signedIn === true) {
            const parts = [root.status.plan, root.status.org, root.status.method].filter(part => (part ?? "").length > 0);
            if ((root.status.version ?? "").length > 0)
                parts.push(Translation.tr("version %1").arg(root.status.version));
            return parts.join(", ");
        }
        return a.signedIn === false ? Translation.tr("Sign in to use it from the sidebar, on your own plan") : root.status.error ?? "";
    }

    below: [
        Flow {
            Layout.fillWidth: true
            visible: actions.count > 0
            spacing: 8

            Repeater {
                id: actions
                model: {
                    const a = root.agent;
                    // All three from the start, so Cancel never moves; two wait for the link.
                    if (a.job === "login")
                        return ["open", "copyLink", "cancel"];
                    if (a.job === "install")
                        return ["cancel"];
                    if (root.busy || !a.checked)
                        return [];
                    if (!a.installed)
                        return a.customPath.length > 0 ? [] : a.agentId === "antigravity" ? ["install"] : ["copyInstall"];
                    return a.signedIn === true ? ["switch", "signOut"] : ["signIn"];
                }

                AppRowButton {
                    id: action
                    required property string modelData
                    readonly property var spec: ({
                        "open": ["open_in_new", Translation.tr("Open it again")],
                        "copyLink": [root.copied ? "check" : "content_copy", root.copied ? Translation.tr("Copied") : Translation.tr("Copy link")],
                        "cancel": ["close", Translation.tr("Cancel")],
                        "install": ["download", Translation.tr("Install")],
                        "copyInstall": [root.copied ? "check" : "content_copy", root.copied ? Translation.tr("Copied") : Translation.tr("Copy install command")],
                        "signIn": ["login", Translation.tr("Sign in")],
                        "switch": ["switch_account", Translation.tr("Switch account")],
                        "signOut": ["logout", root.armed ? Translation.tr("Sign out now") : Translation.tr("Sign out")]
                    })[action.modelData]

                    symbol: action.spec[0]
                    label: action.spec[1]
                    tooltip: action.modelData === "copyInstall" ? root.installCommand : ""
                    danger: action.modelData === "signOut"
                    filled: root.armed
                    enabled: !["open", "copyLink"].includes(action.modelData) || root.link.length > 0
                    onClicked: root.act(action.modelData)
                }
            }
        },
        StyledProgressBar {
            Layout.fillWidth: true
            visible: root.agent.job === "install" && root.agent.progress >= 0
            value: Math.max(0, root.agent.progress)
        },
        StyledIndeterminateProgressBar {
            Layout.fillWidth: true
            visible: root.agent.job === "install" && root.agent.progress < 0
        },
        RowLayout { // Claude Code by hand: the browser shows a code, and its program waits for it
            Layout.fillWidth: true
            visible: root.agent.needsCode
            spacing: 8

            MaterialTextField {
                id: codeField
                Layout.fillWidth: true
                placeholderText: Translation.tr("Code from the browser")
                onAccepted: root.agent.sendCode(codeField.text)
            }
            AppRowButton {
                symbol: "check"
                label: Translation.tr("Continue")
                enabled: codeField.text.trim().length > 0
                onClicked: root.agent.sendCode(codeField.text)
            }
        }
    ]

    function act(what: string): void {
        const a = root.agent;
        switch (what) {
        case "open":
            Qt.openUrlExternally(root.link);
            break;
        case "copyLink":
        case "copyInstall":
            Quickshell.clipboardText = what === "copyLink" ? root.link : root.installCommand;
            root.copied = true;
            break;
        case "cancel":
            a.cancel();
            break;
        case "install":
            a.install();
            break;
        case "signIn":
        case "switch":
            a.signIn();
            break;
        case "signOut":
            if (root.armed)
                a.signOut();
            else
                root.armed = true;
        }
    }
}

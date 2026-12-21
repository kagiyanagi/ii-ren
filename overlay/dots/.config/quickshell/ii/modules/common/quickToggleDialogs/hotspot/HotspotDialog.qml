import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.quickToggles
import QtQuick
import QtQuick.Layouts
import Quickshell.Io

/**
 * Android's Wi-Fi hotspot page as a dialog: the switch, one status line, then the
 * name, password, security and band of the profile p3's Hotspot service runs.
 * Nothing in it opens or closes, so it fits its content. Switching on with
 * unsaved edits saves them first; Save restarts a running hotspot to apply them.
 */
WindowDialog {
    id: root
    backgroundWidth: 380

    readonly property var profile: Hotspot.profile
    property bool profileLoaded: false
    property string security: "wpa-psk"
    property string band: ""
    // The stored password, read once on open. Unknown if NetworkManager would not
    // hand it over: an empty field then keeps it.
    property string storedPassword: ""
    property bool passwordKnown: false
    property bool showPassword: false
    // What this dialog last asked for, so the status line names it while it runs.
    property string action: ""
    // Callbacks outlive the dialog; they check this before touching it.
    property var life: ({ alive: true })

    readonly property bool openNetwork: root.security === "open"
    readonly property string savedSecurity: root.profile ? Hotspot.securityOf(root.profile.keyMgmt) : ""
    readonly property bool passwordChanged: !root.openNetwork
        && (root.passwordKnown ? passwordField.text !== root.storedPassword : passwordField.text.length > 0)
    readonly property bool needsPassword: !root.openNetwork
        && (!root.profile || root.savedSecurity === "open" || (root.passwordKnown && root.storedPassword.length === 0))
    // The radio refuses a key outside 8 to 63 characters, after NetworkManager took it.
    readonly property bool passwordOk: root.openNetwork
        || (root.passwordChanged ? passwordField.text.length >= 8 : !root.needsPassword)
    readonly property bool formValid: ssidField.text.trim().length > 0 && root.passwordOk
    readonly property bool dirty: !root.profile
        || ssidField.text.trim() !== root.profile.ssid
        || root.security !== root.savedSecurity
        || root.band !== root.profile.band
        || root.passwordChanged
    readonly property bool canSave: root.dirty && root.formValid && Hotspot.supported && !Hotspot.busy
    readonly property bool canSwitch: !Hotspot.busy && (Hotspot.active
        || (Hotspot.ready && (root.dirty ? root.formValid : root.profile !== null)))

    function load(): void {
        const p = root.profile;
        if (!p) {
            if (ssidField.text.length === 0 && !ssidField.activeFocus)
                ssidField.text = hostnameFile.text().trim();
            return;
        }
        if (!ssidField.activeFocus)
            ssidField.text = p.ssid;
        root.security = Hotspot.securityOf(p.keyMgmt);
        root.band = p.band;
        root.profileLoaded = true;
        if (root.security === "open") {
            root.storedPassword = "";
            root.passwordKnown = true;
        } else {
            root.readPassword(p.uuid);
        }
    }

    // On stdout only, never in an argv or a log; -e no keeps a ':' in it unescaped.
    function readPassword(uuid: string): void {
        const life = root.life;
        NetworkCommands.run(["nmcli", "-s", "-e", "no", "-g", "802-11-wireless-security.psk", "connection", "show", "uuid", uuid],
            "apsecret", (code, out) => {
                if (!life.alive || code !== 0)
                    return;
                root.storedPassword = out.replace(/\n$/, "");
                root.passwordKnown = true;
                if (passwordField.text.length === 0 && !passwordField.activeFocus)
                    passwordField.text = root.storedPassword;
            });
    }

    function commit(start: bool, closeAfter: bool): void {
        const secret = root.passwordChanged ? passwordField.text : "";
        const life = root.life;
        root.action = start ? (Hotspot.active ? "restart" : "on") : "save";
        Hotspot.save({
            ssid: ssidField.text.trim(),
            security: root.security,
            band: root.band,
            hidden: root.profile?.hidden ?? false
        }, secret, start, ok => {
            if (!life.alive || !ok)
                return;
            if (secret.length > 0) {
                root.storedPassword = secret;
                root.passwordKnown = true;
            }
            if (closeAfter)
                root.dismiss();
        });
    }

    function flip(): void {
        if (!root.canSwitch)
            return;
        if (Hotspot.active) {
            root.action = "off";
            Hotspot.stop();
        } else if (root.dirty) {
            root.commit(true, false);
        } else {
            root.action = "on";
            Hotspot.start(root.profile.uuid);
        }
    }

    function save(): void {
        if (root.canSave)
            root.commit(Hotspot.active && Hotspot.ready, true);
    }

    function dataLabel(bytes: real): string {
        const units = ["B", "kB", "MB", "GB", "TB"];
        let value = bytes;
        let unit = 0;
        while (value >= 1024 && unit < units.length - 1) {
            value /= 1024;
            unit++;
        }
        return unit === 0 ? `${value} ${units[0]}` : `${value.toFixed(1)} ${units[unit]}`;
    }

    readonly property bool failed: !Hotspot.busy && !Hotspot.active && Hotspot.lastError.length > 0
    readonly property string status: {
        if (!NetworkState.managerAvailable)
            return Translation.tr("NetworkManager isn't running");
        if (!NetworkState.hasWifiDevice)
            return Translation.tr("No Wi-Fi adapter");
        if (Hotspot.busy) {
            switch (root.action) {
            case "save": return Translation.tr("Saving…");
            case "restart": return Translation.tr("Restarting…");
            case "off": return Translation.tr("Turning off…");
            default: return Hotspot.active ? Translation.tr("Turning off…") : Translation.tr("Turning on…");
            }
        }
        if (Hotspot.active) {
            if (!Hotspot.iwAvailable)
                return Translation.tr("On");
            const n = Hotspot.stations.length;
            const devices = n === 0 ? Translation.tr("No devices connected")
                : n === 1 ? Translation.tr("1 device connected")
                : Translation.tr("%1 devices connected").arg(n);
            if (n === 0)
                return devices;
            const bytes = Hotspot.stations.reduce((sum, s) => sum + s.rxBytes + s.txBytes, 0);
            return `${devices} · ${Translation.tr("%1 used").arg(root.dataLabel(bytes))}`;
        }
        // nmcli's own sentence: it is the only place the reason is said.
        if (root.failed)
            return Hotspot.lastError;
        if (!Hotspot.probed)
            return Translation.tr("Checking this adapter…");
        if (!Hotspot.apCapable)
            return Translation.tr("Not supported by this Wi-Fi adapter");
        if (!Hotspot.dnsmasqAvailable)
            return Translation.tr("Needs dnsmasq to hand out addresses");
        if (!Hotspot.firewallAvailable)
            return Translation.tr("Needs iptables or nftables to share");
        if (!root.profile)
            return Translation.tr("Not set up yet");
        // The hotspot takes the radio, so a Wi-Fi uplink goes with it.
        if (!Hotspot.concurrentCapable && NetworkState.wifiConnected)
            return Translation.tr("Disconnects from %1").arg(NetworkState.wifiNetworkName);
        if (Hotspot.uplinkName.length === 0)
            return Translation.tr("No connection to share");
        return Translation.tr("Off");
    }

    Component.onCompleted: {
        Hotspot.refreshProfile();
        root.load();
    }
    Component.onDestruction: root.life.alive = false

    Connections {
        target: Hotspot
        // The profile lands a moment after the dialog, and never on top of typing.
        function onProfileChanged(): void {
            if (!root.profileLoaded)
                root.load();
        }
    }

    // Android names the hotspot after the device.
    FileView {
        id: hostnameFile
        path: "/proc/sys/kernel/hostname"
        blockLoading: true
    }

    // The keep awake and Location header: the service owns the state, so the
    // switch never toggles itself and a hotspot that failed to start reads as off.
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 8

        StyledText {
            Layout.fillWidth: true
            text: Translation.tr("Hotspot")
            font.pixelSize: Appearance.font.pixelSize.larger
            font.weight: Font.Bold
            color: Appearance.colors.colOnLayer1
            elide: Text.ElideRight
        }

        StyledSwitch {
            checkable: false
            checked: Hotspot.active
            enabled: root.canSwitch
            onClicked: root.flip()
        }
    }

    // Their status row. A busy hotspot stays at full strength: 0.4 means "can't".
    Rectangle {
        id: statusRow
        Layout.fillWidth: true
        implicitHeight: 56
        radius: Math.min(Appearance.rounding.full, height / 2)
        color: Hotspot.active ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
        readonly property color contentColor: Hotspot.active ? Appearance.colors.colOnPrimary
            : root.failed ? Appearance.colors.colError : Appearance.colors.colSubtext
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            // The tile's drawn icon: its rings unfurl as the access point comes up.
            QuickToggleIcon {
                toggleType: "hotspot"
                text: Hotspot.active ? "wifi_tethering" : "wifi_tethering_off"
                iconSize: Appearance.font.pixelSize.hugeass
                fill: Hotspot.active ? 1 : 0
                toggled: Hotspot.active
                color: statusRow.contentColor
            }

            StyledText {
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.large
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: statusRow.contentColor
                text: root.status
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 12
        enabled: Hotspot.supported

        MaterialTextField {
            id: ssidField
            Layout.fillWidth: true
            opacity: enabled ? 1 : 0.4
            placeholderText: Translation.tr("Hotspot name")
            maximumLength: 32 // an SSID's limit, in bytes; plain ASCII is one each
            onAccepted: root.save()
        }

        // Dimmed in place for an open network: hidden, it shrank the card, which
        // re-centres, and moved everything below out from under the pointer.
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            enabled: !root.openNetwork
            opacity: enabled ? 1 : 0.4
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }

            MaterialTextField {
                id: passwordField
                Layout.fillWidth: true
                echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                placeholderText: Translation.tr("Password")
                maximumLength: 63
                error: !root.passwordOk && passwordField.text.length > 0
                rightPadding: revealButton.width + 12
                onAccepted: root.save()

                // M3's trailing icon, centred on the outline rather than the control,
                // which keeps room for the floating label above it.
                RippleButton {
                    id: revealButton
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.background.verticalCenter
                    implicitWidth: 40
                    implicitHeight: 40
                    buttonRadius: Appearance.rounding.full
                    colBackground: ColorUtils.transparentize(Appearance.colors.colLayer3)
                    colBackgroundHover: Appearance.colors.colLayer3Hover
                    colRipple: Appearance.colors.colLayer3Active
                    colStateLayer: Appearance.colors.colOnLayer3
                    opacity: 1 // the column already dims it (3.1)
                    onClicked: root.showPassword = !root.showPassword
                    contentItem: MaterialSymbol {
                        horizontalAlignment: Text.AlignHCenter
                        iconSize: Appearance.font.pixelSize.larger
                        color: Appearance.colors.colOnSurfaceVariant
                        text: root.showPassword ? "visibility_off" : "visibility"
                    }

                    StyledToolTip {
                        text: root.showPassword ? Translation.tr("Hide password") : Translation.tr("Show password")
                    }
                }
            }

            // M3 supporting text: always there, so the rule is said before it is broken.
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                font.pixelSize: Appearance.font.pixelSize.smaller
                elide: Text.ElideRight
                color: passwordField.error ? Appearance.colors.colError : Appearance.colors.colSubtext
                text: root.openNetwork ? Translation.tr("Not used by an open network")
                    : !root.passwordKnown && !root.needsPassword ? Translation.tr("Leave empty to keep the current one")
                    : Translation.tr("At least 8 characters")
            }
        }

        OptionGroup {
            title: Translation.tr("Security")
            value: root.security
            options: [
                { name: "WPA2", value: "wpa-psk" },
                { name: "WPA3", value: "sae" },
                { name: Translation.tr("None"), value: "open" }
            ]
            onPicked: v => root.security = v
        }

        OptionGroup {
            title: Translation.tr("Band")
            value: root.band
            // What the radio reports it can do; all three until it has been asked.
            options: [
                { name: Hotspot.bandLabel(""), value: "" },
                ...(!Hotspot.probed || Hotspot.band24Capable ? [{ name: Hotspot.bandLabel("bg"), value: "bg" }] : []),
                ...(!Hotspot.probed || Hotspot.band5Capable ? [{ name: Hotspot.bandLabel("a"), value: "a" }] : [])
            ]
            onPicked: v => root.band = v
        }
    }

    WindowDialogButtonRow {
        Layout.topMargin: 4

        Item {
            Layout.fillWidth: true
        }

        DialogButton {
            buttonText: Translation.tr("Cancel")
            onClicked: root.dismiss()
        }

        // The family's filled pill; enabled once there is something to save.
        RippleButton {
            id: saveButton
            buttonRadius: Appearance.rounding.full
            colBackground: Appearance.colors.colPrimary
            colBackgroundHover: Appearance.colors.colPrimaryHover
            colRipple: Appearance.colors.colPrimaryActive
            implicitHeight: 36
            implicitWidth: saveText.implicitWidth + 48
            enabled: root.canSave
            onClicked: root.save()

            contentItem: StyledText {
                id: saveText
                text: Translation.tr("Save")
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                font.pixelSize: Appearance.font.pixelSize.small
                font.variableAxes: ({
                        "wght": 700
                    })
                color: Appearance.colors.colOnPrimary
            }
        }
    }

    // Keep awake's label over an even row of connected buttons.
    component OptionGroup: ColumnLayout {
        id: group
        required property string title
        required property var options
        required property string value
        signal picked(string value)
        Layout.fillWidth: true
        spacing: 8
        // GroupButton has no disabled look of its own (3.1).
        opacity: enabled ? 1 : 0.4

        StyledText {
            Layout.fillWidth: true
            text: group.title
            font.pixelSize: Appearance.font.pixelSize.normal
            font.bold: true
            color: Appearance.colors.colSubtext
        }

        RowLayout {
            Layout.fillWidth: true
            uniformCellSizes: true
            spacing: 4

            Repeater {
                model: group.options
                delegate: SelectionGroupButton {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    leftmost: index === 0
                    rightmost: index === group.options.length - 1
                    buttonText: modelData.name
                    toggled: group.value === modelData.value
                    onClicked: group.picked(modelData.value)
                }
            }
        }
    }
}

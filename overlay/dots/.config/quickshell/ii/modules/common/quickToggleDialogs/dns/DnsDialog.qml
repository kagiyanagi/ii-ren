import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

/**
 * Android's Private DNS, as the audio dialog's device list: a tap on a provider
 * commits it, for the connection in use. Custom unfolds a field under its row
 * instead, which Enter applies. Fixed height, as Wi-Fi's, so the field opening
 * scrolls the list rather than re-centring the card under the pointer.
 */
WindowDialog {
    id: root
    backgroundWidth: 380
    backgroundHeight: 600

    Component.onCompleted: Dns.refresh()

    readonly property var last: Config.options.networking.dns
    // A provider picked from Automatic takes the encryption last chosen.
    readonly property bool wantEncrypted: Dns.canEncrypt && (Dns.provider === "auto" ? last.encrypted : Dns.encrypted)
    property bool customOpen: Dns.provider === "custom"
    property bool customRejected: false
    // As NetworkManager has them, "#hostname" and all.
    readonly property string currentServers: Dns.link ? [...Dns.link.v4, ...Dns.link.v6].join(", ") : ""
    readonly property var parsed: Dns.parse(customField.text)
    readonly property bool customValid: parsed.bad.length === 0 && parsed.v4.length + parsed.v6.length > 0

    readonly property var options: [
        { id: "auto", icon: "router", name: Translation.tr("Automatic"), note: Translation.tr("From the network") },
        ...Dns.providers.map(p => ({ id: p.id, icon: "dns", name: p.name, note: `${Translation.tr(p.note)} · ${p.v4[0]}` })),
        { id: "custom", icon: "edit", name: Translation.tr("Custom"),
          note: Dns.provider === "custom" ? Dns.servers : Translation.tr("Your own servers") }
    ]

    readonly property string status: {
        if (!Dns.available) return Translation.tr("Connect to Wi-Fi or Ethernet to set its DNS");
        if (Dns.busy) return Translation.tr("Applying…");
        if (Dns.failed) return Translation.tr("Couldn't change DNS");
        return Translation.tr("For %1").arg(Dns.link.name);
    }

    function commit(choice): bool {
        if (!Dns.apply(choice)) return false;
        if (choice.provider !== "auto") {
            root.last.provider = choice.provider;
            // Kept for when it can apply, not cleared by a pick made while it can't.
            if (Dns.canEncrypt) root.last.encrypted = choice.encrypted;
            if (choice.custom !== undefined) root.last.custom = choice.custom;
        }
        return true;
    }

    function pick(id: string): void {
        if (Dns.busy) return;
        if (id === "custom") {
            root.customOpen = true;
            customField.forceActiveFocus();
            return;
        }
        root.customOpen = false;
        root.commit({ provider: id, encrypted: root.wantEncrypted });
    }

    function saveCustom(): void {
        if (Dns.busy || !root.customValid) return;
        // Valid text a connection cannot use: IPv6 servers with IPv6 off.
        root.customRejected = !root.commit({ provider: "custom", custom: customField.text.trim(), encrypted: root.wantEncrypted });
    }

    // One row of the list: a pill, as Wi-Fi's networks and the audio devices are.
    component PillRow: RippleButton {
        id: pill
        property string symbol
        property string title
        property string note
        property bool selected: false
        // What sits at the row's end: the check, or a switch.
        default property alias trailing: trailingHolder.data

        Layout.fillWidth: true
        implicitHeight: 56
        buttonRadius: Appearance.rounding.full
        colBackground: pill.selected ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSurfaceContainerHighest
        colBackgroundHover: pill.selected ? Appearance.colors.colPrimaryContainerHover : Appearance.colors.colSurfaceContainerHighestHover
        colRipple: pill.selected ? Appearance.colors.colPrimaryContainerActive : Appearance.colors.colSurfaceContainerHighestActive
        colStateLayer: pill.contentColor
        readonly property color contentColor: pill.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSurface

        contentItem: RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 20
            anchors.rightMargin: 16
            spacing: 10

            MaterialSymbol {
                text: pill.symbol
                iconSize: 22
                fill: pill.selected ? 1 : 0
                color: pill.contentColor
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: pill.title
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.bold: true
                    color: pill.contentColor
                    elide: Text.ElideRight
                    Behavior on color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    text: pill.note
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: pill.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    Behavior on color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }
                }
            }

            Item {
                id: trailingHolder
                implicitWidth: childrenRect.width
                implicitHeight: childrenRect.height
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 2

        StyledText {
            Layout.fillWidth: true
            text: Translation.tr("DNS")
            font.pixelSize: Appearance.font.pixelSize.larger
            font.weight: Font.Bold
            color: Appearance.colors.colOnLayer1
            elide: Text.ElideRight
        }

        StyledText {
            Layout.fillWidth: true
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Dns.failed && !Dns.busy ? Appearance.colors.colError : Appearance.colors.colSubtext
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.status
        }
    }

    StyledFlickable {
        id: flick
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: body.implicitHeight
        clip: true
        // The field opens under the last row, below the fold: its bottom is followed
        // as it grows. A jump to the final spot was clamped, since the content had
        // not grown to it yet.
        onContentHeightChanged: {
            if (!root.customOpen || !customField.activeFocus) return;
            const bottom = customUnfold.y + customUnfold.height;
            if (bottom > contentY + height) {
                contentY = bottom - height;
                scrollTargetY = contentY;
            }
        }

        ColumnLayout {
            id: body
            width: flick.width
            spacing: 6
            enabled: Dns.available

            Repeater {
                model: root.options
                delegate: PillRow {
                    id: row
                    required property var modelData
                    symbol: modelData.icon
                    title: modelData.name
                    note: modelData.note
                    selected: Dns.provider === modelData.id
                    onClicked: root.pick(modelData.id)

                    // EasyEffects' preset check: it grows in on the row in use and its
                    // slot is always kept, so the text beside it never reflows.
                    MaterialSymbol {
                        id: check
                        text: "check"
                        iconSize: Appearance.font.pixelSize.larger
                        color: Appearance.colors.colOnPrimaryContainer
                        property QtObject fadeSpec: Appearance.animation.elementMoveFast
                        opacity: {
                            check.fadeSpec = row.selected ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
                            return row.selected ? 1 : 0;
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: check.fadeSpec.duration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Appearance.animationCurves.expressiveEffects
                            }
                        }
                        scale: row.selected ? 1 : 0
                        Behavior on scale {
                            enabled: row.selected
                            animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(check)
                        }
                    }
                }
            }

            Unfold {
                id: customUnfold
                Layout.fillWidth: true
                shown: root.customOpen

                ColumnLayout {
                    width: parent.width
                    spacing: 4

                    MaterialTextField {
                        id: customField
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        text: Dns.provider === "custom" ? root.currentServers : root.last.custom
                        placeholderText: Translation.tr("e.g. 1.1.1.1, 9.9.9.9")
                        error: root.parsed.bad.length > 0 || root.customRejected
                        rightPadding: saveButton.width + 12
                        onTextEdited: root.customRejected = false
                        onAccepted: root.saveCustom()

                        // The field's Enter, as a trailing icon button.
                        RippleButton {
                            id: saveButton
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.background.verticalCenter
                            implicitWidth: 40
                            implicitHeight: 40
                            buttonRadius: Appearance.rounding.full
                            enabled: root.customValid && !Dns.busy
                            colBackground: ColorUtils.transparentize(Appearance.colors.colLayer3)
                            colBackgroundHover: Appearance.colors.colLayer3Hover
                            colRipple: Appearance.colors.colLayer3Active
                            colStateLayer: Appearance.colors.colOnLayer3
                            onClicked: root.saveCustom()
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                iconSize: Appearance.font.pixelSize.larger
                                color: Appearance.colors.colPrimary
                                text: "check"
                            }
                            StyledToolTip {
                                text: Translation.tr("Save")
                            }
                        }
                    }

                    // M3 supporting text: the format first, the problem once there is one.
                    StyledText {
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        Layout.rightMargin: 16
                        Layout.bottomMargin: 4
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        readonly property bool bad: root.parsed.bad.length > 0 || root.customRejected
                        color: bad ? Appearance.colors.colError : Appearance.colors.colSubtext
                        text: root.parsed.bad.length > 0 ? Translation.tr("Not an IP address: %1").arg(root.parsed.bad[0])
                            : root.customRejected ? Translation.tr("This network has no IPv4 or IPv6 for these servers")
                            : Translation.tr("Separate with commas. Add #hostname to a server to encrypt it")
                    }
                }
            }

            // The Wi-Fi and hotspot dialogs' switch row: the row owns the state, and
            // the switch never toggles itself. Strict, as Android's Private DNS is.
            PillRow {
                id: encryptRow
                Layout.topMargin: 8
                symbol: "lock"
                title: Translation.tr("Encrypted DNS")
                note: !Dns.canEncrypt ? Translation.tr("Needs systemd-resolved")
                    : Dns.provider === "auto" ? Translation.tr("Pick a provider to encrypt")
                    : Dns.encrypted ? Translation.tr("Over TLS, never falls back to plain")
                    : Translation.tr("Sent unencrypted")
                enabled: Dns.canEncrypt && Dns.provider !== "auto"
                onClicked: {
                    if (Dns.busy) return;
                    root.commit({ provider: Dns.provider, custom: Dns.provider === "custom" ? root.currentServers : undefined, encrypted: !Dns.encrypted });
                }

                StyledSwitch {
                    checkable: false
                    checked: Dns.encrypted
                    // Off, the default track is the pill's own colour and vanishes into it
                    inactiveColor: Appearance.colors.colSurfaceContainerLow
                    down: encryptRow.down
                    focusPolicy: Qt.NoFocus
                    opacity: 1 // the row already dims to 0.4 when disabled (3.1)
                    onClicked: encryptRow.clicked()
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 12

        Item {
            Layout.fillWidth: true
        }

        RippleButton {
            id: doneButton
            buttonRadius: Appearance.rounding.full
            colBackground: Appearance.colors.colPrimary
            colBackgroundHover: Appearance.colors.colPrimaryHover
            colRipple: Appearance.colors.colPrimaryActive
            implicitHeight: 36
            implicitWidth: doneText.implicitWidth + 48
            onClicked: root.dismiss()

            contentItem: StyledText {
                id: doneText
                text: Translation.tr("Done")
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
}

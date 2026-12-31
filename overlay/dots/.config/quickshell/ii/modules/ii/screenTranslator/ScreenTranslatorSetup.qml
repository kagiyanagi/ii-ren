pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.usage.limits

/**
 * What one reader or engine needs before it works, and doing it on the spot: a key, a
 * server's address, a download. Opens inside its row (ScreenTranslatorServices).
 */
Item {
    id: root

    required property var entry
    property bool open: false
    property color colContent: ClockStyle.colOnSurface

    /** It has what it needs now. */
    signal ready()

    readonly property string lack: ScreenTranslation.lacks(root.entry)
    readonly property string keyId: root.entry.id === "libre" ? "libre" : root.entry.key
    readonly property bool hasKey: root.keyId.length > 0 && ScreenTranslation.key(root.keyId) !== null
    /** What `ScreenTranslation.get` fetches for it: [what, name], or null. */
    readonly property var download: root.lack === "no-manga" ? ["manga", ""]
        : root.lack === "no-language" && ScreenTranslation.source !== "auto" ? ["language", ScreenTranslation.source]
        : root.lack === "no-language" ? ["language", ScreenTranslation.nearest("en")]
        : root.lack === "no-pair" ? ["pair", `${ScreenTranslation.source}>${ScreenTranslation.target}`] : null
    readonly property bool getting: root.download !== null && ScreenTranslation.getting === root.download.join(":")
    readonly property bool failed: root.download !== null && ScreenTranslation.getFailed === root.download.join(":")
    property bool refused: false

    readonly property string message: {
        if (root.failed)
            return ScreenTranslation.getError;
        if (root.refused)
            return Translation.tr("This isn't a key. Paste it whole, or a service account's JSON");
        if (root.entry.id === "libre")
            return Translation.tr("The key is only for servers that ask for one. It stays in your keyring");
        if (root.lack === "no-key")
            return Translation.tr("It stays in your keyring");
        if (root.lack.length > 0) {
            const why = ScreenTranslation.explain(root.lack, "");
            return `${why.title}. ${why.detail}`;
        }
        return root.hasKey ? Translation.tr("A key is saved in your keyring") : "";
    }

    function save(): void {
        if (root.entry.id === "libre") {
            const address = addressField.text.trim().replace(/\/+$/, "");
            ScreenTranslation.options.libreUrl = address.length === 0 || /^https?:\/\//.test(address) ? address : `https://${address}`;
            if (keyField.text.trim().length > 0)
                ScreenTranslation.saveKey("libre", keyField.text);
        } else if (!ScreenTranslation.saveKey(root.keyId, keyField.text)) {
            root.refused = true;
            return;
        }
        keyField.clear();
        if (root.lack.length === 0)
            root.ready();
    }

    Connections {
        target: ScreenTranslation
        enabled: root.open
        function onGot() {
            if (root.lack.length === 0)
                root.ready();
        }
    }

    onOpenChanged: {
        root.refused = false;
        keyField.clear();
        addressField.text = ScreenTranslation.options.libreUrl;
        if (root.open && root.keyId.length > 0)
            (addressField.visible && addressField.text.length === 0 ? addressField : keyField).forceActiveFocus();
    }

    Layout.fillWidth: true
    visible: implicitHeight > 0
    clip: true
    implicitHeight: root.open ? column.implicitHeight + ClockStyle.gapTiny : 0
    Behavior on implicitHeight {
        enabled: !ClockStyle.reducedMotion
        animation: ClockStyle.motionFast.numberAnimation.createObject(this)
    }

    ColumnLayout {
        id: column
        width: parent.width
        spacing: ClockStyle.gap
        enabled: root.open

        MaterialTextField {
            id: addressField
            Layout.fillWidth: true
            Layout.topMargin: ClockStyle.gapTiny
            visible: root.entry.id === "libre"
            text: ScreenTranslation.options.libreUrl
            placeholderText: Translation.tr("Server's address")
            wrapMode: TextInput.NoWrap
            onAccepted: root.save()
        }
        MaterialTextField {
            id: keyField
            Layout.fillWidth: true
            Layout.topMargin: addressField.visible ? 0 : ClockStyle.gapTiny
            visible: root.keyId.length > 0
            enabled: ScreenTranslation.keyringOpen
            error: root.refused
            echoMode: TextInput.Password
            placeholderText: root.hasKey ? Translation.tr("Paste another key to replace it")
                : root.entry.id === "libre" ? Translation.tr("Key, if it needs one") : Translation.tr("Paste your key")
            wrapMode: TextInput.NoWrap
            onTextChanged: root.refused = false
            onAccepted: root.save()
        }

        StyledText {
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.message
            font.pixelSize: ClockStyle.textSmall
            color: root.colContent
            opacity: 0.8
            wrapMode: Text.Wrap
        }

        ScreenTranslatorProgress {
            Layout.fillWidth: true
            visible: root.getting
            colContent: root.colContent
        }

        Flow {
            Layout.fillWidth: true
            visible: root.keyId.length > 0 || root.download !== null || root.lack === "ai-off" || root.lack === "no-model"
            spacing: ClockStyle.gapSmall

            component Act: LimitsTintButton {
                height_: ClockStyle.chipHeight
                colContent: root.colContent
            }

            Act {
                visible: root.keyId.length > 0
                enabled: root.entry.id === "libre" ? addressField.text.trim().length > 0 : keyField.text.trim().length > 0
                symbol: "check"
                label: Translation.tr("Save")
                onClicked: root.save()
            }
            Act {
                visible: !root.hasKey && (ScreenTranslation.keyInfo[root.keyId]?.url ?? "").length > 0
                symbol: "open_in_new"
                label: Translation.tr("Get a key")
                onClicked: {
                    Qt.openUrlExternally(ScreenTranslation.keyInfo[root.keyId].url);
                    GlobalStates.screenTranslatorOpen = false;
                }
            }
            Act {
                visible: root.hasKey
                symbol: "delete"
                label: Translation.tr("Remove the key")
                onClicked: ScreenTranslation.removeKey(root.keyId)
            }
            Act {
                visible: root.download !== null
                enabled: root.getting || ScreenTranslation.getting.length === 0
                symbol: root.getting ? "close" : "download"
                label: root.getting ? Translation.tr("Cancel")
                    : root.failed ? Translation.tr("Try again")
                    : root.lack === "no-manga" ? Translation.tr("Download")
                    : root.lack === "no-pair" ? Translation.tr("Download %1 to %2").arg(TranslatorService.displayName(ScreenTranslation.source)).arg(TranslatorService.displayName(ScreenTranslation.target))
                    : Translation.tr("Download %1").arg(TranslatorService.displayName(root.download?.[1] ?? ""))
                onClicked: {
                    if (root.getting)
                        ScreenTranslation.cancelGet();
                    else
                        ScreenTranslation.get(root.download[0], root.download[1]);
                }
            }
            Act {
                visible: root.lack === "ai-off" || root.lack === "no-model"
                symbol: "settings"
                label: Translation.tr("AI settings")
                onClicked: {
                    GlobalStates.screenTranslatorOpen = false;
                    GlobalStates.openSettingsPage("aiAssistant");
                }
            }
        }
    }
}

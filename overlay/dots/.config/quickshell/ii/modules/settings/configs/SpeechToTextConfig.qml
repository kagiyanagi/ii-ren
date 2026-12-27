import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.sidebarPolicies.transcribe

/**
 * Speech to text: how the sidebar's Transcribe tab turns a recording into text. The mode
 * and microphone lists are the tab's own; here the models can be downloaded and removed.
 */
ContentPage {
    id: page
    forceWidth: false

    readonly property var options: Config.options.speechToText
    /** Parakeet hears the language itself and takes no hints. */
    readonly property bool guided: SpeechToText.current.whisper
    readonly property string unguided: Translation.tr("%1 does this by itself").arg(SpeechToText.current.name)

    readonly property var languages: [
        { label: Translation.tr("Detect"), value: "auto" },
        { label: Translation.tr("English"), value: "en" },
        { label: Translation.tr("Hindi"), value: "hi" },
        { label: Translation.tr("Spanish"), value: "es" },
        { label: Translation.tr("French"), value: "fr" },
        { label: Translation.tr("German"), value: "de" },
        { label: Translation.tr("Italian"), value: "it" },
        { label: Translation.tr("Portuguese"), value: "pt" },
        { label: Translation.tr("Russian"), value: "ru" },
        { label: Translation.tr("Arabic"), value: "ar" },
        { label: Translation.tr("Chinese"), value: "zh" },
        { label: Translation.tr("Japanese"), value: "ja" },
        { label: Translation.tr("Korean"), value: "ko" }
    ]

    Component.onCompleted: SpeechToText.refresh()

    ContentSection {
        icon: "graphic_eq"
        title: Translation.tr("Transcription mode")

        SpeechModeList {
            Layout.fillWidth: true
            manage: true
            onPicked: id => page.options.mode = id
        }

        AppToggleRow {
            readonly property bool fast: SpeechToText.current.live === true
            enabled: fast
            symbol: "edit_note"
            title: Translation.tr("Write while I speak")
            description: fast ? Translation.tr("The text appears at your cursor as you talk. Off, it comes when you stop")
                : Translation.tr("Only Parakeet and Whisper Base are fast enough for this")
            checked: fast && page.options.live
            onToggled: value => page.options.live = value
        }
    }

    ContentSection {
        icon: "key"
        title: Translation.tr("Groq API key")

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            AppFieldRow {
                id: keyRow
                symbol: "key"
                title: SpeechToText.groqKey === "saved" ? Translation.tr("A key is saved")
                    : SpeechToText.groqKey === "locked" ? Translation.tr("Your keyring is locked") : Translation.tr("No key yet")
                description: SpeechToText.keyFailed ? Translation.tr("The keyring didn't take the key. Unlock it and try again")
                    : Translation.tr("Only the Groq modes use it. It is kept in your keyring")
                placeholder: SpeechToText.groqKey === "saved" ? Translation.tr("Paste another key to replace it") : Translation.tr("Paste your key")
                field.echoMode: TextInput.Password
                field.error: SpeechToText.keyFailed
                onAccepted: keyRow.save()

                function save(): void {
                    SpeechToText.saveGroqKey(keyRow.field.text);
                    keyRow.field.clear();
                }

                AppRowButton {
                    visible: SpeechToText.groqKey === "saved" && keyRow.field.text.length === 0
                    danger: true
                    symbol: "delete"
                    label: Translation.tr("Remove")
                    onClicked: SpeechToText.removeGroqKey()
                }
                AppRowButton {
                    visible: SpeechToText.groqKey !== "saved" && keyRow.field.text.length === 0
                    symbol: "open_in_new"
                    label: Translation.tr("Get a free key")
                    onClicked: Qt.openUrlExternally("https://console.groq.com/keys")
                }
                AppRowButton {
                    visible: keyRow.field.text.length > 0
                    symbol: "check"
                    label: Translation.tr("Save")
                    onClicked: keyRow.save()
                }
            }
        }
    }

    ContentSection {
        icon: "mic"
        title: Translation.tr("Transcription microphone")

        SpeechMicrophoneList {
            Layout.fillWidth: true
            onPicked: name => page.options.microphone = name
        }
    }

    ContentSection {
        icon: "translate"
        title: Translation.tr("Spoken language and words")

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            AppChoiceRow {
                enabled: page.guided
                symbol: "language"
                title: Translation.tr("Language you speak")
                description: page.guided ? Translation.tr("Naming it helps with short recordings") : page.unguided
                options: page.languages
                currentValue: page.options.language
                onSelected: value => page.options.language = value
            }
            AppFieldRow {
                enabled: page.guided
                symbol: "spellcheck"
                title: Translation.tr("Words it should know")
                description: page.guided ? Translation.tr("Names and terms, spelled your way") : Translation.tr("Only the Whisper and Groq modes use this")
                placeholder: Translation.tr("Hyprland, Quickshell")
                value: page.options.vocabulary
                onEdited: text => page.options.vocabulary = text
            }
        }
    }
}

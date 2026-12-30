import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.sidebarPolicies.transcribe

/**
 * Speech to text: how a recording becomes text, for the sidebar's Transcribe tab and for
 * dictation into any window. The mode and microphone lists are the tab's own; here the models
 * can be downloaded and removed.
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

    readonly property var dictation: Config.options.dictation

    Component.onCompleted: SpeechToText.refresh()

    ContentSection {
        icon: "keyboard_voice"
        title: Translation.tr("Dictation")

        KeyboardShortcutBox {
            Layout.fillWidth: true
            text: Translation.tr("Start or stop dictation")
            keys: ["Super", "Shift", "D"]
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            AppToggleRow {
                symbol: "mic"
                title: Translation.tr("Dictate into any window")
                description: Translation.tr("What you say goes where your cursor is, with the mode chosen below")
                checked: page.dictation.enabled
                onToggled: value => page.dictation.enabled = value
            }
            AppChoiceRow {
                enabled: page.dictation.enabled
                symbol: "keyboard"
                title: Translation.tr("How the text gets there")
                description: page.dictation.outputMode === "clipboard" ? Translation.tr("It is only copied, and you paste it yourself")
                    : page.dictation.outputMode === "type" ? Translation.tr("Key by key. Some apps drop letters; pasting doesn't")
                    : Translation.tr("In one piece. What you had copied is put back afterwards")
                options: [
                    { label: Translation.tr("Paste"), value: "paste", icon: "content_paste" },
                    { label: Translation.tr("Type"), value: "type", icon: "keyboard" },
                    { label: Translation.tr("Copy only"), value: "clipboard", icon: "content_copy" }
                ]
                currentValue: page.dictation.outputMode
                onSelected: value => page.dictation.outputMode = value
            }
            AppStepperRow {
                visible: page.dictation.outputMode === "type"
                enabled: page.dictation.enabled
                symbol: "keyboard_alt"
                title: Translation.tr("Milliseconds between keys")
                description: Translation.tr("More, if letters go missing")
                from: 0
                to: 50
                value: page.dictation.typeDelayMs
                onMoved: value => page.dictation.typeDelayMs = value
            }
            AppToggleRow {
                enabled: page.dictation.enabled
                symbol: "pill"
                title: Translation.tr("Recorder at the bottom of the screen")
                description: Translation.tr("Shows what it hears, the mode, and what went wrong")
                checked: page.dictation.showPill
                onToggled: value => page.dictation.showPill = value
            }
            AppToggleRow {
                enabled: page.dictation.enabled && page.dictation.showPill
                symbol: "short_text"
                title: Translation.tr("Show what was written")
                description: Translation.tr("For a moment, with a button to copy it")
                checked: page.dictation.notifyOnTranscription
                onToggled: value => page.dictation.notifyOnTranscription = value
            }
            AppToggleRow {
                enabled: page.dictation.enabled
                symbol: "toolbar"
                title: Translation.tr("Microphone in the bar while dictating")
                description: Translation.tr("If the bar has the dictation indicator")
                checked: page.dictation.showIndicator
                onToggled: value => page.dictation.showIndicator = value
            }
            AppToggleRow {
                enabled: page.dictation.enabled && page.dictation.showIndicator
                symbol: "touch_app"
                title: Translation.tr("Keep it there as a button")
                description: Translation.tr("A click starts dictating")
                checked: page.dictation.alwaysShowIndicator
                onToggled: value => page.dictation.alwaysShowIndicator = value
            }
            AppToggleRow {
                enabled: page.dictation.enabled
                symbol: "water_drop"
                title: Translation.tr("Waveform in the dynamic island")
                description: Translation.tr("If the island is on")
                checked: page.dictation.showInIsland
                onToggled: value => page.dictation.showInIsland = value
            }
        }
    }

    ContentSection {
        icon: "settings_voice"
        title: Translation.tr("While it records")

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            AppToggleRow {
                symbol: "music_off"
                title: Translation.tr("Pause music")
                description: Translation.tr("It goes on when you stop talking")
                checked: page.dictation.pauseMedia
                onToggled: value => page.dictation.pauseMedia = value
            }
            AppToggleRow {
                symbol: "notifications_active"
                title: Translation.tr("Sound at the start and the end")
                description: Translation.tr("For dictation")
                checked: page.dictation.soundFeedback
                onToggled: value => page.dictation.soundFeedback = value
            }
        }
    }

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

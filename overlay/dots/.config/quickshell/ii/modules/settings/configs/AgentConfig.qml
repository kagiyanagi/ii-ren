import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "agent"

/**
 * The sidebar's agents: installed, signed in and offered from here, then what they may do, how a
 * chat looks and how replies are read aloud. Each runs as its own program on your own plan; no
 * key is asked for and no login is read.
 */
ContentPage {
    id: page
    forceWidth: false

    readonly property var options: Config.options.agent
    readonly property bool on: Config.options.policies.agent !== 0
    readonly property bool local: page.options.ttsEngine === "kokoro"
    readonly property bool voiceHere: page.local ? AgentSetup.kokoroInstalled : AgentSetup.edgeInstalled

    // Asked again on every visit: a sign-in in a terminal changes the answer from outside.
    Component.onCompleted: AgentSetup.refresh()

    ContentSection {
        icon: "robot_2"
        title: Translation.tr("Agent")

        KeyboardShortcutBox {
            Layout.fillWidth: true
            text: Translation.tr("Ask about what is on screen")
            keys: ["Super", "Shift", "G"]
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            AppToggleRow {
                symbol: "robot_2"
                title: Translation.tr("Agent in the left sidebar")
                description: Translation.tr("Claude Code, Codex or Antigravity, on your own plan")
                checked: page.on
                onToggled: value => Config.options.policies.agent = value ? 1 : 0
            }
            AppChoiceRow {
                enabled: page.on
                symbol: "start"
                title: Translation.tr("Who answers after a restart")
                description: Translation.tr("The sidebar switches in between")
                options: [{ label: Translation.tr("The last one you used"), value: "" }]
                    .concat(AgentSetup.agents.filter(agent => agent.settings.enable && (!agent.checked || agent.installed))
                        .map(agent => ({ label: agent.label, value: agent.agentId })))
                currentValue: page.options.defaultBackend
                onSelected: value => page.options.defaultBackend = value
            }
        }
    }

    ContentSection {
        icon: "account_circle"
        title: "Claude Code"

        AgentRows {
            agent: AgentSetup.claude
            installCommand: "curl -fsSL https://claude.ai/install.sh | bash"
            usual: Translation.tr("claude, found by itself")
        }
    }

    ContentSection {
        icon: "account_circle"
        title: "Codex"

        AgentRows {
            agent: AgentSetup.codex
            installCommand: "npm install -g @openai/codex"
            usual: Translation.tr("codex, found by itself")
        }
    }

    ContentSection {
        icon: "account_circle"
        title: "Antigravity"

        AgentRows {
            agent: AgentSetup.antigravity
            usual: Translation.tr("The server installed here")
        }
    }

    ContentSection {
        icon: "forum"
        title: Translation.tr("Chat")

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            AppToggleRow {
                symbol: "desktop_windows"
                title: Translation.tr("Let it see and use the desktop")
                description: Translation.tr("Screenshots, windows, clicks and the shell's own controls. It still asks before it clicks")
                checked: page.options.desktopTools
                onToggled: value => page.options.desktopTools = value
            }
            AppFieldRow {
                id: instructions
                symbol: "edit_note"
                title: Translation.tr("Your instructions")
                description: Translation.tr("Every agent gets these, from its next chat on")
                placeholder: Translation.tr("What every agent should know about you")
                value: page.options.instructions
                onEdited: text => page.options.instructions = text
            }
            AppToggleRow {
                symbol: "build"
                title: Translation.tr("Show each tool it uses")
                description: Translation.tr("Commands, edits and searches, as rows in its reply")
                checked: page.options.showToolCalls
                onToggled: value => page.options.showToolCalls = value
            }
            AppToggleRow {
                symbol: "pending"
                title: Translation.tr("Show what it is doing")
                description: Translation.tr("A line over the message box while it works")
                checked: page.options.showStatusLine
                onToggled: value => page.options.showStatusLine = value
            }
            AppToggleRow {
                symbol: "notifications"
                title: Translation.tr("Notify me when it replies or needs me")
                description: Translation.tr("Only while its tab is not on screen")
                checked: page.options.notifyWhenAway
                onToggled: value => page.options.notifyWhenAway = value
            }
            AppStepperRow {
                symbol: "format_list_bulleted"
                title: Translation.tr("Commands listed after a /")
                description: Translation.tr("At most, best match first")
                from: 4
                to: 40
                value: page.options.maxSuggestions
                onMoved: value => page.options.maxSuggestions = value
            }
        }
    }

    ContentSection {
        icon: "volume_up"
        title: Translation.tr("Read aloud")

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            AppChoiceRow {
                symbol: page.local ? "computer" : "cloud"
                title: Translation.tr("Where the voice is made")
                description: page.local ? Translation.tr("Nothing leaves this computer. A 205 MB download once, about 450 MB of memory while in use, and slower to begin")
                    : Translation.tr("The text of what is read is sent to Microsoft. Free, begins quickly, needs the internet")
                options: [
                    { label: Translation.tr("Online, Microsoft"), value: "edge", icon: "cloud" },
                    { label: Translation.tr("On this computer"), value: "kokoro", icon: "computer" }
                ]
                currentValue: page.options.ttsEngine
                onSelected: value => page.options.ttsEngine = value
            }
            AppSettingRow { // Python packages of their own, fetched only when somebody wants a voice
                visible: AgentSetup.voicesChecked && !page.voiceHere
                symbol: "download"
                title: AgentSetup.installingVoices ? Translation.tr("Installing the voices") : Translation.tr("The voices are not installed yet")
                description: AgentSetup.voicesError.length > 0 ? AgentSetup.voicesError : Translation.tr("A few Python packages, kept with the shell's own")

                AppRowButton {
                    enabled: !AgentSetup.installingVoices
                    symbol: "download"
                    label: Translation.tr("Install")
                    onClicked: AgentSetup.installVoices()
                }
                below: StyledIndeterminateProgressBar {
                    Layout.fillWidth: true
                    visible: AgentSetup.installingVoices
                }
            }
            AppChoiceRow { // Each keeps its own pick, so going back finds the voice it had
                enabled: page.voiceHere || !AgentSetup.voicesChecked
                symbol: "record_voice_over"
                title: Translation.tr("Voice")
                options: page.local ? [
                    { label: Translation.tr("Heart, American"), value: "af_heart" },
                    { label: Translation.tr("Bella, American"), value: "af_bella" },
                    { label: Translation.tr("Michael, American"), value: "am_michael" },
                    { label: Translation.tr("Emma, British"), value: "bf_emma" },
                    { label: Translation.tr("George, British"), value: "bm_george" }
                ] : [
                    { label: Translation.tr("Aria, American"), value: "en-US-AriaNeural" },
                    { label: Translation.tr("Guy, American"), value: "en-US-GuyNeural" },
                    { label: Translation.tr("Sonia, British"), value: "en-GB-SoniaNeural" },
                    { label: Translation.tr("Ryan, British"), value: "en-GB-RyanNeural" }
                ]
                currentValue: page.local ? page.options.ttsLocalVoice || "af_heart" : page.options.ttsVoice || "en-US-AriaNeural"
                onSelected: value => {
                    if (page.local)
                        page.options.ttsLocalVoice = value;
                    else
                        page.options.ttsVoice = value;
                }
            }
        }
    }
}

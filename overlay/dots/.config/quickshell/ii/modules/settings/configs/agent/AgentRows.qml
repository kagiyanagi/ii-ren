import QtQuick
import QtQuick.Layouts
import qs.services
import qs.services.agent
import qs.modules.common.widgets

/** One agent's settings: its account, whether it is offered, the model it starts on, its program. */
ColumnLayout {
    id: root

    required property AgentSetupAgent agent
    property string installCommand: ""
    /** What runs while no program is named. */
    property string usual: ""
    readonly property string model: root.agent.settings.model

    Layout.fillWidth: true
    spacing: 2

    AgentAccountRow {
        agent: root.agent
        installCommand: root.installCommand
    }
    AgentServerRow {
        agent: root.agent
    }
    AppToggleRow {
        symbol: "side_navigation"
        title: Translation.tr("Offer it in the sidebar")
        description: checked ? Translation.tr("In the list of agents, once it is installed") : Translation.tr("The sidebar never starts it")
        checked: root.agent.settings.enable
        onToggled: value => root.agent.settings.enable = value
    }
    AppChoiceRow {
        enabled: root.agent.settings.enable
        symbol: "neurology"
        title: Translation.tr("New chats start on")
        description: root.agent.models.length > 0 ? Translation.tr("The sidebar still changes the chat you are in")
            : Translation.tr("Its models are listed here once it has run in the sidebar")
        // A model it stopped offering still shows, so what is in force can always be seen.
        options: [{ label: Translation.tr("The last one you used"), value: "" }]
            .concat(root.agent.models.map(entry => ({ label: entry.label, value: entry.id })))
            .concat(root.model.length > 0 && !root.agent.models.some(entry => entry.id === root.model)
                ? [{ label: Translation.tr("%1 (not offered now)").arg(root.model), value: root.model }] : [])
        currentValue: root.model
        onSelected: value => root.agent.settings.model = value
    }
    AppFieldRow {
        id: program
        enabled: root.agent.settings.enable
        symbol: "terminal"
        title: Translation.tr("Program to run")
        description: Translation.tr("Only if it is somewhere unusual. Press Enter to use it")
        placeholder: root.agent.customPath.length === 0 && (root.agent.status?.path ?? "").length > 0 ? root.agent.status.path : root.usual
        value: root.agent.settings.binary
        // Taken when done, not letter by letter: each change looks for the program again.
        onAccepted: program.save()
        function save(): void {
            const path = program.field.text.trim();
            if (root.agent.settings.binary !== path)
                root.agent.settings.binary = path;
        }
        Connections {
            target: program.field
            function onEditingFinished(): void {
                program.save();
            }
        }
    }
}

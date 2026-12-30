pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.usage.limits

/**
 * Something the agent will not run unasked: what it is, word for word, and the answers its
 * bridge offers. Nothing answers it by accident: no key does, and silence is a no.
 */
AgentRequestCard {
    id: root

    readonly property var choices: root.latched?.choices ?? ["once", "deny"]
    readonly property string command: root.latched?.command ?? ""
    readonly property string description: root.latched?.description ?? ""

    readonly property var labels: ({
            "once": Translation.tr("Allow once"),
            "session": Translation.tr("Allow in this chat"),
            "always": Translation.tr("Always allow"),
            "deny": Translation.tr("Don't allow")
        })
    // No and yes side by side; the answers that reach further are a row of their own.
    readonly property var near: ["deny", "once"].filter(choice => root.choices.includes(choice))
    readonly property var far: root.choices.filter(choice => !root.near.includes(choice))

    symbol: "gpp_maybe"
    title: Translation.tr("%1 wants to run something").arg(AgentService.agentName)

    StyledText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: text.length > 0
        wrapMode: Text.Wrap
        font.pixelSize: ClockStyle.textNormal
        color: ClockStyle.colOnSecondaryContainer
        text: root.description
    }

    Rectangle {
        Layout.fillWidth: true
        visible: root.command.length > 0
        implicitHeight: Math.min(commandText.implicitHeight, 200) + ClockStyle.gap * 2
        radius: ClockStyle.radiusNormal
        color: ColorUtils.applyAlpha(ClockStyle.colOnSecondaryContainer, 0.08)

        StyledFlickable { // All of it can be read before it is allowed
            anchors {
                fill: parent
                margins: ClockStyle.gap
            }
            contentHeight: commandText.implicitHeight
            clip: true

            StyledTextArea {
                id: commandText
                width: parent.width
                padding: 0
                leftPadding: 0
                rightPadding: 0
                background: null
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                textFormat: TextEdit.PlainText
                font.pixelSize: ClockStyle.textSmall + 1
                font.family: Appearance.font.family.monospace
                color: ClockStyle.colOnSecondaryContainer
                text: root.command
            }
        }
    }

    component Answers: RowLayout {
        id: answers
        property var choices: []
        Layout.fillWidth: true
        visible: answers.choices.length > 0
        spacing: ClockStyle.gapSmall
        uniformCellSizes: true

        Repeater {
            model: answers.choices

            LimitsTintButton {
                required property string modelData
                Layout.fillWidth: true
                label: root.labels[modelData] ?? modelData
                solid: modelData === "once"
                colContent: solid ? ClockStyle.colPrimary : ClockStyle.colOnSecondaryContainer
                colSolidContent: ClockStyle.colOnPrimary
                onClicked: AgentService.respondToApproval(modelData)
            }
        }
    }

    Answers {
        choices: root.far
    }
    Answers {
        choices: root.near
    }
}

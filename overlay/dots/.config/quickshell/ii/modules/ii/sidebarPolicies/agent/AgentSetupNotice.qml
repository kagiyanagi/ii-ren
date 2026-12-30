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
 * In place of the greeting when no agent can answer: none installed, every one turned off, or
 * the one chosen stopped as it started, with its own words for why. Each has a way out.
 */
Item {
    id: root

    readonly property string trouble: AgentService.missing ? (AgentService.allDisabled ? "off" : "none")
        : AgentService.lastError.length > 0 && !AgentService.ready && !AgentService.starting ? "failed" : ""
    readonly property bool shown: AgentService.messageIDs.length === 0 && root.trouble.length > 0
    // What it said stays readable as it leaves.
    property string kept: ""
    property string keptError: ""
    onTroubleChanged: root.keep()
    Component.onCompleted: root.keep()
    function keep(): void {
        if (root.trouble.length === 0)
            return;
        root.kept = root.trouble;
        root.keptError = AgentService.lastError;
    }

    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        spacing: ClockStyle.gapLarge

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 220

            PagePlaceholder {
                shown: root.shown
                icon: root.kept === "failed" ? "error" : root.kept === "off" ? "power_settings_new" : "robot_2"
                title: root.kept === "failed" ? Translation.tr("%1 could not start").arg(AgentService.agentName)
                    : root.kept === "off" ? Translation.tr("Every agent is turned off") : Translation.tr("No agent installed")
                description: root.kept === "failed" ? root.keptError
                    : root.kept === "off" ? Translation.tr("Turn one back on in Settings")
                    : Translation.tr("Install Claude Code, Codex or Antigravity and sign in to it. It runs on your own plan")
                descriptionHorizontalAlignment: Text.AlignHCenter
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: ClockStyle.gapSmall
            enabled: root.shown
            opacity: root.shown ? 1 : 0
            visible: opacity > 0
            Behavior on opacity {
                animation: ClockStyle.motionFast.numberAnimation.createObject(this)
            }

            LimitsTintButton {
                height_: ClockStyle.buttonHeight
                symbol: "settings"
                label: Translation.tr("Agent settings")
                solid: root.kept !== "failed"
                colContent: solid ? ClockStyle.colPrimary : ClockStyle.colOnSurface
                colSolidContent: ClockStyle.colOnPrimary
                onClicked: GlobalStates.openSettingsPage("agent")
            }
            LimitsTintButton {
                height_: ClockStyle.buttonHeight
                symbol: "refresh"
                label: Translation.tr("Try again")
                solid: root.kept === "failed"
                colContent: solid ? ClockStyle.colPrimary : ClockStyle.colOnSurface
                colSolidContent: ClockStyle.colOnPrimary
                onClicked: AgentService.retry()
            }
        }
    }
}

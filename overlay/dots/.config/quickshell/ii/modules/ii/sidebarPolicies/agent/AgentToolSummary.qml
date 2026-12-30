pragma ComponentBehavior: Bound

import qs.services // Translation
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import QtQuick
import QtQuick.Layouts
import Quickshell // ScriptModel

/**
 * Several calls in a row, as one line: "Explored 9 files, ran 6 commands". Printed one by one
 * they would bury the answer under twenty lines of `read_file`.
 */
ColumnLayout {
    id: root

    required property var toolCalls

    property bool expanded: false

    /** Passed down; a group holding a search hit opens so the hit can be seen. */
    property string searchQuery: ""
    readonly property bool matchesSearch: {
        const needle = root.searchQuery.trim().toLowerCase();
        if (needle.length === 0)
            return false;
        return (root.toolCalls ?? []).some(call =>
            `${call.toolName ?? ""} ${call.toolInput ?? ""} ${call.toolFullInput ?? ""} ${call.toolResult ?? ""}`
                .toLowerCase().includes(needle));
    }
    readonly property bool open: root.expanded || root.matchesSearch
    // Rows are built the first time the group opens and kept, so a close
    // collapses over them. Binding the model to `open` destroyed them on the frame
    // the fold started closing, and the Revealer shrank over nothing.
    property bool built: false
    onOpenChanged: if (root.open) root.built = true
    Component.onCompleted: if (root.open) root.built = true

    readonly property int total: root.toolCalls?.length ?? 0
    readonly property bool anyRunning: (root.toolCalls ?? []).some(call => call.toolRunning ?? false)
    readonly property int failures: (root.toolCalls ?? []).filter(call => call.toolFailed ?? false).length

    // Grouped the way the agent's own summary groups them.
    readonly property var fileTools: ["read_file", "search_files", "write_file", "patch", "view_file", "skill_view", "skills_list", "skill_manage"]
    readonly property var commandTools: ["terminal", "execute_code", "browser_exec", "shell", "bash"]

    function countOf(names: var): int {
        return (root.toolCalls ?? []).filter(call => names.includes((call.toolName ?? "").toLowerCase())).length;
    }

    readonly property string summary: {
        const files = root.countOf(root.fileTools);
        const commands = root.countOf(root.commandTools);
        const others = root.total - files - commands;
        const parts = [];
        if (files > 0)
            parts.push(files === 1 ? Translation.tr("Explored 1 file") : Translation.tr("Explored %1 files").arg(files));
        if (commands > 0)
            parts.push(commands === 1 ? Translation.tr("ran 1 command") : Translation.tr("ran %1 commands").arg(commands));
        if (others > 0)
            parts.push(others === 1 ? Translation.tr("used 1 tool") : Translation.tr("used %1 tools").arg(others));
        // Said, not shouted: a step that fails on the way is how it finds things out.
        if (root.failures > 0)
            parts.push(Translation.tr("%1 failed").arg(root.failures));
        const line = parts.join(", ");
        return line.charAt(0).toUpperCase() + line.slice(1);
    }

    spacing: 0

    RippleButton {
        Layout.fillWidth: true
        implicitHeight: 32
        padding: 0
        buttonRadius: ClockStyle.radiusSmall
        colBackground: "transparent"
        onClicked: root.expanded = !root.expanded

        contentItem: Item {
            RowLayout {
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: ClockStyle.gapSmall
                    rightMargin: ClockStyle.gapSmall
                }
                spacing: ClockStyle.gapSmall

                Item {
                    implicitWidth: ClockStyle.iconNormal
                    implicitHeight: ClockStyle.iconNormal

                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: !root.anyRunning
                        iconSize: ClockStyle.iconSmall + 2
                        color: root.failures > 0 ? ClockStyle.colError : ClockStyle.colOnSurfaceVariant
                        text: root.failures > 0 ? "error" : "stacks"
                    }
                    Loader {
                        anchors.centerIn: parent
                        active: root.anyRunning
                        sourceComponent: MaterialLoadingIndicator {
                            implicitSize: 20
                            loading: true
                        }
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    font.pixelSize: ClockStyle.textSmall
                    font.weight: Font.DemiBold
                    color: ClockStyle.colOnSurfaceVariant
                    text: root.summary
                }
                MaterialSymbol {
                    iconSize: ClockStyle.iconSmall
                    color: ClockStyle.colSubtext
                    text: "keyboard_arrow_down"
                    rotation: root.open ? 180 : 0
                    Behavior on rotation {
                        animation: ClockStyle.motionDefault.numberAnimation.createObject(this)
                    }
                }
            }
        }
    }

    Revealer {
        Layout.fillWidth: true
        vertical: true
        reveal: root.open

        ColumnLayout {
            // Under the line's text, so the calls read as what it is made of.
            x: ClockStyle.gapLarge
            width: root.width - x
            spacing: 0

            Repeater {
                model: ScriptModel {
                    values: root.built ? (root.toolCalls ?? []) : []
                }

                delegate: ToolActivityRow {
                    required property var modelData
                    Layout.fillWidth: true
                    part: modelData
                    searchQuery: root.searchQuery
                }
            }
        }
    }
}

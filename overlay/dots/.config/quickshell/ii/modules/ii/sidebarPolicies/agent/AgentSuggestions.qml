pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * The commands that fit what has been typed after a `/`, the agent's own and the skills its
 * program has, each with what it does. The arrows move, Tab or a click takes one.
 */
AgentFold {
    id: root

    property var suggestions: []
    property int index: 0
    readonly property var chosen: root.suggestions[root.index] ?? null
    property real maxHeight: 240

    signal accepted(string name)

    shown: root.suggestions.length > 0
    onSuggestionsChanged: {
        root.index = 0;
        if (root.suggestions.length > 0)
            root.kept = root.suggestions;
    }
    // The rows stay while the list leaves.
    property var kept: []

    function move(by: int): void {
        root.index = Math.max(0, Math.min(root.suggestions.length - 1, root.index + by));
    }
    function accept(): void {
        if (root.chosen)
            root.accepted(root.chosen.name);
    }

    StyledListView {
        id: list
        width: root.width
        height: Math.min(contentHeight, root.maxHeight)
        clip: true
        spacing: 0
        animateAppearance: false
        highlightMoveDuration: 0
        currentIndex: root.index
        model: root.kept

        delegate: RippleButton {
            id: row
            required property var modelData
            required property int index
            readonly property bool current: root.index === row.index

            width: list.width
            implicitHeight: 40
            padding: 0
            buttonRadius: ClockStyle.radiusSmall
            colBackground: row.current ? ClockStyle.colSecondaryContainer : "transparent"
            colBackgroundHover: row.current ? ClockStyle.colSecondaryContainerHover : ClockStyle.colSurfaceHover
            colRipple: ClockStyle.colSecondaryContainerActive
            // The caret stays in the message box.
            focusPolicy: Qt.NoFocus
            onClicked: root.accepted(row.modelData.name)

            contentItem: Item {
                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: ClockStyle.gap
                        rightMargin: ClockStyle.gap
                    }
                    spacing: ClockStyle.gap

                    StyledText {
                        Layout.maximumWidth: row.width * 0.5
                        elide: Text.ElideRight
                        text: row.modelData.displayName
                        font.pixelSize: ClockStyle.textNormal
                        font.weight: Font.Medium
                        color: row.current ? ClockStyle.colOnSecondaryContainer : ClockStyle.colOnSurface
                    }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        text: row.modelData.description ?? ""
                        font.pixelSize: ClockStyle.textSmall
                        color: row.current ? ClockStyle.colOnSecondaryContainer : ClockStyle.colSubtext
                    }
                }
            }
        }
    }
}

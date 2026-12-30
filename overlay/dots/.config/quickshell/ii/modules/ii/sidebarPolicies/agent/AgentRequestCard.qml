import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * The agent waiting on you: a tonal card between the chat and the message box, for a permission
 * and for a question alike. The turn is parked until it is answered, so while it is up it has
 * the page's one filled button; Send steps back.
 */
AgentFold {
    id: root

    property var request: null
    property string symbol: ""
    property string title: ""
    default property alias sections: column.data

    // The request goes the instant it is answered. The card leaves on the last real one.
    property var latched: null
    onRequestChanged: {
        if (root.request)
            root.latched = root.request;
        root.shown = Boolean(root.request);
    }

    gap: ClockStyle.gapSmall

    content: Rectangle {
        width: root.width
        height: column.implicitHeight + ClockStyle.gapLarge * 2
        radius: ClockStyle.radiusCard
        color: ClockStyle.colSecondaryContainer

        ColumnLayout {
            id: column
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: ClockStyle.gapLarge
            }
            spacing: ClockStyle.gap

            RowLayout {
                Layout.fillWidth: true
                spacing: ClockStyle.gap

                MaterialSymbol {
                    Layout.alignment: Qt.AlignTop
                    text: root.symbol
                    iconSize: ClockStyle.iconLarge
                    fill: 1
                    color: ClockStyle.colOnSecondaryContainer
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    wrapMode: Text.Wrap
                    text: root.title
                    font.family: ClockStyle.fontTitle
                    font.variableAxes: ClockStyle.axesTitle
                    font.pixelSize: ClockStyle.textLarge
                    color: ClockStyle.colOnSecondaryContainer
                }
            }
        }
    }
}

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.widgets

// One note in a desktop notes widget's list: its title, a delete button, and its
// first lines with "- " lines as check items. Clicking it opens the note.
Rectangle {
    id: root

    required property var modelData
    required property int index
    required property NotesList notes

    signal openRequested(int index)

    radius: Appearance.rounding.windowRounding
    color: WidgetColorScheme.innerShapeColor

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openRequested(root.index)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            StyledText {
                Layout.fillWidth: true
                text: root.modelData.title || Translation.tr("Untitled note")
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.DemiBold
                color: WidgetColorScheme.textColorOnBg
                elide: Text.ElideRight
            }

            RippleButton {
                implicitWidth: 24
                implicitHeight: 24
                buttonRadius: Appearance.rounding.full
                colBackground: "transparent"
                colBackgroundHover: Qt.rgba(0, 0, 0, 0.1)

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "delete"
                    iconSize: 16
                    color: WidgetColorScheme.subtextColorOnBg
                }

                onClicked: root.notes.deleteNote(root.index)
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: bodyColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: false // Allows clicks to pass through to the card's MouseArea

            ColumnLayout {
                id: bodyColumn
                width: parent.width
                spacing: 4

                Repeater {
                    model: root.notes.previewLines(root.modelData.content)

                    delegate: RowLayout {
                        id: line
                        required property var modelData

                        Layout.fillWidth: true
                        spacing: 6

                        MaterialSymbol {
                            visible: line.modelData.check
                            text: "check_box_outline_blank"
                            iconSize: 14
                            color: WidgetColorScheme.subtextColorOnBg
                            Layout.alignment: Qt.AlignTop
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: line.modelData.text
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: WidgetColorScheme.subtextColorOnBg
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }
    }
}

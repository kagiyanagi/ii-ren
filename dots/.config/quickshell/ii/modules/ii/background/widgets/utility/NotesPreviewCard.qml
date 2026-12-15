import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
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

    StateOverlay {
        anchors.fill: parent
        radius: root.radius
        hover: cardArea.containsMouse && !cardArea.pressed
        press: cardArea.pressed
        contentColor: WidgetColorScheme.textColorOnBg
    }

    MouseArea {
        id: cardArea
        anchors.fill: parent
        hoverEnabled: true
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

            // The row keeps its 24px slot; the button overhangs it into the card's
            // padding, so the hit area reaches the 32px minimum (DESIGN.md 3.4).
            Item {
                implicitWidth: 24
                implicitHeight: 24

                RippleButton {
                    id: deleteButton
                    anchors.centerIn: parent
                    implicitWidth: 32
                    implicitHeight: 32
                    buttonRadius: Appearance.rounding.full
                    // Films of the card's content colour, which is the widget's own.
                    colBackground: "transparent"
                    colBackgroundHover: "transparent"
                    colRipple: ColorUtils.transparentize(WidgetColorScheme.textColorOnBg, 0.9)
                    colStateLayer: WidgetColorScheme.textColorOnBg

                    StateOverlay {
                        anchors.fill: parent
                        radius: deleteButton.buttonRadius
                        hover: deleteButton.hovered && !deleteButton.down
                        contentColor: WidgetColorScheme.textColorOnBg
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "delete"
                        iconSize: 16
                        color: WidgetColorScheme.subtextColorOnBg
                    }

                    onClicked: root.notes.deleteNote(root.index)
                }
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

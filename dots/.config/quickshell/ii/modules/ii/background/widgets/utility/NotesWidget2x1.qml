import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.widgets
import qs.modules.ii.background.widgets

AbstractBackgroundWidget {
    id: root

    configEntryName: "notes_widget_2x1"

    implicitWidth: 492
    implicitHeight: 240

    // Theme palette tokens from WidgetColorScheme
    readonly property color cardBgColor: WidgetColorScheme.cardBgColor
    readonly property color textColorOnBg: WidgetColorScheme.textColorOnBg
    readonly property color subtextColorOnBg: WidgetColorScheme.subtextColorOnBg
    readonly property color accentColor: WidgetColorScheme.accentColor
    readonly property color onAccentColor: WidgetColorScheme.onAccentColor

    NotesList {
        id: notesList
    }

    NotesPopup {
        id: popup
        namespace: "quickshell:notesPopup2x1"
    }

    StyledRectangularShadow {
        id: bgShadow
        target: bgRect
        visible: Config.options.background.widgets.enableShadows ?? false
    }

    // Outer card container
    Rectangle {
        id: bgRect
        anchors.fill: parent
        color: root.cardBgColor
        radius: Appearance.rounding.windowRounding

        layer.enabled: Config.options.background.widgets.enableInnerShadow ?? false
        layer.effect: InnerShadow {
            color: Qt.rgba(0, 0, 0, 0.15)
            radius: 8.0 // design-ok: the shadow's blur, not a corner
            samples: 16
            horizontalOffset: 0
            verticalOffset: 1
            spread: 0.0
        }

        // Inner mask container for rounded clipping
        Item {
            id: contentContainer
            anchors.fill: parent
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: contentContainer.width
                    height: contentContainer.height
                    radius: bgRect.radius
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                anchors.topMargin: 12
                anchors.bottomMargin: 0
                spacing: 8

                // Header Row: Title "Notes" on left, Add Button "+" on top right
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    StyledText {
                        Layout.fillWidth: true
                        text: Translation.tr("Notes")
                        font.pixelSize: Appearance.font.pixelSize.large
                        font.weight: Font.DemiBold
                        color: root.textColorOnBg
                        elide: Text.ElideRight
                    }

                    RippleButton {
                        id: newNoteButton
                        implicitWidth: 32
                        implicitHeight: 32
                        buttonRadius: Appearance.rounding.small
                        colBackground: root.accentColor
                        colBackgroundHover: Qt.lighter(root.accentColor, 1.1)
                        colRipple: Qt.lighter(root.accentColor, 1.2)

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "add"
                            iconSize: 18
                            color: root.onAccentColor
                        }

                        onClicked: popup.open(undefined, newNoteButton)
                    }
                }

                // Scrollable list of notes
                ListView {
                    id: notesListView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    snapMode: ListView.SnapToItem
                    model: notesList.tabs

                    delegate: NotesPreviewCard {
                        id: previewCard
                        width: notesListView.width
                        height: notesListView.height * 0.75
                        notes: notesList
                        onOpenRequested: index => popup.open(index, previewCard)
                    }
                }
            }
        }
    }
}

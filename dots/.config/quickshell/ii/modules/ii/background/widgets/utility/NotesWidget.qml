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

    configEntryName: "notes_widget"

    implicitWidth: 240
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
        namespace: "quickshell:notesPopup"
        colCard: root.cardBgColor
        colIcon: root.accentColor
        colTitle: root.textColorOnBg
        colClose: root.subtextColorOnBg
        colCloseHover: Qt.rgba(root.textColorOnBg.r, root.textColorOnBg.g, root.textColorOnBg.b, 0.1)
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

            // Scrollable list of notes with 0 bottom margin
            ListView {
                id: notesListView
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                anchors.topMargin: 6
                anchors.bottomMargin: 0
                spacing: 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                snapMode: ListView.SnapToItem
                model: notesList.tabs

                delegate: NotesPreviewCard {
                    width: notesListView.width
                    height: notesListView.height * 0.7
                    notes: notesList
                    onOpenRequested: index => popup.open(index)
                }
            }

            // Floating action button at bottom right
            RippleButton {
                id: createNoteFab
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 10
                width: 40
                height: 40
                buttonRadius: Appearance.rounding.small
                colBackground: root.accentColor
                colBackgroundHover: Qt.lighter(root.accentColor, 1.1)
                colRipple: Qt.lighter(root.accentColor, 1.2)

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "add"
                    iconSize: 22
                    color: root.onAccentColor
                }

                onClicked: popup.open()
            }
        }
    }
}

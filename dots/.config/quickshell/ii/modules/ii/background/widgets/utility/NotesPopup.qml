import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.overlay.notes

/**
 * The notes editor a desktop notes widget opens over everything: NotesContent in a card
 * on a dimmed backdrop, on the focused monitor. It also answers the notes toggle
 * (GlobalStates.notesOpen) and re-reads notes.json when it closes. Colours are the
 * widget's own.
 */
Scope {
    id: root

    property bool opened: false
    property string namespace: "quickshell:notesPopup"
    property color colCard: Appearance.m3colors.m3surfaceContainerHigh
    property color colIcon: Appearance.colors.colPrimary
    property color colTitle: Appearance.colors.colOnSurface
    property color colClose: Appearance.colors.colOnSurfaceVariant
    property color colCloseHover: Appearance.m3colors.m3surfaceContainerHighest

    function open(tabIndex): void {
        if (tabIndex !== undefined && tabIndex >= 0)
            Persistent.states.overlay.notes.tabIndex = tabIndex;
        root.opened = true;
    }

    function close(): void {
        root.opened = false;
    }

    onOpenedChanged: {
        if (root.opened)
            return;
        NotesService.reload();
        GlobalStates.notesOpen = false;
    }

    Connections {
        target: GlobalStates
        function onNotesOpenChanged() {
            if (GlobalStates.notesOpen && !root.opened)
                root.open();
        }
    }

    LazyLoader {
        active: root.opened

        component: PanelWindow {
            id: notesWin
            color: Qt.rgba(0, 0, 0, 0.4)
            visible: true
            screen: Quickshell.screens.find(s => s.name === (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")) ?? Quickshell.screens[0] ?? null

            WlrLayershell.namespace: root.namespace
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Component.onCompleted: {
                Qt.callLater(() => {
                    notesContentComp.focusAtEnd();
                });
            }

            // Backdrop click to dismiss
            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }

            Rectangle {
                id: dialogCard
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        root.close();
                        event.accepted = true;
                    }
                }
                anchors.centerIn: parent
                width: Math.min(680, parent.width * 0.9)
                height: Math.min(560, parent.height * 0.85)
                color: root.colCard
                radius: Appearance.rounding.windowRounding

                // Stop click propagation to backdrop
                MouseArea {
                    anchors.fill: parent
                    onClicked: mouse => mouse.accepted = true
                }

                StyledDropShadow {
                    target: dialogCard
                    visible: Config.options.background.widgets.enableShadows ?? true
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        MaterialSymbol {
                            text: "note_stack"
                            iconSize: 22
                            color: root.colIcon
                        }

                        StyledText {
                            text: Translation.tr("Notes")
                            font.pixelSize: Appearance.font.pixelSize.large
                            font.weight: Font.DemiBold
                            color: root.colTitle
                            Layout.fillWidth: true
                        }

                        RippleButton {
                            implicitWidth: 32
                            implicitHeight: 32
                            buttonRadius: Appearance.rounding.full
                            colBackground: "transparent"
                            colBackgroundHover: root.colCloseHover

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "close"
                                iconSize: 18
                                color: root.colClose
                            }

                            onClicked: root.close()
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        NotesContent {
                            id: notesContentComp
                            anchors.fill: parent
                            radius: Appearance.rounding.normal
                            isClickthrough: false
                        }
                    }
                }
            }
        }
    }
}

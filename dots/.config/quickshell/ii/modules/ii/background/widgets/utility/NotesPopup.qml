import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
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
    // Intent and mapping are separate, as in Cheatsheet: unloading the window on
    // `opened` would destroy it before its exit could render (DESIGN.md 2.5).
    property bool rendered: false
    // AltTab's settle-in, for a card of about its size. It grows out of the widget
    // that opened it; only the keybind, which has no opener, grows from the centre.
    readonly property real closedScale: 0.92
    property point openOrigin: Qt.point(-1, -1)
    property var openScreen: null
    property string namespace: "quickshell:notesPopup"
    property color colCard: Appearance.m3colors.m3surfaceContainerHigh
    property color colIcon: Appearance.colors.colPrimary
    property color colTitle: Appearance.colors.colOnSurface
    property color colClose: Appearance.colors.colOnSurfaceVariant

    // `from` is the item that was clicked; the card opens on its screen, out of it.
    function open(tabIndex, from): void {
        if (tabIndex !== undefined && tabIndex >= 0)
            Persistent.states.overlay.notes.tabIndex = tabIndex;
        if (!root.rendered) {
            const p = from ? from.mapToItem(null, from.width / 2, from.height / 2) : null;
            root.openOrigin = p ? Qt.point(p.x, p.y) : Qt.point(-1, -1);
            root.openScreen = from?.QsWindow?.window?.screen ?? null;
        }
        root.opened = true;
    }

    function close(): void {
        root.opened = false;
    }

    onOpenedChanged: {
        if (root.opened) {
            root.rendered = true;
            return;
        }
        GlobalStates.notesOpen = false;
    }

    // Re-read only once the editor is gone: during the exit it is still mounted,
    // and a reload then would overwrite its unsaved text before its last save.
    onRenderedChanged: {
        if (!root.rendered)
            NotesService.reload();
    }

    Connections {
        target: GlobalStates
        function onNotesOpenChanged() {
            if (GlobalStates.notesOpen && !root.opened)
                root.open();
        }
    }

    LazyLoader {
        active: root.rendered

        component: PanelWindow {
            id: notesWin
            // Flipped after creation, so the reveal's Behavior is live when it
            // changes; a Behavior skips the initial binding.
            property bool shown: false
            readonly property bool entering: notesWin.shown && root.opened

            color: "transparent"
            visible: true
            screen: root.openScreen ?? Quickshell.screens.find(s => s.name === (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")) ?? Quickshell.screens[0] ?? null

            WlrLayershell.namespace: root.namespace
            WlrLayershell.layer: WlrLayer.Overlay
            // Keyboard and pointer are let go as the exit starts, not when it ends.
            WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            mask: Region {
                item: root.opened ? scrim : null
            }
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Component.onCompleted: {
                notesWin.shown = true;
                Qt.callLater(() => {
                    notesContentComp.focusAtEnd();
                });
            }

            // Unmapped once both the card and the scrim have finished leaving. Also
            // checked on the close itself, for one that lands before either moved.
            function finishExit(): void {
                if (!root.opened && dialogCard.reveal === 0 && scrim.color.a === 0)
                    root.rendered = false;
            }
            onEnteringChanged: notesWin.finishExit()

            Rectangle {
                id: scrim
                anchors.fill: parent
                color: notesWin.entering ? Appearance.colors.colScrim : ColorUtils.transparentize(Appearance.colors.colScrim)
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
                onColorChanged: notesWin.finishExit()

                // Backdrop click to dismiss
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.close()
                }
            }

            // Card and shadow scale as one about the opener's centre (DESIGN.md 2.6).
            Item {
                id: cardScene
                anchors.fill: parent
                opacity: dialogCard.reveal
                transform: Scale {
                    id: cardScale
                    origin.x: root.openOrigin.x >= 0 ? root.openOrigin.x : cardScene.width / 2
                    origin.y: root.openOrigin.y >= 0 ? root.openOrigin.y : cardScene.height / 2
                    xScale: root.closedScale + (1 - root.closedScale) * dialogCard.reveal
                    yScale: cardScale.xScale
                }

                // Elevation 3, a dialog's (DESIGN.md 6.2).
                StyledRectangularShadow {
                    target: dialogCard
                    visible: Config.options.background.widgets.enableShadows ?? true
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
                    radius: Appearance.rounding.verylarge

                    // Scale and opacity ride one driver whose spec is set inside the
                    // binding that writes it (DESIGN.md 2.9): enter decelerates, exit
                    // accelerates at half the duration (2.5), as AltTab's card does.
                    property int revealDuration: Appearance.animation.elementMoveFast.duration
                    property list<real> revealCurve: Appearance.animationCurves.emphasizedDecel
                    property real reveal: {
                        dialogCard.revealDuration = notesWin.entering ? Appearance.animation.elementMoveFast.duration : Math.round(Appearance.animation.elementMoveFast.duration / 2);
                        dialogCard.revealCurve = notesWin.entering ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.emphasizedAccel;
                        return notesWin.entering ? 1 : 0;
                    }
                    Behavior on reveal {
                        NumberAnimation {
                            duration: dialogCard.revealDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: dialogCard.revealCurve
                        }
                    }
                    onRevealChanged: notesWin.finishExit()


                    // Stop click propagation to backdrop
                    MouseArea {
                        anchors.fill: parent
                        onClicked: mouse => mouse.accepted = true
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
                                id: closeButton
                                implicitWidth: 32
                                implicitHeight: 32
                                buttonRadius: Appearance.rounding.full
                                // The card is the widget's colour, so its states are films of
                                // the card's content colour, as PlayerControl's art button does.
                                colBackground: "transparent"
                                colBackgroundHover: "transparent"
                                colRipple: ColorUtils.transparentize(root.colTitle, 0.9)
                                colStateLayer: root.colTitle

                                StateOverlay {
                                    anchors.fill: parent
                                    radius: closeButton.buttonRadius
                                    hover: closeButton.hovered && !closeButton.down
                                    contentColor: root.colTitle
                                }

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
}

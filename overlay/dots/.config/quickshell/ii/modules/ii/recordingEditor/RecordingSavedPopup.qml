import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * The corner card a finished recording leaves: its first frame and length, then
 * Edit, Show in folder and Delete in the screenshot preview's pill (TASTE 2.11).
 * Full-output window so it stacks and swipes like every corner card.
 */
Scope {
    id: root

    LazyLoader {
        active: GlobalStates.videoEditorPopupOpen

        component: PanelWindow {
            id: popupWindow
            color: "transparent"
            visible: true
            screen: {
                const focused = Hyprland.focusedMonitor?.name;
                return Quickshell.screens.find(s => s.name === focused) ?? Quickshell.screens[0];
            }

            WlrLayershell.namespace: "quickshell:videoEditorPopup"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            mask: Region {
                item: frame.maskItem
            }

            CornerPopupFrame {
                id: frame
                key: "videoEditorPopup"
                corner: Config.options.cornerPopups.videoEditor.corner
                screenName: popupWindow.screen?.name ?? ""
                cardWidth: card.implicitWidth
                cardHeight: card.implicitHeight
                // Swiped away: the swipe already faded it out.
                onDismissed: GlobalStates.videoEditorPopupOpen = false

                RecordingSavedCard {
                    id: card
                    path: GlobalStates.videoEditorPath
                    alignRight: frame.atRight
                    transformOrigin: frame.origin
                    onClosed: GlobalStates.videoEditorPopupOpen = false
                    onEditRequested: {
                        if (Config.options.screenRecord.openInLosslessCut) {
                            GlobalStates.launchLosslessCut(card.path);
                        } else {
                            GlobalStates.videoEditorRenderPageOpen = false;
                            GlobalStates.videoEditorOpen = true;
                        }
                    }
                }
            }
        }
    }
}

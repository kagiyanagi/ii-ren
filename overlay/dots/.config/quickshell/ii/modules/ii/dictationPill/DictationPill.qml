pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Dictation's surface: a slim pill above the bottom edge for as long as the shortcut's recording,
 * its result or its problem lasts. It never takes the keyboard, which belongs to the window the
 * words go into; so there is no Escape here, the shortcut and the buttons end it.
 */
Scope {
    id: root

    readonly property bool wanted: !GlobalStates.screenLocked
        && (DictationService.busy || DictationService.inserting || DictationService.blocked
            || DictationService.failed || DictationService.written.length > 0)

    Component.onCompleted: DictationService.hasPill = true
    Component.onDestruction: DictationService.hasPill = false

    RetainedLoader {
        requested: root.wanted

        sourceComponent: PanelWindow {
            id: window

            readonly property bool wanted: root.wanted
            property bool mapped: false
            property bool open: false

            function follow(): void {
                if (window.open === window.wanted)
                    return;
                window.open = window.wanted;
                if (window.open) {
                    if (!window.mapped) {
                        window.screen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
                        window.mapped = true;
                    }
                    motion.open();
                } else {
                    motion.close();
                }
            }

            // Later: from one state to the next there is a moment with neither.
            onWantedChanged: Qt.callLater(window.follow)
            Component.onCompleted: window.follow()

            visible: window.mapped && !GlobalStates.screenLocked
            color: "transparent"
            WlrLayershell.namespace: "quickshell:dictationPill"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors {
                left: true
                right: true
                bottom: true
            }
            implicitHeight: frame.height + frame.anchors.bottomMargin * 2

            mask: Region {
                item: frame
            }

            // Stands still while the pill in it scales: a mask on a scaled item misses clicks.
            Item {
                id: frame
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Math.round((window.screen?.height ?? 1080) * 0.1)
                width: pill.implicitWidth
                height: pill.implicitHeight

                DictationPillContent {
                    id: pill
                    anchors.fill: parent
                    shown: window.open
                    scale: Appearance.animationCurves.arrowPopupScale
                    opacity: 0
                    transformOrigin: Item.Bottom
                }
            }

            ArrowPopupMotion {
                id: motion
                target: pill
                onClosed: {
                    window.mapped = false;
                    pill.putBack();
                }
            }
        }
    }
}

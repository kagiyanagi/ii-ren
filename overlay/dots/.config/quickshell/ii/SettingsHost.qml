// Settings' window inside the shell. p3 runs it as a program of its own (apps/settingsApp), whose
// start takes seconds; here everything it needs is loaded already, so it opens at once.

import QtQuick
import Quickshell
import Quickshell.Wayland

import qs
import qs.modules.common.widgets

FloatingWindow {
    id: root

    // The pages reach the controller through their window.
    readonly property Item settingsController: settings

    visible: false
    title: "illogical-impulse Settings"
    // Clamped to the screen: a 1366x768 laptop is lower than the full size.
    readonly property real screenWidth: root.screen?.width ?? 1920
    readonly property real screenHeight: root.screen?.height ?? 1080
    implicitWidth: Math.min(1100, Math.round(root.screenWidth * 0.92))
    implicitHeight: Math.min(750, Math.round(root.screenHeight * 0.88))
    minimumSize: Qt.size(Math.min(750, Math.round(root.screenWidth * 0.9)),
        Math.min(500, Math.round(root.screenHeight * 0.75)))
    color: "transparent"

    // Asked for while it is open, perhaps on another workspace: go to it.
    Connections {
        target: GlobalStates
        function onSettingsNavigationRequestChanged() {
            if (root.visible)
                ToplevelManager.toplevels.values.find(window => window.title === root.title)?.activate();
        }
    }

    LayOutAhead {
        window: root
        ready: settings.pageReady
        draw: true
    }

    SettingsWindow {
        id: settings
        anchors.fill: parent
        hostWindow: root
    }

    Component.onCompleted: root.visible = GlobalStates.settingsOpen
}

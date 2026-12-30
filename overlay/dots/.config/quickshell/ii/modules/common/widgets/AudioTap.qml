import QtQuick
import qs
import qs.services

/** Keeps AudioBands listening while `wanted`, something plays and the screen is not locked. */
QtObject {
    id: root

    property bool wanted: false
    readonly property bool active: root.wanted && !GlobalStates.screenLocked
        && (MprisController.activePlayer?.isPlaying ?? false)
    property bool _held: false

    function _sync(on: bool): void {
        if (root._held === on)
            return;
        root._held = on;
        AudioBands.listeners += on ? 1 : -1;
    }
    onActiveChanged: root._sync(root.active)
    Component.onCompleted: root._sync(root.active)
    Component.onDestruction: root._sync(false)
}

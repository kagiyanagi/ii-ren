import QtQuick

/** Turns the lock's pages to the login screen's look (LockTarget) for as long as its parent shows. */
Item {
    id: root

    readonly property bool wanted: root.parent?.visible ?? false
    property bool counted: false

    function count(on: bool): void {
        if (root.counted === on)
            return;
        root.counted = on;
        LockTarget.pages += on ? 1 : -1;
    }
    onWantedChanged: root.count(root.wanted)
    Component.onDestruction: root.count(false)
}

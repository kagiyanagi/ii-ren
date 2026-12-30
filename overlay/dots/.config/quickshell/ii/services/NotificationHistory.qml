pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import "notificationHistory.js" as History

/**
 * Every notification received while `notifications.history.enable` is on, kept after
 * it is dismissed. Notifications.qml records, Settings shows. Nothing is read or
 * written before the first of either.
 */
Singleton {
    id: root

    property var entries: []

    function record(notif, sessionStart) {
        root.entries = History.record(root.entries, History.entryOf(notif), sessionStart);
        saveTimer.restart();
    }

    function clear() {
        root.entries = [];
        saveTimer.stop();
        historyFile.setText("[]");
    }

    function groups(query) {
        return History.groups(root.entries, query);
    }

    // One write for a burst.
    Timer {
        id: saveTimer
        interval: 1500
        onTriggered: historyFile.setText(JSON.stringify(root.entries))
    }

    FileView {
        id: historyFile
        path: Directories.notificationHistoryPath
        blockLoading: true
        atomicWrites: true
        printErrors: false // absent until the first entry
    }

    Component.onCompleted: root.entries = History.parse(historyFile.text())
}

pragma Singleton
import QtQuick
import Quickshell
import qs

/**
 * The one garbage collection for every surface that has just let its objects go.
 *
 * A forced collection holds the GUI thread for about 50 ms on a laptop's power-saver
 * profile: three dropped frames if it runs while the surface is still closing. Requests
 * made here share a collection, which waits until the shell has nothing open.
 */
Singleton {
    id: root

    readonly property bool surfaceOpen: GlobalFocusGrab.dismissable.length > 0 || GlobalStates.overviewOpen
        || GlobalStates.anyBarPopupOpen || GlobalStates.sessionOpen

    function request(): void {
        trim.restart();
    }

    Timer {
        id: trim
        // Longer than any closing motion and the deferred deletions after it.
        interval: 5000
        onTriggered: {
            if (root.surfaceOpen)
                trim.restart();
            else
                gc();
        }
    }
}

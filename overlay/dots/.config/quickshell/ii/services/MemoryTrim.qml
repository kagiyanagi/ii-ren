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

    /** A surface was taken down: what it leaves is worth a collection. */
    function request(): void {
        trim.restart();
    }

    // The launcher stays loaded and only litters. Left alone, the engine collects after four
    // or five uses, in the middle of whatever moves then; every third stays ahead of it.
    function noteUse(): void {
        if (++root.uses >= 3)
            root.request();
    }
    property int uses: 0

    Timer {
        id: trim
        // Longer than any closing motion and the deferred deletions after it.
        interval: 5000
        onTriggered: {
            if (root.surfaceOpen) {
                trim.restart();
                return;
            }
            root.uses = 0;
            gc();
        }
    }
}

pragma Singleton
import Quickshell

/** The desktop's widgets live in the session: none of them is here. */
Singleton {
    readonly property var allWidgets: []
}

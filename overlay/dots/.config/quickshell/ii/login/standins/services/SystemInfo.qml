pragma Singleton
import Quickshell
import qs.modules.common

Singleton {
    // Whoever is about to log in (Main.qml).
    property string username: ""
    readonly property string distroName: Config.given.system?.distro ?? ""
}

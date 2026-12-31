pragma Singleton
import QtQuick
import Quickshell
import "../../login/options.js" as Options

/**
 * The shell's settings, as it last wrote them for the login screen (services/LoginScreen.qml).
 * Whatever is missing or unreadable is left at its default: a bad file may cost the look,
 * never the way in.
 */
Singleton {
    id: root

    readonly property bool ready: true
    property var options: Options.over(null)
    readonly property LoginLook look: LoginLook {}
    // The rest of what came: pictures, person, words, weather, power, fonts.
    property var given: ({})

    function load(encoded: string): void {
        let given = {};
        try {
            given = JSON.parse(Qt.atob(encoded)) ?? {};
        } catch (error) {
            console.warn("[login] the look could not be read:", error);
        }
        root.given = given;
        Options.apply(root.look, given.look ?? {});
        root.options = Object.assign(Options.over(given.options), { "lock": root.look });
    }
}

pragma Singleton
import QtQuick

/** SDDM's greeter starts nothing and knows no shell folder. */
QtObject {
    function execDetached(command): void {
    }
    function shellPath(path: string): string {
        return Qt.resolvedUrl(`../${path}`);
    }
    function env(name: string): string {
        return "";
    }
}

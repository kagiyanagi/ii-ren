import QtQuick

/** What the shell reads from files comes with the look here (Config.load). */
QtObject {
    property string path
    property bool watchChanges
    property bool blockLoading
    property bool blockAllReads
    signal loaded
    signal fileChanged
    function text(): string {
        return "";
    }
    function reload(): void {
    }
}

import QtQuick
import Quickshell.Io

/** The desktop's own "open file" window. */
Process {
    id: root

    /// As "*.ttf *.otf".
    property string patterns: "*"
    signal picked(path: string)

    function open(): void {
        root.running = true;
    }

    command: ["sh", "-c", 'if command -v kdialog >/dev/null 2>&1; then exec kdialog --getopenfilename "$HOME" "$1"; '
        + 'elif command -v zenity >/dev/null 2>&1; then exec zenity --file-selection --file-filter="$1"; fi', "sh", root.patterns]
    stdout: StdioCollector {
        id: answer
    }
    onExited: code => {
        const path = answer.text.trim();
        if (code === 0 && path !== "")
            root.picked(path);
    }
}

import QtQuick
import Quickshell.Hyprland
import Quickshell.Io
import qs
import qs.services
import qs.modules.common

/** The system's file dialog for audio and video. The sidebar stays open behind it. */
Process {
    id: root

    signal picked(var paths)

    readonly property string types: "*.mp3 *.m4a *.m4b *.aac *.ogg *.oga *.opus *.flac *.wav *.wma *.amr *.aif *.aiff "
        + "*.mp4 *.m4v *.mkv *.webm *.mov *.avi *.mpg *.mpeg *.3gp *.ts *.wmv *.flv"
    property bool holding: false

    function choose(): void {
        if (!root.running)
            root.running = true;
    }

    function hold(on: bool): void {
        if (root.holding === on)
            return;
        root.holding = on;
        GlobalStates.policiesHoldOpen = Math.max(0, GlobalStates.policiesHoldOpen + (on ? 1 : -1));
        if (on) // the grab would keep the keyboard from the dialog; the sidebar takes it back after
            GlobalFocusGrab.dismiss();
    }

    // The title is the one the window rules float and centre, so it is not translated.
    command: ["sh", "-c", `
        if command -v kdialog > /dev/null; then
            exec kdialog --title "$1" --multiple --separate-output --getopenfilename "$HOME" "$2 ($4)|$3 (*)"
        fi
        exec zenity --file-selection --multiple --separator="$(printf '\\n')" --title="$1" --file-filter="$2 | $4" --file-filter="$3 | *"`,
        "sh", "Open File", Translation.tr("Audio and video"), Translation.tr("All files"), root.types]
    stdout: StdioCollector {
        id: output
        onStreamFinished: {
            const paths = output.text.split("\n").filter(path => path.startsWith("/"));
            if (paths.length > 0)
                root.picked(paths);
        }
    }

    // A window that opens beside a layer with the keyboard does not get it by itself.
    readonly property Connections opening: Connections {
        target: Hyprland
        enabled: root.running
        function onRawEvent(event: var): void {
            if (event.name !== "openwindow")
                return;
            const [address, , app] = event.data.split(",");
            if (/kdialog|zenity/i.test(app))
                Hyprland.dispatch(`hl.dsp.focus({ window = "address:0x${address}" })`);
        }
    }

    onRunningChanged: root.hold(root.running)
    Component.onDestruction: root.hold(false)
}

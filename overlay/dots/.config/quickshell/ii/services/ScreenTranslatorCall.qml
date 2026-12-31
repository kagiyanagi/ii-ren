import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

/**
 * One question to scripts/screenTranslator/screen_translator.py: asked on stdin, as it may hold
 * a key, and answered once, whatever happens. Asking again drops the answer still on its way.
 */
Process {
    id: root

    required property string action
    property var request: null
    property var answer: null
    property bool again: false

    signal progressed(real value)
    signal answered(var result)

    function ask(request: var): void {
        root.request = request;
        if (root.running) {
            root.again = true;
            root.signal(15);
            return;
        }
        root.answer = null;
        root.stdinEnabled = true;
        root.running = true;
    }
    function cancel(): void {
        root.request = null;
        root.again = false;
        if (root.running)
            root.signal(15);
    }

    command: ["sh", "-c", 'eval "venv=$ILLOGICAL_IMPULSE_VIRTUAL_ENV"; exec "${venv:-$HOME/.local/state/quickshell/.venv}/bin/python" -B "$1" "$2"',
        "sh", `${Directories.scriptPath}/screenTranslator/screen_translator.py`, root.action]
    onStarted: {
        root.write(JSON.stringify(root.request ?? {}));
        root.stdinEnabled = false;
    }
    stdout: SplitParser {
        onRead: line => {
            let said = null;
            try {
                said = JSON.parse(line);
            } catch (e) {
                return;
            }
            if (said.progress !== undefined)
                root.progressed(said.progress);
            else
                root.answer = said;
        }
    }
    onExited: {
        if (root.again) {
            root.again = false;
            Qt.callLater(root.ask, root.request);
        } else if (root.request !== null) {
            root.request = null;
            root.answered(root.answer ?? { error: "engine", detail: "" });
        }
    }
}

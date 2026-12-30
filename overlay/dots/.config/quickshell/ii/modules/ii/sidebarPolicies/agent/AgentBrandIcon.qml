import QtQuick
import qs.modules.common.widgets

/** An agent's own mark, in the colour of what it sits on. */
CustomIcon {
    id: root

    property string agentId: ""
    property real size: 20

    width: root.size
    height: root.size
    source: ({
            "claude": "bootstrap_claude.svg",
            "codex": "openai-symbolic.svg",
            "antigravity": "material-symbols_antigravity.svg"
        })[root.agentId] ?? "bootstrap_claude.svg"
    colorize: true
}

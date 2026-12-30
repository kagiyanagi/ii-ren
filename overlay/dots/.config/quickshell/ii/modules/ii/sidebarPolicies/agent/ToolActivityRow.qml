pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.services
import Quickshell
import QtQuick
import QtQuick.Layouts
import org.kde.syntaxhighlighting

/**
 * One thing the agent did, as one quiet line of the reply: what kind of thing, and on what.
 * Pressed, it opens over what it was called with and what came back.
 */
Item {
    id: root

    required property var part

    property bool expanded: false

    /*
     * What a transcript search is looking for.
     *
     * A row whose command or output matches opens itself: the search counts hits
     * in tool text, so a hit that stayed folded away would be a number pointing at
     * nothing. The text is not marked -- these draw in StyledText, which
     * SpeechHighlight has no selection API to work with.
     */
    property string searchQuery: ""
    readonly property bool matchesSearch: {
        const needle = root.searchQuery.trim().toLowerCase();
        if (needle.length === 0)
            return false;
        return `${root.part?.toolName ?? ""} ${root.commandText} ${root.resultText}`.toLowerCase().includes(needle);
    }
    readonly property bool open: root.expanded || root.matchesSearch

    readonly property string commandText: {
        const full = (root.part?.toolFullInput ?? "").trim();
        return full.length > 0 ? full : (root.part?.toolInput ?? "").trim();
    }
    readonly property string resultText: (root.part?.toolResult ?? "").trim();
    readonly property bool hasResult: root.resultText.length > 0
    readonly property bool isRunning: root.part?.toolRunning ?? false
    readonly property bool hasFailed: root.part?.toolFailed ?? false
    readonly property bool canExpand: root.commandText.length > 0 || root.hasResult || root.isRunning

    // Ceiling on what is ever handed to a Text at once: past this the line count
    // stops being the thing that costs, and the characters start to. Copy still
    // takes the whole return.
    readonly property int maxShownChars: 8000
    // How much of a long command or return shows before its Show more.
    readonly property int previewLineCount: 12

    readonly property var resultLines: root.hasResult ? root.resultText.split("\n") : []
    readonly property string shownResult: {
        // read_file numbers every line as `12|`, which in front of a line breaks
        // what the highlighter reads there (`#include`, a heredoc, indentation).
        const body = root.resultLines.every(line => /^\s*\d+\|/.test(line))
            ? root.resultLines.map(line => line.replace(/^\s*\d+\|/, "")).join("\n") : root.resultText;
        return body.length > root.maxShownChars ? `${body.slice(0, root.maxShownChars)}\n${Translation.tr("… truncated")}` : body;
    }

    /*
     * The call's arguments, laid out to be read rather than printed as JSON.
     *
     * One argument is usually the call itself (the file a write puts down, the
     * line a shell runs, the code it executes). It becomes the highlighted body, in
     * the language its path or its tool says. The rest are one-line `key value`
     * rows above it. As JSON, a written file was one escaped string wrapped across
     * the whole sidebar.
     */
    readonly property var argLayout: root.layoutArgs(root.part?.toolArgs ?? null, root.part?.toolName ?? "", root.commandText)
    readonly property string bodyLanguage: root.languageFor(root.argLayout.file, root.argLayout.kind)
    readonly property string resultLanguage: {
        if (root.hasFailed)
            return "";
        const path = root.argLayout.lines.find(line => root.pathKeys.includes(line.key))?.value ?? "";
        if (path.length > 0 && root.fileReadTools.includes((root.part?.toolName ?? "").toLowerCase()))
            return root.languageFor(path, "");
        return /^\s*[\[{]/.test(root.shownResult) ? "JSON" : "";
    }

    readonly property var pathKeys: ["path", "file_path", "filepath", "filename", "file", "target_file"]
    readonly property var fileReadTools: ["read_file", "view_file", "cat", "read_document"]

    function languageFor(file: string, kind: string): string {
        if (file.length === 0)
            return kind;
        const byName = Repository.definitionForFileName(file).name ?? "";
        return byName.length > 0 ? byName : kind;
    }

    /**
     * `{ lines: [{key, value}], body, file, kind }` for a call's arguments.
     * `file` is the path whose language the body is written in, when it is a file's
     * text; `kind` is the language the tool implies otherwise ("Bash", "Python").
     * tools/check-agent-thread.py runs this under node.
     */
    function layoutArgs(args, name, fallback) {
        const tool = (name ?? "").toLowerCase();
        const shell = ["terminal", "shell", "bash", "run_command", "execute_command", "command_execution"].includes(tool);
        if (!args || typeof args !== "object" || Array.isArray(args)) {
            const text = (fallback ?? "").trim();
            return { lines: [], body: text, file: "", kind: shell ? "Bash" : /^[\[{]/.test(text) ? "JSON" : "" };
        }
        const keys = Object.keys(args);
        const isText = key => typeof args[key] === "string" && args[key].length > 0;
        const bodyKey = ["content", "code", "command", "new_string", "patch", "diff", "script", "text", "query"].find(isText)
            ?? keys.filter(key => isText(key) && args[key].includes("\n")).sort((a, b) => args[b].length - args[a].length)[0]
            ?? "";
        const lines = keys.filter(key => key !== bodyKey && args[key] !== null && args[key] !== undefined && args[key] !== "")
            .map(key => ({ key: key, value: typeof args[key] === "string" ? args[key] : JSON.stringify(args[key]) }));
        const path = keys.find(key => ["path", "file_path", "filepath", "filename", "file", "target_file"].includes(key) && isText(key)) ?? "";
        let kind = "";
        if (bodyKey === "command" || (shell && bodyKey !== ""))
            kind = "Bash";
        else if (bodyKey === "code")
            kind = typeof args.language === "string" && args.language.length > 0 ? args.language
                : ["execute_code", "run_python", "python", "execute_python"].includes(tool) ? "Python" : "";
        else if (bodyKey === "patch" || bodyKey === "diff")
            kind = "Diff";
        const fileBody = ["content", "new_string", "text", "script"].includes(bodyKey) || (bodyKey === "code" && kind === "");
        return { lines: lines, body: bodyKey ? args[bodyKey] : "", file: fileBody && path ? args[path] : "", kind: kind };
    }

    // What the call cost, for the expanded header. A zero exit is the silent
    // default; only a failing one is worth the space.
    readonly property string metaText: {
        const parts = [];
        const code = root.part?.toolExitCode ?? null;
        if (code !== null && code !== 0)
            parts.push(Translation.tr("exit %1").arg(code));
        const seconds = root.part?.duration ?? 0;
        if (seconds >= 0.05)
            parts.push(seconds < 1 ? Translation.tr("%1 ms").arg(Math.round(seconds * 1000)) : Translation.tr("%1 s").arg(seconds.toFixed(1)));
        return parts.join("   ");
    }

    /** `read_file` as "Read file": the row names what ran, not its identifier. */
    function toolLabel(name): string {
        const raw = (name ?? "").replace(/[_-]+/g, " ").trim();
        if (raw.length === 0)
            return "";
        return raw.charAt(0).toUpperCase() + raw.slice(1);
    }

    function toolIcon(name): string {
        switch ((name ?? "").toLowerCase()) {
        case "run_command":
        case "bash":
        case "shell":
        case "execute_command":
        case "command_execution":
            return "terminal";
        case "search_web":
        case "web_search":
        case "google_search":
        case "brave_search":
        case "internet_search":
            return "search";
        case "view_file":
        case "read_file":
        case "cat":
        case "read_document":
            return "description";
        case "write_to_file":
        case "create_file":
        case "write_file":
            return "edit_document";
        case "replace_file_content":
        case "edit_file":
        case "str_replace_editor":
        case "multi_replace_file_content":
        case "sed_file":
            return "edit";
        case "find_by_name":
        case "list_dir":
        case "ls":
        case "find":
            return "folder_open";
        case "grep_search":
        case "search":
        case "rg":
        case "ripgrep":
            return "manage_search";
        case "read_url_content":
        case "fetch_url":
        case "browse":
        case "open_browser_url":
        case "read_browser_page":
            return "public";
        case "capture_browser_screenshot":
        case "screenshot":
            return "screenshot";
        case "generate_image":
            return "image";
        case "run_python":
        case "python":
        case "execute_python":
        case "notebook_execution":
            return "code";
        case "call_mcp_tool":
        case "mcp":
            return "electrical_services";
        case "send_message":
        case "invoke_subagent":
        case "define_subagent":
            return "group";
        case "ask_question":
        case "ask_permission":
        case "ask_custom_permission":
            return "contact_support";
        case "manage_task":
        case "schedule":
            return "schedule";
        case "desktop_do":
        case "desktop_look":
        case "desktop_state":
            return "desktop_windows";
        case "view_calendar":
        case "get_calendar":
            return "calendar_month";
        case "computer":
            return "computer";
        default:
            return "build";
        }
    }

    // The details are built the first time the row opens and kept after, so a
    // close collapses over them instead of over nothing.
    property bool built: false
    onOpenChanged: if (root.open) root.built = true
    Component.onCompleted: if (root.open) root.built = true

    implicitHeight: layout.implicitHeight
    implicitWidth: layout.implicitWidth

    ColumnLayout {
        id: layout
        width: root.width
        spacing: 0

        RippleButton {
            id: headerButton
            Layout.fillWidth: true
            implicitHeight: 32
            padding: 0
            buttonRadius: ClockStyle.radiusSmall
            colBackground: "transparent"
            // Nothing to open is not "disabled": the line keeps its full strength.
            pointingHandCursor: root.canExpand
            rippleEnabled: root.canExpand
            colBackgroundHover: root.canExpand ? Appearance.colors.colLayer1Hover : "transparent"
            onClicked: if (root.canExpand) root.expanded = !root.expanded

            contentItem: Item {
                RowLayout {
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: ClockStyle.gapSmall
                        rightMargin: ClockStyle.gapSmall
                    }
                    spacing: ClockStyle.gapSmall

                    Item { // The same place while it runs and after, so nothing shifts
                        implicitWidth: ClockStyle.iconNormal
                        implicitHeight: ClockStyle.iconNormal

                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: !root.isRunning
                            text: root.hasFailed ? "error" : root.toolIcon(root.part?.toolName)
                            iconSize: ClockStyle.iconSmall + 2
                            color: root.hasFailed ? ClockStyle.colError : ClockStyle.colOnSurfaceVariant
                        }
                        Loader {
                            anchors.centerIn: parent
                            active: root.isRunning
                            sourceComponent: MaterialLoadingIndicator {
                                implicitSize: 20
                                loading: true
                            }
                        }
                    }
                    StyledText {
                        text: root.toolLabel(root.part?.toolName)
                        font.pixelSize: ClockStyle.textSmall
                        font.weight: Font.DemiBold
                        color: ClockStyle.colOnSurfaceVariant
                    }
                    StyledText {
                        Layout.fillWidth: true
                        // Or one long path makes the reply wider than the sidebar.
                        Layout.minimumWidth: 0
                        text: root.part?.toolInput ?? ""
                        textFormat: Text.PlainText
                        font.pixelSize: ClockStyle.textSmall
                        font.family: Appearance.font.family.monospace
                        color: ClockStyle.colSubtext
                        elide: Text.ElideMiddle
                    }
                    MaterialSymbol {
                        visible: root.canExpand
                        text: "keyboard_arrow_down"
                        iconSize: ClockStyle.iconSmall
                        color: ClockStyle.colSubtext
                        rotation: root.open ? 180 : 0
                        Behavior on rotation {
                            animation: ClockStyle.motionDefault.numberAnimation.createObject(this)
                        }
                    }
                }
            }
        }

        // Opening is a size change between paragraphs, so it is revealed, clipped: shown
        // outright, the card painted over the next paragraph while the height grew.
        Revealer {
            Layout.fillWidth: true
            vertical: true
            reveal: root.open

            Loader {
                width: parent.width
                active: root.built
                sourceComponent: details
            }
        }
    }

    FontMetrics {
        id: monoMetrics
        font.family: Appearance.font.family.monospace
        font.pixelSize: Appearance.font.pixelSize.smaller
    }

    /** One half of a call, what went in or what came out: its name, a copy button, its text. */
    component Half: ColumnLayout {
        id: half
        property string title: ""
        property string note: ""
        property string copied: ""
        property string tip: ""
        property color colTitle: ClockStyle.colSubtext
        default property alias text: textColumn.data

        Layout.fillWidth: true
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            spacing: ClockStyle.gapSmall

            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: half.title
                font.pixelSize: ClockStyle.textSmall
                font.weight: Font.DemiBold
                color: half.colTitle
            }
            StyledText {
                visible: half.note.length > 0
                text: half.note
                font.pixelSize: ClockStyle.textSmall
                font.family: ClockStyle.fontNumbers
                color: half.colTitle
            }
            AgentActionButton {
                id: copyButton
                visible: half.copied.length > 0
                glyph: "content_copy"
                tip: half.tip
                confirmedTip: Translation.tr("Copied")
                onClicked: {
                    Quickshell.clipboardText = half.copied;
                    copyButton.confirm();
                }
            }
        }
        ColumnLayout {
            id: textColumn
            Layout.fillWidth: true
            spacing: ClockStyle.gapTiny
        }
    }

    Component {
        id: details

        Item {
            implicitHeight: card.height + ClockStyle.gapTiny * 2

            Rectangle {
                id: card
                y: ClockStyle.gapTiny
                width: parent.width
                height: column.implicitHeight + ClockStyle.gapSmall + ClockStyle.gap
                radius: ClockStyle.radiusNormal
                color: Appearance.colors.colLayer2

                ColumnLayout {
                    id: column
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        topMargin: ClockStyle.gapTiny
                        leftMargin: ClockStyle.gap
                        rightMargin: ClockStyle.gapSmall
                    }
                    spacing: ClockStyle.gapSmall

                    Half {
                        visible: root.argLayout.lines.length > 0 || root.argLayout.body.length > 0
                        title: Translation.tr("Called with")
                        copied: root.commandText
                        tip: Translation.tr("Copy command")

                        Repeater {
                            model: root.argLayout.lines

                            RowLayout {
                                id: argument
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: ClockStyle.gapSmall

                                StyledText {
                                    Layout.alignment: Qt.AlignTop
                                    text: argument.modelData.key
                                    font.pixelSize: ClockStyle.textSmall
                                    font.family: Appearance.font.family.monospace
                                    color: ClockStyle.colSubtext
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: argument.modelData.value
                                    textFormat: Text.PlainText
                                    elide: Text.ElideMiddle
                                    font.pixelSize: ClockStyle.textSmall
                                    font.family: Appearance.font.family.monospace
                                    color: Appearance.colors.colOnLayer2
                                }
                            }
                        }
                        ClampBox {
                            visible: root.argLayout.body.length > 0
                            maxHeight: monoMetrics.lineSpacing * root.previewLineCount
                            colBase: Appearance.colors.colLayer2
                            colHover: Appearance.colors.colLayer2Hover
                            colActive: Appearance.colors.colLayer2Active

                            ToolCode {
                                width: parent.width
                                text: root.argLayout.body.length > root.maxShownChars
                                    ? `${root.argLayout.body.slice(0, root.maxShownChars)}\n${Translation.tr("… truncated")}` : root.argLayout.body
                                language: root.bodyLanguage
                            }
                        }
                    }

                    Half {
                        visible: root.hasResult || root.isRunning
                        title: root.hasFailed ? Translation.tr("Came back with an error") : root.hasResult ? Translation.tr("Came back") : Translation.tr("Running…")
                        note: root.metaText.length > 0 ? root.metaText : root.resultLines.length > 1 ? Translation.tr("%1 lines").arg(root.resultLines.length) : ""
                        colTitle: root.hasFailed ? ClockStyle.colError : ClockStyle.colSubtext
                        // The whole return, never the clipped preview.
                        copied: root.resultText
                        tip: Translation.tr("Copy the whole output")

                        ClampBox {
                            visible: root.hasResult
                            maxHeight: monoMetrics.lineSpacing * root.previewLineCount
                            colBase: Appearance.colors.colLayer2
                            colHover: Appearance.colors.colLayer2Hover
                            colActive: Appearance.colors.colLayer2Active

                            ToolCode {
                                width: parent.width
                                text: root.shownResult
                                language: root.resultLanguage
                                color: root.hasFailed ? ClockStyle.colError : Appearance.colors.colOnLayer2
                            }
                        }
                    }
                }
            }
        }
    }
}

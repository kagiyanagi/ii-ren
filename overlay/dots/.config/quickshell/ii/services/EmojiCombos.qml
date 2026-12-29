pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import "../modules/common/functions/emojiText.js" as EmojiText

/**
 * Text faces and combinations for the emoji panel: a set of our own, and what emojidb.org
 * has for a searched word. The site is asked once typing rests, only for the panel, and its
 * answers are kept for the session alone.
 */
Singleton {
    id: root

    readonly property bool online: Config.options.search.modules.emojis.online
    readonly property int minimumLength: 2
    readonly property int mostResults: 300

    property string wanted: ""
    /** The site's entries for `wanted`, in its own order: most liked first. */
    readonly property var found: root.answers[root.wanted] ?? []
    property var answers: ({})
    readonly property bool loading: restTimer.running || fetchProc.running
    property bool failed: false

    function entry(text: string, words: string, source: string): var {
        return { raw: text, emoji: text, name: words, category: "combo", kind: EmojiText.kindOf(text), source: source };
    }

    /** One that was copied before, known by its text alone. */
    function entryFor(raw: string): var {
        const face = EmojiText.faces().find(face => face.text === raw);
        return root.entry(raw, face?.words ?? "", "");
    }

    /** Our own faces for a search, or all of them. */
    function faces(query: string): var {
        return (query.length === 0 ? EmojiText.faces() : EmojiText.searchFaces(query))
            .map(face => root.entry(face.text, face.words, ""));
    }

    /** Ask the site about a word; an empty one stops asking. */
    function search(query: string): void {
        const slug = root.online ? query.trim().toLowerCase().replace(/[\s\/?#]+/g, "-") : "";
        const asks = slug.length >= root.minimumLength;
        if (root.wanted === (asks ? slug : ""))
            return;
        root.wanted = asks ? slug : "";
        root.failed = false;
        restTimer.stop();
        fetchProc.running = false;
        if (asks && !root.answers[slug])
            restTimer.restart();
    }

    function plainText(text: string): string {
        return text.replace(/&(#x?[0-9a-f]+|lt|gt|quot|apos|nbsp|amp);/gi, (whole, code) => {
            if (code[0] !== "#")
                return ({ lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: " ", amp: "&" })[code.toLowerCase()];
            const point = code[1].toLowerCase() === "x" ? parseInt(code.slice(2), 16) : parseInt(code.slice(1), 10);
            return point > 0 && point <= 0x10FFFF ? String.fromCodePoint(point) : whole;
        });
    }

    // The word comes back as the first line: an answer that was overtaken still finds its place.
    function take(output: string): void {
        const lines = output.split("\n");
        const slug = lines.shift();
        const seen = new Set();
        const entries = [];
        for (const line of lines) {
            const text = root.plainText(line).trim();
            if (text.length === 0 || seen.has(text))
                continue;
            seen.add(text);
            entries.push(root.entry(text, slug.replace(/-/g, " "), "emojidb.org"));
        }
        // The last few words are enough to go back to.
        const kept = Object.keys(root.answers).slice(-12);
        const answers = {};
        kept.forEach(key => answers[key] = root.answers[key]);
        answers[slug] = entries;
        root.answers = answers;
    }

    // ── Pictures ──
    // Combinations are shown as pictures drawn by a helper: see draw_combos.py for why.
    property var pictures: ({})
    /** Without the helper's libraries they are shown as text. */
    property bool drawable: true
    property var toDraw: []
    readonly property string ink: String(Appearance.colors.colOnSurface)
    onInkChanged: {
        root.pictures = ({});
        root.draw(root.toDraw);
    }

    /** Have pictures of these made, the first ones first. */
    function draw(texts: var): void {
        root.toDraw = texts;
        const missing = texts.filter(text => !root.pictures[text]);
        if (root.drawable && missing.length > 0)
            drawProc.exec([`${Directories.scriptPath}/emoji/draw_combos.py`, `${FileUtils.trimFileProtocol(Directories.genericCache)}/quickshell/emoji-combos`,
                root.ink, Appearance.font.family.main, JSON.stringify(missing)]);
    }

    Process {
        id: drawProc
        stdout: SplitParser {
            onRead: line => root.pictures = Object.assign({}, root.pictures, JSON.parse(line))
        }
        // 1 is Python's own failure; one that was replaced ends by a signal.
        onExited: exitCode => {
            if (exitCode === 1 || exitCode === 127)
                root.drawable = false;
        }
    }

    Timer {
        id: restTimer
        interval: 400
        onTriggered: fetchProc.exec(["bash", "-c",
            'page=$(curl -sS --compressed -m 12 "$2") || exit 1; printf "%s\\n" "$1"; '
            + 'grep -oP "<div class=\\"emoji\\"\\s*>\\K[^<]+" <<< "$page" | head -n "$3"',
            "emoji-combos", root.wanted, `https://emojidb.org/${encodeURIComponent(root.wanted)}-emojis`, String(root.mostResults)])
    }

    Process {
        id: fetchProc
        // A dead first DNS server costs a second then, not the usual five.
        environment: ({ RES_OPTIONS: "timeout:1 attempts:2" })
        stdout: StdioCollector {
            onStreamFinished: if (this.text.length > 0) root.take(this.text)
        }
        onExited: exitCode => {
            if (exitCode === 1 && root.wanted !== "" && !root.answers[root.wanted])
                root.failed = true;
        }
    }
}

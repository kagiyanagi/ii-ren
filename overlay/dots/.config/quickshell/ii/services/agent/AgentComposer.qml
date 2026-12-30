import qs.modules.common
import qs.modules.common.functions
import qs.services
import Quickshell
import Quickshell.Io
import QtQuick

/**
 * What the composer holds besides its text: attachment chips, and what each
 * staged. Images are staged with the bridge and go out with the next prompt;
 * anything else (a PDF included) is referenced by path, and the agent reads it
 * with its own tools. A chip is a token in the composer's text, which
 * AgentAttachmentChips draws a chip behind; sending swaps it for what the model
 * reads. tools/check-agent-composer.py runs restoredTurn() under node.
 */
Scope {
    id: root

    /** What carries the attach calls to the bridge: call(method, params, callback). */
    required property var connection
    property string sessionId: ""

    /*
     * Composer token -> { kind, name, send, paths, icon, thumb }. kind is image,
     * file or folder; paths are the images it staged; thumb is the picture a tile
     * shows, empty for a file. A token is the name bracketed with U+2063, led by
     * figure spaces the chip's icon sits on, in non-breaking characters so it never
     * wraps. Sending swaps it for `send`, which is what the model reads.
     */
    property var markers: ({})
    property var attachedImages: []

    /** A chip, to be placed where the caret is. */
    signal inserted(string token)
    /** A chip, to be taken back out of the composer's text. */
    signal removed(string token)
    /** Why an attachment could not be made. */
    signal notice(string text)

    function _addMarker(kind: string, name: string, send: string, paths: var): void {
        const shown = name.length > 28 ? name.slice(0, 27) + "…" : name;
        // Four figure spaces hold the icon and the gap after it; the one at the end is
        // the chip's right padding. U+202F, not U+00A0: a TextArea hands U+00A0 back
        // as a plain space, which read as an edit inside the token and deleted it.
        const base = "⁣    " + shown.replace(/ /g, " ").replace(/-/g, "‑");
        let token = base + " ⁣";
        for (let n = 2; root.markers[token]; n++)
            token = `${base} ${n} ⁣`;
        root.markers = Object.assign({}, root.markers, { [token]: root._marker(kind, name, send, paths) });
        root.attachedImages = [...root.attachedImages, ...paths];
        root.inserted(token);
    }

    function _marker(kind: string, name: string, send: string, paths: var): var {
        const icon = kind === "folder" ? "folder" : root.iconForFile(name);
        const thumb = kind === "image" ? (paths[0] ?? "") : "";
        return { kind, name, send, paths, icon, thumb };
    }

    /** A Material Symbol for what the file's extension says it is. */
    function iconForFile(str) {
        const name = FileUtils.fileNameForPath((str ?? "").toString()).toLowerCase();
        const dot = name.lastIndexOf(".");
        const ext = dot > 0 ? name.slice(dot + 1) : "";
        const groups = [
            ["image", "png jpg jpeg webp gif bmp svg ico tif tiff heic heif avif jxl"],
            ["movie", "mp4 mkv webm avi mov m4v flv wmv mpg mpeg 3gp"],
            ["music_note", "mp3 flac ogg opus wav aac m4a wma alac aiff mid midi"],
            ["picture_as_pdf", "pdf"],
            ["folder_zip", "zip tar gz tgz bz2 xz zst rar 7z lz4 cab"],
            ["html", "html htm xhtml"],
            ["css", "css scss sass less"],
            ["javascript", "js mjs cjs jsx ts tsx"],
            ["php", "php"],
            ["terminal", "sh bash zsh fish ps1 bat cmd"],
            ["code", "py rs go c cc cpp cxx h hpp java kt kts swift rb lua qml cs dart scala zig nim hs ml ex exs clj vue svelte r jl pl asm s"],
            ["data_object", "json jsonc yaml yml toml xml ini conf cfg env lock plist"],
            ["table", "csv tsv xls xlsx ods numbers"],
            ["slideshow", "ppt pptx odp key"],
            ["article", "doc docx odt rtf pages tex"],
            ["markdown", "md markdown mdx rst org"],
            ["description", "txt log text nfo"],
            ["menu_book", "epub mobi azw3 djvu cbz cbr"],
            ["font_download", "ttf otf woff woff2"],
            ["android", "apk aab"],
            ["deployed_code", "exe msi appimage deb rpm flatpak snap pkg dmg bin run"],
            ["album", "iso img"],
            ["database", "db sqlite sqlite3 sql mdb"],
            ["key", "pem key crt cer gpg asc pub p12 pfx"],
            ["view_in_ar", "stl obj blend fbx gltf glb 3mf step"],
            ["draw", "psd xcf kra ai sketch fig"],
            ["calendar_month", "ics"],
            ["contact_page", "vcf"],
            ["mail", "eml msg mbox"]
        ];
        const hit = groups.find(group => group[1].split(" ").includes(ext));
        return hit ? hit[0] : "draft";
    }

    /**
     * A stored user turn, back as { text, attachments }: the text holds each chip's
     * `send`, so the chips come back from it alone. An image's pixels went to the
     * agent, not into the text, so a restored image chip has no thumbnail.
     */
    function restoredTurn(body: string): var {
        const text = body.trim();
        const attachments = [];
        // An exec loop: the shell's JS engine has no matchAll
        const refs = /\[Image: ([^\]\n]+)\]|@(file|folder):("[^"\n]+"|`[^`\n]+`|'[^'\n]+'|\S+)/g;
        for (let match = refs.exec(text); match !== null; match = refs.exec(text)) {
            if (attachments.some(item => item.send === match[0]))
                continue;
            if (match[1]) {
                attachments.push(root._marker("image", match[1], match[0], []));
            } else {
                const path = match[3].replace(/^["'`]|["'`]$/g, "");
                attachments.push(root._marker(match[2], match[2] === "folder" ? FileUtils.folderNameForPath(path) : FileUtils.fileNameForPath(path), match[0], []));
            }
        }
        return { text, attachments };
    }

    /** The chip's text is gone from the composer: unstage what it carried. */
    function dropMarker(token: string): void {
        const marker = root.markers[token];
        if (!marker)
            return;
        const next = Object.assign({}, root.markers);
        delete next[token];
        root.markers = next;
        // The bridge detaches every copy of a path, so one pasted twice stays
        // staged while the other chip holds it
        const kept = Object.values(next).reduce((all, item) => all.concat(item.paths), []);
        marker.paths.filter(path => !kept.includes(path))
            .forEach(path => root.connection.call("image.detach", { session_id: root.sessionId, path: path }, null));
        root.attachedImages = root.attachedImages.filter(item => !marker.paths.includes(item) || kept.includes(item));
    }

    /** A tile's X: the chip leaves the composer, and what it carried the session. */
    function removeMarker(token: string): void {
        root.removed(token);
        root.dropMarker(token);
    }

    /** `text` with each chip swapped for what the model reads. */
    function expand(text: string): string {
        return text.replace(/⁣[^⁣]*⁣/g, token => root.markers[token]?.send ?? "");
    }

    function attachImage(path: string): void {
        const clean = FileUtils.trimFileProtocol((path ?? "").trim());
        if (clean.length === 0)
            return;
        if (root.sessionId.length === 0) {
            root.notice(Translation.tr("Still connecting — try the attachment again in a moment."));
            return;
        }
        root.connection.call("image.attach", { session_id: root.sessionId, path: clean }, (result, error) => {
            if (error) {
                // A non-image goes to file.attach instead, which hands back an
                // @file: ref.
                root._attachAsFile(clean, error.message ?? "");
                return;
            }
            // A paste is written to a timestamped temp file, a name nobody chose
            const file = FileUtils.fileNameForPath(clean);
            const name = file.startsWith("agent-clip-") ? "image" + file.slice(file.lastIndexOf(".")) : file;
            root._addMarker("image", name, `[Image: ${name}]`, [result.path ?? clean]);
        });
    }

    function _attachAsFile(path: string, imageError: string): void {
        root.connection.call("file.attach", { session_id: root.sessionId, path: path }, (result, error) => {
            // A folder fails both attaches. Asked here, it goes in as an @folder:
            // reference, which the agent lists with its own tools.
            if (error) {
                const probe = root._isFolderProbe.createObject(root, { command: ["test", "-d", path] });
                probe.exited.connect(code => {
                    probe.destroy();
                    if (code === 0) {
                        const quoted = /[\s`"']/.test(path) ? `"${path}"` : path;
                        root._addMarker("folder", FileUtils.folderNameForPath(path), `@folder:${quoted}`, []);
                    } else {
                        root.notice(imageError.length > 0 ? imageError : (error.message ?? Translation.tr("Could not attach that file")));
                    }
                });
                probe.running = true;
                return;
            }
            // A staged file is referenced by text, not held as an attachment.
            root._addMarker("file", FileUtils.fileNameForPath(path), (result.ref_text ?? result.path ?? "").toString(), []);
        });
    }

    property Component _isFolderProbe: Process {}

    function detachAll(): void {
        Object.keys(root.markers).forEach(token => root.removeMarker(token));
    }

    /**
     * Attach the image on the clipboard; `onText` runs instead when it holds text.
     * scripts/agent/clipboard-image.sh says which source wins and why.
     */
    function attachClipboardImage(onText: var): void {
        if (clipboardImageProc.running)
            return;
        clipboardImageProc.onText = onText ?? null;
        clipboardImageProc.command = [root.clipboardImageScript, Directories.tempImages, Cliphist.cliphistBinary];
        clipboardImageProc.running = true;
    }

    readonly property string clipboardImageScript: FileUtils.trimFileProtocol(Quickshell.shellPath("scripts/agent/clipboard-image.sh"))

    Process {
        id: clipboardImageProc
        property var onText: null
        stdout: StdioCollector {
            onStreamFinished: {
                const result = this.text.trim();
                if (result === "text")
                    clipboardImageProc.onText?.();
                else if (result.length > 0)
                    result.split("\n").forEach(line => root.attachImage(line.startsWith("file://") ? decodeURIComponent(line) : line));
                else
                    root.notice(Translation.tr("No image found in clipboard"));
            }
        }
    }
}

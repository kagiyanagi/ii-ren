pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.services.ai
import qs.modules.common

/**
 * What the screen translator can read and translate with, what each still needs, and getting
 * it: shared by the overlay and by its settings page. The work is done by
 * scripts/screenTranslator/screen_translator.py; an overlay's own run is a
 * ScreenTranslationSession. Built on first use, so it costs nothing before.
 */
Singleton {
    id: root

    readonly property var options: Config.options.screenTranslator
    readonly property string source: root.options.source || "auto"
    readonly property string target: root.options.target || root.nearest(TranslatorService.hostLanguage)

    readonly property var readers: [
        { id: "tesseract", name: Translation.tr("Tesseract"), online: false, key: "",
            summary: Translation.tr("Quick, private, and good with clear text") },
        { id: "manga", name: Translation.tr("Manga OCR"), online: false, key: "",
            summary: Translation.tr("Japanese in comics: speech bubbles and vertical text") },
        { id: "gemini", name: Translation.tr("Gemini"), online: true, key: "gemini",
            summary: Translation.tr("Any language, anywhere. Sends the picture to Google") },
        { id: "vision", name: Translation.tr("Google Cloud Vision"), online: true, key: "googleCloud",
            summary: Translation.tr("Exact, also on photos. Sends the picture to Google") }
    ]
    readonly property var engines: [
        { id: "google", name: Translation.tr("Google Translate"), online: true, key: "",
            summary: Translation.tr("Free, nothing to set up") },
        { id: "deepl", name: Translation.tr("DeepL"), online: true, key: "deepl",
            summary: Translation.tr("The most natural for European languages") },
        { id: "ai", name: Translation.tr("AI model"), online: true, key: "",
            summary: Translation.tr("Understands context: it sees all the text at once") },
        { id: "googleCloud", name: Translation.tr("Google Cloud"), online: true, key: "googleCloud",
            summary: Translation.tr("Google Translate through your own project") },
        { id: "libre", name: Translation.tr("LibreTranslate"), online: true, key: "",
            summary: Translation.tr("A server of yours, or one you trust") },
        { id: "argos", name: Translation.tr("Argos"), online: false, key: "",
            summary: Translation.tr("Works without the internet. Simpler translations") }
    ]
    readonly property var reader: root.readers.find(entry => entry.id === root.options.reader) ?? root.readers[0]
    readonly property var engine: root.engines.find(entry => entry.id === root.options.engine) ?? root.engines[0]

    readonly property var keyInfo: ({
        deepl: { name: "DeepL", url: "https://www.deepl.com/your-account/keys", path: ["screenTranslator", "deepl"] },
        gemini: { name: "Gemini", url: "https://aistudio.google.com/apikey", path: ["apiKeys", "gemini"] },
        googleCloud: { name: "Google Cloud", url: "https://console.cloud.google.com/apis/credentials", path: ["screenTranslator", "googleCloud"] },
        libre: { name: "LibreTranslate", url: "", path: ["screenTranslator", "libre"] }
    })

    // ── Languages ─────────────────────────────────────────────────────────
    /** The language list's code for a locale: "en-US" is "en", "pt-BR" stays. */
    function nearest(code: string): string {
        const short = code.split("-")[0];
        const exact = TranslatorService.find(code);
        return exact ? exact.code : ({ zh: "zh-CN", pt: "pt-BR" })[short] ?? short;
    }
    function setSource(code: string): void {
        root.options.source = code;
    }
    function setTarget(code: string): void {
        if (code !== "auto")
            root.options.target = code;
    }

    // ── Keys ──────────────────────────────────────────────────────────────
    readonly property bool keyringOpen: KeyringStorage.loaded
    /** A string, or for Google Cloud also a service account's JSON; null without one. */
    function key(id: string): var {
        const data = KeyringStorage.keyringData ?? {};
        if (id === "googleCloud") {
            const own = data.screenTranslator?.googleCloud;
            const account = data.googleCloud?.serviceAccountKey;
            return own ? own : account?.private_key ? account : null;
        }
        return (id === "gemini" ? data.apiKeys?.gemini : data.screenTranslator?.[id]) || null;
    }
    function saveKey(id: string, text: string): bool {
        const value = text.trim();
        if (!root.keyringOpen || value.length === 0)
            return false;
        if (id === "googleCloud" && value.startsWith("{")) {
            let account = null;
            try {
                account = JSON.parse(value);
            } catch (e) {}
            if (!account?.private_key)
                return false;
            KeyringStorage.setNestedFields([
                { path: ["googleCloud", "serviceAccountKey"], value: account },
                { path: root.keyInfo.googleCloud.path, value: "" }
            ]);
            return true;
        }
        KeyringStorage.setNestedField(root.keyInfo[id].path, value);
        return true;
    }
    function removeKey(id: string): void {
        if (!root.keyringOpen)
            return;
        const gone = [{ path: root.keyInfo[id].path, value: "" }];
        if (id === "googleCloud")
            gone.push({ path: ["googleCloud", "serviceAccountKey"], value: {} });
        KeyringStorage.setNestedFields(gone);
    }

    // ── What is on this computer ──────────────────────────────────────────
    property bool known: false
    property bool hasTesseract: false
    property bool hasUv: false
    property bool hasManga: false
    /** [{ code, size (MB), here, system }]: what Tesseract can be taught to read. */
    property var readable: []
    /** "English, Français": what Tesseract can read here, or "" while unknown. */
    readonly property string readableNames: root.readableHere.map(entry => TranslatorService.displayName(entry.code)).join(", ")
    readonly property var readableHere: root.readable.filter(entry => entry.here)
    property var pairs: []

    function refresh(): void {
        TranslatorService.ensureLanguages();
        if (!statusCall.running)
            statusCall.ask({});
    }
    function takeStatus(result: var): void {
        if (result.error)
            return;
        root.hasTesseract = result.tesseract;
        root.hasUv = result.uv;
        root.hasManga = result.manga;
        root.readable = result.languages;
        root.pairs = result.pairs;
        root.known = true;
    }

    ScreenTranslatorCall {
        id: statusCall
        action: "status"
        onAnswered: result => root.takeStatus(result)
    }

    /** All that Argos has a package for, most of them to and from English. */
    readonly property var argosLanguages: ["ar", "az", "bg", "bn", "ca", "cs", "da", "de", "el", "en", "eo", "es", "et", "eu", "fa", "fi", "fr", "ga", "gl", "he", "hi", "hu",
        "id", "it", "ja", "ko", "ky", "lt", "lv", "ms", "nb", "nl", "pb", "pl", "pt", "ro", "ru", "sk", "sl", "sq", "sv", "sw", "th", "tl", "tr", "uk", "ur", "vi", "zh", "zt"]
    /** Argos' own names, as in the helper. */
    function argosCode(code: string): string {
        return ({ "pt-BR": "pb", "pt-PT": "pt", "zh-CN": "zh", "zh-TW": "zt", "no": "nb" })[code] ?? code.split("-")[0];
    }
    function fromArgos(code: string): string {
        return ({ pb: "pt-BR", pt: "pt-PT", zh: "zh-CN", zt: "zh-TW", nb: "no" })[code] ?? code;
    }
    function hasPair(from: string, to: string): bool {
        const a = root.argosCode(from), b = root.argosCode(to);
        return a === b || root.pairs.includes(`${a}-${b}`)
            || a !== "en" && b !== "en" && root.pairs.includes(`${a}-en`) && root.pairs.includes(`en-${b}`);
    }

    // ── Downloads ─────────────────────────────────────────────────────────
    /** "language:ja", "manga:" or "pair:ja>en"; empty when nothing is on its way. */
    property string getting: ""
    /** 0 to 1, or below 0 while there is no telling. */
    property real progress: -1
    property string getFailed: ""
    property string getError: ""

    signal got(string what)

    function get(what: string, name: string): void {
        if (getCall.running || removeCall.running)
            return;
        root.getFailed = "";
        root.progress = -1;
        root.getting = `${what}:${name}`;
        getCall.ask({ what: what, name: name });
    }
    function cancelGet(): void {
        getCall.cancel();
        root.getting = "";
        root.refresh();
    }
    function remove(what: string, name: string): void {
        if (!getCall.running && !removeCall.running)
            removeCall.ask({ what: what, name: name });
    }

    ScreenTranslatorCall {
        id: getCall
        action: "get"
        onProgressed: value => root.progress = value
        onAnswered: result => {
            const what = root.getting;
            root.getting = "";
            if (result.error) {
                root.getFailed = what;
                root.getError = root.explain(result.error, "").title;
                return;
            }
            root.takeStatus(result);
            root.got(what);
        }
    }
    ScreenTranslatorCall {
        id: removeCall
        action: "remove"
        onAnswered: result => root.takeStatus(result)
    }

    // ── What is missing ───────────────────────────────────────────────────
    /** Why this reader or engine cannot start, as a code `explain` knows; "" when it can. */
    function lacks(entry: var): string {
        if (entry.key.length > 0)
            return !root.keyringOpen ? "keyring" : root.key(entry.key) ? "" : "no-key";
        if (entry.id === "ai")
            return Config.options.policies.ai === 0 ? "ai-off" : root.aiProbe.model ? "" : "no-model";
        if (entry.id === "libre")
            return root.options.libreUrl.length > 0 ? "" : "address";
        if (!root.known)
            return "";
        if (entry.id === "manga")
            return root.hasManga ? "" : "no-manga";
        if (entry.id === "tesseract")
            return !root.hasTesseract ? "no-tesseract" : root.readableHere.length === 0 ? "no-language"
                : root.source !== "auto" && !root.readableHere.some(l => l.code === root.source)
                    ? (root.readable.some(l => l.code === root.source) ? "no-language" : "unreadable") : "";
        if (entry.id === "argos")
            return root.source !== "auto" && !root.hasPair(root.source, root.target) ? "no-pair" : "";
        return "";
    }
    readonly property string aiModelName: root.aiProbe.modelName

    // Resolves the model the AI chat is on, within the privacy policy; never started here.
    readonly property AiTextTask aiProbe: AiTextTask {}

    /** { symbol, title, detail, serious, fix }: `fix` names what mends it (ScreenTranslatorNotice). */
    function explain(code: string, detail: string): var {
        const language = c => TranslatorService.displayName(c || root.source);
        const engineName = root.engine.name;
        switch (code) {
        case "no-tesseract":
            return { symbol: "deployed_code", title: Translation.tr("Tesseract isn't installed"), detail: Translation.tr("Install the tesseract package, or read with something else"), fix: "services" };
        case "no-language":
            return { symbol: "download", title: detail || root.source !== "auto" ? Translation.tr("Tesseract can't read %1 yet").arg(language(detail)) : Translation.tr("Tesseract has no language to read"),
                detail: Translation.tr("It takes a small download, once"), fix: detail || root.source !== "auto" ? "language" : "services" };
        case "unreadable":
            return { symbol: "translate", title: Translation.tr("Tesseract can't read %1").arg(language(detail)), detail: Translation.tr("Gemini and Google Cloud Vision can"), fix: "services" };
        case "no-manga":
            return { symbol: "download", title: Translation.tr("Manga OCR isn't on this computer yet"), detail: Translation.tr("About 2 GB, once. After that it works without the internet"), fix: "manga" };
        case "no-pair":
            return { symbol: "download", title: Translation.tr("Argos can't translate from %1 yet").arg(language(detail)), detail: Translation.tr("About 100 to 400 MB, once. After that it works without the internet"), fix: "pair", from: detail };
        case "say-source":
            return { symbol: "translate", title: Translation.tr("Argos can't tell which language this is"), detail: Translation.tr("Choose the language to translate from"), fix: "source" };
        case "keyring":
            return { symbol: "lock", title: Translation.tr("Your keyring is locked"), detail: Translation.tr("The key is in it. Unlock it, then try again"), fix: "retry" };
        case "no-key":
            return { symbol: "key", title: Translation.tr("A key is missing"), detail: Translation.tr("Add it once, and it stays in your keyring"), fix: "services" };
        case "key":
            return { symbol: "key_off", title: Translation.tr("The key was refused"), detail: detail, serious: true, fix: "services" };
        case "address":
            return { symbol: "dns", title: Translation.tr("LibreTranslate needs a server's address"), detail: Translation.tr("Yours, or a public one"), fix: "services" };
        case "ai-off":
            return { symbol: "robot_2", title: Translation.tr("The AI features are switched off"), detail: Translation.tr("Turn them on in Settings, or choose another service"), fix: "services" };
        case "no-model":
            return { symbol: "robot_2", title: Translation.tr("No AI model is set up yet"), detail: Translation.tr("Choose one in the sidebar's AI chat, or use another service"), fix: "services" };
        case "offline":
            return { symbol: "cloud_off", title: Translation.tr("No answer from the internet"), detail: Translation.tr("Check the connection, then try again"), fix: "retry" };
        case "quota":
            return { symbol: "hourglass_disabled", title: Translation.tr("%1's allowance is used up").arg(engineName), detail: Translation.tr("Another service can take over"), fix: "services" };
        case "rate":
            return { symbol: "hourglass", title: Translation.tr("Too many requests at once"), detail: Translation.tr("Wait a moment, then try again"), fix: "retry" };
        case "language":
            return { symbol: "translate", title: Translation.tr("%1 doesn't know this pair of languages").arg(engineName), detail: "", fix: "services" };
        case "no-uv":
            return { symbol: "deployed_code", title: Translation.tr("This download needs uv"), detail: Translation.tr("Install the uv package, then try again"), fix: "retry" };
        case "disk":
            return { symbol: "hard_drive", title: Translation.tr("It couldn't be saved"), detail: detail, serious: true, fix: "retry" };
        case "install":
            return { symbol: "error", title: Translation.tr("The installation failed"), detail: detail, serious: true, fix: "retry" };
        case "picture":
            return { symbol: "image_not_supported", title: Translation.tr("The screen couldn't be captured"), detail: "", serious: true, fix: "" };
        case "nothing":
            return { symbol: "search_off", title: Translation.tr("There is no text to read here"),
                detail: root.reader.id === "tesseract" && root.readableNames.length > 0 ? Translation.tr("Tesseract only reads %1 so far").arg(root.readableNames) : "", fix: root.reader.id === "tesseract" ? "languages" : "services" };
        case "same":
            return { symbol: "check", title: Translation.tr("Everything here is in %1 already").arg(language(root.target)),
                detail: root.reader.id === "tesseract" && root.source === "auto" ? Translation.tr("Tesseract only reads %1 so far").arg(root.readableNames) : "", fix: root.reader.id === "tesseract" ? "languages" : "" };
        }
        return { symbol: "error", title: Translation.tr("Something went wrong"), detail: detail, serious: true, fix: "retry" };
    }

    Component.onCompleted: root.refresh()
}

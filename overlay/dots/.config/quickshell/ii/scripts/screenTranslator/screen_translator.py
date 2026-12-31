#!/usr/bin/env python3
"""The screen translator's helper: reads the text in a picture and translates it.

    screen_translator.py status | read | translate | get | remove    < request.json

The request comes on stdin, keys included: a command line is readable by every process.
Answers are JSON lines; the last holds the result or {"error": code, "detail": text}, and
ScreenTranslation.qml says each code in words. Runs in the shell's venv (OpenCV, numpy);
the offline engines have a venv of their own, made when one is first asked for.
"""
import base64
import concurrent.futures
import json
import os
import pathlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

DATA = pathlib.Path(os.environ.get("XDG_DATA_HOME") or pathlib.Path.home() / ".local/share") / "quickshell/screenTranslator"
TESSDATA, ARGOS, VENV = DATA / "tessdata", DATA / "argos", DATA / "venv"
SYSTEM_TESSDATA = [pathlib.Path(p) for p in ("/usr/share/tessdata", "/usr/share/tesseract-ocr/5/tessdata", "/usr/share/tesseract/tessdata")]
TESSDATA_URL = "https://github.com/tesseract-ocr/tessdata_fast/raw/4.1.0/{}.traineddata"
ARGOS_INDEX = "https://raw.githubusercontent.com/argosopentech/argospm-index/main/index.json"
GOOGLE_KEYLESS = "https://translate.googleapis.com/translate_a/t"
GOOGLE_TRANSLATE = "https://translation.googleapis.com/language/translate/v2"
GOOGLE_VISION = "https://vision.googleapis.com/v1/images:annotate"
GEMINI = "https://generativelanguage.googleapis.com/v1beta/models/{}:generateContent"
DEEPL = ("https://api.deepl.com", "https://api-free.deepl.com")

# The shell's code: Tesseract's name for it, and the download in MB.
READABLE = {
    "ar": ("ara", 1.4), "bg": ("bul", 1.7), "bn": ("ben", 0.9), "ca": ("cat", 1.1), "cs": ("ces", 3.8), "da": ("dan", 2.6),
    "de": ("deu", 1.5), "el": ("ell", 1.4), "en": ("eng", 4.1), "es": ("spa", 2.3), "et": ("est", 4.5), "fa": ("fas", 0.4),
    "fi": ("fin", 7.9), "fr": ("fra", 1.1), "he": ("heb", 1.0), "hi": ("hin", 1.1), "hr": ("hrv", 4.1), "hu": ("hun", 5.3),
    "id": ("ind", 1.1), "it": ("ita", 2.7), "ja": ("jpn", 2.5), "ko": ("kor", 1.7), "lt": ("lit", 3.2), "lv": ("lav", 2.7),
    "mr": ("mar", 2.1), "ms": ("msa", 1.7), "nl": ("nld", 6.1), "no": ("nor", 3.6), "pl": ("pol", 4.8), "pt-BR": ("por", 2.0),
    "pt-PT": ("por", 2.0), "ro": ("ron", 2.4), "ru": ("rus", 3.9), "sk": ("slk", 4.4), "sl": ("slv", 3.0), "sr-Cyrl": ("srp", 2.1),
    "sv": ("swe", 4.2), "ta": ("tam", 3.2), "te": ("tel", 2.8), "th": ("tha", 1.1), "tr": ("tur", 4.6), "uk": ("ukr", 3.8),
    "ur": ("urd", 1.4), "vi": ("vie", 0.5), "zh-CN": ("chi_sim", 2.5), "zh-TW": ("chi_tra", 2.4),
}
CJK = re.compile(r"[\u2e80-\u30ff\u3400-\u9fff\uf900-\ufaff\uff00-\uffef]")


class Failure(Exception):
    def __init__(self, code, detail=""):
        super().__init__(code)
        self.code, self.detail = code, str(detail)[:300]


def say(value):
    print(json.dumps(value, ensure_ascii=False), flush=True)


# ── The web ──────────────────────────────────────────────────────────────

def fetch(url, body=None, headers=None, form=None, timeout=30):
    data = urllib.parse.urlencode(form).encode() if form is not None else json.dumps(body).encode() if body is not None else None
    kind = "application/x-www-form-urlencoded" if form is not None else "application/json"
    request = urllib.request.Request(url, data, {"Content-Type": kind, "User-Agent": "Mozilla/5.0", **(headers or {})})
    try:
        with urllib.request.urlopen(request, timeout=timeout) as reply:
            return json.load(reply)
    except urllib.error.HTTPError as error:
        raise refusal(error.code, error.read().decode("utf-8", "replace")) from None
    except (urllib.error.URLError, TimeoutError, ConnectionError) as error:
        raise Failure("offline", getattr(error, "reason", error)) from None
    except ValueError:
        raise Failure("answer") from None


def refusal(status, text):
    try:
        said = json.loads(text)
        said = said.get("message") or said.get("error") or text
        said = said.get("message", text) if isinstance(said, dict) else said
    except (ValueError, AttributeError):
        said = "" if "<html" in text.lower() else text
    low = str(said).lower()
    if status in (401, 403) or "api key" in low or "api_key" in low:
        return Failure("key", said)
    if status == 456 or "quota" in low and status != 429:
        return Failure("quota", said)
    if status == 429:
        return Failure("rate", said)
    if status == 400 and ("lang" in low or "not supported" in low):
        return Failure("language", said)
    return Failure("server", said or status)


def google_auth(request):
    """A Google Cloud key: an API key, or a service account's JSON."""
    key = request.get("key")
    if not key:
        raise Failure("key")
    if isinstance(key, str):
        return {"X-Goog-Api-Key": key}
    try:
        import google.auth.transport.requests
        import google.oauth2.service_account
        account = google.oauth2.service_account.Credentials.from_service_account_info(
            key, scopes=["https://www.googleapis.com/auth/cloud-platform"])
        account.refresh(google.auth.transport.requests.Request())
    except google.auth.exceptions.TransportError as error:
        raise Failure("offline", error) from None
    except Exception as error:
        raise Failure("key", error) from None
    return {"Authorization": f"Bearer {account.token}"}


# ── Reading ──────────────────────────────────────────────────────────────

def tessdata():
    """One folder with every language there is: the downloads, and links to the system's."""
    TESSDATA.mkdir(parents=True, exist_ok=True)
    for folder in SYSTEM_TESSDATA:
        for file in folder.glob("*.traineddata"):
            link = TESSDATA / file.name
            if not link.exists():
                link.unlink(missing_ok=True)
                link.symlink_to(file)
    for file in TESSDATA.glob("*.traineddata"):
        if file.is_symlink() and not file.exists():
            file.unlink()
    return {file.name.removesuffix(".traineddata") for file in TESSDATA.glob("*.traineddata")}


def flatten(gray, window):
    """Dark text on white whatever it was on: the distance from what lies around it, at twice
    the size. `window` is that surrounding: wide for headings, narrow for text in a button."""
    import cv2
    import numpy as np
    big = cv2.resize(gray, None, fx=2, fy=2, interpolation=cv2.INTER_CUBIC)
    size = (big.shape[1], big.shape[0])
    half = cv2.resize(gray, None, fx=0.5, fy=0.5, interpolation=cv2.INTER_AREA)
    around = cv2.resize(cv2.medianBlur(half, window), size, interpolation=cv2.INTER_NEAREST)
    distance = cv2.absdiff(big, around).astype(np.float32)
    strongest = cv2.dilate(cv2.resize(distance, None, fx=0.25, fy=0.25, interpolation=cv2.INTER_AREA), np.ones((9, 9)))
    strongest = np.maximum(cv2.resize(strongest, size), 40)  # below that it is noise, not faint text
    return (255 - np.clip(distance / strongest * 280, 0, 255)).astype(np.uint8)


def tesseract(gray, window, languages, folder):
    import cv2
    picture = f"{folder}/{window}.png"
    cv2.imwrite(picture, flatten(gray, window), [cv2.IMWRITE_PNG_COMPRESSION, 1])
    run = subprocess.run(
        ["tesseract", picture, "stdout", "-l", "+".join(languages), "--psm", "11", "-c", "tessedit_create_tsv=1", "-c", "tessedit_create_txt=0"],
        capture_output=True, text=True, env={**os.environ, "TESSDATA_PREFIX": str(TESSDATA), "OMP_THREAD_LIMIT": "2"})
    if run.returncode != 0:
        raise Failure("engine", run.stderr.strip().splitlines()[-1] if run.stderr.strip() else "")
    lines = {}
    for row in run.stdout.splitlines():
        cell = row.split("\t")
        if len(cell) < 12 or cell[0] != "5" or not cell[11].strip():
            continue
        x, y, w, h = (int(v) / 2 for v in cell[6:10])
        lines.setdefault(tuple(cell[2:5]), []).append({"text": cell[11].strip(), "box": (x, y, x + w, y + h), "sure": float(cell[10])})
    return [line for words in lines.values() for line in split_line(words)]


def joined(parts):
    """Words into text: no space where Chinese or Japanese meets itself."""
    text = ""
    for part in parts:
        if text and not (CJK.match(part[0]) and CJK.match(text[-1])):
            text += " "
        text += part
    return text


def around(boxes):
    boxes = list(boxes)
    return (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes))


def split_line(words):
    """One line of Tesseract's can run across two columns, or hold noise at its ends."""
    height = sorted(w["box"][3] - w["box"][1] for w in words)[len(words) // 2]
    runs = [[]]
    for word in words:
        if runs[-1] and word["box"][0] - runs[-1][-1]["box"][2] > height * 2:
            runs.append([])
        runs[-1].append(word)
    for run in runs:
        while run and run[-1]["sure"] < 30:
            run.pop()
        while run and run[0]["sure"] < 30:
            run.pop(0)
        if not run:
            continue
        text = joined(w["text"] for w in run)
        letters = sum(c.isalpha() for c in text)
        sure = sum(w["sure"] for w in run) / len(run)
        if letters >= 2 and letters * 2 >= len(text.replace(" ", "")) and sure >= (45 if letters > 3 else 60):
            yield {"text": text, "box": around(w["box"] for w in run), "sure": sure}


def overlap(a, b):
    w = min(a[2], b[2]) - max(a[0], b[0])
    h = min(a[3], b[3]) - max(a[1], b[1])
    return w * h if w > 0 and h > 0 else 0


def paragraphs(lines):
    """Lines that go on from one another become one text, which a translator needs whole."""
    done = []
    for line in sorted(lines, key=lambda l: (l["box"][1], l["box"][0])):
        x0, y0, x1, y1 = line["box"]
        height = y1 - y0
        for block in reversed(done):
            last = block["lines"][-1]["box"]
            tall = last[3] - last[1]
            if (max(height, tall) <= min(height, tall) * 1.5 and -0.3 * tall <= y0 - last[3] <= 0.9 * tall
                    and abs(x0 - last[0]) < tall * 1.2
                    # a short line ends a paragraph, unless the next is no longer
                    and (last[2] - last[0]) >= (x1 - x0) * 0.6 and len(block["lines"][-1]["text"]) > 12):
                block["lines"].append(line)
                break
        else:
            done.append({"lines": [line]})
    return [{"text": joined(l["text"] for l in b["lines"]), "box": around(l["box"] for l in b["lines"]),
             "line": sorted(l["box"][3] - l["box"][1] for l in b["lines"])[len(b["lines"]) // 2], "lines": len(b["lines"])} for b in done]


def read_tesseract(image, request):
    import cv2
    if not shutil.which("tesseract"):
        raise Failure("no-tesseract")
    here = tessdata() - {"osd"}
    source = request.get("source") or "auto"
    if source == "auto":
        languages = sorted(here & {name for name, _ in READABLE.values()}, key=lambda name: name == "eng") or sorted(here)
    else:
        name = READABLE.get(source, (None,))[0]
        if name is None:
            raise Failure("unreadable", source)
        if name not in here:
            raise Failure("no-language", source)
        languages = [name] + ["eng"] * (name != "eng" and "eng" in here)
    if not languages:
        raise Failure("no-language", "")
    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    with tempfile.TemporaryDirectory() as folder, concurrent.futures.ThreadPoolExecutor(2) as pool:
        wide, narrow = pool.map(lambda window: tesseract(gray, window, languages, folder), (33, 15))
    # The narrow pass hollows out headings: it only adds what the wide one missed.
    lines = wide + [l for l in narrow if l["sure"] >= 60 and not any(overlap(l["box"], w["box"]) for w in wide)]
    return paragraphs(lines)


def read_manga(image, request):
    if not (VENV / "bin/python").exists():
        raise Failure("no-manga")
    code = ("import json,sys\nout=sys.stdout; sys.stdout=sys.stderr\n"
            "from mokuro.manga_page_ocr import MangaPageOcr\n"
            "out.write(json.dumps([{'box':[float(v) for v in b['box']],'size':float(b['font_size']),'lines':b['lines']}"
            " for b in MangaPageOcr()(sys.argv[1])['blocks']]))")
    run = subprocess.run([VENV / "bin/python", "-c", code, request["image"]], capture_output=True, text=True)
    if run.returncode != 0:
        raise Failure("no-manga" if "No module named 'mokuro'" in run.stderr else "engine", run.stderr.strip()[-300:])
    return [{"text": "".join(b["lines"]), "box": b["box"], "line": b["size"], "lines": len(b["lines"])}
            for b in json.loads(run.stdout) if "".join(b["lines"]).strip()]


def as_png(image, longest=None):
    import cv2
    height, width = image.shape[:2]
    if longest and max(height, width) > longest:
        image = cv2.resize(image, None, fx=longest / max(height, width), fy=longest / max(height, width), interpolation=cv2.INTER_AREA)
    return base64.b64encode(cv2.imencode(".png", image)[1]).decode()


def read_vision(image, request):
    reply = fetch(request.get("url") or GOOGLE_VISION, {"requests": [{
        "image": {"content": as_png(image)}, "features": [{"type": "DOCUMENT_TEXT_DETECTION"}]}]}, google_auth(request))
    answer = (reply.get("responses") or [{}])[0]
    if answer.get("error"):
        raise Failure("server", answer["error"].get("message", ""))

    def box(shape):
        points = shape.get("vertices", [])
        return around((p.get("x", 0), p.get("y", 0)) * 2 for p in points)

    lines = []
    for page in answer.get("fullTextAnnotation", {}).get("pages", []):
        for block in page.get("blocks", []):
            for paragraph in block.get("paragraphs", []):
                text, words = "", paragraph.get("words", [])
                for symbol in (s for w in words for s in w.get("symbols", [])):
                    text += symbol.get("text", "")
                    pause = symbol.get("property", {}).get("detectedBreak", {}).get("type")
                    text += " " if pause in ("SPACE", "SURE_SPACE", "EOL_SURE_SPACE", "LINE_BREAK") else ""
                if text.strip() and words:
                    whole = box(paragraph["boundingBox"])
                    tall = [b[3] - b[1] for b in (box(w["boundingBox"]) for w in words)]
                    line = sorted(tall)[len(tall) // 2] or 1
                    text = re.sub(f"(?<={CJK.pattern}) (?={CJK.pattern})", "", text.strip())
                    lines.append({"text": text, "box": whole, "line": line, "lines": max(1, round((whole[3] - whole[1]) / line / 1.4))})
    return lines


def read_gemini(image, request):
    if not request.get("key"):
        raise Failure("key")
    ask = ("Find every piece of text in this screenshot. Keep a paragraph whole, keep separate labels, buttons and columns apart, "
           "leave out icons and stray symbols. For each give its text exactly as written, box_2d as [ymin, xmin, ymax, xmax] "
           "normalised to 0-1000, and the number of lines it takes.")
    schema = {"type": "ARRAY", "items": {"type": "OBJECT", "required": ["text", "box_2d", "lines"], "properties": {
        "text": {"type": "STRING"}, "box_2d": {"type": "ARRAY", "items": {"type": "INTEGER"}}, "lines": {"type": "INTEGER"}}}}
    url = request.get("url") or GEMINI.format(request.get("model") or "gemini-flash-latest")
    reply = fetch(url, {"contents": [{"parts": [{"inline_data": {"mime_type": "image/png", "data": as_png(image, 2560)}}, {"text": ask}]}],
                        "generationConfig": {"responseMimeType": "application/json", "responseSchema": schema, "temperature": 0}},
                  {"x-goog-api-key": request["key"]}, timeout=90)
    try:
        found = json.loads("".join(part.get("text", "") for part in reply["candidates"][0]["content"]["parts"] if not part.get("thought")))
    except (KeyError, IndexError, ValueError):
        raise Failure("answer") from None
    height, width = image.shape[:2]
    blocks = []
    for item in found:
        if len(item.get("box_2d") or []) != 4 or not str(item.get("text", "")).strip():
            continue
        y0, x0, y1, x1 = (min(1000, max(0, v)) for v in item["box_2d"])
        if x1 > x0 and y1 > y0:
            lines = max(1, int(item.get("lines") or 1))
            box = (x0 * width / 1000, y0 * height / 1000, x1 * width / 1000, y1 * height / 1000)
            blocks.append({"text": " ".join(str(item["text"]).split()), "box": box, "line": (box[3] - box[1]) / (lines * 1.35 - 0.35), "lines": lines})
    return blocks


def colours(image, box):
    """What lies under the text and what it is written in."""
    import numpy as np
    x0, y0, x1, y1 = (int(round(v)) for v in box)
    crop = image[max(0, y0 - 2):y1 + 2, max(0, x0 - 2):x1 + 2].reshape(-1, 3)
    if len(crop) == 0:
        return None
    crop = crop[::max(1, len(crop) // 20000)]
    steps = (crop >> 3).astype(int)
    index = steps[:, 0] << 10 | steps[:, 1] << 5 | steps[:, 2]
    under = np.median(crop[index == np.bincount(index).argmax()], axis=0)
    distance = np.abs(crop - under).sum(axis=1)
    written = np.median(crop[distance >= max(60, distance.max() * 0.8)], axis=0) if distance.max() >= 60 else 255 - under
    return ["#%02x%02x%02x" % tuple(int(v) for v in c[::-1]) for c in (under, written)]


def letter_size(text, line, lines, width, height):
    """What the text was written in. Ink is nearly as tall as that; but ー is flat, and full
    width letters are exactly as wide as they are tall."""
    letters = text.replace(" ", "")
    if lines == 1 and len(CJK.findall(letters)) == len(letters):
        return min(max(max(width, height) / len(letters), line * 0.5), line * 2)
    return line * 0.92


def read(request):
    import cv2
    image = cv2.imread(request["image"], cv2.IMREAD_COLOR)
    if image is None:
        raise Failure("picture")
    blocks = {"tesseract": read_tesseract, "manga": read_manga, "vision": read_vision, "gemini": read_gemini}[request["reader"]](image, request)
    scale = float(request.get("scale") or 1)
    result = []
    for block in blocks:
        pair = colours(image, block["box"])
        if pair:
            x0, y0, x1, y1 = (v / scale for v in block["box"])
            result.append({"text": block["text"], "x": x0, "y": y0, "w": x1 - x0, "h": y1 - y0, "lines": block["lines"],
                           "size": letter_size(block["text"], block["line"] / scale, block["lines"], x1 - x0, y1 - y0), "under": pair[0], "written": pair[1]})
    return {"blocks": result}


# ── Translating ──────────────────────────────────────────────────────────

def batches(texts, count, size):
    batch, length = [], 0
    for text in texts:
        if batch and (len(batch) >= count or length + len(text) > size):
            yield batch
            batch, length = [], 0
        batch.append(text)
        length += len(text)
    if batch:
        yield batch


def translate_google_free(texts, source, target, request):
    out = []
    for batch in batches(texts, 100, 4000):
        query = urllib.parse.urlencode({"client": "gtx", "sl": source, "tl": target, "format": "text"})
        reply = fetch(f"{request.get('url') or GOOGLE_KEYLESS}?{query}", form=[("q", t) for t in batch])
        if len(reply) != len(batch):
            raise Failure("answer")
        out += [(r[0], r[1]) if isinstance(r, list) else (r, source) for r in reply]
    return out


def translate_google_cloud(texts, source, target, request):
    headers, out = google_auth(request), []
    for batch in batches(texts, 100, 20000):
        body = {"q": batch, "target": target, "format": "text", **({} if source == "auto" else {"source": source})}
        reply = fetch(request.get("url") or GOOGLE_TRANSLATE, body, headers)
        out += [(t["translatedText"], t.get("detectedSourceLanguage", source)) for t in reply["data"]["translations"]]
    return out


def translate_deepl(texts, source, target, request):
    if not request.get("key"):
        raise Failure("key")
    into = {"en": "EN-US", "zh-CN": "ZH-HANS", "zh-TW": "ZH-HANT", "no": "NB"}.get(target, target.upper())
    came = {"no": "NB"}.get(source, source.split("-")[0].upper())
    host, out = request.get("url") or DEEPL[request["key"].endswith(":fx")], []
    for batch in batches(texts, 50, 30000):
        reply = fetch(host + "/v2/translate", {"text": batch, "target_lang": into, **({} if source == "auto" else {"source_lang": came})},
                      {"Authorization": f"DeepL-Auth-Key {request['key']}"})
        out += [(t["text"], t.get("detected_source_language", source).lower()) for t in reply["translations"]]
    return out


def translate_libre(texts, source, target, request):
    if not request.get("url"):
        raise Failure("address")
    host = request["url"].rstrip("/")
    known = {l["code"].lower(): l["code"] for l in fetch(host + "/languages")}

    def name(code):
        others = {"pt-BR": ["pb"], "zh-CN": ["zh-Hans", "zh"], "zh-TW": ["zh-Hant", "zt"], "no": ["nb"]}.get(code, [])
        for option in [code, *others, code.split("-")[0]]:
            if option.lower() in known:
                return known[option.lower()]
        raise Failure("language", code)

    body = {"source": "auto" if source == "auto" else name(source), "target": name(target), "format": "text"}
    if request.get("key"):
        body["api_key"] = request["key"]
    out = []
    for batch in batches(texts, 50, 4000):
        reply = fetch(host + "/translate", {**body, "q": batch}, timeout=90)
        seen = reply.get("detectedLanguage") or [{}] * len(batch)
        out += [(t, d.get("language", source)) for t, d in zip(reply["translatedText"], seen)]
    return out


def argos_code(code):
    return {"pt-BR": "pb", "pt-PT": "pt", "zh-CN": "zh", "zh-TW": "zt", "no": "nb"}.get(code, code.split("-")[0])


def argos_pairs():
    pairs = {}
    for file in ARGOS.glob("*/metadata.json"):
        about = json.loads(file.read_text())
        pairs[about["from_code"], about["to_code"]] = file.parent
    return pairs


def argos_route(source, target, pairs):
    """The packages from one language to another: straight, or by way of English."""
    if (source, target) in pairs:
        return [(source, target)]
    return [(source, "en"), ("en", target)] if "en" not in (source, target) else [(source, target)]


ARGOS_RUN = r"""
import json, pathlib, re, sys
import ctranslate2, sentencepiece
ask = json.load(sys.stdin); texts = ask["texts"]
for folder in map(pathlib.Path, ask["route"]):
    words = sentencepiece.SentencePieceProcessor(model_file=str(folder / "sentencepiece.model"))
    prefix = json.loads((folder / "metadata.json").read_text()).get("target_prefix", "")
    model = ctranslate2.Translator(str(folder / "model"), device="cpu", inter_threads=2, intra_threads=2)
    cut = [[p for p in re.split(r"(?<=[。！？])|(?<=[.!?])\s+", t) if p.strip()] for t in texts]
    flat = [p.strip() for parts in cut for p in parts]
    done = iter(model.translate_batch([words.encode(p, out_type=str) for p in flat], beam_size=4, max_batch_size=32,
        target_prefix=[[prefix]] * len(flat) if prefix else None, replace_unknowns=True))
    texts = [" ".join(words.decode([w for w in next(done).hypotheses[0] if w != prefix]).strip() for _ in parts) for parts in cut]
print(json.dumps(texts))
"""


def guess_language(text):
    """For the offline engine, which cannot tell: by script, and nothing where that says too little."""
    for code, letters in (("ja", r"[\u3040-\u30ff]"), ("ko", r"[\uac00-\ud7af]"), ("zh", r"[\u4e00-\u9fff]"), ("ru", r"[\u0400-\u04ff]"),
                          ("el", r"[\u0370-\u03ff]"), ("ar", r"[\u0600-\u06ff]"), ("he", r"[\u0590-\u05ff]"), ("th", r"[\u0e00-\u0e7f]"), ("hi", r"[\u0900-\u097f]")):
        if len(re.findall(letters, text)) * 4 >= sum(c.isalpha() for c in text) > 0:
            return code
    return ""


def translate_argos(texts, source, target, request):
    pairs, into, out = argos_pairs(), argos_code(target), [None] * len(texts)
    groups, guesses = {}, [guess_language(t) for t in texts]
    if "ja" in guesses:  # a label all in kanji beside Japanese is Japanese
        guesses = ["ja" if g == "zh" else g for g in guesses]
    for i, text in enumerate(texts):
        came = argos_code(source) if source != "auto" else guesses[i]
        if came in ("ja", "zh", "zt", "ko", "ru", "el", "ar", "he", "th", "hi") and not guesses[i]:
            came = ""  # not a letter of that language: the model would make something up
        if came in ("", into):
            out[i] = (text, came)  # nothing to do, or nothing it could know
        else:
            groups.setdefault(came, []).append(i)
    if source == "auto" and not groups and any(not guess_language(t) for t in texts):
        raise Failure("say-source")
    for came, places in groups.items():
        route = argos_route(came, into, pairs)
        missing = [f"{a}-{b}" for a, b in route if (a, b) not in pairs]
        if missing or not (VENV / "bin/python").exists():
            raise Failure("no-pair", came)
        run = subprocess.run([VENV / "bin/python", "-c", ARGOS_RUN], capture_output=True, text=True,
                             input=json.dumps({"texts": [texts[i] for i in places], "route": [str(pairs[p]) for p in route]}))
        if run.returncode != 0:
            raise Failure("engine", run.stderr.strip()[-300:])
        for i, text in zip(places, json.loads(run.stdout)):
            out[i] = (text, came)
    return out


def translate(request):
    engines = {"google": translate_google_free, "googleCloud": translate_google_cloud, "deepl": translate_deepl,
               "libre": translate_libre, "argos": translate_argos}
    texts = request["texts"]
    out = engines[request["engine"]](texts, request.get("source") or "auto", request["target"], request) if texts else []
    return {"translations": [t for t, _ in out], "languages": [l for _, l in out]}


# ── What is here, and getting the rest ───────────────────────────────────

def status(request):
    here = tessdata()
    return {
        "tesseract": bool(shutil.which("tesseract")), "uv": bool(shutil.which("uv")),
        "languages": [{"code": c, "size": mb, "here": n in here, "system": (TESSDATA / f"{n}.traineddata").is_symlink()} for c, (n, mb) in READABLE.items()],
        "manga": bool(list(VENV.glob("lib/python*/site-packages/mokuro"))),
        "pairs": ["-".join(pair) for pair in argos_pairs()],
    }


def download(url, path, start=0.0, share=1.0):
    part = path.with_name(path.name + ".part")
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=30) as reply, open(part, "wb") as file:
            total, done, told = int(reply.headers.get("Content-Length") or 0), 0, 0
            while chunk := reply.read(1 << 16):
                file.write(chunk)
                done += len(chunk)
                if total and time.monotonic() - told > 0.1:
                    told = time.monotonic()
                    say({"progress": start + share * done / total})
            if total and done != total:
                raise Failure("offline")
        part.replace(path)
    except (urllib.error.URLError, TimeoutError, ConnectionError) as error:
        raise Failure("offline", getattr(error, "reason", error)) from None
    except OSError as error:
        raise Failure("disk", error) from None
    finally:
        part.unlink(missing_ok=True)


def packages(*names):
    """Into the venv of the offline engines. Torch is the processor's build: the other is 5 GB."""
    if not shutil.which("uv"):
        raise Failure("no-uv")
    DATA.mkdir(parents=True, exist_ok=True)
    steps = [] if (VENV / "bin/python").exists() else [["uv", "venv", "-q", "--python", "3.12", VENV]]
    steps.append(["uv", "pip", "install", "-q", "--python", VENV / "bin/python", "--torch-backend", "cpu", *names])
    for step in steps:
        run = subprocess.run(step, capture_output=True, text=True)
        if run.returncode != 0:
            raise Failure("install", run.stderr.strip()[-300:])


def get(request):
    what, name = request["what"], request.get("name", "")
    if what == "language":
        file = READABLE[name][0]
        tessdata()
        (TESSDATA / f"{file}.traineddata").unlink(missing_ok=True)
        download(TESSDATA_URL.format(file), TESSDATA / f"{file}.traineddata")
    elif what == "manga":
        say({"progress": -1})
        packages("mokuro")
        # Its models come at the first use: that is now, not over a comic.
        run = subprocess.run([VENV / "bin/python", "-c", "from mokuro.manga_page_ocr import MangaPageOcr; MangaPageOcr()"], capture_output=True, text=True)
        if run.returncode != 0:
            raise Failure("install", run.stderr.strip()[-300:])
    elif what == "pair":
        import zipfile
        source, target = (argos_code(c) for c in name.split(">"))
        offered = {(p["from_code"], p["to_code"]): p["links"][0] for p in fetch(ARGOS_INDEX) if p.get("links")}
        pairs = argos_pairs()
        route = [p for p in argos_route(source, target, {**offered, **pairs}) if p not in pairs]
        if any(p not in offered for p in route):
            raise Failure("language", name)
        say({"progress": -1})
        packages("ctranslate2", "sentencepiece")
        for i, pair in enumerate(route):
            file = ARGOS / f"{'-'.join(pair)}.zip"
            download(offered[pair], file, i / len(route), 1 / len(route))
            with tempfile.TemporaryDirectory(dir=ARGOS) as folder:
                with zipfile.ZipFile(file) as archive:  # extractall keeps members inside the folder
                    archive.extractall(folder)
                file.unlink()
                inside = next(pathlib.Path(folder).glob("*/metadata.json"), None)
                if inside is None or not (inside.parent / "sentencepiece.model").exists():
                    raise Failure("language", name)
                inside.parent.replace(ARGOS / "-".join(pair))
    return status(request)


def remove(request):
    what, name = request["what"], request.get("name", "")
    if what == "language":
        file = TESSDATA / f"{READABLE[name][0]}.traineddata"
        if not file.is_symlink():
            file.unlink(missing_ok=True)
    elif what == "pair" and re.fullmatch(r"[a-z]+-[a-z]+", name):
        shutil.rmtree(ARGOS / name, ignore_errors=True)
    elif what == "manga" and VENV.exists():
        subprocess.run(["uv", "pip", "uninstall", "-q", "--python", VENV / "bin/python", "mokuro", "torch", "torchvision", "transformers", "manga-ocr"],
                       capture_output=True)
    return status(request)


def main():
    # Cancelled: leave through the `finally`s, which stop the child and drop the half file.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    actions = {"status": status, "read": read, "translate": translate, "get": get, "remove": remove}
    try:
        say(actions[sys.argv[1]](json.loads(sys.stdin.read() or "{}")))
    except Failure as failure:
        say({"error": failure.code, "detail": failure.detail})
    except Exception as error:  # the shell is waiting for an answer, not a traceback
        print(repr(error), file=sys.stderr)
        say({"error": "engine", "detail": f"{type(error).__name__}: {error}"[:300]})


if __name__ == "__main__":
    main()

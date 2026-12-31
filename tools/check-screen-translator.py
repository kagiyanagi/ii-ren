#!/usr/bin/env python3
"""The screen translator's helper, against providers played by a local server: nothing leaves
this machine and no key is needed. It reads build/.

What it holds: each provider is asked the way its API wants it and its answer lands at the
right text; a failure comes back as the code ScreenTranslation.qml puts in words; a key goes
to its own provider and never on a command line; Tesseract finds text with its colours.
"""
import concurrent.futures
import http.server
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import threading

SHELL = pathlib.Path(__file__).resolve().parents[1] / "build/dots/.config/quickshell/ii"
HELPER = SHELL / "scripts/screenTranslator/screen_translator.py"
VENV = pathlib.Path(os.path.expandvars(os.environ.get("ILLOGICAL_IMPULSE_VIRTUAL_ENV") or "$HOME/.local/state/quickshell/.venv"))
asked, failures = {}, []


class Provider(http.server.BaseHTTPRequestHandler):
    """/<case>/...: what the case's provider would say. A number as the case is that HTTP error."""

    def log_message(self, *_):
        pass

    def do_GET(self):
        self.do_POST()

    def do_POST(self):
        case = self.path.split("/")[1].split("?")[0]
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
        body = json.loads(raw) if raw.startswith("{") else raw
        asked.setdefault(case, []).append({"path": self.path, "headers": {k.lower(): v for k, v in self.headers.items()}, "body": body})
        if case.isdigit():
            return self.reply({"error": {"message": "no"}}, int(case))
        if case == "google":
            from urllib.parse import parse_qsl
            return self.reply([[f"<{v}>", "ja"] for k, v in parse_qsl(raw) if k == "q"])
        if case == "deepl":
            return self.reply({"translations": [{"text": f"<{t}>", "detected_source_language": "JA"} for t in body["text"]]})
        if case == "cloud":
            return self.reply({"data": {"translations": [{"translatedText": f"<{t}>", "detectedSourceLanguage": "ja"} for t in body["q"]]}})
        if case == "libre" and self.path.endswith("/languages"):
            return self.reply([{"code": "en"}, {"code": "ja"}, {"code": "pb"}])
        if case == "libre":
            return self.reply({"translatedText": [f"<{t}>" for t in body["q"]], "detectedLanguage": [{"language": "ja"}] * len(body["q"])})
        if case == "gemini":
            found = [{"text": "Hello  there", "box_2d": [100, 100, 200, 500], "lines": 1}, {"text": "bad", "box_2d": [1, 2], "lines": 1}]
            return self.reply({"candidates": [{"content": {"parts": [{"text": json.dumps(found)}]}}]})
        if case == "vision":
            def box(x0, y0, x1, y1):
                return {"vertices": [{"x": x0, "y": y0}, {"x": x1, "y": y0}, {"x": x1, "y": y1}, {"x": x0, "y": y1}]}
            letters = [{"text": c, **({"property": {"detectedBreak": {"type": "SPACE"}}} if c == "o" else {})} for c in "Hello"]
            words = [{"boundingBox": box(80, 40, 200, 80), "symbols": letters}, {"boundingBox": box(210, 40, 400, 80), "symbols": [{"text": c} for c in "there"]}]
            return self.reply({"responses": [{"fullTextAnnotation": {"pages": [{"blocks": [{"paragraphs": [{"boundingBox": box(80, 40, 400, 80), "words": words}]}]}]}}]})
        return self.reply({}, 404)

    def reply(self, answer, code=200):
        data = json.dumps(answer).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def run(action, request, home):
    done = subprocess.run([VENV / "bin/python", "-B", HELPER, action], input=json.dumps(request), capture_output=True, text=True, timeout=60,
                          env={**os.environ, "XDG_DATA_HOME": str(home)})
    return json.loads(done.stdout.strip().splitlines()[-1])


def check(name, right, saw=""):
    print(("ok    " if right else "FAIL  ") + name + ("" if right else f"\n      {saw}"))
    if not right:
        failures.append(name)


def main():
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Provider)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    at = f"http://127.0.0.1:{server.server_port}"
    with tempfile.TemporaryDirectory() as folder:
        home = pathlib.Path(folder)
        picture = home / "screen.png"
        subprocess.run([VENV / "bin/python", "-c", "import sys, cv2, numpy as np\n"
                        "i = np.full((400, 800, 3), (40, 30, 30), np.uint8)\n"
                        "cv2.putText(i, 'Hello there', (80, 72), cv2.FONT_HERSHEY_SIMPLEX, 1.1, (240, 240, 240), 2, cv2.LINE_AA)\n"
                        "cv2.putText(i, 'Second line of text', (80, 300), cv2.FONT_HERSHEY_SIMPLEX, 1.1, (240, 240, 240), 2, cv2.LINE_AA)\n"
                        "cv2.imwrite(sys.argv[1], i)", picture], check=True)
        two = {"texts": ["ホーム", "設定"], "source": "auto", "target": "en"}
        look = {"image": str(picture), "scale": 2, "source": "auto"}
        runs = {
            "google": ("translate", {**two, "engine": "google", "url": f"{at}/google"}),
            "deepl": ("translate", {**two, "engine": "deepl", "key": "deepl-key", "url": f"{at}/deepl"}),
            "deepl no": ("translate", {**two, "source": "ja", "target": "no", "engine": "deepl", "key": "deepl-key", "url": f"{at}/deepl"}),
            "cloud": ("translate", {**two, "engine": "googleCloud", "key": "cloud-key", "url": f"{at}/cloud"}),
            "libre": ("translate", {**two, "target": "pt-BR", "engine": "libre", "key": "libre-key", "url": f"{at}/libre/"}),
            "libre lacks": ("translate", {**two, "target": "fi", "engine": "libre", "url": f"{at}/libre"}),
            "libre address": ("translate", {**two, "engine": "libre", "url": ""}),
            "deepl keyless": ("translate", {**two, "engine": "deepl", "key": None}),
            "argos": ("translate", {**two, "engine": "argos"}),
            "argos guess": ("translate", {**two, "texts": ["Bonjour"], "engine": "argos"}),
            "argos foreign": ("translate", {**two, "texts": ["Already English"], "source": "ja", "engine": "argos"}),
            "gone": ("translate", {**two, "engine": "google", "url": "http://127.0.0.1:9/x"}),
            "403": ("translate", {**two, "engine": "deepl", "key": "k", "url": f"{at}/403"}),
            "456": ("translate", {**two, "engine": "deepl", "key": "k", "url": f"{at}/456"}),
            "429": ("translate", {**two, "engine": "google", "url": f"{at}/429"}),
            "tesseract": ("read", {**look, "reader": "tesseract"}),
            "gemini": ("read", {**look, "reader": "gemini", "key": "gemini-key", "url": f"{at}/gemini"}),
            "vision": ("read", {**look, "reader": "vision", "key": "cloud-key", "url": f"{at}/vision"}),
            "manga": ("read", {**look, "reader": "manga"}),
            "no picture": ("read", {**look, "reader": "tesseract", "image": "/nowhere.png"}),
            "status": ("status", {}),
        }
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            said = dict(zip(runs, pool.map(lambda r: run(r[0], r[1], home), runs.values())))

        for name in ("google", "deepl", "cloud", "libre"):
            check(f"{name}: each translation at its text", said[name].get("translations") == ["<ホーム>", "<設定>"], said[name])
            check(f"{name}: says the language", said[name].get("languages") == ["ja", "ja"], said[name])
        deepl = asked["deepl"]
        check("deepl: the key in its header only", all(a["headers"].get("authorization") == "DeepL-Auth-Key deepl-key" and "deepl-key" not in a["path"] + json.dumps(a["body"]) for a in deepl), deepl)
        check("deepl: its own language names", sorted(a["body"]["target_lang"] for a in deepl) == ["EN-US", "NB"], deepl)
        check("google cloud: the key in its header only", "cloud-key" in json.dumps(asked["cloud"][0]["headers"]) and "cloud-key" not in asked["cloud"][0]["path"], asked["cloud"])
        libre = [a for a in asked["libre"] if "/translate" in a["path"]]
        check("libre: the server's own language name", libre[0]["body"]["target"] == "pb", libre)
        check("google: no key goes to it", "key" not in json.dumps(asked["google"]), asked["google"])
        for name, code in {"libre lacks": "language", "libre address": "address", "deepl keyless": "key", "argos": "no-pair", "argos guess": "say-source",
                           "gone": "offline", "403": "key", "456": "quota", "429": "rate", "manga": "no-manga", "no picture": "picture"}.items():
            check(f"{name}: fails as {code!r}", said[name].get("error") == code, said[name])
        check("argos: leaves alone what is not in the language", said["argos foreign"].get("translations") == ["Already English"], said["argos foreign"])

        blocks = said["tesseract"].get("blocks", [])
        if said["tesseract"].get("error") in ("no-tesseract", "no-language"):
            print("skip  tesseract is not here")
        else:
            check("tesseract: both lines, apart", [b["text"] for b in blocks] == ["Hello there", "Second line of text"], said["tesseract"])
            check("tesseract: in the screen's own pixels", bool(blocks) and abs(blocks[0]["x"] - 40) < 6 and blocks[0]["y"] < 40, blocks[:1])
            check("tesseract: the colours under and of the text", bool(blocks) and blocks[0]["under"] == "#1e1e28" and blocks[0]["written"] > "#d0", blocks[:1])
        for name in ("gemini", "vision"):
            blocks = said[name].get("blocks", [])
            check(f"{name}: one block, clean", [b["text"] for b in blocks] == ["Hello there"], said[name])
            check(f"{name}: where it is", bool(blocks) and abs(blocks[0]["x"] - 40) < 3, blocks)
        check("gemini: the key in its header only", asked["gemini"][0]["headers"].get("x-goog-api-key") == "gemini-key" and "gemini-key" not in asked["gemini"][0]["path"], "")

    # Every code the helper or the session can fail with has words, not "Something went wrong".
    service = (SHELL / "services/ScreenTranslation.qml").read_text()
    codes = set(re.findall(r'Failure\("([a-z-]+)"', HELPER.read_text()))
    worded = set(re.findall(r'case "([a-z-]+)":', service))
    check("every failure has its words", codes - worded <= {"answer", "server", "engine"}, codes - worded)
    config = (SHELL / "modules/common/Config.qml").read_text()
    for what in ("reader", "engine"):
        listed = json.loads(re.search(rf'"screenTranslator\.{what}": (\[.*?\])', config).group(1))
        block = re.search(rf"property var {what}s: \[(.*?)\n    \]", service, re.S).group(1)
        check(f"config allows every {what}", sorted(listed) == sorted(re.findall(r'\bid: "(\w+)"', block)), listed)

    print(f"\n{len(failures)} failed" if failures else "\nall good")
    return bool(failures)


if __name__ == "__main__":
    sys.exit(main())

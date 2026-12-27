#!/usr/bin/env python3
"""The speech models kept on this computer: which are here, fetching one, removing one.

  models.py status         one JSON line: tools, Groq key, models that are ready
  models.py download ID    JSON lines: {"progress": 0..1}, then {"done": true} or {"error": code}
  models.py remove ID

Titles and descriptions are the shell's (services/SpeechToText.qml); files are here only.
"""
import glob
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request

DATA = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "ii-ren")
MODELS = os.path.join(DATA, "models")
RUNTIME = os.path.join(DATA, "speech-venv")
RUNTIME_PACKAGE = "sherpa-onnx==2.0.4"
KEYRING_CHECK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "keyring", "is_unlocked.sh")
# The entry legacy ii-ren's dictation saved, so its key carries over.
KEY_ATTRS = ["application", "ii-ren", "secret", "groq-api-key"]

WHISPER = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/"
PARAKEET = "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/main/"

# id: (engine, [(path under MODELS, url, bytes, sha256)])
CATALOGUE = {
    "parakeet-v3": ("parakeet", [
        ("parakeet-v3/encoder.int8.onnx", PARAKEET + "encoder.int8.onnx", 653312901,
         "75746d7d8c3c386eb12e4a853f97bc821c577f2635aba078777ed3466c5dfd2f"),
        ("parakeet-v3/decoder.int8.onnx", PARAKEET + "decoder.int8.onnx", 11845274,
         "0222a86147299d4dee90edf95b6d13827edb42ad8b7c9cf0b2582f030937c0b5"),
        ("parakeet-v3/joiner.int8.onnx", PARAKEET + "joiner.int8.onnx", 6355277,
         "cbd02f3696e9944970111fb439d9c3fd365a80374565f13f2b9c7007d253fc98"),
        ("parakeet-v3/tokens.txt", PARAKEET + "tokens.txt", 93939,
         "d58544679ea4bc6ac563d1f545eb7d474bd6cfa467f0a6e2c1dc1c7d37e3c35d"),
    ]),
    "whisper-base": ("whisper", [
        ("ggml-base-q5_1.bin", WHISPER + "ggml-base-q5_1.bin", 59707625,
         "422f1ae452ade6f30a004d7e5c6a43195e4433bc370bf23fac9cc591f01a8898")]),
    "whisper-small": ("whisper", [
        ("ggml-small-q5_1.bin", WHISPER + "ggml-small-q5_1.bin", 190085487,
         "ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb")]),
    "whisper-large": ("whisper", [
        ("ggml-large-v3-turbo-q5_0.bin", WHISPER + "ggml-large-v3-turbo-q5_0.bin", 574041195,
         "394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2")]),
}


class Failed(Exception):
    """Carries the code the shell turns into a sentence."""


def say(**event) -> None:
    print(json.dumps(event), flush=True)


def path_of(name: str) -> str:
    return os.path.join(MODELS, name)


def runtime_python() -> str:
    return os.path.join(RUNTIME, "bin", "python")


def runtime_ready() -> bool:
    return os.path.exists(runtime_python()) \
        and bool(glob.glob(os.path.join(RUNTIME, "lib", "python*", "site-packages", "sherpa_onnx")))


def file_ready(name: str, size: int) -> bool:
    try:
        return os.path.getsize(path_of(name)) == size
    except OSError:
        return False


def ready(model: str) -> bool:
    engine, files = CATALOGUE[model]
    return all(file_ready(name, size) for name, _, size, _ in files) and (engine != "parakeet" or runtime_ready())


def groq_key() -> tuple[str, str]:
    """The key and why there is none: "", "missing" or "locked". Never asks to unlock."""
    env = os.environ.get("GROQ_API_KEY", "").strip()
    try:
        if subprocess.run([KEYRING_CHECK], capture_output=True, timeout=10).returncode != 0:
            return env, "" if env else "locked"
        found = subprocess.run(["secret-tool", "lookup", *KEY_ATTRS], capture_output=True, text=True, timeout=10)
        key = found.stdout.strip() or env
    except (OSError, subprocess.TimeoutExpired):
        key = env
    return key, "" if key else "missing"


def status() -> None:
    say(whisper=bool(shutil.which("whisper-cli")), uv=bool(shutil.which("uv")),
        recorder=bool(shutil.which("pw-record")), groq=groq_key()[1] or "saved",
        ready=[model for model in CATALOGUE if ready(model)])


def fetch(name: str, url: str, size: int, digest: str, progress) -> None:
    """Downloads to NAME.part, resuming one that is there, and moves it into place once it checks out."""
    target = path_of(name)
    part = target + ".part"
    os.makedirs(os.path.dirname(target), exist_ok=True)
    have = os.path.getsize(part) if os.path.exists(part) else 0
    if have > size:
        os.remove(part)
        have = 0
    seen = hashlib.sha256()
    if have:
        with open(part, "rb") as old:
            while block := old.read(1 << 20):
                seen.update(block)
    if have < size:
        request = urllib.request.Request(url, headers={"User-Agent": "speech-to-text/1.0"})
        if have:
            request.add_header("Range", f"bytes={have}-")
        with urllib.request.urlopen(request, timeout=30) as answer:
            if have and answer.status != 206:  # the server sent it whole
                have, seen = 0, hashlib.sha256()
            with open(part, "ab" if have else "wb") as out:
                while block := answer.read(1 << 18):
                    out.write(block)
                    seen.update(block)
                    have += len(block)
                    progress(have)
    if have < size:
        raise Failed("offline")  # cut short; the next try goes on from here
    if seen.hexdigest() != digest:
        os.remove(part)
        raise Failed("damaged")
    os.replace(part, target)


def install_runtime() -> None:
    if not shutil.which("uv"):
        raise Failed("no-uv")
    for command in (["uv", "venv", "--quiet", "--clear", "--python", "3.12", RUNTIME],
                    ["uv", "pip", "install", "--quiet", "--python", runtime_python(), RUNTIME_PACKAGE]):
        done = subprocess.run(command, stdin=subprocess.DEVNULL, capture_output=True, text=True)
        if done.returncode != 0:
            print(done.stderr, file=sys.stderr)
            raise Failed("runtime")


def download(model: str) -> None:
    engine, files = CATALOGUE[model]
    total = sum(size for _, _, size, _ in files)
    missing = [entry for entry in files if not file_ready(entry[0], entry[2])]
    os.makedirs(MODELS, exist_ok=True)
    if shutil.disk_usage(MODELS).free < sum(entry[2] for entry in missing) + (200 << 20):
        raise Failed("full")
    finished = total - sum(entry[2] for entry in missing)
    told = 0.0

    def progress(have: int) -> None:
        nonlocal told
        if time.monotonic() - told >= 0.25:
            told = time.monotonic()
            say(progress=round((finished + have) / total, 4))

    progress(0)
    if engine == "parakeet" and not runtime_ready():
        install_runtime()
    for name, url, size, digest in missing:
        fetch(name, url, size, digest, progress)
        finished += size


def remove(model: str) -> None:
    engine, files = CATALOGUE[model]
    for name, *_ in files:
        for path in (path_of(name), path_of(name) + ".part"):
            if os.path.exists(path):
                os.remove(path)
    if engine == "parakeet":
        shutil.rmtree(RUNTIME, ignore_errors=True)
        try:
            os.rmdir(path_of("parakeet-v3"))
        except OSError:
            pass


def main() -> None:
    action, model = (sys.argv[1:] + ["", ""])[:2]
    if action == "status":
        status()
    elif action in ("download", "remove") and model in CATALOGUE:
        try:
            (download if action == "download" else remove)(model)
            say(done=True)
        except Failed as failure:
            say(error=str(failure))
        except urllib.error.HTTPError as failure:
            print(failure, file=sys.stderr)
            say(error="refused")
        except OSError as failure:  # URLError and timeouts are OSErrors too
            print(failure, file=sys.stderr)
            say(error="full" if failure.errno == 28 else "offline")
    else:
        sys.exit("usage: models.py status | download ID | remove ID")


if __name__ == "__main__":
    main()

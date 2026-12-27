#!/usr/bin/env python3
"""One recording, from the microphone to text, for services/SpeechToText.qml.

  session.py '{"mode": ..., "language": ..., "microphone": ..., "vocabulary": ..., "limit": seconds}'

stdin   "stop" ends the recording and transcribes it. After an error "retry {...}", with the
        same keys, transcribes it again. End of input, or SIGTERM, throws all of it away.
stdout  JSON lines: recording | level | transcribing | text | done | error

The audio lives in this process and nowhere else: no file is written, and it is gone with
the process. It leaves the computer only in the Groq modes.
"""
import codecs
import io
import json
import math
import os
import re
import select
import signal
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid
import wave

import models

RATE = 16000
BLOCK = RATE // 20 * 2  # 50 ms of s16: one level
GROQ_URL = "https://api.groq.com/openai/v1/audio/transcriptions"
GROQ_MODELS = {"groq-turbo": "whisper-large-v3-turbo", "groq-large": "whisper-large-v3"}
# Speech engines make words up out of silence ("you", "Thank you."), so a recording whose
# loudest 50 ms stays under this is not given to one.
SILENCE_DB = -55
# Whisper's own notes for what is not speech: [BLANK_AUDIO], (music).
NOTE = re.compile(r"\s*[\[(][^\])]*[\])]\s*")

children: list[subprocess.Popen] = []


class Failed(Exception):
    def __init__(self, code: str, detail: str = ""):
        super().__init__(code)
        self.code, self.detail = code, detail


def say(event: str, **fields) -> None:
    print(json.dumps({"event": event, **fields}), flush=True)


def spawn(command: list[str], **options) -> subprocess.Popen:
    child = subprocess.Popen(command, **options)
    children.append(child)
    return child


def leave(*_) -> None:
    for child in children:
        if child.poll() is None:
            child.kill()
    os._exit(0)


def decibels(block: bytes) -> float:
    samples = memoryview(block).cast("h")
    power = sum(s * s for s in samples) / max(1, len(samples))
    return 10 * math.log10(power / 32768 ** 2) if power > 0 else -120.0


def split(pcm: bytes, longest: int, search: int) -> list[bytes]:
    """Pieces of at most `longest` seconds, each cut at the quietest 50 ms of its last `search`."""
    pieces, start = [], 0
    while len(pcm) - start > longest * RATE * 2:
        end = start + longest * RATE * 2
        blocks = range(end - search * RATE * 2, end, BLOCK)
        cut = min(blocks, key=lambda at: decibels(pcm[at:at + BLOCK])) + BLOCK // 2
        pieces.append(pcm[start:cut])
        start = cut
    pieces.append(pcm[start:])
    return pieces


def wav(pcm: bytes) -> bytes:
    out = io.BytesIO()
    with wave.open(out, "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes(pcm)
    return out.getvalue()


def threads() -> str:
    """The real cores: a second thread on each made every model here slower."""
    return str(max(2, min(8, (os.cpu_count() or 4) // 2)))


def prompt(ask: dict) -> str:
    """Whisper goes on in the prompt's style: one that ends mid-sentence gets no punctuation back."""
    words = ask.get("vocabulary", "").strip()
    return words if not words or words[-1] in ".!?" else words + "."


class Commands:
    """stdin as lines, read without Python's buffer so that select() tells the truth."""

    def __init__(self):
        self.rest = b""

    def read(self) -> list[str]:
        data = os.read(0, 65536)
        if not data:
            leave()
        *lines, self.rest = (self.rest + data).split(b"\n")
        return [line.decode("utf-8", "replace").strip() for line in lines]


def record(ask: dict, commands: Commands) -> bytes:
    command = ["pw-record", "--raw", "--rate", str(RATE), "--channels", "1", "--format", "s16",
               "--latency", "50ms", "--media-category", "Capture", "--media-role", "Communication",
               "-P", '{ application.name = "Speech to text" node.name = "speech-to-text" }']
    if ask.get("microphone"):
        command += ["--target", ask["microphone"]]
    recorder = spawn([*command, "-"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    pipe = recorder.stdout.fileno()
    pcm, told, loudest = bytearray(), 0, -120.0
    longest = int(ask.get("limit", 3600)) * RATE * 2
    started = time.monotonic()
    stopping = False
    while not stopping and len(pcm) < longest:
        waiting, _, _ = select.select([pipe, 0], [], [], 1)
        if 0 in waiting:
            stopping = "stop" in commands.read()
        if pipe in waiting:
            data = os.read(pipe, 65536)
            if not data:
                break  # the microphone went away: keep what was said
            if not pcm:
                say("recording")
            pcm += data
        elif not pcm and time.monotonic() - started > 4:
            break
        while len(pcm) - told >= BLOCK:
            level = decibels(pcm[told:told + BLOCK])
            loudest = max(loudest, level)
            told += BLOCK
            # -60 to -6 dB, bent so that a voice moves the bars more than the room does.
            say("level", value=round(min(1, max(0, (level + 60) / 54)) ** 1.5, 3))
    recorder.kill()
    if not pcm:
        reason = "" if stopping else recorder.stderr.read().decode("utf-8", "replace").strip()
        raise Failed("nothing" if stopping else "microphone", reason[-200:])
    if loudest <= -119:
        raise Failed("muted")
    if loudest < SILENCE_DB:
        raise Failed("silence")
    return bytes(pcm[:len(pcm) // 2 * 2])


def load_parakeet() -> subprocess.Popen:
    return spawn([models.runtime_python(), os.path.join(os.path.dirname(os.path.abspath(__file__)), "parakeet.py"),
                  models.path_of("parakeet-v3"), threads()],
                 stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)


def by_parakeet(pcm: bytes, engine: subprocess.Popen):
    try:
        for piece in split(pcm, 40, 15):
            engine.stdin.write(len(piece).to_bytes(4, "little") + piece)
            engine.stdin.flush()
            answer = engine.stdout.readline()
            if not answer:
                break
            yield " " + json.loads(answer).strip()
        else:
            engine.stdin.close()
            return
    except BrokenPipeError:
        pass
    raise Failed("engine", engine.stderr.read().decode("utf-8", "replace").strip()[-300:])


def by_whisper(pcm: bytes, ask: dict):
    path = models.path_of(models.CATALOGUE[ask["mode"]][1][0][0])
    command = ["whisper-cli", "-m", path, "-l", ask.get("language") or "auto", "-t", threads(), "-nt", "-np", "-sns"]
    if words := prompt(ask):
        command += ["--prompt", words, "--carry-initial-prompt"]
    # Without this a failing ggml runs gdb, which prints a stack trace where the text belongs.
    # -of: given "-" to read, whisper-cli takes it for the output's name too and prints nothing.
    # No file comes of it without an --output-* as well.
    engine = spawn([*command, "-of", "speech", "-f", "-"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                   env={**os.environ, "GGML_NO_BACKTRACE": "1"})
    errors: list[bytes] = []
    reader = threading.Thread(target=lambda: errors.append(engine.stderr.read()), daemon=True)
    reader.start()
    try:
        engine.stdin.write(wav(pcm))
        engine.stdin.close()
    except BrokenPipeError:
        pass
    decoder = codecs.getincrementaldecoder("utf-8")("replace")
    while data := os.read(engine.stdout.fileno(), 65536):
        yield decoder.decode(data).replace("\n", " ")
    if engine.wait() != 0:
        reader.join(1)
        raise Failed("engine", b"".join(errors).decode("utf-8", "replace").strip()[-300:])


def by_groq(pcm: bytes, ask: dict):
    key, why = models.groq_key()
    if not key:
        raise Failed("key-" + why)
    fields = {"model": GROQ_MODELS[ask["mode"]], "response_format": "json", "temperature": "0"}
    if ask.get("language") not in (None, "", "auto"):
        fields["language"] = ask["language"]
    if words := prompt(ask):
        fields["prompt"] = words
    for piece in split(pcm, 600, 30):  # 19 MB each; the free tier takes 25
        yield " " + ask_groq(key, fields, wav(piece)).strip()


def ask_groq(key: str, fields: dict, audio: bytes) -> str:
    edge = uuid.uuid4().hex
    body = b"".join(f'--{edge}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode()
                    for name, value in fields.items())
    body += (f'--{edge}\r\nContent-Disposition: form-data; name="file"; filename="speech.wav"\r\n'
             "Content-Type: audio/wav\r\n\r\n").encode() + audio + f"\r\n--{edge}--\r\n".encode()
    # Cloudflare in front of Groq refuses urllib's own User-Agent before it looks at the key.
    request = urllib.request.Request(GROQ_URL, data=body, headers={
        "Authorization": f"Bearer {key}", "User-Agent": "speech-to-text/1.0",
        "Content-Type": f"multipart/form-data; boundary={edge}"})
    try:
        with urllib.request.urlopen(request, timeout=120) as answer:
            return json.load(answer)["text"]
    except urllib.error.HTTPError as error:
        if error.code in (401, 403):
            raise Failed("key-refused")
        if error.code == 429:
            raise Failed("limit")
        try:
            detail = json.load(error)["error"]["message"]
        except (ValueError, KeyError, TypeError):
            detail = ""
        raise Failed("groq", f"{error.code} {detail}".strip()[:300])
    except (OSError, ValueError, KeyError) as error:
        raise Failed("offline", str(getattr(error, "reason", error))[:200])


def transcribe(pcm: bytes, ask: dict, parakeet) -> None:
    mode = ask["mode"]
    if mode in GROQ_MODELS:
        pieces = by_groq(pcm, ask)
    elif mode == "parakeet-v3":
        pieces = by_parakeet(pcm, parakeet or load_parakeet())
    else:
        pieces = by_whisper(pcm, ask)
    heard = False
    for piece in pieces:
        if not piece.strip() or NOTE.fullmatch(piece):
            continue
        say("text", text=piece if heard else piece.lstrip())
        heard = True
    if not heard:
        raise Failed("silence")


def main() -> None:
    ask = json.loads(sys.argv[1])
    signal.signal(signal.SIGTERM, leave)
    signal.signal(signal.SIGINT, leave)
    commands = Commands()
    parakeet = load_parakeet() if ask["mode"] == "parakeet-v3" else None
    try:
        pcm = record(ask, commands)
    except Failed as failure:
        say("error", code=failure.code, detail=failure.detail, kept=False)
        leave()

    retries: list[dict] = []
    asked = threading.Semaphore(0)

    def listen() -> None:  # the engines block, and the shell may throw it all away meanwhile
        while True:
            for line in commands.read():
                if line.startswith("retry "):
                    retries.append(json.loads(line[6:]))
                    asked.release()

    threading.Thread(target=listen, daemon=True).start()
    while True:
        say("transcribing", seconds=round(len(pcm) / RATE / 2, 1))
        try:
            transcribe(pcm, ask, parakeet)
            say("done")
            leave()
        except Failed as failure:
            say("error", code=failure.code, detail=failure.detail, kept=failure.code != "silence")
            if failure.code == "silence":
                leave()
        parakeet = None
        asked.acquire()
        ask = retries.pop(0)


if __name__ == "__main__":
    main()

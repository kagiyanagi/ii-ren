#!/usr/bin/env python3
"""One recording, from the microphone or a file to text, for services/SpeechToText.qml.

  session.py '{"mode": ..., "language": ..., "microphone": ..., "vocabulary": ..., "limit": seconds}'

With "live": true the text comes while it records, see Live. With "file": path nothing is
recorded: ffmpeg takes the sound out of that file, whatever its format, video too.

stdin   "stop" ends the recording and transcribes it; "stop {...}" does so with these keys, and
        another mode starts over ("anew"). "pause", "resume", "cut N" (see Live). After an error
        "retry {...}" transcribes it again. End of input, or SIGTERM, throws all of it away.
stdout  JSON lines: recording | paused | level | live | cut | anew | transcribing | progress | text
        | done | error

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
# A file's sound is kept whole in memory: 115 MB an hour.
LONGEST_FILE = 6 * 3600
# Whisper's own notes for what is not speech: [BLANK_AUDIO], (music).
NOTE = re.compile(r"\s*[\[(][^\])]*[\])]\s*")

children: list[subprocess.Popen] = []


class Failed(Exception):
    def __init__(self, code: str, detail: str = ""):
        super().__init__(code)
        self.code, self.detail = code, detail


def say(event: str, **fields) -> None:
    sys.stdout.write(json.dumps({"event": event, **fields}) + "\n")  # in one piece: threads talk too
    sys.stdout.flush()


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


def open_microphone(ask: dict) -> subprocess.Popen:
    command = ["pw-record", "--raw", "--rate", str(RATE), "--channels", "1", "--format", "s16",
               "--latency", "50ms", "--media-category", "Capture", "--media-role", "Communication",
               "-P", '{ application.name = "Speech to text" node.name = "speech-to-text" }']
    if ask.get("microphone"):
        command += ["--target", ask["microphone"]]
    return spawn([*command, "-"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)


def record(ask: dict, commands: Commands, live: "Live | None") -> bytes:
    pcm = live.pcm if live else bytearray()
    longest = int(ask.get("limit", 3600)) * RATE * 2
    told, loudest = 0, -120.0
    recorder, opened, heard = open_microphone(ask), time.monotonic(), False
    paused = stopping = False
    while not stopping and len(pcm) < longest and not (live and live.failure):
        pipe = recorder.stdout.fileno()
        waiting, _, _ = select.select([0] if paused else [pipe, 0], [], [], 1)
        for line in commands.read() if 0 in waiting else []:
            if line.startswith("stop"):
                ask.update(json.loads(line[4:] or "{}"))
                stopping = True
            elif line.startswith("cut ") and live:
                live.cut(int(line[4:]))
            elif line == "pause" and not paused:
                paused = True
                recorder.kill()  # the microphone is off, not ignored
                pcm += bytes(-len(pcm) % BLOCK)
                if live:
                    live.rest(True)
                say("paused")
            elif line == "resume" and paused:
                paused, heard = False, False
                recorder, opened = open_microphone(ask), time.monotonic()
                if live:
                    live.rest(False)
        if paused or stopping:
            continue
        if pipe in waiting and recorder.stdout.fileno() == pipe:
            data = os.read(pipe, 65536)
            if not data:
                break  # the microphone went away: keep what was said
            if not heard:
                heard = True
                say("recording")
            pcm += data
        elif not heard and time.monotonic() - opened > 4:
            break
        while len(pcm) - told >= BLOCK:
            level = decibels(pcm[told:told + BLOCK])
            loudest = max(loudest, level)
            told += BLOCK
            if live:
                live.feed(level)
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


def read_file(path: str) -> bytes:
    # "file:" keeps a name like "-i" or "concat:x" a name.
    command = ["ffmpeg", "-nostdin", "-v", "error", "-i", "file:" + path, "-map", "0:a:0", "-t", str(LONGEST_FILE + 1),
               "-ac", "1", "-ar", str(RATE), "-f", "s16le", "-"]
    try:
        converter = spawn(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    except FileNotFoundError:
        raise Failed("no-ffmpeg")
    pcm, errors = converter.communicate()
    pcm = pcm[:len(pcm) // 2 * 2]
    if not pcm:  # what a damaged file gave before it broke off is used
        reason = errors.decode("utf-8", "replace").strip()
        raise Failed("no-sound" if "matches no streams" in reason else "unreadable", reason[-200:])
    if len(pcm) > LONGEST_FILE * RATE * 2:
        raise Failed("too-long")
    if not any(decibels(pcm[at:at + BLOCK]) >= SILENCE_DB for at in range(0, len(pcm), BLOCK)):
        raise Failed("silence")
    return pcm


class Live:
    """Writes along while the recording runs.

    The phrase being spoken is transcribed again and again from its start, so that its words
    and punctuation settle as it grows; a longer silence, or 20 seconds, ends it. Each `live`
    event replaces the one before it until one is `final`. `cut N` (the user moved the cursor)
    leaves the text of event N as it is and starts a new phrase from the sound after it.

    All positions are counted in blocks of 50 ms.
    """
    LEAD = 6          # kept in front of the first sound
    BREATH = 7        # quiet for this long: worth a look at once
    ENDED = 24        # quiet for this long: the phrase is over
    LONGEST = 400

    def __init__(self, engine):
        self.engine = engine          # bytes -> text
        self.pcm, self.levels = bytearray(), []
        self.start = self.seen = 0    # of the phrase; how far its last event heard
        self.seq, self.ends = 0, {}
        self.shown = ""
        self.heard = False
        self.turn = 0                 # moves with every cut: a result from before it is void
        self.resting = self.closing = False
        self.not_before = 0.0
        self.failure: Failed | None = None
        self.lock = threading.Condition()
        self.thread = threading.Thread(target=self.run, daemon=True)
        self.thread.start()

    def feed(self, level: float) -> None:
        with self.lock:
            self.levels.append(level)
            self.lock.notify()

    def rest(self, resting: bool) -> None:
        with self.lock:
            self.resting = resting
            self.lock.notify()

    def close(self) -> None:
        with self.lock:
            self.closing = True
            self.lock.notify()
        self.thread.join()

    def abandon(self) -> None:
        """Nothing more comes from here; a phrase the engine still has is void."""
        with self.lock:
            self.start = self.seen = len(self.levels)
            self.shown = ""
            self.turn += 1
            self.closing = True
            say("anew")
            self.lock.notify()

    def cut(self, seq: int) -> None:
        with self.lock:
            end = self.ends.get(seq, self.start)
            near = range(max(0, end - self.LEAD), min(len(self.levels), end + self.LEAD))
            self.start = self.seen = min(near, key=lambda at: self.levels[at], default=end)
            self.shown = ""
            self.turn += 1
            say("cut")
            self.lock.notify()

    def loud(self) -> float:
        """What counts as voice: well above the room, wherever the room is."""
        recent = sorted(self.levels[-200:])
        return max(SILENCE_DB, min(-35, recent[len(recent) // 10] + 10)) if recent else 0

    def next(self) -> tuple[int, int, bool] | None:
        """What to transcribe now, as (from, to, final)."""
        count, loud = len(self.levels), self.loud()
        voiced = [at for at in range(self.start, count) if self.levels[at] > loud]
        over = self.resting or self.closing
        if len(voiced) < 4 and not self.shown:  # a click is not a word
            if not over:
                self.start = max(self.start, (voiced[0] if voiced else count) - self.LEAD)
            return None
        if not self.shown:
            self.start = max(self.start, voiced[0] - self.LEAD)
        quiet = count - 1 - (voiced[-1] if voiced else self.start)
        fresh = bool(voiced) and voiced[-1] >= self.seen
        if over or quiet >= self.ENDED:
            if fresh:
                return self.start, count, True
            self.publish(self.shown, count, True)
            return None
        if count - self.start >= self.LONGEST:
            return self.start, count, False
        if fresh and (quiet >= self.BREATH
                      or count - max(self.seen, voiced[0]) >= 20 and time.monotonic() >= self.not_before):
            return self.start, count, False
        return None

    def publish(self, text: str, end: int, final: bool) -> None:
        if text or self.shown:
            self.seq += 1
            self.ends[self.seq] = end
            self.heard = self.heard or bool(text)
            say("live", seq=self.seq, text=text, final=final)
        self.shown, self.seen = text, end
        if final:
            self.start, self.shown = end, ""

    def hear(self, start: int, end: int) -> str:
        return NOTE.sub(" ", self.engine(bytes(self.pcm[start * BLOCK:end * BLOCK]))).strip()

    def run(self) -> None:
        try:
            while True:
                with self.lock:
                    while not (job := self.next()):
                        if self.closing:
                            return
                        self.lock.wait()
                    start, end, final = job
                    turn = self.turn
                began = time.monotonic()
                middle = 0
                if end - start >= self.LONGEST:
                    middle = min(range(end - self.LONGEST // 2, end - 20), key=lambda at: self.levels[at])
                texts = [self.hear(start, middle), self.hear(middle, end)] if middle else [self.hear(start, end)]
                # At most a quarter of the time is spent on phrases that are still growing.
                self.not_before = time.monotonic() + 3 * (time.monotonic() - began)
                with self.lock:
                    if turn != self.turn:
                        continue
                    if middle:
                        self.publish(texts[0], middle, True)
                    self.publish(texts[-1], end, final)
        except Failed as failure:
            self.failure = failure


def load_parakeet() -> subprocess.Popen:
    return spawn([models.runtime_python(), os.path.join(os.path.dirname(os.path.abspath(__file__)), "parakeet.py"),
                  models.path_of("parakeet-v3"), threads()],
                 stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)


def ask_parakeet(engine: subprocess.Popen, piece: bytes) -> str:
    try:
        engine.stdin.write(len(piece).to_bytes(4, "little") + piece)
        engine.stdin.flush()
        if answer := engine.stdout.readline():
            return json.loads(answer).strip()
    except BrokenPipeError:
        pass
    raise Failed("engine", engine.stderr.read().decode("utf-8", "replace").strip()[-300:])


def by_parakeet(pcm: bytes, engine: subprocess.Popen):
    heard = 0
    for piece in split(pcm, 40, 15):
        text = ask_parakeet(engine, piece)
        heard += len(piece)
        say("progress", value=round(heard / len(pcm), 3))
        yield " " + text


def by_whisper(pcm: bytes, ask: dict):
    path = models.path_of(models.CATALOGUE[ask["mode"]][1][0][0])
    command = ["whisper-cli", "-m", path, "-l", ask.get("language") or "auto", "-t", threads(), "-nt", "-np", "-sns"]
    if words := prompt(ask):
        command += ["--prompt", words, "--carry-initial-prompt"]
    if ask.get("file"):
        command.append("-pp")
    # Without this a failing ggml runs gdb, which prints a stack trace where the text belongs.
    # -of: given "-" to read, whisper-cli takes it for the output's name too and prints nothing.
    # No file comes of it without an --output-* as well.
    engine = spawn([*command, "-of", "speech", "-f", "-"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                   env={**os.environ, "GGML_NO_BACKTRACE": "1"})
    errors: list[bytes] = []

    def listen() -> None:
        for line in engine.stderr:
            if told := re.search(rb"progress = +(\d+)%", line):
                say("progress", value=min(1, int(told[1]) / 100))
            else:
                errors.append(line)

    reader = threading.Thread(target=listen, daemon=True)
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
    heard = 0
    for piece in split(pcm, 600, 30):  # 19 MB each; the free tier takes 25
        text = ask_groq(key, fields, wav(piece)).strip()
        heard += len(piece)
        say("progress", value=round(heard / len(pcm), 3))
        yield " " + text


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
    commands, mode = Commands(), ask["mode"]
    parakeet = load_parakeet() if ask["mode"] == "parakeet-v3" else None
    live = None
    if ask.get("live"):
        live = Live((lambda pcm: ask_parakeet(parakeet, pcm)) if parakeet
                    else lambda pcm: "".join(by_whisper(pcm, ask)))
    retries: list[dict] = []
    asked = threading.Semaphore(0)

    def listen() -> None:  # the engines block, and the shell may throw it all away meanwhile
        while True:
            for line in commands.read():
                if line.startswith("cut ") and live:
                    live.cut(int(line[4:]))
                elif line.startswith("retry "):
                    retries.append(json.loads(line[6:]))
                    asked.release()

    listener = threading.Thread(target=listen, daemon=True)
    if ask.get("file"):  # record() reads the commands itself
        listener.start()
    try:
        pcm = read_file(ask["file"]) if ask.get("file") else record(ask, commands, live)
    except Failed as failure:
        say("error", code=failure.code, detail=failure.detail, kept=False)
        leave()
    if live and ask["mode"] != mode:
        live.abandon()
        live = None
    if not ask.get("file"):
        listener.start()

    while True:
        say("transcribing", seconds=round(len(pcm) / RATE / 2, 1))
        try:
            if live:
                live.close()
                if live.failure:
                    pcm = pcm[live.start * BLOCK:]  # the rest is written already
                    raise live.failure
                if not live.heard:
                    raise Failed("silence")
            else:
                transcribe(pcm, ask, parakeet)
            say("done")
            leave()
        except Failed as failure:
            say("error", code=failure.code, detail=failure.detail, kept=failure.code != "silence")
            if failure.code == "silence":
                leave()
        parakeet = live = None
        asked.acquire()
        ask = retries.pop(0)


if __name__ == "__main__":
    main()

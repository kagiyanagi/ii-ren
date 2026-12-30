#!/usr/bin/env python3
"""The parts of scripts/speechToText that need no microphone, model or network."""
import array
import hashlib
import http.server
import importlib.util
import io
import math
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import threading
import unittest
import wave
from unittest import mock

FOLDER = pathlib.Path(__file__).resolve().parents[1] / "speechToText"
sys.dont_write_bytecode = True
sys.path.insert(0, str(FOLDER))
spec = importlib.util.spec_from_file_location("speech_session", FOLDER / "session.py")
session = importlib.util.module_from_spec(spec)
spec.loader.exec_module(session)
models = session.models


def tone(seconds: float, height: int = 8000) -> bytes:
    return array.array("h", (int(height * math.sin(i / 5)) for i in range(int(seconds * session.RATE)))).tobytes()


class Audio(unittest.TestCase):
    def test_loudness_is_relative_to_full_scale(self):
        self.assertEqual(session.decibels(bytes(3200)), -120)
        self.assertAlmostEqual(session.decibels(array.array("h", [16384] * 1600).tobytes()), -6.02, places=2)

    def test_a_long_recording_is_cut_where_it_is_quiet_and_loses_nothing(self):
        pcm = tone(8) + bytes(session.RATE // 2 * 2) + tone(6)
        pieces = session.split(pcm, 10, 4)
        self.assertEqual(b"".join(pieces), pcm)
        self.assertEqual(len(pieces), 2)
        self.assertTrue(8 <= len(pieces[0]) / session.RATE / 2 <= 8.5)

    def test_a_short_one_stays_whole(self):
        self.assertEqual(session.split(tone(3), 10, 4), [tone(3)])

    def test_the_wav_is_what_the_engines_expect(self):
        with wave.open(io.BytesIO(session.wav(tone(1)))) as file:
            self.assertEqual((file.getframerate(), file.getnchannels(), file.getsampwidth(), file.getnframes()),
                             (16000, 1, 2, 16000))


@unittest.skipUnless(shutil.which("ffmpeg"), "needs ffmpeg")
class Files(unittest.TestCase):
    """A file in any format becomes what the microphone would have sent."""
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = pathlib.Path(folder.name)

    def make(self, name, *options):
        path = self.folder / name
        subprocess.run(["ffmpeg", "-v", "error", *options, "file:" + str(path)], check=True, stdin=subprocess.DEVNULL)
        return str(path)

    def fails(self, path):
        with self.assertRaises(session.Failed) as failed:
            session.read_file(path)
        return failed.exception.code

    TONE = ("-f", "lavfi", "-i", "sine=duration=2:sample_rate=44100")
    PICTURE = ("-f", "lavfi", "-i", "color=size=64x64:duration=2:rate=5")

    def test_music_and_video_both_give_their_sound(self):
        for path in (self.make("a.mp3", *self.TONE, "-ac", "2"), self.make("b.mp4", *self.PICTURE, *self.TONE),
                     self.make("it's $(x) 100%.ogg", *self.TONE), self.make("-i.wav", *self.TONE)):
            self.assertAlmostEqual(len(session.read_file(path)) / session.RATE / 2, 2, delta=0.1, msg=path)

    def test_what_cannot_be_transcribed_says_why(self):
        self.assertEqual(self.fails(self.make("silent.mp4", *self.PICTURE)), "no-sound")
        self.assertEqual(self.fails(self.make("quiet.wav", "-f", "lavfi", "-i", "anullsrc=duration=1")), "silence")
        (self.folder / "notes.txt").write_text("hello")
        self.assertEqual(self.fails(str(self.folder / "notes.txt")), "unreadable")
        self.assertEqual(self.fails(str(self.folder)), "unreadable")
        with mock.patch.dict(os.environ, PATH=str(self.folder)):
            self.assertEqual(self.fails("a.mp3"), "no-ffmpeg")


class Text(unittest.TestCase):
    def test_the_words_to_know_end_as_a_sentence(self):
        self.assertEqual(session.prompt({"vocabulary": " Hyprland, Quickshell "}), "Hyprland, Quickshell.")
        self.assertEqual(session.prompt({"vocabulary": ""}), "")

    def heard(self, *pieces):
        said = []
        with mock.patch.object(session, "by_whisper", lambda *_: iter(pieces)), \
                mock.patch.object(session, "say", lambda event, **fields: said.append(fields.get("text"))):
            session.transcribe(b"", {"mode": "whisper-base"}, None)
        return "".join(said)

    def test_whispers_notes_are_not_text(self):
        self.assertEqual(self.heard(" [BLANK_AUDIO]", " Hello there.", " (music)", " Bye."), "Hello there. Bye.")

    def test_only_notes_is_silence(self):
        with self.assertRaises(session.Failed) as failed:
            self.heard(" [BLANK_AUDIO] ")
        self.assertEqual(failed.exception.code, "silence")


class Phrases(unittest.TestCase):
    """What Live asks to have transcribed. No thread runs: next() is called by hand."""
    def live(self, *parts):
        with mock.patch.object(session.threading.Thread, "start"):
            live = session.Live(None)
        for level, blocks in parts:
            live.levels += [level] * blocks
        return live

    def next(self, live):
        with mock.patch.object(session, "say") as say:
            return live.next(), [call.kwargs for call in say.call_args_list]

    def test_silence_and_a_click_are_never_transcribed(self):
        self.assertIsNone(self.next(self.live((-70, 100)))[0])
        self.assertIsNone(self.next(self.live((-70, 40), (-20, 2), (-70, 40)))[0])

    def test_a_breath_shows_the_phrase_and_a_silence_ends_it(self):
        live = self.live((-70, 40), (-20, 15), (-70, 7))
        self.assertEqual(self.next(live)[0], (34, 62, False))
        live.levels += [-70] * 20
        self.assertEqual(self.next(live)[0], (34, 82, True))

    def test_what_is_shown_already_is_ended_without_the_engine(self):
        live = self.live((-20, 20), (-70, 30))
        live.shown, live.seen = "Hello.", 28
        job, said = self.next(live)
        self.assertIsNone(job)
        self.assertEqual(said, [{"seq": 1, "text": "Hello.", "final": True}])

    def test_a_cut_starts_again_at_the_quiet_near_what_was_shown(self):
        live = self.live((-20, 20), (-70, 3), (-20, 20))
        live.ends[1] = 24
        with mock.patch.object(session, "say"):
            live.cut(1)
        self.assertEqual(live.start, 20)

    def test_what_another_mode_takes_over_says_nothing_more(self):
        live = self.live((-20, 20), (-70, 7))
        with mock.patch.object(session, "say") as say:
            live.abandon()
            self.assertIsNone(live.next())
        self.assertEqual([call.args for call in say.call_args_list], [("anew",)])


class Stopping(unittest.TestCase):
    def test_stop_may_bring_another_mode(self):
        ask = {"mode": "parakeet-v3"}
        with subprocess.Popen(["head", "-c", "32000", "/dev/urandom"], stdout=subprocess.PIPE, stderr=subprocess.PIPE) as sound:
            commands = mock.Mock(read=lambda: ['stop {"mode": "groq-turbo"}'])
            ready = iter([([sound.stdout.fileno()], [], []), ([0], [], [])])
            with mock.patch.object(session, "open_microphone", return_value=sound), \
                    mock.patch.object(session.select, "select", lambda *_: next(ready)), \
                    mock.patch.object(session, "say"):
                self.assertTrue(session.record(ask, commands, None))
        self.assertEqual(ask["mode"], "groq-turbo")


class Inserting(unittest.TestCase):
    """insert.sh with stand-ins that write down what they were asked."""
    def insert(self, how, dispatched="ok"):
        with tempfile.TemporaryDirectory() as folder:
            log = pathlib.Path(folder, "log")
            stand_ins = {"wl-copy": 'echo "copy $* <$(cat)>" >> "$LOG"',
                         "wl-paste": '[ "$1" = --list-types ] && echo text/plain || printf before',
                         "hyprctl": f'echo "$2" >> "$LOG"; echo {dispatched}',
                         "wtype": 'echo "wtype $* <$(cat)>" >> "$LOG"', "sleep": ":"}
            for name, body in stand_ins.items():
                pathlib.Path(folder, name).write_text(f"#!/bin/sh\n{body}\n")
                os.chmod(pathlib.Path(folder, name), 0o755)
            done = subprocess.run([str(FOLDER / "insert.sh"), how, "7"], input="$(id) `x`", text=True, capture_output=True,
                                  env={**os.environ, "PATH": f"{folder}:{os.environ['PATH']}", "LOG": str(log), "XDG_RUNTIME_DIR": folder})
            return done.returncode, log.read_text().splitlines()

    def test_a_paste_keeps_out_of_the_history_and_puts_the_clipboard_back(self):
        code, did = self.insert("paste")
        self.assertEqual(code, 0)
        self.assertEqual(did[0], "copy --type text/plain --sensitive <$(id) `x`>")
        self.assertIn('mods = "CTRL", key = "V"', did[1])
        self.assertEqual(did[2], "copy --sensitive --type text/plain <before>")

    def test_a_terminal_pastes_with_shift(self):
        self.assertIn('mods = "CTRL SHIFT"', self.insert("paste-shift")[1][1])

    def test_a_paste_that_fails_leaves_the_text_on_the_clipboard(self):
        code, did = self.insert("paste", dispatched="no")
        self.assertEqual((code, did[-1]), (3, "copy --type text/plain <$(id) `x`>"))

    def test_typing_takes_its_pace(self):
        self.assertEqual(self.insert("type"), (0, ["wtype -d 7 - <$(id) `x`>"]))


if __name__ == "__main__":
    unittest.main()

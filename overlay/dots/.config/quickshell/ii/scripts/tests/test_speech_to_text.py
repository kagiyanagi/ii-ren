#!/usr/bin/env python3
"""The parts of scripts/speechToText that need no microphone, model or network."""
import array
import hashlib
import http.server
import importlib.util
import io
import math
import pathlib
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


if __name__ == "__main__":
    unittest.main()

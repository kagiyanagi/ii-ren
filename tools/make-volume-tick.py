#!/usr/bin/env python3
"""Make the volume tick of the bundled Android theme (assets/sounds/aosp/stereo/audio-volume-change.wav).

Android has no sound for a volume change. The theme used to borrow Effect_Tick, Android's
key click: a 5 ms burst peaking at -15 dBFS with almost nothing above 1 kHz, voiced for a
phone speaker. In earbuds it was a dull knock, and music at the same level covered it
(analysed 2026-12-13). This is a short tonal pop in its place:

- pitch: D6 (1175 Hz) with its octave, above the band where music and speech carry most of
  their energy, so they mask it less, and where the ear is more sensitive at low volume.
  It starts a little sharp and settles within the first ~15 ms, a pop rather than a beep.
- shape: a 2.5 ms raised-cosine attack and an exponential decay (the octave dies faster),
  faded to exact zero over the last 16 ms, so nothing starts or stops on a click.
- length: 80 ms. The shell's helper never cuts a tick short, so this is also the fastest
  a held key ticks.
- level: peaks at -9 dBFS, about 13 dB above Effect_Tick in RMS over 100 ms. It plays at
  the output's level, as the music does, so it shows how loud that level is.

Writes 48 kHz 16-bit stereo WAV, which every player reads and nothing re-encodes.
Usage: python3 tools/make-volume-tick.py [output path]
"""
import math
import sys
import wave
from array import array
from pathlib import Path

RATE = 48000
LENGTH = 0.080
PITCH = 1174.66  # D6
SHARP = 0.08     # starts this much above the pitch
SETTLE = 0.006   # time constant of the pitch settling
ATTACK = 0.0025
DECAY = 0.018    # time constant of the fundamental
OCTAVE, OCTAVE_DECAY = 0.35, 0.009
FADE = 0.016
PEAK_DBFS = -9.0

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else (
    Path(__file__).resolve().parent.parent
    / "dots/.config/quickshell/ii/assets/sounds/aosp/stereo/audio-volume-change.wav")

frames = round(RATE * LENGTH)
signal, phase = [], 0.0
for n in range(frames):
    t = n / RATE
    phase += 2 * math.pi * PITCH * (1 + SHARP * math.exp(-t / SETTLE)) / RATE
    attack = 0.5 - 0.5 * math.cos(math.pi * min(1.0, t / ATTACK))
    fade = 0.5 + 0.5 * math.cos(math.pi * min(1.0, max(0.0, t - (LENGTH - FADE)) / FADE))
    signal.append(attack * fade * (math.exp(-t / DECAY) * math.sin(phase)
                                   + OCTAVE * math.exp(-t / OCTAVE_DECAY) * math.sin(2 * phase)))

gain = 10 ** (PEAK_DBFS / 20) / max(abs(s) for s in signal)
pcm = array("h")
for s in signal:
    v = round(s * gain * 32767)
    pcm.extend((v, v))
with wave.open(str(OUT), "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(pcm.tobytes())
print(f"{OUT}: {frames / RATE * 1000:.0f} ms, peak {PEAK_DBFS} dBFS")

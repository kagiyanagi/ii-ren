#!/usr/bin/env python3
"""Make the bundled Android theme's volume tick (overlay/.../aosp/stereo/audio-volume-change.wav).

Android has no volume sound, and its key click (Effect_Tick) was a dull knock in earbuds
that music covered. This is a short tonal pop instead: D6 with its octave, settling from a
little sharp in ~15 ms; a 2.5 ms attack and an exponential decay faded to zero; 80 ms, the
fastest a held key ticks since the helper never cuts one short; peak -9 dBFS.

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
    / "overlay/dots/.config/quickshell/ii/assets/sounds/aosp/stereo/audio-volume-change.wav")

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

#!/usr/bin/env python3
"""Generates the probe's custom alarm sound: a two-tone siren that wobbles.

Synthesised here so the repo carries no third-party audio.
"""
import math
import struct
import wave
from pathlib import Path

RATE = 22050
SECONDS = 6
out = Path(__file__).resolve().parent.parent / "Probe/Resources/probe-siren.wav"
frames = bytearray()
phase = 0.0
for i in range(RATE * SECONDS):
    t = i / RATE
    base = 740 if int(t * 2) % 2 == 0 else 587
    phase += 2 * math.pi * (base + 25 * math.sin(2 * math.pi * 7 * t)) / RATE
    tone = math.sin(phase) + 0.4 * math.sin(3 * phase)
    frames += struct.pack("<h", int(tone / 1.4 * 0.7 * 32767))
with wave.open(str(out), "wb") as f:
    f.setnchannels(1)
    f.setsampwidth(2)
    f.setframerate(RATE)
    f.writeframes(bytes(frames))

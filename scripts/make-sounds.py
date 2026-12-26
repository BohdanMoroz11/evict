#!/usr/bin/env python3
"""Generates the terror sounds into Evict/Resources.

Synthesised here so the repo carries no third-party audio. They are meant to be hard
to ignore, not loud: the peak level stays moderate and the phone's volume decides.
"""
import math
import struct
import wave
from pathlib import Path

RATE = 22050
OUT = Path(__file__).resolve().parent.parent / "Evict/Resources"
sin, tau = math.sin, 2 * math.pi


def siren(t):
    """Two-tone siren with a nervous wobble."""
    base = 740 if int(t * 2) % 2 == 0 else 587
    return sin(tau * base * t + 3.5 * sin(tau * 7 * t)) + 0.4 * sin(tau * 3 * base * t)


def backup(t):
    """Reversing lorry whose beeps speed up, then start over."""
    u = t % 6
    beat = u * (1 + u / 4) % 1
    return (sin(tau * 1250 * t) + 0.5 * sin(tau * 2500 * t)) if beat < 0.5 else 0


def doorbell(t):
    """Someone leaning on an out-of-tune doorbell."""
    u = t % 0.9
    f = 660 if u < 0.4 else 505
    return math.exp(-3 * (u % 0.45)) * (sin(tau * f * t) + 0.7 * sin(tau * f * 1.06 * t))


def tooth(t):
    """Dentist's drill: a whine that keeps sagging and recovering."""
    phase = tau * (1500 * t + 60 * sin(tau * 0.7 * t))
    return (sin(phase) + 0.5 * sin(1.5 * phase)) * (0.7 + 0.3 * sin(tau * 31 * t))


for sound in (siren, backup, doorbell, tooth):
    samples = [sound(i / RATE) for i in range(RATE * 12)]
    peak = max(map(abs, samples))
    data = b"".join(struct.pack("<h", int(s / peak * 0.7 * 32767)) for s in samples)
    with wave.open(str(OUT / f"{sound.__name__}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data)

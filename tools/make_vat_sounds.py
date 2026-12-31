#!/usr/bin/env python3
"""Makes the vat's placeholder sounds in assets/sounds, from nothing but math, so
they're free to use. Never replaces a file that exists.  Needs: pip install numpy"""
import wave
from pathlib import Path

import numpy as np

RATE = 44100
FOLDER = Path(__file__).resolve().parents[1] / "assets/sounds"
rng = np.random.default_rng(4)


def seconds(length):
    return np.arange(int(length * RATE)) / RATE


def tone(hz):
    return np.sin(2 * np.pi * np.cumsum(hz) / RATE)


def band(noise, centre, width):
    """Keeps only the part of a sound near a (possibly moving) pitch."""
    out, low, mid = np.zeros_like(noise), 0.0, 0.0
    f = 2 * np.sin(np.pi * np.minimum(centre, 8000) / RATE)
    for i, x in enumerate(noise):
        low += f[i] * mid
        mid += f[i] * (x - low - width * mid)
        out[i] = mid
    return out


def roll():  # One bar of drum roll, getting louder. Stops dead for the squish.
    t = seconds(1.98)
    out = np.zeros_like(t)
    for hit in np.arange(0, 1.95, 1 / 16):
        s = t - hit
        out += np.where(s >= 0, np.exp(-np.maximum(s, 0) * 45) * (0.25 + 0.75 * hit / 2), 0) * rng.uniform(0.85, 1)
    return out * (rng.normal(size=t.size) * 0.5 + np.sin(2 * np.pi * 185 * t))


def squish():  # A big soft thump, then a wobbly squelch.
    t = seconds(1.3)
    thump = tone(40 + 90 * np.exp(-t * 14)) * np.exp(-t * 5) * 1.6
    centre = 500 + 350 * np.sin(2 * np.pi * 7 * t * (1 - 0.3 * t)) + 900 * np.exp(-t * 6)
    return thump + band(rng.normal(size=t.size), centre, 0.18) * np.exp(-t * 3.2) * 0.9


def pop():  # A cork.
    t = seconds(0.25)
    return tone(260 + 900 * np.minimum(t * 18, 1)) * np.exp(-t * 26) + rng.normal(size=t.size) * np.exp(-t * 180) * 0.4


def tick():
    t = seconds(0.2)
    return tone(np.full(t.size, 880.0)) * np.exp(-t * 22)


def launch():  # A whoosh with a rising slide whistle.
    t = seconds(2.8)
    rise = np.minimum(t * 12, 1) * np.exp(-t * 1.3)
    whoosh = band(rng.normal(size=t.size), 300 + 2600 * (t / 2.8), 0.6) * rise * 1.3
    whistle = tone((500 + 1500 * (t / 2.8) ** 1.4) * (1 + 0.012 * np.sin(2 * np.pi * 7 * t))) * rise * 0.35
    return (whoosh + whistle) * np.minimum((2.8 - t) * 4, 1)


for make in (roll, squish, pop, tick, launch):
    path = FOLDER / f"vat_{make.__name__}.wav"
    if path.exists():
        continue
    sound = make()
    sound = sound / np.abs(sound).max() * 0.8
    sound[-200:] *= np.linspace(1, 0, 200)
    with wave.open(str(path), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((sound * 32767).astype("<i2").tobytes())
    print("made", path.name)

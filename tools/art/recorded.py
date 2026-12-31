"""Cuts and mixes real recordings into assets/audio.

    python3 tools/art/recorded.py <folder with the unpacked sound/ of UFO: Alien Invasion 2.5>

Only files listed there as CC BY-SA 3.0 or public domain are used; see assets/CREDITS.md. (Ubuntu: package ufoai-sound.)
"""
import os
import subprocess
import sys

import numpy as np
from scipy.signal import istft, resample_poly, stft

import audio
from audio import band, circular, decay, noise, ring_room, room, save, soft, sweep, time

RATE = audio.RATE = 44100
SOURCE = sys.argv[1]
rng = np.random.default_rng(5)


def load(name):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{SOURCE}/{name}.ogg", "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").astype(float)


def trim(x, floor=0.02, before=0.004, after=None):
    """Starts right at the sound, so it lands on the frame it belongs to."""
    loud = np.abs(x) > floor * np.abs(x).max()
    start = max(0, int(np.argmax(loud) - before * RATE))
    end = len(x) - int(np.argmax(loud[::-1]))
    x = x[start:end if after is None else min(end, start + int(after * RATE))].copy()
    fade = min(len(x) // 4, int(0.03 * RATE))
    x[-fade:] *= np.linspace(1, 0, fade)
    return x


def pitch(x, ratio):
    """Lower than 1 is deeper and slower."""
    return resample_poly(x, 100, int(100 * ratio))


def mix(*layers):
    out = np.zeros(max(len(x) for x, _ in layers))
    for x, gain in layers:
        out[: len(x)] += x / np.abs(x).max() * gain
    return out


def steps():
    for i in range(4):
        # Heel, sole and a little of the street around it.
        for name, source, deep in (("stone", "stone", 0.45), ("tile", "tile", 0.30), ("wood", "wood", 0.55)):
            x = trim(load(f"footsteps/{source}{i + 1}"), after=0.34)
            t = np.arange(len(x)) / RATE
            weight = sweep(t, 120, 62, 45) * decay(t, 30)
            save(f"step_{name}{i}", room(mix((band(x, 90, 9000), 1.0), (weight, deep)), 0.35, 0.10 if name == "stone" else 0.22, 4200), 0.8, 4)
        save(f"step_wet{i}", band(trim(load(f"footsteps/splash{i + 1}"), 0.35, after=0.32), 300, 9000), 0.7, 3)


def guns():
    for name, source, deep, tail in (("shot_pistol", "bullet-pistol", 0.5, 0.9), ("shot_rifle", "bullet-sniper", 0.8, 1.6), ("shot_rocket", "rocket-human", 0.7, 1.0)):
        x = trim(load(f"weapons/{source}"))
        t = np.arange(len(x)) / RATE
        # The street answers.
        save(name, room(soft(mix((x, 1.0), (sweep(t, 160, 45, 24) * decay(t, 11), deep)), 1.6), tail, 0.32, 2600), 0.95, 4)
    x = trim(load("weapons/explosion-rocket"))
    t = np.arange(len(x)) / RATE
    save("explosion", room(soft(mix((x, 1.0), (sweep(t, 90, 26, 6) * decay(t, 2.4), 1.0)), 1.8), 2.2, 0.35, 1800), 0.97, 4)
    save("reload", trim(load("weapons/reload-pistol")), 0.7)
    save("bolt", trim(load("weapons/reload-sniper")), 0.7)
    save("pin", trim(load("weapons/grenade-pin")), 0.6)
    save("bounce", trim(load("weapons/grenade-bounce")), 0.7)
    save("empty", trim(load("ui/click3"), after=0.12), 0.5)
    save("impact", trim(load("impact/bullet-impact")), 0.7)
    save("hit_flesh", trim(load("impact/bullet-bodyimpact")), 0.8)
    save("hit_blade", trim(load("impact/knife-bodyimpact")), 0.8)
    save("swoosh", trim(load("weapons/melee-swoosh")), 0.7)
    save("swoosh_heavy", trim(pitch(load("weapons/melee-swoosh"), 0.72)), 0.8)
    save("glass", trim(load("misc/breakglass03")), 0.85, 4)
    save("door", trim(load("doors/door1-open")), 0.7)


def voices():
    save("hurt0", trim(load("soldiers/malehurt01")), 0.85)
    save("hurt1", trim(load("civilians/civmalehurt01a")), 0.85)
    save("death_man", trim(load("soldiers/maledeath03")), 0.85)
    save("scream0", room(trim(load("civilians/civfemscream01a")), 0.9, 0.3), 0.85)
    save("scream1", room(trim(load("civilians/civfemscream02a")), 0.9, 0.3), 0.85)
    # The hollow: something that used to be a voice, an octave too low, with breath over it.
    for i, source in enumerate(("aliens/ortnok/hurt3", "aliens/ortnok/hurt7", "aliens/shevaar/hurt2")):
        x = trim(pitch(load(source), 0.62))
        save(f"moan{i}", room(soft(mix((x, 1.0), (whisper(x), 0.5)), 1.3), 1.4, 0.45, 2200), 0.8)
    x = trim(pitch(load("aliens/shevaar/die1"), 0.7))
    save("shriek", room(soft(mix((x, 1.0), (trim(pitch(load("civilians/civfemscream02a"), 0.55)), 0.8)), 2.0), 1.6, 0.4), 0.95, 4)
    save("death_hollow", room(trim(pitch(load("aliens/ortnok/die2"), 0.68)), 1.2, 0.35, 2400), 0.85)


def whisper(x):
    """The same words without a voice: the spectrum stays, the pitch goes."""
    _, _, z = stft(x, RATE, nperseg=1024)
    smooth = np.apply_along_axis(lambda m: np.convolve(m, np.ones(9) / 9, "same"), 0, np.abs(z))
    out = istft(smooth * np.exp(2j * np.pi * rng.random(z.shape)), RATE, nperseg=1024)[1][: len(x)]
    return band(out, 700, 8000)


def loops():
    news = load("ambience/tv_newswav")
    n = int(14 * RATE)
    murmur = np.zeros(n)
    # Many people at once: the same speaker, cut up, higher and lower.
    for k in range(26):
        voice = pitch(news, rng.uniform(0.78, 1.45))
        long = min(len(voice), int(rng.uniform(1.6, 4.0) * RATE))
        start = rng.integers(0, len(voice) - long + 1)
        cut = voice[start:start + long] * np.hanning(long) ** 0.4
        np.add.at(murmur, (rng.integers(0, n) + np.arange(long)) % n, cut * rng.uniform(0.3, 1.0))
    murmur = ring_room(np.fft.irfft(np.fft.rfft(murmur) * bell(n, 380, 1.1), n), 1.2, 2.0)
    save("crowd", murmur, 0.6, 3)
    ghost = np.zeros(n)
    voice = whisper(pitch(news, 0.8))
    for k in range(9):
        long = min(len(voice), int(rng.uniform(1.2, 3.0) * RATE))
        start = rng.integers(0, len(voice) - long + 1)
        np.add.at(ghost, (rng.integers(0, n) + np.arange(long)) % n, (voice[start:start + long] * np.hanning(long))[::1 if k % 2 else -1])
    save("whispers", ring_room(ghost, 1.6, 3.5), 0.6, 3)
    # The dead hour: a building-sized breath, metal far away, no traffic.
    hush = circular([(48, 0.35, 2, 1.0), (72, 0.2, 3, 0.7), (210, 0.25, 1, 0.22), (1900, 0.5, 2, 0.03)], 18)
    t = time(18)
    for f, turns in ((58.27, 1), (61.74, 2), (87.31, 3)):
        hush = hush + 0.6 * np.sin(2 * np.pi * round(f * 18) / 18 * t) * (0.5 + 0.5 * np.sin(2 * np.pi * turns * t / 18))
    save("deadhour", ring_room(hush, 0.8, 4.0), 0.6, 3)
    t = time(6.0)
    tone = 640 + 340 * np.sin(2 * np.pi * t / 3.0 - np.pi / 2)
    wail = np.sin(2 * np.pi * np.cumsum(tone) / RATE)
    save("siren", ring_room(band(soft(wail, 2.5), 350, 2600), 0.9, 2.5), 0.7, 2)


def bell(n, centre, width):
    freq = np.maximum(np.fft.rfftfreq(n, 1 / RATE), 1)
    return np.exp(-(np.log(freq / centre) / width) ** 2)


def clock():
    t = time(0.5)
    save("page", band(noise(0.5), 1800, 8000) * (np.abs(band(noise(0.5), 0, 30)) * 20) * np.sin(np.pi * t / 0.5), 0.4, 2)
    # A great bell for three o'clock, and the tick of the watch.
    t = time(6.0)
    bell_tone = sum(np.sin(2 * np.pi * 98 * r * t + p) * np.exp(-t * d) * g for r, d, g, p in ((0.5, 0.5, 1.0, 0), (1, 0.7, 0.9, 1), (1.19, 0.9, 0.7, 2), (1.5, 1.2, 0.5, 3), (2.0, 1.1, 0.6, 1), (2.52, 1.9, 0.4, 2), (3.01, 2.6, 0.25, 0), (4.2, 4.0, 0.2, 1)))
    save("toll", room(soft(bell_tone * np.clip(t / 0.003, 0, 1) + band(noise(6.0), 500, 3000) * decay(t, 40) * 1.2, 1.2), 3.0, 0.5, 2600), 0.95, 4)
    t = time(0.09)
    save("tick", sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, d in ((2350, 90), (3900, 130), (6100, 200))) + band(noise(0.09), 2000, 9000) * decay(t, 260), 0.5, 3)
    t = time(3.2)
    chime = sum(np.sin(2 * np.pi * f * t) * decay(np.maximum(t - s, 0), 2.2, 0.002) * (t > s) for f, s in ((1661.2, 0.0), (1318.5, 0.35), (1479.9, 0.7), (987.8, 1.05)))
    save("chime", room(chime, 2.0, 0.5), 0.7, 3)


if __name__ == "__main__":
    for part in (steps, guns, voices, loops, clock) if len(sys.argv) < 3 else [globals()[sys.argv[2]]]:
        part()

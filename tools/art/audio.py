"""Synthesises every sound and the music into assets/audio (Ogg Vorbis, through ffmpeg).

Nothing is sampled: impacts are filtered noise and decaying modes, and loops are written into circular buffers so their ends join without a click.
"""
import os
import subprocess
import wave

import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve

RATE = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio")
rng = np.random.default_rng(11)


def time(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def noise(seconds):
    return rng.standard_normal(int(seconds * RATE))


def band(x, low, high, order=2):
    top = RATE / 2 * 0.98
    if low <= 0:
        return sosfilt(butter(order, min(high, top), "low", fs=RATE, output="sos"), x)
    if high >= top:
        return sosfilt(butter(order, low, "high", fs=RATE, output="sos"), x)
    return sosfilt(butter(order, [low, high], "band", fs=RATE, output="sos"), x)


def decay(t, rate, attack=0.002):
    return np.exp(-t * rate) * np.clip(t / attack, 0, 1)


def sweep(t, start, end, rate):
    """A sine gliding from start to end Hz."""
    return np.sin(2 * np.pi * np.cumsum(end + (start - end) * np.exp(-t * rate)) / RATE)


def modes(t, base, ratios, rate, spread=0.4):
    out = np.zeros_like(t)
    for i, ratio in enumerate(ratios):
        out += np.sin(2 * np.pi * base * ratio * t + rng.uniform(0, 6)) * np.exp(-t * rate * (1 + spread * i)) / (1 + 0.45 * i)
    return out


def room(x, seconds=1.2, wet=0.25, dark=3200):
    tail = noise(seconds) * np.exp(-time(seconds) * 5.0 / seconds)
    tail = band(tail, 120, dark)
    tail /= np.sqrt((tail ** 2).sum())
    padded = np.concatenate([x, np.zeros(int(seconds * RATE))])
    return padded + wet * fftconvolve(padded, tail)[: len(padded)] * 1.6


def ring_room(x, wet=0.3, seconds=2.5):
    """The same, wrapped round the ends of a loop."""
    tail = noise(seconds) * np.exp(-time(seconds) * 5.0 / seconds)
    tail = band(tail, 100, 3000)
    tail /= np.sqrt((tail ** 2).sum())
    wide = np.zeros(len(x))
    wide[: min(len(tail), len(x))] = tail[: len(x)]
    return x + wet * np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(wide), len(x)) * 1.6


def soft(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


def save(name, x, peak=0.9, quality=3):
    x = np.asarray(x, float)
    x = x / (np.abs(x).max() + 1e-9) * peak
    os.makedirs(OUT, exist_ok=True)
    raw = os.path.join(OUT, name + ".wav")
    with wave.open(raw, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-c:a", "libvorbis", "-q:a", str(quality), "-map_metadata", "-1",
                    os.path.join(OUT, name + ".ogg")], check=True)
    os.remove(raw)
    print(f"{name:14s} {len(x) / RATE:5.1f}s")


def throat(seconds, pitch, formants, rough=0.5, glide=0.0):
    t = time(seconds)
    phase = np.cumsum(pitch * (1 + 0.6 * band(noise(seconds), 0, 18) + glide * t / seconds)) / RATE
    buzz = ((phase % 1.0) - 0.5) * (1 + rough * np.sin(np.pi * phase))
    source = buzz + noise(seconds) * 0.35 * (0.4 + 0.6 * np.abs(np.sin(np.pi * phase)))
    return sum(band(source, f * 0.82, f * 1.2) * g for f, g in formants)


# --- Music ---------------------------------------------------------------------------

class Loop:
    def __init__(self, bpm, bars, beats=4):
        self.beat = 60 / bpm
        self.length = int(bars * beats * self.beat * RATE)
        self.data = np.zeros(self.length)

    def add(self, at_beat, sound, gain=1.0):
        start = int(at_beat * self.beat * RATE)
        index = (start + np.arange(len(sound))) % self.length
        np.add.at(self.data, index, sound * gain)

    def pad(self, frequency, gain, colour=(1, 0.5, 0.33, 0.2, 0.12), breath=0.12, swell=1, phase=0.0):
        """A held note whose pitch fits the loop a whole number of times."""
        seconds = self.length / RATE
        t = np.arange(self.length) / RATE
        out = np.zeros(self.length)
        for i, strength in enumerate(colour):
            for detune in (-0.0035, 0.0, 0.004):
                turns = round(frequency * (i + 1) * (1 + detune) * seconds)
                out += strength * np.sin(2 * np.pi * turns * t / seconds + rng.uniform(0, 6))
        out *= 0.55 + 0.45 * np.sin(2 * np.pi * (swell * t / seconds + phase))
        self.data += gain * out


def kick():
    t = time(0.6)
    return soft(sweep(t, 190, 44, 32) * decay(t, 7) * 1.6 + band(noise(0.6), 1500, 6000) * decay(t, 160) * 0.3, 1.6)


def pulse(note, seconds, bite=1.0):
    """A dark synthesiser note whose filter snaps shut."""
    t = time(seconds)
    saw = sum(((note * d * t) % 1.0) - 0.5 for d in (0.995, 1.0, 1.006))
    return (band(saw, 0, 380) + band(saw, 380, 2200) * np.exp(-t * 16) * bite) * decay(t, 4.5 / seconds, 0.004)


def circular(centres, seconds):
    """Coloured noise that loops, because it is made in the frequency domain."""
    n = int(seconds * RATE)
    freq = np.maximum(np.fft.rfftfreq(n, 1 / RATE), 1)
    out = np.zeros(n)
    for centre, width, turns, gain in centres:
        shape = np.exp(-(np.log(freq / centre) / width) ** 2) / np.sqrt(freq)
        layer = np.fft.irfft(shape * np.exp(2j * np.pi * rng.random(len(freq))), n)
        out += gain * layer / layer.std() * (0.7 + 0.3 * np.sin(2 * np.pi * turns * np.arange(n) / n + turns))
    return out


def music():
    # Unseen: a clock, a low drone and one lonely note.
    quiet = Loop(60, 8)
    quiet.pad(49.0, 0.5)
    quiet.pad(73.4, 0.26, swell=2, phase=0.3)
    quiet.pad(77.8, 0.07, swell=3, phase=0.6)
    for beat in range(32):
        t = time(0.06)
        quiet.add(beat, band(noise(0.06), 2200, 7000) * decay(t, 130), 0.10 if beat % 2 else 0.16)
    for beat, note in [(3, 293.7), (11, 277.2), (19, 233.1), (27, 220.0)]:
        t = time(4.0)
        quiet.add(beat, modes(t, note, [1, 2.01, 3.02], 1.3) * np.clip(t / 0.01, 0, 1), 0.13)
    save("music_quiet", ring_room(quiet.data, 0.9, 4.0), 0.5)
    # Hunted: they know roughly where you are.
    hunt = Loop(108, 8)
    chase = Loop(140, 16)
    line = [36.7, 36.7, 43.7, 36.7, 38.9, 36.7, 36.7, 34.6]
    for bar in range(8):
        for step in range(8):
            hunt.add(bar * 4 + step / 2, pulse(line[(step + bar) % 8] * 2, 0.26, 0.6), 0.55)
        hunt.add(bar * 4, kick(), 0.8)
        hunt.add(bar * 4 + 2.5, kick(), 0.55)
    hunt.pad(73.4, 0.12, swell=2)
    hunt.pad(77.8, 0.06, swell=1)
    save("music_hunt", ring_room(hunt.data, 0.3), 0.65)
    # Chased: run.
    for bar in range(16):
        for step in range(16):
            chase.add(bar * 4 + step / 4, pulse(line[(step // 2 + bar) % 8] * (4 if step % 4 == 3 else 2), 0.13, 1.4), 0.60)
        for beat in range(4):
            chase.add(bar * 4 + beat, kick(), 1.0)
            t = time(0.09)
            chase.add(bar * 4 + beat + 0.5, band(noise(0.09), 6000, 13000) * decay(t, 55), 0.28)
        for beat in (1, 3):
            t = time(0.24)
            chase.add(bar * 4 + beat, band(noise(0.24), 900, 6500) * decay(t, 22) + sweep(t, 330, 170, 40) * decay(t, 20), 0.45)
        if bar % 4 == 3:
            t = time(1.7)
            chase.add(bar * 4, band(noise(1.7), 800, 5000) * (t / 1.7) ** 2, 0.25)
    for bar, note in [(0, 146.8), (4, 155.6), (8, 174.6), (12, 155.6)]:
        t = time(6.4)
        horn = sum(np.sin(2 * np.pi * note * k * t + 0.4 * np.sin(2 * np.pi * 5 * t)) / k ** 1.3 for k in range(1, 8))
        chase.add(bar * 4, horn * np.sin(np.pi * t / 6.4) ** 0.8, 0.13)
    save("music_chase", soft(ring_room(chase.data, 0.2), 0.7), 0.8)
    # The city at night: traffic far away.
    hum = circular([(90, 0.6, 2, 1.0), (260, 0.5, 3, 0.45), (900, 0.5, 5, 0.10)], 16)
    save("city", hum, 0.5, 2)
    rain = circular([(3200, 0.9, 1, 1.0), (900, 0.5, 2, 0.3)], 8)
    save("rain", rain, 0.4, 2)
    beat = time(0.8)
    late = np.maximum(beat - 0.22, 0)
    save("heart", sweep(beat, 80, 42, 30) * decay(beat, 15, 0.008) + 0.7 * sweep(late, 70, 40, 30) * decay(late, 16, 0.008), 0.9, 2)


def effects():
    for i in range(3):
        t = time(0.2)
        slap = band(noise(0.2), 700 + 200 * i, 4200) * decay(t, 48) + band(noise(0.2), 70, 300) * decay(t, 32) * 1.1
        splash = band(noise(0.2), 2500, 8000) * decay(t, 26, 0.02) * 0.25
        save(f"step{i}", slap + splash, 0.7, 2)
    for name, seconds, low, high in [("swoosh", 0.26, 500, 2600), ("swoosh_heavy", 0.42, 220, 1500)]:
        t = time(seconds)
        shape = np.sin(np.pi * (t / seconds) ** 1.6) ** 2.2
        save(name, band(noise(seconds), low, high) * shape, 0.8)
    t = time(0.35)
    save("hit", soft(band(noise(0.35), 300, 2200) * decay(t, 34) * 1.6 + sweep(t, 200, 62, 38) * decay(t, 15) * 1.4, 2.0))
    t = time(0.6)
    save("hit_heavy", room(soft(band(noise(0.6), 220, 2600) * decay(t, 17) * 1.4 + sweep(t, 210, 42, 20) * decay(t, 8) * 1.9, 2.2), 0.6, 0.15))
    grunt = throat(0.34, 122, [(560, 1.0), (1050, 0.6), (2500, 0.2)], 0.4, -0.35)
    save("hurt", grunt * np.sin(np.pi * np.linspace(0, 1, len(grunt)) ** 0.6))
    t = time(0.3)
    save("thud", sweep(t, 150, 62, 40) * decay(t, 17) + band(noise(0.3), 200, 900) * decay(t, 40) * 0.5)
    t = time(0.07)
    save("click", band(noise(0.07), 1400, 6000) * decay(t, 90) + sweep(t, 700, 380, 60) * decay(t, 60) * 0.6, 0.5, 2)
    t = time(1.0)
    lid = modes(t, 118, [1, 1.7, 2.6, 3.9, 5.2], 7) * 0.8 + band(noise(1.0), 300, 3000) * decay(t, 20) + band(noise(1.0), 900, 2600) * np.sin(np.pi * np.clip(t / 0.35, 0, 1)) * 0.25
    save("lid", room(lid, 0.7, 0.2), 0.8)
    # The reveal: a rising two-tone alarm over a boom.
    t = time(3.4)
    tone = np.where((t * 2.4) % 1 < 0.5, 622.0, 466.0)
    alarm = band(np.sign(np.sin(2 * np.pi * np.cumsum(tone) / RATE)), 200, 2600) * np.clip((3.0 - t) * 3, 0, 1)
    save("reveal", room(soft(alarm * 0.55 + sweep(t, 110, 30, 5) * decay(t, 1.8) * 2.0, 1.6), 1.6, 0.4), 0.9)
    t = time(0.12)
    save("beep", np.sin(2 * np.pi * 1480 * t) * np.sin(np.pi * t / 0.12) ** 0.5, 0.5, 2)
    t = time(0.9)
    talk = throat(0.9, 105, [(620, 1.0), (1300, 0.8), (2300, 0.5)], 0.6) * (0.4 + 0.6 * np.sign(np.sin(2 * np.pi * 4.7 * t)) * np.sin(2 * np.pi * 2.1 * t))
    static = band(noise(0.9), 1200, 3200) * (0.25 + (t < 0.05) + (t > 0.84))
    save("radio", soft(band(talk, 500, 2800) * 3 + static * 0.5, 2.0) * np.clip((0.9 - t) * 40, 0, 1), 0.6, 2)
    t = time(1.6)
    chord = sum(np.sin(2 * np.pi * f * t) * decay(np.maximum(t - d, 0), 3.2, 0.004) * (t > d) for f, d in ((523.3, 0.0), (659.3, 0.09), (784.0, 0.18), (1046.5, 0.27)))
    save("cash", room(chord, 1.0, 0.25), 0.6)
    t = time(1.2)
    warm = sum(np.sin(2 * np.pi * f * t) for f in (293.7, 440, 587.3)) * np.clip(t * 6, 0, 1) * np.exp(-t * 3.5)
    save("heal", room(warm + band(noise(1.2), 1500, 6000) * decay(t, 18) * 0.5, 0.8, 0.3), 0.6)
    t = time(5.0)
    roll = band(noise(5.0), 25, 170) * np.exp(-t * 0.9) * (0.55 + 0.45 * np.interp(t, np.linspace(0, 5, 26), rng.random(26)))
    crack = band(noise(5.0), 300, 5000) * decay(t, 11) * 0.35
    save("thunder", soft(roll * 2.4 + crack, 1.4), 0.9, 2)
    t = time(2.6)
    save("caught", room(soft(sweep(t, 90, 26, 3) * decay(t, 1.5) * 2 + modes(t, 73.4, [1, 1.06, 1.5, 2.02], 1.2), 1.6), 2.0, 0.4))


if __name__ == "__main__":
    effects()
    music()

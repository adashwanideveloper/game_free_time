"""Generates the tileable PBR materials (albedo, normal, AO/roughness/metal) in assets/textures.

    python3 tools/art/textures.py            # everything
    python3 tools/art/textures.py rock mud   # only these
"""
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

N = 1024
OUT = os.path.join(os.path.dirname(__file__), "../../assets/textures")
Y, X = np.mgrid[0:N, 0:N] / N


# --- Building blocks (all of them wrap at the edges) ----------------------------------

def spectral(seed, beta=2.0, low=1, high=N, stretch=(1.0, 1.0)):
    """Fractal noise in 0..1. A larger beta is smoother; a small first stretch value makes streaks along v."""
    rng = np.random.default_rng(seed)
    fy = np.fft.fftfreq(N)[:, None] * N * stretch[1]
    fx = np.fft.fftfreq(N)[None, :] * N * stretch[0]
    f = np.hypot(fy, fx)
    f[0, 0] = 1
    amplitude = f ** (-beta / 2) * (f >= low) * np.exp(-(f / high) ** 2)
    amplitude[0, 0] = 0
    noise = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * amplitude).real
    noise = noise / noise.std()
    return np.clip(noise * 0.18 + 0.5, 0, 1)


def warp(image, amount, seed, beta=3.0):
    dy = (spectral(seed, beta) - 0.5) * amount * N
    dx = (spectral(seed + 1, beta) - 0.5) * amount * N
    return ndimage.map_coordinates(image, [Y * N + dy, X * N + dx], order=1, mode="wrap")


def worley(points, warp_by=0.0, seed=0, k=2, aspect=1.0):
    """Distances to the nearest k points, and which point is nearest."""
    y, x = Y.copy(), X.copy()
    if warp_by:
        y = y + (spectral(seed + 50, 2.6) - 0.5) * warp_by
        x = x + (spectral(seed + 51, 2.6) - 0.5) * warp_by
    tree = cKDTree(np.mod(points * [1, aspect], [1, aspect]), boxsize=[1, aspect])
    distance, index = tree.query(np.stack([np.mod(y, 1), np.mod(x, 1) * aspect], -1).reshape(-1, 2) % [1, aspect], k=k)
    return distance.reshape(N, N, k), index.reshape(N, N, k)


def relaxed(count, seed, rounds=6):
    """Evenly spread random points."""
    rng = np.random.default_rng(seed)
    points = rng.random((count, 2))
    samples = rng.random((count * 60, 2))
    for _ in range(rounds):
        _, owner = cKDTree(points, boxsize=1).query(samples)
        delta = (samples - points[owner] + 0.5) % 1 - 0.5
        shift = np.stack([np.bincount(owner, delta[:, i], count) for i in (0, 1)], 1)
        points = (points + shift / np.maximum(1, np.bincount(owner, minlength=count))[:, None]) % 1
    return points


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ridge(seed, beta=2.2, low=1, high=N, stretch=(1, 1)):
    return 1 - np.abs(spectral(seed, beta, low, high, stretch) * 2 - 1)


def blur(image, sigma):
    return ndimage.gaussian_filter(image, sigma, mode="wrap")


def ramp(value, *stops):
    """Colour ramp: (position, 'rrggbb') pairs."""
    at = [s[0] for s in stops]
    rgb = [[int(s[1][i:i + 2], 16) / 255 for i in (0, 2, 4)] for s in stops]
    return np.stack([np.interp(value, at, [c[i] for c in rgb]) for i in range(3)], -1)


def mix(a, b, t):
    t = np.asarray(t)
    return a * (1 - t[..., None]) + b * t[..., None]


def rgb(code):
    return np.ones((N, N, 3)) * [int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)]


def save(name, albedo, height, rough, strength=6.0, metal=0.0, ao=1.0):
    os.makedirs(OUT, exist_ok=True)
    relief = blur(height, 1.3) * 0.72 + height * 0.28  # large shapes first, a little grit on top
    dx = (np.roll(relief, -1, 1) - np.roll(relief, 1, 1)) * strength * N / 256
    dy = (np.roll(relief, -1, 0) - np.roll(relief, 1, 0)) * strength * N / 256
    normal = np.stack([-dx * 4, dy * 4, np.ones_like(dx)], -1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    cavity = np.clip(1 - np.maximum(0, blur(height, 12) - height) * ao * 5, 0.15, 1) * \
        np.clip(1 - np.maximum(0, blur(height, 3) - height) * ao * 6, 0.35, 1)
    albedo = np.clip(albedo * (0.45 + 0.55 * cavity[..., None]), 0, 1)
    orm = np.stack([cavity, np.clip(rough, 0.04, 1) * np.ones((N, N)), np.ones((N, N)) * metal], -1)
    for suffix, image, quality in (("a", albedo, 90), ("n", normal * 0.5 + 0.5, 92), ("r", orm, 86)):
        Image.fromarray((np.clip(image, 0, 1) * 255 + 0.5).astype(np.uint8)).save(
            f"{OUT}/{name}_{suffix}.webp", quality=quality, method=5)
    print(name)


# --- Materials ------------------------------------------------------------------------


def iron():
    dents = spectral(111, 2.2, 4)
    fine = spectral(112, 1.1, 8)
    rust = smooth(0.52, 0.68, spectral(113, 2.0) * 0.8 + fine * 0.2)
    scratch = smooth(0.9, 0.99, ridge(114, 1.6, 12, stretch=(0.06, 1.0)))
    albedo = mix(ramp(fine, (0.2, "3a3b3f"), (0.8, "6d6f74")), rgb("a5a8ad"), scratch * 0.6 * (1 - rust))
    albedo = mix(albedo, ramp(fine, (0.2, "2c1710"), (0.8, "6a3a20")), rust)
    save("iron", albedo, dents * 0.4 + fine * 0.12 + rust * fine * 0.25 - scratch * 0.04, 0.42 + 0.45 * rust + 0.12 * fine, 4, metal=0.85 * (1 - rust))


def paint():
    """Old bus paint in neutral grey, tinted per panel in the shader, with rust showing through."""
    fine, base = spectral(121, 1.2, 6), spectral(122, 2.4)
    streak = spectral(123, 2.2, 3, stretch=(0.07, 1.0))
    chipped = smooth(0.60, 0.64, spectral(124, 1.9, 3) * 0.65 + streak * 0.35)
    albedo = ramp(base * 0.5 + streak * 0.5, (0.2, "8a8a8a"), (0.8, "d8d8d8"))
    albedo = mix(albedo, ramp(fine, (0.2, "2b150d"), (0.8, "7a4221")), chipped)
    albedo *= (1 - 0.5 * smooth(0.55, 0.75, streak))[..., None]
    save("paint", albedo, (1 - chipped) * 0.3 + chipped * fine * 0.25 + base * 0.1, 0.38 + 0.5 * chipped + 0.15 * streak, 3)


def leather():
    d, _ = worley(relaxed(2600, 131, 2), 0.02, 131)
    pore = np.clip((d[..., 1] - d[..., 0]) * 70, 0, 1)
    crease = warp(ridge(133, 2.0, 3), 0.05, 134) ** 4
    wear = spectral(135, 2.2)
    albedo = ramp(wear * 0.7 + pore * 0.2 + crease * 0.1, (0.2, "1d130d"), (0.5, "3f2a1c"), (0.85, "6e4d34"))
    save("leather", albedo, pore * 0.25 + wear * 0.3 - crease * 0.2, 0.62 - 0.18 * wear + 0.1 * crease, 3)


def cloth():
    threads = 128
    u, v = X * threads, Y * threads
    over = (np.floor(u) + np.floor(v)) % 2
    warp_t, weft_t = np.sin(np.pi * (u % 1)), np.sin(np.pi * (v % 1))
    weave = np.where(over > 0, warp_t, weft_t)
    wear, fuzz = spectral(141, 2.4), spectral(142, 0.8, 20)
    albedo = ramp(wear * 0.6 + weave * 0.25 + fuzz * 0.2, (0.2, "6a6a6a"), (0.6, "a5a5a5"), (1, "d8d8d8"))
    save("cloth", albedo, weave * 0.16 + wear * 0.35 + fuzz * 0.08, 0.95, 3)


def noise():
    """Three soft fractal noises for the shaders, evenly spread over 0..1."""
    layers = []
    for seed, beta, low in ((61, 2.6, 2), (62, 2.0, 2), (63, 1.6, 4)):
        layer = spectral(seed, beta, low, 200)
        layers.append(np.clip((layer - 0.5) * 1.35 + 0.5, 0, 1))
    Image.fromarray((np.stack(layers, -1) * 255).astype(np.uint8)).resize((512, 512)).save(f"{OUT}/noise.webp", quality=95)
    print("noise")


ALL = [noise, brick, concrete, asphalt, paving, plaster, iron, paint, leather, cloth]

if __name__ == "__main__":
    wanted = sys.argv[1:]
    with ProcessPoolExecutor(4) as pool:
        for job in [pool.submit(f) for f in ALL if not wanted or f.__name__ in wanted]:
            job.result()

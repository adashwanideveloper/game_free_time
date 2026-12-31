"""Builds the cast in modern clothes, and the street models.

    python3 tools/art/people.py [runner agent brute car van dumpster skin]
"""
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image
from scipy import ndimage

from human import BASE, ROOT, SKELETON, Human, normals, write_glb
from pieces import (Piece, ball, band, box, fbm3, grid, lathe, noise3, occlusion, shell, strap, surfaces, tube, tufts)

MACRO = "macrodetails/"
BOTH = lambda name, amount: {name.format(s=s): amount for s in "lr"}
smoothstep = lambda a, b, x: np.clip((x - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((x - a) / (b - a), 0, 1))


def finish(folder, name, pieces, reach=0.3):
    occlusion(pieces, reach=reach)
    skinned = pieces[0].w is not None
    data = surfaces(pieces, skinned)
    os.makedirs(f"{ROOT}/assets/{folder}", exist_ok=True)
    write_glb(f"{ROOT}/assets/{folder}/{name}.glb", data, skinned)
    print(name, sum(len(s["tri"]) for s in data.values()), "triangles")


def bare(human, mask, color=(1, 1, 1)):
    """The visible skin, with the shared skin texture's own UVs."""
    pick = mask[human.f].all(1)
    used, f = np.unique(human.f[pick], return_inverse=True)
    piece = Piece("skin", human.v[used], f.reshape(-1, 4), human.uv[human.fuv[pick]], human.w[used], color)
    piece.n = human.n[used]
    return piece


def eyes(human, white=(0.75, 0.72, 0.68), iris=(0.16, 0.22, 0.25), material="eye"):
    made = []
    for group in ("helper-l-eye", "helper-r-eye"):
        f, fuv = human.group(group)
        used, index = np.unique(f, return_inverse=True)
        v = human.v[used]
        forward = v[:, 2] - v[:, 2].max()
        middle = v[forward > -0.002].mean(0)
        away = np.linalg.norm(v[:, :2] - middle[:2], axis=1)
        color = np.where((away < 0.0055)[:, None], iris, white) * np.where(away < 0.002, 0.1, 1)[:, None]
        made.append(Piece(material, v, index.reshape(-1, 4), human.uv[fuv], human.w[used], color))
    return made


def skirt(human, material, color, top=1.02, bottom=0.60, flare=0.07, gap=0.35, torn=0.05, seed=2, tiles=(7, 2), pull=0.75):
    """A split tunic skirt. Each half follows its own thigh."""
    rng = np.random.default_rng(seed)
    columns, rows = 72, 14
    a = np.linspace(0, 2 * np.pi, columns, endpoint=False)
    ragged = ndimage.gaussian_filter1d(rng.normal(0, 1, columns), 0.8, mode="wrap") * torn
    slit = np.exp(-((np.abs(np.sin(a)) - 1) / 0.03) ** 2) * gap
    rings = []
    for t in np.linspace(0, 1, rows):
        wide, deep = 0.168 + flare * t, 0.128 + flare * 1.05 * t
        fold = 0.010 * np.sin(a * 11 + 0.7) * t + 0.006 * np.sin(a * 23) * t
        y = top - t * (top - bottom) * (1 - slit * 0.6) + ragged * t ** 2
        rings.append(np.stack([np.cos(a) * (wide + fold), y, np.sin(a) * (deep + fold) - 0.008], -1))
    piece = grid(material, np.array(rings), tiles, True, color)
    share = smoothstep(top, bottom, piece.v[:, 1]) ** 0.8 * pull
    left = smoothstep(-0.05, 0.05, piece.v[:, 0])
    piece.w = np.zeros((len(piece.v), len(SKELETON.names)))
    piece.w[:, SKELETON.index["pelvis"]] = 1 - share
    piece.w[:, SKELETON.index["thigh_l"]] = share * left
    piece.w[:, SKELETON.index["thigh_r"]] = share * (1 - left)
    piece.sway = 0.35 * smoothstep(top, bottom, piece.v[:, 1])
    return piece


def boot_foot(human, side, color, grow=0.012):
    """A shoe lofted round the foot from heel to toe, so no toes show through."""
    name = "l" if side > 0 else "r"
    v = human.v[np.unique(human.f)]
    w = human.bone(f"foot_{name}", f"ball_{name}")[np.unique(human.f)]
    foot = v[(w > 0.35) & (v[:, 1] < 0.17)]
    z0, z1 = foot[:, 2].min() - grow, foot[:, 2].max() + grow
    rings = []
    a = np.linspace(0, 2 * np.pi, 18, endpoint=False)
    for t in np.linspace(0, 1, 15):
        z = z0 + (z1 - z0) * t
        near = foot[np.abs(foot[:, 2] - np.clip(z, z0 + 0.02, z1 - 0.03)) < 0.02]
        round_off = np.sqrt(np.clip(1 - (abs(t - 0.5) * 2) ** 5, 0, 1))
        half = (np.ptp(near[:, 0]) / 2 + grow) * max(round_off, 0.02)
        middle = (near[:, 0].min() + near[:, 0].max()) / 2
        top = (near[:, 1].max() + grow) * (0.45 + 0.55 * round_off)
        c, q = np.cos(a), np.sin(a)
        rings.append(np.stack([middle + np.sign(c) * np.abs(c) ** 0.75 * half,
                               np.maximum(top / 2 + np.sign(q) * np.abs(q) ** 0.75 * top / 2, 0.003), np.full(18, z)], -1))
    upper = grid("leather", np.array(rings), (3, 5), True, color).follow(human)
    sole = [r * [1, 0, 1] + [0, 0, 0] + np.stack([(r[:, 0] - r[:, 0].mean()) * 0.07, np.where(np.sin(a) > 0, 0.020, 0.0), a * 0], -1) for r in rings]
    return [upper, grid("leather", np.array(sole), (3, 5), True, np.array(color) * 0.4).follow(human)]


def lip_mask(human):
    delta = np.linalg.norm(BASE.target("mouth/mouth-lowerlip-volume-incr"), axis=1) + np.linalg.norm(BASE.target("mouth/mouth-upperlip-volume-incr"), axis=1)
    return delta / delta.max()


# --- Clothes -------------------------------------------------------------------------------

def shoes(human, color, sole=(0.4, 0.4, 0.4)):
    made = []
    for side in (1, -1):
        upper, under = boot_foot(human, side, color, 0.010)
        under.color = np.ones((len(under.v), 3)) * np.asarray(sole)
        made += [upper, under]
    return made


def trousers(human, color, tiles=7, wrinkle=0.009):
    leg, y = human.bone("thigh", "calf", "foot", "pelvis"), human.v[:, 1]
    return shell(human, (leg > 0.45) & (y > 0.085) & (y < 1.06), 0.013 + 0.010 * smoothstep(0.5, 0.1, y), "cloth", color, smooth=9,
                 wrinkle=wrinkle, frequency=11, tiles=tiles)


def top(human, material, color, offset, low, sleeves=0.70, wrinkle=0.010, smooth=14, neck=1.50, tiles=7):
    """A jacket or a sweater, down to `low` and out to `sleeves`."""
    y, x = human.v[:, 1], np.abs(human.v[:, 0])
    on = (human.bone("spine", "clavicle", "pelvis", "upperarm", "lowerarm", "neck", *(("thigh",) if low < 0.88 else ())) > 0.5) & (x < sleeves) & (y > low) & (y < neck)
    return shell(human, on, offset, material, color, smooth=smooth, wrinkle=wrinkle, frequency=8, tiles=tiles)


def scalp(human, color, length=0.03, count=2600, seed=3, low=0.0, fall=0.45):
    """Short hair: a tinted cap with locks growing from it."""
    v = human.v
    body = np.isin(np.arange(len(v)), np.unique(human.f))
    top_of = v[body][:, 1].max()
    z = SKELETON.at["Head"][2]
    line = top_of - 0.075 - 0.085 * smoothstep(0.05, -0.05, v[:, 2] - z) - low
    ears = (np.abs(v[:, 0]) > 0.072) & (v[:, 1] < top_of - 0.10)
    mask = body & (human.bone("Head") > 0.8) & (v[:, 1] > line) & ~ears
    cap = shell(human, mask, 0.004, "hair", np.asarray(color) * 0.5, smooth=2, tiles=4, thickness=0.004)
    pick = mask & body
    hair = tufts(v[pick], human.n[pick], human.w[pick], count, length, 0.010, seed, fall=fall, lift=0.8, material="hair",
                 root=np.asarray(color) * 0.6, tip=np.asarray(color) * 1.5, segments=2)
    return [cap, hair]


def collar(human, material, color, y0, y1, r0, r1, front=0.0):
    a = np.linspace(0, 2 * np.pi, 36, endpoint=False)
    centre = SKELETON.at["neck_01"]
    rings = []
    for t in np.linspace(0, 1, 7):
        r = r0 + (r1 - r0) * t + 0.012 * np.sin(np.pi * t)
        rings.append(np.stack([np.cos(a) * r, y0 + (y1 - y0) * t - front * np.maximum(0, np.sin(a)) ** 4 * (1 - t * 0.3),
                               centre[2] + 0.012 + np.sin(a) * r * 1.05], -1))
    rings += [r * [0.94, 1, 0.94] + [0, -0.012, 0.0] for r in rings[::-1][:3]]
    return grid(material, np.array(rings), (5, 1), True, color).follow(human)


# --- The runner ------------------------------------------------------------------------------

def runner():
    human = Human({MACRO + "caucasian-male-young": 0.55, MACRO + "asian-male-young": 0.45,
                   MACRO + "universal-male-young-averagemuscle-averageweight": 1.0,
                   **BOTH("armslegs/{s}-upperarm-shoulder-muscle-incr", 0.3), "torso/torso-vshape-incr": 0.25}, girth=1.05)
    arm = human.bone("lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky")
    x = np.abs(human.v[:, 0])
    hoodie, zipper = np.array([0.105, 0.108, 0.098]), (0.55, 0.55, 0.58)
    skin = bare(human, ((arm > 0.4) & (x > 0.60)) | (human.bone("Head", "neck") > 0.35), (0.86, 0.72, 0.62))
    jacket = top(human, "cloth", hoodie, 0.024, 0.93, 0.715, 0.012)
    pieces = [skin, *eyes(human, iris=(0.10, 0.06, 0.03)), trousers(human, (0.060, 0.068, 0.088)), jacket, *shoes(human, (0.16, 0.13, 0.10), (0.30, 0.29, 0.27))]
    pieces.append(band([jacket], 1, 0.955, 0.06, 0.002, "cloth", hoodie * 0.75, (0, 0), within=0.3, tiles=20).follow(human))
    surface = (jacket.v, jacket.solve_normals())
    pieces.append(strap(surface, [(0, 1.46, 0.10), (0, 1.30, 0.17), (0, 1.12, 0.17), (0, 0.95, 0.15)], 0.012, 0.002, "iron", zipper).follow(human))
    # The hood lies folded behind the neck.
    pieces.append(collar(human, "cloth", np.array([0.24, 0.24, 0.235]), 1.425, 1.535, 0.135, 0.088, 0.05))
    fold = [(np.sin(a) * 0.125, 1.47 - 0.055 * np.cos(a), -0.075 - 0.075 * np.cos(a)) for a in np.linspace(-1.5, 1.5, 15)]
    pieces.append(tube("cloth", fold, 0.036 * np.cos(np.linspace(-1.35, 1.35, 15)) ** 0.5 + 0.004, 12, (1, 6), (0.24, 0.24, 0.235), flat=1.3).follow(human))
    for s in (-1, 1):
        cord = [(s * 0.035, 1.43, 0.115), (s * 0.042, 1.37, 0.152), (s * 0.040, 1.29, 0.176)]
        pieces.append(tube("cloth", cord, 0.0035, 6, (0.2, 2), (0.9, 0.88, 0.84)).follow(human))
    # The tracker on the left wrist: the reason they always find you.
    pieces.append(band([skin], 0, 0.735, 0.040, 0.006, "rubber", (0.05, 0.05, 0.055), (1.441, -0.068), within=0.1).bound("lowerarm_l"))
    pieces.append(box("rubber", (0.036, 0.014, 0.034), (0.735, 1.478, -0.068), 0.4, (0.05, 0.05, 0.055)).bound("lowerarm_l"))
    pieces.append(box("alarm", (0.022, 0.004, 0.018), (0.735, 1.4865, -0.068), 0.3).bound("lowerarm_l"))
    pieces += scalp(human, (0.055, 0.040, 0.032), 0.026, 2600, fall=1.1)
    finish("people", "runner", pieces)


# --- The hunters -----------------------------------------------------------------------------

def agent():
    """A long black coat, a shirt and tie, leather gloves."""
    human = Human({MACRO + "caucasian-male-old": 0.6, MACRO + "caucasian-male-young": 0.4,
                   MACRO + "universal-male-young-averagemuscle-averageweight": 1.0, "head/head-rectangular": 0.7, "chin/chin-width-incr": 0.5}, girth=1.06)
    arm = human.bone("lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky")
    x, y = np.abs(human.v[:, 0]), human.v[:, 1]
    black = np.array([0.030, 0.031, 0.036])
    shirt = shell(human, (human.bone("spine", "neck", "clavicle") > 0.6) & (y > 1.0) & (y < 1.53) & (x < 0.14), 0.010, "cloth", (0.60, 0.61, 0.63), smooth=12, tiles=9)
    coat = top(human, "cloth", black, 0.026, 0.98, 0.72, 0.009, 24)
    # Open the coat in a V down to the waist.
    v = coat.v
    cut = (v[:, 2] > 0.02) & (np.abs(v[:, 0]) < np.interp(v[:, 1], [1.08, 1.47], [0.0, 0.075]))
    keep = ~cut[coat.f].any(1)
    coat.f, coat.uv = coat.f[keep], coat.uv[keep]
    pieces = [bare(human, human.bone("Head", "neck") > 0.35, (0.95, 0.88, 0.84)), *eyes(human), shirt, coat, trousers(human, black * 0.9), *shoes(human, (0.05, 0.05, 0.05), (0.03, 0.03, 0.03))]
    gloves = (arm > 0.5) & (x > 0.70)
    pieces.append(shell(human, gloves, 0.003, "leather", (0.10, 0.09, 0.09), smooth=1, tiles=9, thickness=0.004))
    tail = skirt(human, "cloth", black, 1.05, 0.50, 0.075, 0.25, 0.004, 3, pull=0.6)
    pieces += [tail, collar(human, "cloth", black * 1.2, 1.44, 1.545, 0.115, 0.088, 0.05)]
    surface = (shirt.v, shirt.solve_normals())
    pieces.append(strap(surface, [(0, 1.485, 0.06), (0, 1.40, 0.13), (0, 1.25, 0.15), (0, 1.10, 0.13)], 0.045, 0.004, "cloth", (0.16, 0.015, 0.015)).follow(human))
    pieces += scalp(human, (0.10, 0.085, 0.075), 0.020, 2600, 5)
    # An earpiece with a coiled wire.
    pieces.append(ball("rubber", 0.010, (0.081, SKELETON.at["Head"][1] + 0.052, SKELETON.at["Head"][2] + 0.012), 8, (0.04, 0.04, 0.04)).bound("Head"))
    finish("people", "agent", pieces)


def brute():
    """A balaclava, a plate carrier and cargo trousers."""
    human = Human({MACRO + "african-male-young": 0.6, MACRO + "caucasian-male-old": 0.4,
                   MACRO + "universal-male-young-maxmuscle-averageweight": 1.0, "torso/torso-muscle-dorsi-incr": 0.6,
                   **BOTH("armslegs/{s}-upperarm-shoulder-muscle-incr", 0.8), **BOTH("armslegs/{s}-upperarm-muscle-incr", 0.8)}, girth=1.16)
    arm = human.bone("lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky")
    x, y, z = np.abs(human.v[:, 0]), human.v[:, 1], human.v[:, 2]
    head = human.bone("Head", "neck") > 0.35
    top_of = human.v[np.unique(human.f)][:, 1].max()
    black, olive = np.array([0.035, 0.036, 0.040]), np.array([0.075, 0.080, 0.062])
    eye_y = np.mean([human.v[np.unique(human.group(g)[0])][:, 1].mean() for g in ("helper-l-eye", "helper-r-eye")])
    slit = (np.abs(y - eye_y - 0.004) < 0.020) & (z > SKELETON.at["Head"][2] + 0.03)
    pieces = [bare(human, head | (arm > 0.4), (0.50, 0.36, 0.29)), *eyes(human)]
    mask = shell(human, head & ~slit & (y > 1.40), 0.0075, "cloth", black, smooth=3, tiles=9, thickness=0.006, wrinkle=0.0015, frequency=20)
    shirt = top(human, "cloth", olive, 0.014, 0.96, 0.60, 0.008, 6)
    pieces += [mask, shirt, trousers(human, olive * 0.85, wrinkle=0.012), *shoes(human, (0.06, 0.055, 0.05), (0.03, 0.03, 0.03))]
    vest_on = (human.bone("spine", "clavicle") > 0.55) & (y > 1.08) & (y < 1.44) & (x < 0.19)
    vest = shell(human, vest_on, 0.040, "cloth", black * 1.3, smooth=40, wrinkle=0.002, tiles=12)
    pieces.append(vest)
    for level in (1.13, 1.21, 1.29):
        pieces.append(band([vest], 1, level, 0.022, 0.003, "leather", (0.10, 0.10, 0.10), (0, 0), within=0.33).follow(human))
    front = vest.v[:, 2].max()
    for i in (-1, 0, 1):
        pieces.append(box("cloth", (0.075, 0.13, 0.045), (i * 0.085, 1.16, front + 0.004 - 0.018 * abs(i)), 0.4, black * 1.5, tiles=8).follow(human))
    pieces.append(box("cloth", (0.05, 0.10, 0.04), (0.13, 1.34, front - 0.045), 0.4, black * 1.2, tiles=8).follow(human))
    pieces.append(tube("rubber", [(0.13, 1.38, front - 0.04), (0.132, 1.47, front - 0.045), (0.134, 1.53, front - 0.05)], 0.004, 6, color=(0.03, 0.03, 0.03)).follow(human))
    pieces.append(band([shirt], 1, 1.00, 0.055, 0.012, "leather", (0.12, 0.11, 0.10), (0, 0), within=0.32).follow(human))
    for s in (-1, 1):
        pieces.append(box("cloth", (0.045, 0.15, 0.12), (s * 0.185, 0.72, -0.02), 0.5, olive * 0.8, tiles=8).follow(human))
        pieces.append(box("rubber", (0.10, 0.13, 0.05), (s * 0.095, 0.50, 0.075), 0.7, (0.04, 0.04, 0.042)).follow(human))
    pieces.append(shell(human, (arm > 0.5) & (x > 0.70), 0.004, "leather", (0.12, 0.11, 0.10), smooth=1, tiles=9, thickness=0.004))
    finish("people", "brute", pieces)


# --- The street ------------------------------------------------------------------------------

def _wheels(pieces, radius, width, track, axles):
    for z in axles:
        for s in (-1, 1):
            tyre = [(0.0, 0.5), (0.58, 0.5), (0.62, 0.42), (0.66, 0.50), (0.94, 0.46), (1.0, 0.3), (1.0, -0.3), (0.94, -0.46), (0.6, -0.5), (0.0, -0.5)]
            wheel = lathe("rubber", [(r * radius, h * width) for r, h in tyre], 28, (8, 1), (0.055, 0.055, 0.058))
            rim = lathe("chrome", [(0.0, 0.44), (0.10, 0.45), (0.14, 0.36), (0.50, 0.33), (0.60, 0.47), (0.62, 0.40)][::-1], 28, (2, 1), (0.62, 0.63, 0.66)).moved(np.diag([radius, width, radius]))
            made = [wheel, rim]
            for k in range(5):
                a = k * 2 * np.pi / 5
                made.append(box("chrome", (0.16 * radius, 0.10 * width, 0.52 * radius), (0, 0.41 * width, 0.33 * radius), 0.4, (0.55, 0.56, 0.60), cuts=2)
                            .moved(np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])))
            for p in made:
                pieces.append(p.moved(np.array([[0, s, 0], [-s, 0, 0], [0, 0, 1]], float), (s * track, radius, z)))


def _body(long, half, profile_low, profile_high, rows, tumble, material="paint"):
    """Lofts a car body from nose to tail: a rounded cross-section between a lower and an upper outline."""
    rings = []
    t = np.linspace(-1, 1, rows)
    for q in t:
        z = q * long / 2
        low, high = np.interp(q, *zip(*profile_low)), np.interp(q, *zip(*profile_high))
        wide = half * (1 - 0.16 * np.abs(q) ** 7) * (0.965 + 0.035 * np.cos(q * 2))
        mid = low + (high - low) * 0.55
        shape = [(-0.92, low), (-1.0, low + 0.07), (-1.015, low + (high - low) * 0.30), (-0.985, mid), (-1.0, mid + 0.03), (-0.955, high - 0.03), (-0.86, high), (-0.45, high + tumble),
                 (0.0, high + tumble * 1.25)]
        shape += [(-a, b) for a, b in shape[-2::-1]]
        rings.append([(a * wide, b, z) for a, b in shape])
    rings = [[(x * 0.93, y, z) for x, y, z in rings[0]]] + rings + [[(x * 0.93, y, z) for x, y, z in rings[-1]]]
    for end in (0, -1):
        middle = np.mean(rings[end], 0)
        flat = np.array(rings[end])
        rings.insert(0 if end == 0 else len(rings), (middle + (flat - middle) * 0.02).tolist())
    return grid(material, np.array(rings), (4, 6), True, (1, 1, 1))


def _cabin(sections, half, base, pieces, glass_frame):
    """The greenhouse: (z, height, width) sections, glass between painted pillars."""
    rings = []
    for z, high, wide in sections:
        rings.append([(-half * 0.965 * wide ** 0.3, base, z), (-half * 0.84 * wide, high - 0.04, z), (-half * 0.74 * wide, high, z), (0, high + 0.018, z),
                      (half * 0.74 * wide, high, z), (half * 0.84 * wide, high - 0.04, z), (half * 0.965 * wide ** 0.3, base, z)])
    ring = np.array(rings)
    glass = grid("glass", ring, (1, 1), color=(1, 1, 1))
    if (normals(glass.v, glass.f)[:, 1]).sum() < 0:
        glass.f, glass.uv = glass.f[:, ::-1], glass.uv[:, ::-1]
    pieces.append(glass)
    a, b = glass_frame
    roof = ring[a:b + 1, 1:6] + [0, 0.012, 0]
    panel = grid("paint", roof, (2, 2), color=(1, 1, 1))
    if (normals(panel.v, panel.f)[:, 1]).sum() < 0:
        panel.f, panel.uv = panel.f[:, ::-1], panel.uv[:, ::-1]
    pieces.append(panel)
    for s in (0, 6):
        n = 1 if s == 0 else 5
        for i in (1, (a + b) // 2 + 0, len(sections) - 2):
            pieces.append(tube("paint" if i != (a + b) // 2 else "rubber", [ring[i, s] * [1.004, 1, 1], (ring[i, s] + ring[i, n]) / 2 * [1.012, 1, 1], ring[i, n] * [1.01, 1, 1]], 0.028, 6,
                               color=(1, 1, 1) if i != (a + b) // 2 else (0.03, 0.03, 0.03)))
        pieces.append(tube("chrome", [ring[i, s] * [1.01, 1, 1] + [0, 0.012, 0] for i in range(len(sections))], 0.012, 6, color=(0.5, 0.5, 0.52)))


def _arches(pieces, radius, track, axles):
    for z in axles:
        for s in (-1, 1):
            a = np.linspace(-0.15, np.pi + 0.15, 18)
            pieces.append(tube("rubber", [(s * (track + 0.085), radius + np.sin(k) * radius * 1.16, z + np.cos(k) * radius * 1.16) for k in a], 0.030, 6, color=(0.02, 0.02, 0.022)))
            pieces.append(lathe("rubber", [(0, 0.02), (radius * 1.13, 0.02), (radius * 1.13, -0.02), (0, -0.02)], 24, color=(0.012, 0.012, 0.013))
                          .moved(np.array([[0, 1, 0], [-1, 0, 0], [0, 0, 1]], float), (s * (track + 0.070), radius, z)))


def _details(pieces, long, half, light_y, front=True):
    for s in (-1, 1):
        pieces.append(box("headlamp", (0.36, 0.105, 0.06), (s * half * 0.68, light_y, long / 2 - 0.035), 0.6))
        pieces.append(box("taillamp", (0.34, 0.11, 0.06), (s * half * 0.70, light_y + 0.09, -long / 2 + 0.03), 0.6))
        pieces.append(box("rubber", (0.08, 0.11, 0.17), (s * (half + 0.10), light_y + 0.36, long * 0.155), 0.6, (0.05, 0.05, 0.05)))
        for z in (0.06, -0.21):
            pieces.append(box("chrome", (0.02, 0.022, 0.15), (s * half * 1.0, light_y + 0.13, long * z), 0.6, (0.5, 0.5, 0.52)))
            pieces.append(box("rubber", (0.008, 0.40, 0.008), (s * half * 0.998, light_y - 0.06, long * z - 0.18), 0.2, (0.01, 0.01, 0.01)))
        pieces.append(box("rubber", (0.05, 0.11, long * 0.50), (s * half * 0.96, 0.26, 0), 0.6, (0.03, 0.03, 0.032)))
    pieces.append(box("rubber", (half * 1.05, 0.16, 0.05), (0, light_y - 0.08, long / 2 - 0.012), 0.4, (0.02, 0.02, 0.022)))
    for k in range(4):
        pieces.append(box("chrome", (half * 1.0, 0.010, 0.02), (0, light_y - 0.135 + k * 0.036, long / 2 + 0.012), 0.4, (0.45, 0.45, 0.48), cuts=1))
    for s in (1, -1):
        pieces.append(box("rubber", (half * 1.86, 0.13, 0.16), (0, 0.30, s * (long / 2 - 0.045)), 0.7, (0.03, 0.03, 0.032)))
        pieces.append(box("plate", (0.46, 0.11, 0.012), (0, 0.37 if s > 0 else 0.52, s * (long / 2 + 0.034 - (0.0 if s > 0 else 0.028))), 0.2, (0.85, 0.83, 0.72), cuts=1))


def car():
    long, half, r = 4.55, 0.90, 0.325
    axles = (1.36, -1.36)
    pieces = [_body(long, half, [(-1, 0.36), (-0.9, 0.24), (0.9, 0.22), (1, 0.32)],
                    [(-1, 0.86), (-0.93, 0.965), (-0.6, 0.985), (-0.45, 0.955), (0.3, 0.925), (0.5, 0.885), (0.85, 0.77), (0.96, 0.70), (1, 0.62)], 46, 0.022)]
    _cabin([(-1.92, 0.975, 0.92), (-1.30, 1.36, 0.96), (-0.85, 1.445, 1.0), (-0.15, 1.465, 1.0), (0.32, 1.40, 0.98), (1.12, 0.925, 0.95)], half, 0.93, pieces, (1, 4))
    _arches(pieces, r, half - 0.09, axles)
    _wheels(pieces, r, 0.22, half - 0.055, axles)
    _details(pieces, long, half, 0.63)
    finish("street", "car", pieces, 0.6)


def van():
    long, half, r = 5.3, 1.0, 0.36
    axles = (1.72, -1.55)
    pieces = [_body(long, half, [(-1, 0.36), (1, 0.34)], [(-1, 1.16), (0.5, 1.14), (0.72, 1.08), (0.94, 0.94), (1, 0.80)], 40, 0.012)]
    _cabin([(-2.62, 1.98, 0.97), (-2.55, 2.10, 1.0), (0.2, 2.12, 1.0), (0.95, 2.05, 0.98), (1.72, 1.12, 0.95)], half, 1.10, pieces, (0, 3))
    for s in (-1, 1):
        wall = box("paint", (0.03, 0.86, 2.85), (0, 0, 0), 0.3, cuts=2).moved(np.array([[0.996, 0.12 * s, 0], [-0.12 * s, 0.996, 0], [0, 0, 1]]).T, (s * 0.925, 1.55, -1.15))
        pieces.append(wall)
    pieces.append(box("paint", (1.78, 0.95, 0.03), (0, 1.52, -2.62), 0.3, cuts=2))
    _arches(pieces, r, half - 0.09, axles)
    _wheels(pieces, r, 0.24, half - 0.055, axles)
    _details(pieces, long, half, 0.72)
    finish("street", "van", pieces, 0.6)


def dumpster():
    """Big enough to climb into."""
    green = (0.10, 0.22, 0.15)
    pieces = [box("paint", (1.9, 1.05, 1.10), (0, 0.68, 0), 0.08, green, cuts=4)]
    for i in range(6):
        for s in (-1, 1):
            pieces.append(box("paint", (0.07, 0.92, 0.05), (-0.80 + i * 0.32, 0.68, s * 0.565), 0.3, green, cuts=2))
    for s in (-1, 1):
        pieces.append(box("paint", (0.93, 0.05, 1.20), (s * 0.475, 1.25 + 0.0, 0.0), 0.4, (0.035, 0.04, 0.04), cuts=3).moved(None, (0, 0.0, 0)))
        pieces.append(box("iron", (0.10, 0.12, 0.55), (s * 1.0, 0.80, 0), 0.3, (0.5, 0.5, 0.5), cuts=2))
        for z in (-0.4, 0.4):
            pieces.append(ball("rubber", 0.085, (s * 0.8, 0.085, z), 10, (0.05, 0.05, 0.05), (0.6, 1, 1)))
    pieces.append(box("paint", (1.98, 0.07, 1.18), (0, 1.19, 0), 0.4, green, cuts=3))
    finish("street", "dumpster", pieces, 0.5)


def skin():
    """One skin for everyone: colour, pores, veins and lips, painted in 3D on MakeHuman's UVs."""
    size = 1024
    human = Human({MACRO + "caucasian-male-young": 0.7, MACRO + "caucasian-male-old": 0.3, MACRO + "universal-male-young-maxmuscle-averageweight": 1.0})
    lips = lip_mask(human)
    knuckle = human.bone("index", "middle", "ring", "pinky", "thumb", "hand")
    ears = np.zeros(len(human.v))
    data = np.c_[human.v, lips, knuckle, human.bone("Head"), human.n]
    canvas = np.zeros((size, size, data.shape[1]))
    filled = np.zeros((size, size), bool)
    uv = human.uv[human.fuv] * [size, -size] + [0, size]
    for corners in ((0, 1, 2), (0, 2, 3)):
        tri, value = uv[:, corners], data[human.f[:, corners]]
        for p, d in zip(tri, value):
            lo, hi = np.floor(p.min(0)).astype(int), np.ceil(p.max(0)).astype(int) + 1
            lo, hi = np.maximum(lo, 0), np.minimum(hi, size)
            if (hi <= lo).any():
                continue
            gx, gy = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
            e1, e2 = p[1] - p[0], p[2] - p[0]
            det = e1[0] * e2[1] - e1[1] * e2[0]
            if abs(det) < 1e-9:
                continue
            dx, dy = gx - p[0, 0], gy - p[0, 1]
            b, c = (dx * e2[1] - dy * e2[0]) / det, (e1[0] * dy - e1[1] * dx) / det
            inside = (b >= -0.02) & (c >= -0.02) & (b + c <= 1.02)
            iy, ix = gy[inside].astype(int), gx[inside].astype(int)
            b, c = b[inside][:, None], c[inside][:, None]
            canvas[iy, ix] = d[0] * (1 - b - c) + d[1] * b + d[2] * c
            filled[iy, ix] = True
    nearest = ndimage.distance_transform_edt(~filled, return_distances=False, return_indices=True)
    canvas = canvas[nearest[0], nearest[1]]
    p = canvas[..., :3].reshape(-1, 3)
    n3 = lambda f, o=3: fbm3(p, f, o).reshape(size, size)
    lips, knuckle, head = canvas[..., 3], canvas[..., 4], canvas[..., 5]
    tone = n3(9) * 0.5 + 0.5
    blotch, pores, fine = n3(28), n3(190, 2), n3(420, 1)
    veins = smoothstep(0.90, 0.99, 1 - np.abs(n3(13, 2)) * 1.6) * smoothstep(0.25, 0.5, np.abs(canvas[..., 0]))
    color = np.array([0.56, 0.385, 0.29]) * (0.86 + 0.24 * tone[..., None])
    color = color + np.array([0.06, -0.012, -0.016]) * (blotch + 0.35 * knuckle + 0.2)[..., None]
    color = color * (1 + 0.10 * pores + 0.07 * fine)[..., None]
    color = color * (1 - veins[..., None] * np.array([0.10, 0.03, 0.0]))
    color = color * (1 - lips[..., None] * 0.55) + np.array([0.40, 0.18, 0.15]) * lips[..., None] * 0.55
    # Eyebrows: short strokes along an arch over each eye.
    eye = np.array([np.abs(human.v[np.unique(human.group("helper-l-eye")[0])][:, i]).mean() for i in (0, 1)])
    side, up = np.abs(canvas[..., 0]) - eye[0], canvas[..., 1] - eye[1]
    arch = 0.0215 - 7.0 * (side - 0.004) ** 2 - 0.10 * side
    brow = np.exp(-((up - arch) / 0.0042) ** 4) * smoothstep(-0.026, -0.018, side) * smoothstep(0.030, 0.016, side) * head * (canvas[..., 2] > 0.05)
    brow = brow * np.clip(0.75 + fine * 0.9, 0, 1)
    color = color * (1 - brow[..., None] * 0.85)
    scar = np.exp(-((n3(5, 1) - 0.33) / 0.010) ** 2) * smoothstep(0.2, 0.4, n3(4, 1)) * (1 - head)
    color = color * (1 - scar[..., None] * 0.35) + np.array([0.75, 0.55, 0.48]) * scar[..., None] * 0.35
    dirt = smoothstep(0.1, 0.6, n3(16)) * 0.30
    color = color * (1 - dirt[..., None] * np.array([0.7, 0.75, 0.8]))
    height = pores * 0.5 + fine * 0.35 + veins * 0.7 + scar * 0.6 + blotch * 0.2
    dx, dy = ndimage.sobel(height, 1), ndimage.sobel(height, 0)
    normal = np.stack([-dx * 0.10, dy * 0.10, np.ones_like(dx)], -1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    rough = 0.52 + 0.10 * pores + 0.25 * dirt - 0.12 * lips
    orm = np.stack([np.clip(1 + pores * 0.2, 0, 1), rough, np.zeros_like(rough)], -1)
    for suffix, image in (("a", color), ("n", normal * 0.5 + 0.5), ("r", orm)):
        Image.fromarray((np.clip(image, 0, 1) * 255 + 0.5).astype(np.uint8)).save(f"{ROOT}/assets/textures/skin_{suffix}.webp", quality=92, method=5)
    print("skin")


ALL = [runner, agent, brute, car, van, dumpster, skin]

if __name__ == "__main__":
    import cast  # noqa: the cast builds on this file
    ALL += cast.ALL
    wanted = sys.argv[1:] or [f.__name__ for f in ALL]
    with ProcessPoolExecutor(4) as pool:
        for job in [pool.submit(f) for f in ALL if f.__name__ in wanted]:
            job.result()

"""The people of the city, the police, and what walks in the dead hour. Run through people.py."""
import numpy as np

from human import SKELETON, Human, normals
from people import MACRO, BOTH, bare, boot_foot, collar, eyes, finish, scalp, shoes, skirt, smoothstep, top, trousers
from pieces import Piece, ball, band, box, grid, lathe, relax, shell, strap, tube

ARM = ("lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky")


def body(race, sex, age="young", build="averagemuscle-averageweight", girth=1.0, **more):
    human = Human({f"{MACRO}{race}-{sex}-{age}": 1.0, f"{MACRO}universal-{sex}-{age}-{build}": 1.0, **more}, girth=girth)
    if sex == "female":
        # Clothes grow from the body, so the chest has to be as smooth as cloth.
        v = human.v
        soft = relax(v, human.f, 60)
        share = smoothstep(1.08, 1.16, v[:, 1]) * smoothstep(1.46, 1.38, v[:, 1]) * smoothstep(0.0, 0.05, v[:, 2]) * (np.abs(v[:, 0]) < 0.22)
        human.v = v + (soft - v) * share[:, None]
        human.n = normals(human.v, human.f)
    return human


def flesh(human, tint, wrist=0.70):
    return bare(human, ((human.bone(*ARM) > 0.4) & (np.abs(human.v[:, 0]) > wrist)) | (human.bone("Head", "neck") > 0.35), tint)


def crown(human):
    return human.v[np.unique(human.f)][:, 1].max()


def mane(human, color, length, count=150, spread=(0.9, 2 * np.pi - 0.9), width=0.034, seed=4, segments=9, over=0.0):
    """Long hair: ribbons that run from the parting over the skull and hang down. Angle 0 is the face."""
    rng = np.random.default_rng(seed)
    head = SKELETON.at["Head"]
    peak = crown(human)
    centre = np.array([0, peak - 0.105, head[2] + 0.018])
    v = human.v[np.unique(human.f)]
    near = v[(v[:, 1] > head[1] - 0.02)]
    line = peak - 0.10 - 0.09 * smoothstep(0.04, -0.05, human.v[:, 2] - head[2])
    made = [shell(human, (human.bone("Head") > 0.8) & (human.v[:, 1] > line), 0.007, "hair", np.asarray(color) * 0.8, smooth=2, tiles=4, thickness=0.004)]
    for k in range(count):
        a = rng.uniform(*spread)
        out = np.array([np.sin(a), 0, np.cos(a)])
        side = np.array([np.cos(a), 0, -np.sin(a)])
        # How far the skull reaches in this direction, at each height.
        reach = 0.086 + (0.052 if np.cos(a) > 0 else 0.030) * abs(np.cos(a)) + rng.uniform(0.002, 0.014)
        long = length * rng.uniform(0.82, 1.08)
        path = [centre + [0, 0.100, 0] + out * 0.012]
        for t in np.linspace(0.25, 1.0, 4):
            path.append(centre + out * reach * np.sin(t * np.pi / 2) + [0, 0.103 * np.cos(t * np.pi / 2), 0])
        for t in np.linspace(0, 1, segments)[1:]:
            fall = t * long
            # Rest on the shoulders and chest instead of passing through them.
            shoulder = smoothstep(0.12, 0.24, fall) * (0.035 + 0.075 * abs(np.cos(a)))
            path.append(centre + out * (reach + shoulder + over * t) + [0, -fall, 0] + side * 0.018 * np.sin(t * 5 + k))
        path = np.array(path)
        wide = width * rng.uniform(0.6, 1.2) * np.interp(np.linspace(0, 1, len(path)), [0, 0.2, 0.8, 1], [0.4, 1, 0.9, 0.15])
        rows = [path + side * wide[:, None] * s + out * 0.006 * (1 - abs(s)) for s in (-0.5, 0, 0.5)]
        tone = np.asarray(color) * rng.uniform(0.6, 1.5)
        piece = grid("hair", np.array(rows), (1, 1), color=tone)
        piece.n = np.tile(np.array([out * 0.9 + side * s * 0.7 + [0, 0.3, 0] for s in (-1, 0, 1)])[:, None], (1, len(path), 1)).reshape(-1, 3)
        piece.w = np.zeros((len(piece.v), len(SKELETON.names)))
        low = smoothstep(centre[1] - 0.16, centre[1] - 0.45, piece.v[:, 1])
        piece.w[:, SKELETON.index["Head"]] = 1 - low
        piece.w[:, SKELETON.index["spine_03"]] = low
        made.append(piece)
    return made


def open_coat(human, material, color, offset, low, wide=0.07):
    coat = top(human, material, color, offset, low, 0.735, 0.010, 18)
    v = coat.v
    cut = (v[:, 2] > 0.02) & (np.abs(v[:, 0]) < np.interp(v[:, 1], [1.0, 1.47], [0.012, wide]))
    keep = ~cut[coat.f].any(1)
    coat.f, coat.uv = coat.f[keep], coat.uv[keep]
    return coat


def undershirt(human, color):
    return shell(human, (human.bone("spine", "neck", "clavicle", "pelvis") > 0.6) & (human.v[:, 1] > 0.92) & (human.v[:, 1] < 1.51) & (np.abs(human.v[:, 0]) < 0.15), 0.010, "cloth", color, smooth=12, tiles=9)


# --- The people who live here ---------------------------------------------------------------
# Clothes are pale: the game tints every passer-by differently.

def civ_man():
    human = body("caucasian", "male", girth=1.04)
    coat = open_coat(human, "cloth", (0.21, 0.20, 0.19), 0.030, 0.84)
    pieces = [flesh(human, (0.95, 0.86, 0.80)), *eyes(human), undershirt(human, (0.38, 0.38, 0.40)), coat, trousers(human, (0.07, 0.07, 0.08)), *shoes(human, (0.10, 0.07, 0.05), (0.05, 0.05, 0.05))]
    pieces.append(collar(human, "cloth", (0.25, 0.07, 0.06), 1.42, 1.525, 0.125, 0.095, 0.03))
    pieces += scalp(human, (0.12, 0.085, 0.06), 0.026, 900, 5, fall=1.0)
    finish("people", "civ_man", pieces)


def civ_worker():
    human = body("african", "male", girth=1.05)
    shirt = top(human, "cloth", (0.27, 0.27, 0.29), 0.016, 0.93, 0.735, 0.009, 9)
    pieces = [flesh(human, (0.42, 0.31, 0.26)), *eyes(human, iris=(0.06, 0.035, 0.02)), shirt, trousers(human, (0.085, 0.085, 0.095), wrinkle=0.011), *shoes(human, (0.16, 0.10, 0.06), (0.06, 0.05, 0.05))]
    pieces.append(band([shirt], 1, 0.985, 0.045, 0.006, "leather", (0.09, 0.07, 0.05), (0, 0), within=0.32).follow(human))
    pieces.append(collar(human, "cloth", (0.29, 0.29, 0.31), 1.44, 1.515, 0.108, 0.088, 0.04))
    surface = (shirt.v, shirt.solve_normals())
    pieces.append(strap(surface, [(0.13, 1.44, 0.02), (0.02, 1.28, 0.16), (-0.14, 1.08, 0.12), (-0.17, 1.0, 0.0)], 0.045, 0.006, "leather", (0.12, 0.10, 0.08)).follow(human))
    pieces += scalp(human, (0.03, 0.025, 0.022), 0.010, 900, 7, fall=0.3)
    finish("people", "civ_worker", pieces)


def civ_woman():
    human = body("caucasian", "female", girth=1.0)
    coat = open_coat(human, "cloth", (0.30, 0.25, 0.20), 0.028, 0.84, 0.06)
    pieces = [flesh(human, (1.0, 0.89, 0.83)), *eyes(human, iris=(0.12, 0.16, 0.10)), undershirt(human, (0.50, 0.48, 0.46)), coat, trousers(human, (0.045, 0.045, 0.055), wrinkle=0.004), *shoes(human, (0.06, 0.04, 0.035), (0.03, 0.03, 0.03))]
    pieces.append(band([coat], 1, 1.06, 0.045, 0.004, "cloth", (0.22, 0.18, 0.14), (0, 0), within=0.3).follow(human))
    pieces += mane(human, (0.12, 0.070, 0.042), 0.30, 110)
    finish("people", "civ_woman", pieces)


def civ_young():
    human = body("asian", "female", girth=1.0)
    puffer = top(human, "cloth", (0.33, 0.33, 0.35), 0.034, 0.90, 0.735, 0.004, 22)
    v = puffer.v
    puffer.v = v + puffer.solve_normals() * (np.abs(np.sin(v[:, 1] * 38)) * 0.014 * (np.abs(v[:, 0]) < 0.24))[:, None]
    puffer.n = None
    pieces = [flesh(human, (0.98, 0.86, 0.76)), *eyes(human, iris=(0.07, 0.04, 0.025)), puffer, trousers(human, (0.10, 0.115, 0.15), wrinkle=0.004), *shoes(human, (0.45, 0.44, 0.43), (0.6, 0.6, 0.6))]
    pieces.append(collar(human, "cloth", (0.33, 0.33, 0.35), 1.42, 1.53, 0.135, 0.105, 0.02))
    y, z = human.v[:, 1], human.v[:, 2]
    line = crown(human) - 0.085 - 0.03 * smoothstep(0.05, -0.05, z - SKELETON.at["Head"][2])
    pieces.append(shell(human, (human.bone("Head") > 0.8) & (y > line), 0.020, "cloth", (0.20, 0.09, 0.08), smooth=6, tiles=9, thickness=0.01, wrinkle=0.002))
    pieces += mane(human, (0.028, 0.022, 0.020), 0.20, 90)
    finish("people", "civ_young", pieces)


def civ_old():
    human = body("asian", "male", "old", girth=1.02)
    knit = top(human, "cloth", (0.25, 0.23, 0.18), 0.020, 0.92, 0.735, 0.011, 12)
    pieces = [flesh(human, (0.92, 0.80, 0.70)), *eyes(human, iris=(0.07, 0.05, 0.04)), knit, trousers(human, (0.13, 0.12, 0.10), wrinkle=0.013), *shoes(human, (0.09, 0.07, 0.06), (0.05, 0.05, 0.05))]
    pieces.append(collar(human, "cloth", (0.45, 0.45, 0.46), 1.44, 1.515, 0.105, 0.088, 0.04))
    # A flat cap.
    peak, z = crown(human), SKELETON.at["Head"][2]
    pieces.append(ball("cloth", 0.112, (0, peak - 0.028, z + 0.016), 18, (0.12, 0.11, 0.10), (1.0, 0.42, 1.18)).bound("Head"))
    pieces.append(ball("cloth", 0.075, (0, peak - 0.050, z + 0.125), 12, (0.11, 0.10, 0.09), (1.0, 0.16, 0.75)).bound("Head"))
    pieces += scalp(human, (0.42, 0.42, 0.42), 0.016, 800, 5, fall=0.8)
    finish("people", "civ_old", pieces)


def police():
    human = body("caucasian", "male", girth=1.08)
    navy = np.array([0.020, 0.026, 0.050])
    shirt = top(human, "cloth", navy, 0.018, 0.94, 0.735, 0.007, 9)
    pieces = [flesh(human, (0.95, 0.84, 0.77)), *eyes(human), shirt, trousers(human, navy * 0.8), *shoes(human, (0.03, 0.03, 0.03), (0.02, 0.02, 0.02))]
    y, x = human.v[:, 1], np.abs(human.v[:, 0])
    vest = shell(human, (human.bone("spine", "clavicle") > 0.55) & (y > 1.06) & (y < 1.45) & (x < 0.19), 0.036, "cloth", navy * 0.7, smooth=40, wrinkle=0.002, tiles=12)
    pieces += [vest, collar(human, "cloth", navy * 1.1, 1.44, 1.515, 0.108, 0.088, 0.04)]
    front = vest.v[:, 2].max()
    for level in (1.115, 1.29):
        pieces.append(band([vest], 1, level, 0.040, 0.003, "plate", (0.62, 0.64, 0.62), (0, 0), within=0.33).follow(human))
    pieces.append(ball("chrome", 0.030, (0.085, 1.365, front - 0.012), 10, (0.9, 0.75, 0.35), (1, 1.2, 0.35)).follow(human))
    pieces.append(band([shirt], 1, 1.0, 0.055, 0.012, "leather", (0.04, 0.04, 0.04), (0, 0), within=0.32).follow(human))
    pieces.append(box("leather", (0.045, 0.15, 0.075), (-0.215, 0.90, 0.0), 0.5, (0.04, 0.04, 0.04)).follow(human))
    pieces.append(box("rubber", (0.045, 0.11, 0.03), (0.135, 1.37, front - 0.03), 0.4, (0.03, 0.03, 0.03)).follow(human))
    peak, z = crown(human), SKELETON.at["Head"][2]
    pieces.append(lathe("cloth", [(0.0, 0.075), (0.125, 0.070), (0.142, 0.050), (0.112, 0.022), (0.108, -0.022), (0.100, -0.022)], 26, (4, 1), navy * 0.9).moved(np.diag([1, 1, 1.16]), (0, peak - 0.050, z + 0.016)).bound("Head"))
    pieces.append(ball("rubber", 0.088, (0, peak - 0.072, z + 0.120), 14, (0.02, 0.02, 0.02), (1.0, 0.12, 0.70)).bound("Head"))
    pieces.append(ball("chrome", 0.020, (0, peak - 0.020, z + 0.150), 8, (0.9, 0.75, 0.35), (1, 1.2, 0.4)).bound("Head"))
    pieces += scalp(human, (0.08, 0.06, 0.05), 0.012, 500, 5, 0.02, fall=1.0)
    finish("people", "police", pieces)


# --- What walks in the dead hour --------------------------------------------------------------

def sockets(human, piece, mouth=1.0):
    """Shadows where the eyes and the mouth should be."""
    v = piece.v
    at = [human.v[np.unique(human.group(g)[0])].mean(0) for g in ("helper-l-eye", "helper-r-eye")]
    dark = np.zeros(len(v))
    for eye in at:
        dark = np.maximum(dark, np.exp(-((np.linalg.norm((v - eye) * [1, 1.15, 0.6], axis=1) / 0.027) ** 3)))
    lips = np.array([0, at[0][1] - 0.068, at[0][2] + 0.015])
    dark = np.maximum(dark, mouth * np.exp(-((np.linalg.norm((v - lips) * [1.25, 0.62, 0.35], axis=1) / 0.027) ** 4)))
    piece.color = piece.color * (1 - 0.985 * dark[:, None])
    return at


def hollow():
    """One of the missing, after too many dead hours."""
    human = body("caucasian", "male", "old", "minmuscle-minweight", girth=0.93)
    # Pull the jaw down and push the eyes in.
    v = human.v
    eye = np.mean([v[np.unique(human.group(g)[0])].mean(0) for g in ("helper-l-eye", "helper-r-eye")], 0)
    jaw = smoothstep(eye[1] - 0.060, eye[1] - 0.095, v[:, 1]) * smoothstep(SKELETON.at["Head"][2] - 0.01, SKELETON.at["Head"][2] + 0.05, v[:, 2]) * (human.bone("Head") > 0.6)
    human.v = v - np.outer(jaw, [0, 0.026, -0.004])
    skin = bare(human, np.ones(len(human.v), bool), (0.50, 0.66, 0.78))
    grime = 0.72 + 0.28 * np.sin(skin.v[:, 0] * 23 + skin.v[:, 1] * 17) * np.sin(skin.v[:, 1] * 41 + 2)
    limbs = np.clip(np.maximum(np.abs(skin.v[:, 0]) - 0.55, 0) * 2.8 + np.maximum(0.35 - skin.v[:, 1], 0) * 1.6, 0, 0.85)
    skin.color = skin.color * grime[:, None] * (1 - limbs[:, None] * np.array([0.9, 0.95, 0.95]))
    sockets(human, skin)
    y = human.v[:, 1]
    rag = trousers(human, (0.075, 0.070, 0.060), wrinkle=0.014)
    rng = np.random.default_rng(3)
    hem = 0.30 + 0.12 * np.sin(rag.v[:, 0] * 60) * np.cos(rag.v[:, 2] * 55)
    keep = (rag.v[:, 1] > hem)[rag.f].all(1) & (rng.random(len(rag.f)) > 0.012)
    rag.f, rag.uv = rag.f[keep], rag.uv[keep]
    shirt = top(human, "cloth", (0.17, 0.165, 0.15), 0.012, 1.0, 0.42, 0.012, 5, 1.46)
    torn = np.sin(shirt.v[:, 0] * 31 + 1) * np.sin(shirt.v[:, 1] * 27) * np.cos(shirt.v[:, 2] * 24)
    keep = (torn < 0.45)[shirt.f].all(1)
    shirt.f, shirt.uv = shirt.f[keep], shirt.uv[keep]
    pieces = [skin, rag, shirt, *eyes(human, (0.004, 0.004, 0.005), (0.30, 0.32, 0.30))]
    # A few last strands of hair.
    pieces += scalp(human, (0.10, 0.10, 0.10), 0.07, 90, 9, fall=1.4)[1:]
    # Everyone who is lost wears a stopped watch.
    pieces.append(band([skin], 0, 0.735, 0.022, 0.004, "leather", (0.05, 0.04, 0.03), (1.441, -0.068), within=0.1).bound("lowerarm_l"))
    pieces.append(lathe("chrome", [(0, 0.006), (0.017, 0.006), (0.019, 0), (0, 0)], 14, color=(0.5, 0.48, 0.4)).moved(None, (0.735, 1.474, -0.068)).bound("lowerarm_l"))
    finish("people", "hollow", pieces)


def mourner():
    """She comes closer only while nobody looks."""
    human = body("caucasian", "female", "old", "minmuscle-minweight", girth=0.95)
    skin = flesh(human, (0.52, 0.68, 0.80), 0.42)
    skin.color = skin.color * (1 - np.clip((np.abs(skin.v[:, 0]) - 0.60) * 3.0, 0, 0.9))[:, None]
    sockets(human, skin)
    white = np.array([0.36, 0.36, 0.355])
    gown = top(human, "cloth", white, 0.016, 0.98, 0.50, 0.010, 14, 1.47)
    tail = skirt(human, "cloth", white * 0.95, 1.06, 0.07, 0.20, 0.0, 0.05, 6, tiles=(7, 5), pull=0.55)
    for p in (gown, tail):
        p.color = p.color * np.clip(0.35 + p.v[:, 1] * 0.62, 0.25, 1)[:, None] * (0.8 + 0.2 * np.sin(p.v[:, 0] * 37 + p.v[:, 1] * 9))[:, None]
    pieces = [skin, *eyes(human, (0.004, 0.004, 0.005), (0.004, 0.004, 0.005)), gown, tail]
    pieces += mane(human, (0.018, 0.017, 0.019), 0.62, 210, (0.0, 2 * np.pi), 0.040, segments=11, over=0.015)
    finish("people", "mourner", pieces)


def keeper():
    """A tall man in black with a clock where his face should be. It always says three."""
    human = Human({MACRO + "caucasian-male-old": 1.0, MACRO + "universal-male-old-minmuscle-minweight": 0.7, MACRO + "universal-male-young-averagemuscle-averageweight": 0.3}, girth=0.98)
    arm, x, y = human.bone(*ARM), np.abs(human.v[:, 0]), human.v[:, 1]
    black = np.array([0.016, 0.016, 0.019])
    coat = open_coat(human, "cloth", black, 0.024, 0.96, 0.055)
    pieces = [bare(human, human.bone("Head", "neck") > 0.35, (0.10, 0.10, 0.11)), undershirt(human, (0.30, 0.29, 0.27)), coat, trousers(human, black), *shoes(human, (0.02, 0.02, 0.02), (0.02, 0.02, 0.02))]
    pieces.append(shell(human, (arm > 0.5) & (x > 0.70), 0.003, "leather", (0.30, 0.29, 0.27), smooth=1, tiles=9, thickness=0.004))
    pieces += [skirt(human, "cloth", black, 1.05, 0.22, 0.12, 0.30, 0.02, 3, pull=0.55), collar(human, "cloth", black * 1.3, 1.44, 1.575, 0.120, 0.105, 0.06)]
    surface = (coat.v, coat.solve_normals())
    pieces.append(tube("chrome", [(0.045, 1.16, 0.165), (0.075, 1.10, 0.175), (0.115, 1.09, 0.165), (0.14, 1.13, 0.14)], 0.004, 6, color=(0.9, 0.7, 0.3)).follow(human))
    head, peak = SKELETON.at["Head"], crown(human)
    face = np.array([0, peak - 0.120, head[2] + 0.146])
    upright = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)  # +Y of the lathe looks out of the face
    dial = [lathe("dial", [(0, 0.012), (0.094, 0.010), (0.100, 0.004)], 40, (1, 1), (0.92, 0.88, 0.76)),
            lathe("chrome", [(0.099, 0.0), (0.103, 0.018), (0.112, 0.018), (0.116, 0.0), (0.112, -0.05), (0.03, -0.07)], 40, (6, 1), (0.75, 0.58, 0.28))]
    for hour in range(12):
        a = hour * np.pi / 6
        big = hour % 3 == 0
        dial.append(box("rubber", (0.008 if big else 0.004, 0.003, 0.018 if big else 0.012), (0, 0.0145, -0.078), 0.2, (0.01, 0.01, 0.01), cuts=1).moved(np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])))
    dial.append(box("rubber", (0.0075, 0.003, 0.052), (0, 0.017, -0.024), 0.2, (0.02, 0.0, 0.0), cuts=1).moved(np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]], float)))
    dial.append(box("rubber", (0.0050, 0.003, 0.080), (0, 0.019, -0.036), 0.2, (0.02, 0.0, 0.0), cuts=1))
    dial.append(ball("chrome", 0.007, (0, 0.019, 0), 8, (0.75, 0.58, 0.28)))
    pieces += [p.moved(upright, face).bound("Head") for p in dial]
    # A tall hat.
    pieces.append(lathe("cloth", [(0, 0.20), (0.100, 0.20), (0.104, 0.18), (0.094, 0.02), (0.160, 0.012), (0.164, 0.0), (0.09, -0.004)], 34, (6, 2), black * 1.2).moved(np.diag([1, 1, 1.08]), (0, peak - 0.030, head[2] + 0.010)).bound("Head"))
    pieces.append(lathe("leather", [(0.097, 0.050), (0.0985, 0.048), (0.0975, 0.022), (0.095, 0.020)], 34, (6, 1), (0.16, 0.02, 0.02)).moved(np.diag([1, 1, 1.08]), (0, peak - 0.030, head[2] + 0.010)).bound("Head"))
    finish("people", "keeper", pieces)


# --- A weapon nobody photographs --------------------------------------------------------------

def launcher():
    """A shoulder-fired rocket launcher, +Z forward, origin at the grip."""
    green, black = (0.105, 0.115, 0.070), (0.03, 0.03, 0.032)
    lie = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)
    at = (0, 0.105, 0.0)
    pieces = [lathe("paint", [(0.036, 0.62), (0.046, 0.62), (0.050, 0.58), (0.046, 0.55), (0.044, 0.10), (0.047, 0.09), (0.047, -0.12), (0.044, -0.13), (0.044, -0.38), (0.050, -0.44), (0.070, -0.52), (0.064, -0.52), (0.036, -0.40)], 26, (3, 4), green).moved(lie, at)]
    pieces.append(lathe("cloth", [(0.047, 0.06), (0.054, 0.05), (0.054, -0.09), (0.047, -0.10)], 22, (3, 1), (0.16, 0.11, 0.07)).moved(lie, at))
    pieces.append(box("rubber", (0.030, 0.10, 0.040), (0, 0.0, 0.0), 0.5, black).moved(np.array([[1, 0, 0], [0, 0.97, 0.24], [0, -0.24, 0.97]]).T))
    pieces.append(box("rubber", (0.030, 0.10, 0.036), (0, 0.010, 0.30), 0.5, black))
    pieces.append(tube("iron", [(0, 0.045, 0.045), (0, 0.015, 0.055), (0, -0.002, 0.03), (0, 0.01, 0.01)], 0.004, 6, color=(0.2, 0.2, 0.2)))
    pieces.append(box("iron", (0.022, 0.060, 0.10), (0.045, 0.175, 0.06), 0.4, (0.10, 0.10, 0.10)))
    pieces.append(lathe("glass", [(0, 0.055), (0.016, 0.055), (0.018, 0.05), (0.018, -0.05), (0, -0.05)], 14).moved(lie, (0.045, 0.200, 0.06)))
    for z in (0.36, -0.28):
        pieces.append(lathe("iron", [(0.046, 0.012), (0.051, 0.010), (0.051, -0.010), (0.046, -0.012)], 22, (4, 1), (0.25, 0.25, 0.24)).moved(lie, (at[0], at[1], z)))
    finish("props", "launcher", pieces)
    rocket = [lathe("paint", [(0, 0.34), (0.010, 0.33), (0.022, 0.27), (0.041, 0.17), (0.041, 0.13), (0.024, 0.07), (0.019, 0.0), (0.019, -0.22), (0, -0.22)], 20, (3, 3), (0.16, 0.17, 0.10)).moved(lie)]
    for k in range(4):
        a = k * np.pi / 2 + np.pi / 4
        rocket.append(box("iron", (0.05, 0.004, 0.08), (0.035, 0, -0.17), 0.2, (0.3, 0.3, 0.3), cuts=1).moved(np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])))
    finish("props", "rocket", rocket)


ALL = [civ_man, civ_worker, civ_woman, civ_young, civ_old, police, hollow, mourner, keeper, launcher]

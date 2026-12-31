"""Realistic bodies for the game's skeleton.

Loads the CC0 MakeHuman base mesh, morphs it, and refits it bone by bone to the rest pose of
tools/mannequin.glb, so every existing animation drives the new characters.
Coordinates are glTF/Godot: metres, Y up, characters face +Z.
"""
import json
import os
import struct

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "../..")
MAKEHUMAN = os.environ.get("MAKEHUMAN", "/home/user/makehumancommunity/makehuman/makehuman/data")
MPFB = os.environ.get("MPFB", "/home/user/makehumancommunity/mpfb2/src/mpfb/data")


# --- The game's skeleton ----------------------------------------------------------------

def read_glb(path):
    raw = open(path, "rb").read()
    size = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20:20 + size]), raw[28 + size:]


def _matrix(node):
    m = np.eye(4)
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    m[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                 [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                 [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    m[:3, :3] *= np.array(node.get("scale", (1, 1, 1)))
    m[:3, 3] = node.get("translation", (0, 0, 0))
    return m


class Skeleton:
    def __init__(self):
        doc, _ = read_glb(f"{ROOT}/tools/mannequin.glb")
        self.nodes = [{k: v for k, v in n.items() if k not in ("mesh", "skin")} for n in doc["nodes"]]
        self.scene = doc["scenes"][0]["nodes"]
        self.joints = doc["skins"][0]["joints"]
        self.world = {}

        def walk(index, parent):
            here = parent @ _matrix(self.nodes[index])
            self.world[index] = here
            for child in self.nodes[index].get("children", []):
                walk(child, here)
        for top in self.scene:
            walk(top, np.eye(4))
        self.names = [self.nodes[j]["name"] for j in self.joints]
        self.index = {n: i for i, n in enumerate(self.names)}
        self.rest = np.array([self.world[j] for j in self.joints])
        self.at = {n: self.rest[i][:3, 3] for i, n in enumerate(self.names)}


SKELETON = Skeleton()


# --- MakeHuman ---------------------------------------------------------------------------

class Base:
    """The raw MakeHuman mesh: vertices, quads, UVs, and which vertices each group uses."""

    def __init__(self):
        vertices, uvs, faces, face_uvs, groups, group = [], [], [], [], [], ""
        for line in open(f"{MAKEHUMAN}/3dobjs/base.obj"):
            word = line.split()
            if not word:
                continue
            if word[0] == "v":
                vertices.append([float(x) for x in word[1:4]])
            elif word[0] == "vt":
                uvs.append([float(x) for x in word[1:3]])
            elif word[0] == "g":
                group = word[1]
            elif word[0] == "f":
                pairs = [w.split("/") for w in word[1:]]
                if len(pairs) == 3:
                    pairs.append(pairs[2])
                faces.append([int(p[0]) - 1 for p in pairs])
                face_uvs.append([int(p[1]) - 1 for p in pairs])
                groups.append(group)
        self.v, self.uv = np.array(vertices), np.array(uvs)
        self.f, self.fuv, self.g = np.array(faces), np.array(face_uvs), np.array(groups)
        self.weights = json.load(open(f"{MPFB}/rigs/standard/weights.game_engine.json"))["weights"]
        self.rig = json.load(open(f"{MPFB}/rigs/standard/rig.game_engine.json"))

    def target(self, name):
        delta = np.zeros_like(self.v)
        for line in open(f"{MAKEHUMAN}/targets/{name}.target"):
            if line.strip() and line[0] != "#":
                i, x, y, z = line.split()
                delta[int(i)] = float(x), float(y), float(z)
        return delta

    def cube(self, group, v):
        return v[np.unique(self.f[self.g == group])].mean(0)


BASE = Base()
TORSO = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head"]
AIM = {"upperarm": "lowerarm", "lowerarm": "hand", "hand": "middle_01", "thigh": "calf", "calf": "foot"}


def _turn(a, b):
    """Smallest rotation that takes direction a to direction b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), a @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def _frame(a, b):
    x = a / np.linalg.norm(a)
    z = np.cross(x, b)
    z /= np.linalg.norm(z)
    return np.stack([x, np.cross(z, x), z], 1)


class Human:
    """v: fitted vertices, w: weights on the game skeleton, f/fuv: body quads."""

    def __init__(self, morphs, girth=1.0):
        v = BASE.v.copy()
        for name, amount in morphs.items():
            v += BASE.target(name) * amount
        source = {}
        for bone, data in BASE.rig.items():
            source[bone] = BASE.cube(data["head"]["cube_name"], v)
        target = {b: SKELETON.at["Head" if b == "head" else b] for b in BASE.rig if b != "Root"}
        hips_s = (source["thigh_l"] + source["thigh_r"]) / 2
        hips_t = (target["thigh_l"] + target["thigh_r"]) / 2
        scale = (target["upperarm_l"][1] - target["foot_l"][1]) / (source["upperarm_l"][1] - source["foot_l"][1])
        self.scale = scale
        moves = {}
        # Torso: keep MakeHuman's profile, stretch only the height between joints.
        depth = hips_t[2] - hips_s[2] * scale - 0.012
        # One straight map from hips to neck: stretching bone by bone would crease the chest.
        y0, y1 = hips_s[1], source["neck_01"][1]
        t0, t1 = hips_t[1], target["neck_01"][1]
        for bone in TORSO:
            above = bone in ("neck_01", "head")
            pivot, goal = (y1, t1) if above else (y0, t0)
            stretch = scale if above else (t1 - t0) / (y1 - y0)
            wide = scale * (1 + (girth - 1) * (0.4 if above else 1))
            moves[bone] = (np.diag([wide, stretch, wide]), np.array([0, pivot, 0]), np.array([0, goal, depth]))

        def apply(bone, p):
            m, s, t = moves[bone]
            return m @ (p - s) + t
        turns = {}
        for side in "lr":
            m, s, t = moves["spine_03"]
            shoulder = f"upperarm_{side}"
            shift = target[shoulder] - apply("spine_03", source[shoulder])
            moves[f"clavicle_{side}"] = (m, s, t + shift)
            for stem in ("upperarm", "lowerarm", "hand", "thigh", "calf"):
                bone, child = f"{stem}_{side}", f"{AIM[stem]}_{side}"
                a, b = source[child] - source[bone], target[child] - target[bone]
                if stem == "hand":
                    a2 = source[f"index_01_{side}"] - source[f"pinky_01_{side}"]
                    b2 = target[f"index_01_{side}"] - target[f"pinky_01_{side}"]
                    turn = _frame(b, b2) @ _frame(a, a2).T
                else:
                    turn = _turn(a, b)
                along = a / np.linalg.norm(a)
                stretch = np.linalg.norm(b) / np.linalg.norm(a)
                wide = scale * (girth if stem != "hand" else 1.0)
                grow = np.eye(3) * wide + np.outer(along, along) * (stretch - wide)
                turns[bone] = turn
                moves[bone] = (turn @ grow, source[bone], target[bone])
            foot, ball = f"foot_{side}", f"ball_{side}"
            flat = lambda p: np.array([p[0], 0, p[2]])
            turn = _turn(flat(source[ball] - source[foot]), flat(target[ball] - target[foot]))
            sole = v[np.unique(BASE.f[BASE.g == "body"])][:, 1].min()
            tall = target[foot][1] / (source[foot][1] - sole)
            m = turn @ np.diag([scale, tall, scale])
            moves[foot] = moves[ball] = (m, source[foot], target[foot])
            for finger in ("thumb", "index", "middle", "ring", "pinky"):
                for n in ("01", "02", "03"):
                    bone = f"{finger}_{n}_{side}"
                    child = f"{finger}_0{int(n) + 1}_{side}"
                    if n != "03":
                        a, b = source[child] - source[bone], target[child] - target[bone]
                        turns[bone] = _turn(turns[f"hand_{side}"] @ a, b) @ turns[f"hand_{side}"]
                    else:
                        turns[bone] = turns[f"{finger}_02_{side}"]
                    moves[bone] = (turns[bone] * scale, source[bone], target[bone])
        # Blend the per-bone moves with MakeHuman's own weights.
        count = len(v)
        self.w = np.zeros((count, len(SKELETON.names)))
        for bone, pairs in BASE.weights.items():
            if bone != "Root" and pairs:
                data = np.array(pairs)
                self.w[data[:, 0].astype(int), SKELETON.index["Head" if bone == "head" else bone]] += data[:, 1]
        # Helper geometry without weights follows its nearest body vertex.
        from scipy.spatial import cKDTree
        total = self.w.sum(1)
        good = total > 0.01
        if (~good).any():
            _, near = cKDTree(v[good]).query(v[~good])
            self.w[~good] = self.w[good][near]
            total = self.w.sum(1)
        self.w /= total[:, None]
        out = np.zeros_like(v)
        for bone, (m, s, t) in moves.items():
            i = SKELETON.index["Head" if bone == "head" else bone]
            use = self.w[:, i] > 0
            out[use] += self.w[use, i][:, None] * ((v[use] - s) @ m.T + t)
        self.v = out
        body = BASE.g == "body"
        self.f, self.fuv, self.uv = BASE.f[body], BASE.fuv[body], BASE.uv
        self.n = normals(self.v, self.f)
        self.moves, self.source = moves, source

    def group(self, name):
        pick = BASE.g == name
        return BASE.f[pick], BASE.fuv[pick]

    def bone(self, *names):
        """Total weight on every bone whose name starts with one of the given names."""
        pick = [i for i, n in enumerate(SKELETON.names) if n.startswith(names)]
        return self.w[:, pick].sum(1)


def normals(v, f):
    n = np.zeros_like(v)
    a = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    if f.shape[1] == 4:
        a = a + np.cross(v[f[:, 2]] - v[f[:, 0]], v[f[:, 3]] - v[f[:, 0]])
    for k in range(f.shape[1]):
        np.add.at(n, f[:, k], a)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


# --- Writing glTF ------------------------------------------------------------------------

def write_glb(path, surfaces, skinned=True, split=False):
    """surfaces: {material: dict(v, n, uv, tri, color, w[, uv2])}, one vertex per unique corner.
    On a skinned model, "fur.dense" goes into a second mesh that can be hidden far away.
    split gives every surface its own node, named after it."""
    chunks, views, accessors, primitives, materials = [], [], [], [], []
    offset = 0

    def add(array, kind, component, target=None, bounds=False):
        nonlocal offset
        data = array.tobytes()
        data += b"\0" * (-len(data) % 4)
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target:
            view["target"] = target
        views.append(view)
        accessor = {"bufferView": len(views) - 1, "componentType": component, "count": len(array), "type": kind}
        if component in (5121, 5123) and kind in ("VEC4",) and array.dtype.kind == "u" and target == 34962:
            accessor["normalized"] = bounds == "norm"
        if bounds is True:
            accessor["min"], accessor["max"] = array.min(0).tolist(), array.max(0).tolist()
        accessors.append(accessor)
        chunks.append(data)
        offset += len(data)
        return len(accessors) - 1

    for name, s in surfaces.items():
        attributes = {
            "POSITION": add(s["v"].astype("<f4"), "VEC3", 5126, 34962, True),
            "NORMAL": add(s["n"].astype("<f4"), "VEC3", 5126, 34962),
            "TEXCOORD_0": add(s["uv"].astype("<f4"), "VEC2", 5126, 34962),
        }
        if "uv2" in s:
            attributes["TEXCOORD_1"] = add(s["uv2"].astype("<f4"), "VEC2", 5126, 34962)
        color = np.clip(s.get("color", np.ones((len(s["v"]), 4))), 0, 1)
        attributes["COLOR_0"] = add((color * 255 + 0.5).astype("u1"), "VEC4", 5121, 34962, "norm")
        if skinned:
            order = np.argsort(-s["w"], axis=1)[:, :4]
            weight = np.take_along_axis(s["w"], order, 1)
            weight /= weight.sum(1, keepdims=True)
            attributes["JOINTS_0"] = add(order.astype("u1"), "VEC4", 5121, 34962)
            attributes["WEIGHTS_0"] = add(weight.astype("<f4"), "VEC4", 5126, 34962)
        tri = s["tri"].astype("<u4").reshape(-1)
        primitives.append({"attributes": attributes, "indices": add(tri, "SCALAR", 5125, 34963), "material": len(materials)})
        materials.append({"name": name, "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 1}})
    doc = {"asset": {"version": "2.0"}, "scene": 0, "materials": materials,
           "meshes": [{"name": "Body", "primitives": primitives}]}
    if skinned:
        inverse = np.linalg.inv(SKELETON.rest).transpose(0, 2, 1).astype("<f4").reshape(-1, 16)
        nodes = [dict(n) for n in SKELETON.nodes]
        body = next(i for i, n in enumerate(nodes) if n["name"] == "Mannequin")
        nodes[body] = {"name": "Body", "mesh": 0, "skin": 0}
        dense = [i for i, n in enumerate(surfaces) if "." in n]
        if dense:
            doc["meshes"] = [{"name": "Body", "primitives": [p for i, p in enumerate(primitives) if i not in dense]},
                             {"name": "Dense", "primitives": [primitives[i] for i in dense]}]
            nodes.append({"name": "Dense", "mesh": 1, "skin": 0})
            parent = next(n for n in nodes if body in n.get("children", []))
            parent["children"] = parent["children"] + [len(nodes) - 1]
            for m in materials:
                m["name"] = m["name"].split(".")[0]
        doc |= {"nodes": nodes, "scenes": [{"nodes": SKELETON.scene}],
                "skins": [{"joints": SKELETON.joints, "inverseBindMatrices": add(inverse, "MAT4", 5126)}]}
    elif split:
        doc |= {"meshes": [{"name": n.replace(".", "_"), "primitives": [p]} for n, p in zip(surfaces, primitives)],
                "nodes": [{"name": n.replace(".", "_"), "mesh": i} for i, n in enumerate(surfaces)],
                "scenes": [{"nodes": list(range(len(surfaces)))}]}
        for m in materials:
            m["name"] = m["name"].split(".")[0]
    else:
        doc |= {"nodes": [{"name": "Body", "mesh": 0}], "scenes": [{"nodes": [0]}]}
    doc |= {"bufferViews": views, "accessors": accessors, "buffers": [{"byteLength": offset}]}
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob = b"".join(chunks)
    with open(path, "wb") as file:
        file.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        file.write(struct.pack("<I4s", len(text), b"JSON") + text)
        file.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)

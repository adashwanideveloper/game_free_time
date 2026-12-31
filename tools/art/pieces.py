"""Clothing and props as numpy meshes: shells grown from a body, straps, tufts of fur, solids."""
import numpy as np
from scipy import ndimage, sparse
from scipy.spatial import cKDTree

from human import SKELETON, normals

_lattice = np.random.default_rng(7).random((32, 32, 32))


def noise3(p, frequency):
    """Smooth value noise in -1..1 at 3D points."""
    return ndimage.map_coordinates(_lattice, (np.asarray(p) * frequency + 100.3).T, order=2, mode="grid-wrap") * 2 - 1


def fbm3(p, frequency, octaves=4):
    return sum(noise3(p, frequency * 2 ** i) * 0.5 ** i for i in range(octaves)) / 1.6


class Piece:
    """A mesh with one UV per face corner. color is a per-vertex tint; sway (alpha) lets wind move it."""

    def __init__(self, material, v, f, uv, w=None, color=(1, 1, 1), sway=None, n=None):
        self.material, self.v, self.f = material, np.asarray(v, float), np.asarray(f, int)
        if self.f.shape[1] == 3:
            self.f = np.c_[self.f, self.f[:, 2]]
            uv = np.concatenate([uv, uv[:, 2:3]], 1)
        self.uv, self.w = np.asarray(uv, float), w
        self.color = np.ones((len(self.v), 3)) * np.asarray(color)
        self.sway = np.zeros(len(self.v)) if sway is None else sway
        self.n = n

    def solve_normals(self):
        if self.n is None:
            # Weld by position, so seams stay smooth.
            _, first, back = np.unique(np.round(self.v, 5), axis=0, return_index=True, return_inverse=True)
            back = back.reshape(-1)
            self.n = normals(self.v[first], back[self.f])[back]
        return self.n

    def moved(self, matrix=None, offset=(0, 0, 0)):
        if matrix is not None:
            self.v = self.v @ np.asarray(matrix).T
            if self.n is not None:
                self.n = self.n @ np.asarray(matrix).T
        self.v = self.v + np.asarray(offset)
        return self

    def bound(self, bone):
        self.w = np.zeros((len(self.v), len(SKELETON.names)))
        self.w[:, SKELETON.index[bone]] = 1
        return self

    def follow(self, human, k=6):
        body = np.unique(human.f)
        distance, near = cKDTree(human.v[body]).query(self.v, k=k)
        share = 1 / (distance + 0.004)
        self.w = (human.w[body[near]] * (share / share.sum(1, keepdims=True))[..., None]).sum(1)
        return self


def _edges(f):
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 3]], f[:, [3, 0]]])
    return e


def relax(v, f, rounds, keep=None, strength=0.5):
    e = _edges(f)
    e = e[e[:, 0] != e[:, 1]]
    n = len(v)
    a = sparse.coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (n, n)).tocsr()
    a.data[:] = 1
    degree = np.maximum(np.asarray(a.sum(1)).ravel(), 1)
    v = v.copy()
    for _ in range(rounds):
        moved = v + strength * ((a @ v) / degree[:, None] - v)
        if keep is not None:
            moved[keep] = v[keep]
        v = moved
    return v


def rim(f):
    """Boundary edges, in face order."""
    e = _edges(f)
    e = e[e[:, 0] != e[:, 1]]
    key = np.sort(e, 1)
    _, index, count = np.unique(key, axis=0, return_index=True, return_counts=True)
    return e[index[count == 1]]


def subdivide(v, f, uv, *extra):
    """Splits every quad in four, carrying per-vertex arrays along."""
    corners = np.stack([f, np.roll(f, -1, 1)], -1).reshape(-1, 2)
    key, back = np.unique(np.sort(corners, 1), axis=0, return_inverse=True)
    back = back.reshape(-1, 4)
    n = len(v)
    mids, centre = n + back, n + len(key) + np.arange(len(f))[:, None]

    def spread(a):
        return np.concatenate([a, a[key].mean(1), a[f].mean(1)])
    uv_mid, uv_centre = (uv + np.roll(uv, -1, 1)) / 2, uv.mean(1, keepdims=True)
    faces, uvs = [], []
    for k in range(4):
        p = (k + 3) % 4
        faces.append(np.stack([f[:, k], mids[:, k], centre[:, 0], mids[:, p]], 1))
        uvs.append(np.stack([uv[:, k], uv_mid[:, k], uv_centre[:, 0], uv_mid[:, p]], 1))
    return (spread(v), np.concatenate(faces), np.concatenate(uvs)) + tuple(spread(a) for a in extra)


def _calm(v, f):
    """Normals without the noise of very small faces."""
    n = relax(normals(v, f), f, 8)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def shell(human, mask, offset, material, color=(1, 1, 1), smooth=4, wrinkle=0.0, frequency=9.0, tiles=5.0,
          fine=0, thickness=0.02, squash=(1, 1, 1)):
    """A garment: the masked part of the body, smoothed, grown outwards and wrinkled."""
    pick = mask[human.f].all(1)
    used, f = np.unique(human.f[pick], return_inverse=True)
    f = f.reshape(-1, 4)
    v, w, uv = human.v[used], human.w[used], human.uv[human.fuv[pick]] * tiles
    v = relax(v, f, smooth)
    grow = offset[used] if isinstance(offset, np.ndarray) else np.full(len(v), float(offset))
    v = v + _calm(v, f) * grow[:, None]
    for _ in range(fine):
        v, f, uv, w, grow = subdivide(v, f, uv, w, grow)
        v = relax(v, f, 1)
    if wrinkle:
        p = v * np.array([1, 0.45, 1]) * squash
        fold = 1 - np.abs(fbm3(p, frequency, 3)) * 2.2
        v = v + _calm(v, f) * (fold * wrinkle)[:, None]
    # Tiny faces crumple when they are blown up; pull them flat between their neighbours.
    size = np.linalg.norm(np.cross(v[f[:, 2]] - v[f[:, 0]], v[f[:, 3]] - v[f[:, 1]]), axis=1) / 2
    largest = np.zeros(len(v))
    np.maximum.at(largest, f.reshape(-1), np.repeat(size, 4))
    tiny = (largest < 6e-5) & (np.abs(v[:, 0]) < 0.25) & (v[:, 1] > 1.05) & (v[:, 1] < 1.42)
    if tiny.any():
        for _ in range(3):
            near = np.zeros(len(v), bool)
            near[f[tiny[f].any(1)].reshape(-1)] = True
            tiny |= near
        v = relax(v, f, 400, ~tiny)
    n = normals(v, f)
    # Turn the open edges inwards so the garment has visible thickness.
    e = rim(f)
    base = len(v)
    ring, order = np.unique(e, return_inverse=True)
    order = order.reshape(-1, 2)
    inner = v[ring] - n[ring] * thickness
    f_rim = np.stack([e[:, 1], e[:, 0], base + order[:, 0], base + order[:, 1]], 1)
    uv_of = np.zeros((len(v), 2))
    uv_of[f.reshape(-1)] = uv.reshape(-1, 2)
    uv_rim = np.stack([uv_of[e[:, 1]], uv_of[e[:, 0]], uv_of[e[:, 0]] + 0.05, uv_of[e[:, 1]] + 0.05], 1)
    piece = Piece(material, np.r_[v, inner], np.r_[f, f_rim], np.r_[uv, uv_rim], np.r_[w, w[ring]], color)
    return piece


def grid(material, points, uv_scale=(1, 1), closed=False, color=(1, 1, 1), sway=None):
    """A sheet or tube from a rows x columns grid of points."""
    points = np.asarray(points, float)
    if closed:
        points = np.concatenate([points, points[:, :1]], 1)
    rows, columns = points.shape[:2]
    index = np.arange(rows * columns).reshape(rows, columns)
    f = np.stack([index[:-1, :-1], index[:-1, 1:], index[1:, 1:], index[1:, :-1]], -1).reshape(-1, 4)
    u, t = np.meshgrid(np.linspace(0, uv_scale[0], columns), np.linspace(0, uv_scale[1], rows))
    uv = np.stack([u, t], -1).reshape(-1, 2)[f]
    if closed:
        # Face outwards whichever way the rings were listed.
        away = (points - points[:, :-1].mean(1, keepdims=True)).reshape(-1, 3)
        if (normals(points.reshape(-1, 3), f) * away).sum() < 0:
            f, uv = f[:, ::-1], uv[:, ::-1]
    return Piece(material, points.reshape(-1, 3), f, uv, color=color, sway=None if sway is None else np.asarray(sway).reshape(-1))


def tube(material, path, radii, sides=8, uv_scale=(1, 3), color=(1, 1, 1), ridges=0.0, flat=1.0):
    """A tapering tube along a path, used for horns, handles and rope."""
    path = np.asarray(path, float)
    radii = np.broadcast_to(radii, len(path)).astype(float)
    tangent = np.gradient(path, axis=0)
    tangent /= np.linalg.norm(tangent, axis=1, keepdims=True)
    side = np.cross(tangent[0], [0.31, 0.17, 0.93])
    rings = []
    for p, t, r, i in zip(path, tangent, radii, range(len(path))):
        side = side - t * (side @ t)
        side /= np.linalg.norm(side)
        up = np.cross(t, side)
        a = np.linspace(0, 2 * np.pi, sides, endpoint=False)
        r = r * (1 + ridges * (i % 2))
        rings.append(p + r * (np.cos(a)[:, None] * side + np.sin(a)[:, None] * up * flat))
    # Collapse both ends to close the tube.
    rings = [np.repeat(path[:1], sides, 0)] + rings + [np.repeat(path[-1:], sides, 0)]
    return grid(material, np.array(rings), uv_scale, True, color)


def lathe(material, profile, sides=20, uv_scale=(3, 1), color=(1, 1, 1)):
    """Spins (radius, height) pairs round the Y axis."""
    a = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    rings = [[(r * np.cos(t), y, r * np.sin(t)) for t in a] for r, y in profile]
    return grid(material, np.array(rings), uv_scale, True, color)


def box(material, size, at=(0, 0, 0), bevel=0.15, color=(1, 1, 1), tiles=2.0, cuts=3, rough=0.0):
    """A cube with rounded edges and, if asked, an uneven surface."""
    size = np.asarray(size, float)
    pieces_v, pieces_f, pieces_uv, base = [], [], [], 0
    t = np.linspace(-1, 1, cuts + 1)
    a, b = np.meshgrid(t, t)
    index = np.arange((cuts + 1) ** 2).reshape(cuts + 1, cuts + 1)
    f = np.stack([index[:-1, :-1], index[:-1, 1:], index[1:, 1:], index[1:, :-1]], -1).reshape(-1, 4)
    for axis in range(3):
        for sign in (-1, 1):
            p = np.zeros((a.size, 3))
            p[:, axis] = sign
            p[:, (axis + 1) % 3], p[:, (axis + 2) % 3] = a.ravel() * sign, b.ravel()
            uv = np.stack([a.ravel() * size[(axis + 1) % 3], b.ravel() * size[(axis + 2) % 3]], -1) * tiles / 2
            pieces_v.append(p)
            pieces_f.append(f + base)
            pieces_uv.append(uv[f])
            base += len(p)
    v = np.concatenate(pieces_v)
    radius = bevel * size.min() / 2
    core = np.clip(v * size / 2, -(size / 2 - radius), size / 2 - radius)
    away = v * size / 2 - core
    length = np.linalg.norm(away, axis=1, keepdims=True)
    v = core + away / np.maximum(length, 1e-9) * np.minimum(length, radius)
    if rough:
        v = v + np.stack([noise3(v + s, 5 / size.max()) for s in (0, 9, 18)], -1) * rough
    return Piece(material, v + np.asarray(at), np.concatenate(pieces_f), np.concatenate(pieces_uv), color=color)


def ball(material, radius, at=(0, 0, 0), sides=14, color=(1, 1, 1), stretch=(1, 1, 1), tiles=(2, 1)):
    t = np.linspace(0, np.pi, sides // 2 + 1)
    piece = lathe(material, [(np.sin(a) * radius, np.cos(a) * radius) for a in t], sides, tiles, color)
    return piece.moved(np.diag(stretch), at)


def turn(axis, degrees):
    axis = np.asarray(axis, float) / np.linalg.norm(axis)
    a = np.radians(degrees)
    k = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
    return np.eye(3) + np.sin(a) * k + (1 - np.cos(a)) * k @ k


def aim(direction, up=(0, 1, 0)):
    """Rotation that points +Y along a direction."""
    y = np.asarray(direction, float) / np.linalg.norm(direction)
    x = np.cross(up if abs(y @ np.asarray(up, float)) < 0.95 else (0, 0, 1), y)
    x /= np.linalg.norm(x)
    return np.stack([x, y, np.cross(x, y)], 1)


def band(pieces, axis, at, width, offset, material="leather", color=(1, 1, 1), centre=None, sides=28, within=0.3, tiles=6):
    """A belt or cuff that wraps whatever the given pieces already cover. axis: 0 for arms, 1 for legs and waist."""
    v = np.concatenate([p.v for p in pieces])
    others = [i for i in range(3) if i != axis]
    around = np.ones(len(v), bool) if centre is None else np.linalg.norm(v[:, others] - np.asarray(centre), axis=1) < within
    slab = max(width, 0.03)
    near = around & (np.abs(v[:, axis] - at) < slab)
    while near.sum() < 24 and slab < 0.3:
        slab *= 1.3
        near = around & (np.abs(v[:, axis] - at) < slab)
    p = v[near][:, others]
    middle = p.mean(0) if centre is None else np.asarray(centre)
    angle, radius = np.arctan2(*(p - middle).T[::-1]), np.linalg.norm(p - middle, axis=1)
    a = np.linspace(-np.pi, np.pi, sides, endpoint=False)
    reach = []
    for t in a:
        d = np.abs((angle - t + np.pi) % (2 * np.pi) - np.pi)
        close = d < 0.35
        reach.append(np.percentile(radius[close], 92) if close.any() else np.median(radius))
    reach = ndimage.gaussian_filter1d(np.array(reach), 1.0, mode="wrap") + offset
    rings = []
    for along, extra in ((-0.5, -0.012), (-0.5, 0), (-0.25, 0.003), (0.25, 0.003), (0.5, 0), (0.5, -0.012)):
        ring = np.zeros((sides, 3))
        ring[:, axis] = at + along * width
        ring[:, others[0]] = middle[0] + np.cos(a) * (reach + extra)
        ring[:, others[1]] = middle[1] + np.sin(a) * (reach + extra)
        rings.append(ring)
    rings = np.array(rings)
    return grid(material, rings, (tiles, width * 5), True, color)


def strap(surface, path, width, lift, material="leather", color=(1, 1, 1), samples=40, tiles=5):
    """A ribbon laid over a surface (v, n) along a rough 3D path."""
    v, n = surface
    path = np.asarray(path, float)
    t = np.linspace(0, len(path) - 1, samples)
    points = np.stack([np.interp(t, np.arange(len(path)), path[:, i]) for i in range(3)], -1)
    _, near = cKDTree(v).query(points, k=8)
    normal = ndimage.gaussian_filter1d(n[near].mean(1), 2, axis=0)
    normal /= np.linalg.norm(normal, axis=1, keepdims=True)
    height = (v[near] * normal[:, None]).sum(-1).max(1)
    points = points + normal * (height - (points * normal).sum(1))[:, None]
    points = ndimage.gaussian_filter1d(points, 1.5, axis=0, mode="nearest") + normal * lift
    side = np.cross(np.gradient(points, axis=0), normal)
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    rows = [points + side * width * s + normal * h for s, h in
            ((0.5, -0.012), (0.5, 0), (0.25, 0.004), (-0.25, 0.004), (-0.5, 0), (-0.5, -0.012))]
    piece = grid(material, np.array(rows), (tiles, width * 6), color=color)
    if (normals(piece.v, piece.f).reshape(6, samples, 3)[2] * normal).sum() < 0:
        piece.f, piece.uv = piece.f[:, ::-1], piece.uv[:, ::-1]
    return piece


def tufts(v, n, w, count, length, width, seed=0, fall=0.8, material="fur", root=(0.35, 0.33, 0.3), tip=(1, 1, 1),
          lift=0.35, segments=3, curl=0.25, density=None):
    """Tapering locks of hair rooted on a surface, hanging down by `fall`."""
    rng = np.random.default_rng(seed)
    p = None if density is None else density / density.sum()
    pick = rng.choice(len(v), count, p=p)
    base, out, weight = v[pick], n[pick], w[pick]
    base = base + rng.normal(0, 0.012, (count, 3))
    long = length * rng.uniform(0.55, 1.25, count)[:, None]
    down = np.array([0, -1.0, 0]) + rng.normal(0, 0.28, (count, 3))
    flow = out * lift + down * fall
    flow /= np.linalg.norm(flow, axis=1, keepdims=True)
    side = np.cross(flow, out)
    side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-6)
    side = side + rng.normal(0, 0.25, side.shape)
    rows = segments + 1
    vs, ns, cs = [], [], []
    for i in range(rows):
        t = i / segments
        # Leave the skin outwards, then droop.
        centre = base + flow * long * t + out * long * (0.30 * np.sin(t * np.pi * 0.7)) + down * long * curl * t * t
        wide = width * (1 - t ** 1.6) * rng.uniform(0.8, 1.1, count)[:, None] + 0.0008
        for s in (-1, 0, 1):
            vs.append(centre + side * wide * s * 0.5 + out * wide * 0.28 * (1 - abs(s)))
            ns.append(out * 0.8 + side * s * 0.75 + np.array([0, 0.25, 0]))
            shade = np.asarray(root) * (1 - t) + np.asarray(tip) * t
            cs.append(np.ones((count, 1)) * shade * rng.uniform(0.75, 1.15, (count, 1)) if i == 0 and s == -1 else np.ones((count, 1)) * shade)
    v3, n3, c3 = (np.stack(a, 1).reshape(-1, 3) for a in (vs, ns, cs))
    per = rows * 3
    tone = rng.uniform(0.7, 1.2, count)
    c3 = c3 * np.repeat(tone, per)[:, None]
    f, uv = [], []
    shift = rng.random((count, 1, 2))
    for i in range(segments):
        for s in (0, 1):
            f.append(np.array([i * 3 + s, i * 3 + s + 1, i * 3 + s + 4, i * 3 + s + 3])[::-1])
            uv.append(np.array([[s * 0.06, i * 0.2], [s * 0.06 + 0.06, i * 0.2], [s * 0.06 + 0.06, i * 0.2 + 0.2], [s * 0.06, i * 0.2 + 0.2]])[::-1])
    f = (np.arange(count)[:, None, None] * per + np.array(f)).reshape(-1, 4)
    uv = (shift[:, None] + np.array(uv)[None]).reshape(-1, 4, 2)
    n3 = n3 / np.linalg.norm(n3, axis=1, keepdims=True)
    return Piece(material, v3, f, uv, np.repeat(weight, per, 0), c3, n=n3)


def occlusion(pieces, rays=28, reach=0.35, strength=0.85, floor=False):
    """Darkens each vertex colour by how enclosed the vertex is."""
    import bpy  # noqa: F401  (provides mathutils)
    from mathutils.bvhtree import BVHTree
    from mathutils import Vector
    v, f, base = [], [], 0
    for p in pieces:
        p.solve_normals()
        v.append(p.v)
        f.append(p.f + base)
        base += len(p.v)
    faces = [tuple(dict.fromkeys(q)) for q in np.concatenate(f).tolist()]
    tree = BVHTree.FromPolygons(np.concatenate(v).tolist(), [q for q in faces if len(q) > 2])
    i = np.arange(rays) + 0.5
    phi, z = i * 2.399963, 1 - i / rays
    dome = np.stack([np.cos(phi) * np.sqrt(1 - z * z), np.sin(phi) * np.sqrt(1 - z * z), z], -1)
    for p in pieces:
        keys, first, back = np.unique(np.round(np.c_[p.v, p.n], 3), axis=0, return_index=True, return_inverse=True)
        light = np.zeros(len(first))
        for j, k in enumerate(first):
            n = p.n[k]
            x = np.cross(n, (0.3, 0.9, 0.2))
            x /= max(np.linalg.norm(x), 1e-6)
            rotated = dome @ np.stack([x, np.cross(n, x), n])
            start = Vector(p.v[k] + n * 0.004)
            seen = 0.0
            for d in rotated:
                hit = tree.ray_cast(start, Vector(d), reach)[3]
                seen += 1.0 if hit is None else (hit / reach) ** 1.3
            light[j] = seen / rays
        light = light[back.reshape(-1)]
        much = strength * (0.65 if p.material == "fur" else 1.0)
        p.color = p.color * (1 - much + much * np.clip(light * 1.15, 0, 1) ** 1.2)[:, None]


def surfaces(pieces, skinned=True):
    """Merges pieces by material into unique-corner triangle lists for write_glb."""
    result = {}
    for material in dict.fromkeys(p.material for p in pieces):
        parts, base = [], 0
        for p in (q for q in pieces if q.material == material):
            n = p.solve_normals()
            corners = np.c_[p.f.reshape(-1), np.round(p.uv.reshape(-1, 2), 5)]
            unique, back = np.unique(corners, axis=0, return_inverse=True)
            index = unique[:, 0].astype(int)
            quad = back.reshape(-1, 4)
            tri = np.concatenate([quad[:, [0, 1, 2]], quad[:, [0, 2, 3]]])
            tri = tri[(tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])]
            part = {"v": p.v[index], "n": n[index], "uv": unique[:, 1:], "color": np.c_[p.color, p.sway][index], "tri": tri + base}
            if skinned:
                part["w"] = p.w[index]
            parts.append(part)
            base += len(index)
        result[material] = {k: np.concatenate([q[k] for q in parts]) for k in parts[0]}
    return result


def reduce(piece, ratio):
    """Fewer triangles for shapes only seen from afar (positions and tint only)."""
    import bpy
    mesh = bpy.data.meshes.new("reduce")
    mesh.from_pydata(piece.v.tolist(), [], [tuple(dict.fromkeys(q)) for q in piece.f.tolist()])
    item = bpy.data.objects.new("reduce", mesh)
    bpy.context.scene.collection.objects.link(item)
    modifier = item.modifiers.new("d", "DECIMATE")
    modifier.ratio, modifier.use_collapse_triangulate = ratio, True
    result = item.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    v = np.array([p.co for p in result.vertices])
    f = np.array([tuple(p.vertices) for p in result.polygons])
    bpy.data.objects.remove(item)
    return Piece(piece.material, v, f, np.zeros((len(f), 3, 2)), color=piece.color.mean(0))

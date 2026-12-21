"""Builds guardian.glb: the stone Guardian that wakes in the shrines.

A rigged, animated low-poly stone giant (about 4.2 m tall) with a copper chest plate and glowing
gold eyes. Each body part is a rounded, chipped stone block skinned rigidly to one bone.
Animations: Idle, Walk, Warn (roar), Attack (two-fist slam), Death. Faces +Z like the other animals.

Usage: python make_guardian.py out.glb
"""
import json, math, struct, sys
import numpy as np

rng = np.random.default_rng(4)

# ----------------------------------------------------------------- skeleton (name, parent, local offset)
BONES = [
    ("Root", None, (0, 0, 0)),
    ("Hips", "Root", (0, 1.75, 0)),
    ("Chest", "Hips", (0, 0.55, 0)),
    ("Head", "Chest", (0, 1.25, 0.12)),
    ("ShoulderL", "Chest", (1.05, 0.95, 0)),
    ("ElbowL", "ShoulderL", (0, -0.95, 0)),
    ("ShoulderR", "Chest", (-1.05, 0.95, 0)),
    ("ElbowR", "ShoulderR", (0, -0.95, 0)),
    ("LegL", "Hips", (0.45, -0.1, 0)),
    ("KneeL", "LegL", (0, -0.8, 0)),
    ("LegR", "Hips", (-0.45, -0.1, 0)),
    ("KneeR", "LegR", (0, -0.8, 0)),
]
IDX = {b[0]: i for i, b in enumerate(BONES)}


def bind_pos(name):
    p = np.zeros(3)
    while name:
        b = BONES[IDX[name]]
        p += np.array(b[2], float)
        name = b[1]
    return p


# ----------------------------------------------------------------- geometry
STONE, DARK, COPPER, GOLD = 0, 1, 2, 3
parts = {m: {"pos": [], "nrm": [], "col": [], "jnt": []} for m in range(4)}


def block(bone, center, size, mat, radius=0.12, chip=0.05, n=3, tint=1.0):
    """A rounded, slightly irregular box, flat-shaded, skinned to one bone."""
    c = np.array(center, float)
    half = np.array(size, float) / 2
    r = min(radius, *(half * 0.9))
    inner = half - r
    faces = []
    for axis in range(3):
        for sign in (-1, 1):
            u, v = [a for a in range(3) if a != axis]
            grid = np.zeros((n + 1, n + 1, 3))
            for i in range(n + 1):
                for j in range(n + 1):
                    p = np.zeros(3)
                    p[axis] = sign
                    p[u] = -1 + 2 * i / n
                    p[v] = -1 + 2 * j / n
                    grid[i, j] = p
            for i in range(n):
                for j in range(n):
                    a, b, cc, d = grid[i, j], grid[i + 1, j], grid[i + 1, j + 1], grid[i, j + 1]
                    quad = [a, b, cc, d] if sign > 0 else [a, d, cc, b]
                    if axis == 1:
                        quad = quad[::-1]
                    faces.append(quad)
    cache = {}

    def shape(p):
        k = tuple(np.round(p, 4))
        if k not in cache:
            q = p * half
            clamped = np.clip(q, -inner, inner)
            off = q - clamped
            ln = np.linalg.norm(off)
            pos = clamped + (off / ln * r if ln > 1e-9 else 0)
            pos = pos + rng.normal(0, chip, 3) * (0.6 + 0.4 * np.abs(p))
            cache[k] = pos + c
        return cache[k]

    jb = IDX[bone]
    for quad in faces:
        vs = [shape(p) for p in quad]
        for tri in ((vs[0], vs[1], vs[2]), (vs[0], vs[2], vs[3])):
            nrm = np.cross(tri[1] - tri[0], tri[2] - tri[0])
            ln = np.linalg.norm(nrm)
            if ln < 1e-9:
                continue
            nrm /= ln
            shade = tint * (0.86 + 0.18 * rng.random())
            for p in tri:
                parts[mat]["pos"].append(p)
                parts[mat]["nrm"].append(nrm)
                parts[mat]["col"].append((shade, shade, shade, 1.0))
                parts[mat]["jnt"].append(jb)


def at(bone, off):
    return bind_pos(bone) + np.array(off, float)


# Torso, pelvis and back rocks
block("Hips", at("Hips", (0, 0.05, 0)), (1.25, 0.6, 0.85), STONE, 0.15, 0.04)
block("Hips", at("Hips", (0, 0.3, 0)), (1.0, 0.25, 0.7), DARK, 0.06, 0.02)
block("Chest", at("Chest", (0, 0.65, 0)), (2.0, 1.35, 1.15), STONE, 0.22, 0.06, 4)
block("Chest", at("Chest", (0, 0.72, 0.6)), (1.05, 0.9, 0.12), COPPER, 0.05, 0.01)        # chest plate
block("Chest", at("Chest", (0, 0.72, 0.67)), (0.38, 0.38, 0.06), GOLD, 0.06, 0.005)        # glowing seal on the plate
for x, y, s in ((-0.55, 1.15, 0.55), (0.6, 1.2, 0.5), (0.0, 1.35, 0.6), (-0.2, 0.5, 0.45), (0.45, 0.35, 0.4)):
    block("Chest", at("Chest", (x, y, -0.55)), (s, s * 0.8, s * 0.6), STONE, 0.12, 0.07, 2, 0.85)
# Head with brow, jaw and eyes
block("Head", at("Head", (0, 0.32, 0)), (0.78, 0.7, 0.72), STONE, 0.12, 0.04)
block("Head", at("Head", (0, 0.5, 0.33)), (0.82, 0.16, 0.2), DARK, 0.05, 0.02)
block("Head", at("Head", (0, 0.06, 0.24)), (0.6, 0.18, 0.4), DARK, 0.05, 0.02)
for x in (-0.18, 0.18):
    block("Head", at("Head", (x, 0.36, 0.37)), (0.15, 0.09, 0.05), GOLD, 0.03, 0.0)
# Arms: boulder shoulders, upper arms, heavy forearms and fists
for side, s in (("L", 1), ("R", -1)):
    sh, el = "Shoulder" + side, "Elbow" + side
    block(sh, at(sh, (0.12 * s, 0.1, 0)), (0.85, 0.7, 0.85), STONE, 0.18, 0.06)
    block(sh, at(sh, (0, -0.45, 0)), (0.55, 0.8, 0.55), DARK, 0.1, 0.04)
    block(el, at(el, (0, -0.45, 0)), (0.72, 0.95, 0.72), STONE, 0.14, 0.05)
    block(el, at(el, (0, -0.25, 0)), (0.78, 0.12, 0.78), COPPER, 0.03, 0.01)              # copper band
    block(el, at(el, (0, -1.1, 0.05)), (0.85, 0.7, 0.85), STONE, 0.16, 0.06)              # fist
    leg, knee = "Leg" + side, "Knee" + side
    block(leg, at(leg, (0, -0.38, 0)), (0.62, 0.85, 0.65), STONE, 0.12, 0.05)
    block(knee, at(knee, (0, -0.42, 0)), (0.68, 0.85, 0.72), STONE, 0.12, 0.05)
    block(knee, at(knee, (0, -0.8, 0.14)), (0.78, 0.25, 1.05), DARK, 0.08, 0.03)          # foot

# ----------------------------------------------------------------- animation helpers
def quat(axis, deg):
    a = math.radians(deg) / 2
    ax = np.array(axis, float); ax /= np.linalg.norm(ax)
    return [*(ax * math.sin(a)), math.cos(a)]


def qmul(a, b):
    x1, y1, z1, w1 = a; x2, y2, z2, w2 = b
    return [w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2, w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
            w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2, w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2]


def rx(d): return quat((1, 0, 0), d)
def ry(d): return quat((0, 1, 0), d)
def rz(d): return quat((0, 0, 1), d)


def clip(name, length, fps, fn, loop=True):
    """fn(t01) -> {bone: quaternion or ('t', xyz)}. Sampled into keyframes."""
    frames = int(length * fps) + 1
    times = [i / fps for i in range(frames)]
    tracks = {}
    for t in times:
        u = (t / length) % 1.0 if loop else min(1.0, t / length)
        for bone, val in fn(u).items():
            tracks.setdefault(bone, []).append(val)
    return name, times, tracks


S = lambda u, k=1.0, ph=0.0: math.sin((u * k + ph) * 2 * math.pi)


def idle(u):
    return {"Chest": rx(2 + 1.5 * S(u)), "Head": qmul(ry(10 * S(u, 1, 0.1)), rx(-2 * S(u))),
            "ShoulderL": qmul(rz(6 + 2 * S(u)), rx(4 * S(u, 1, .2))), "ShoulderR": qmul(rz(-6 - 2 * S(u)), rx(4 * S(u, 1, .7))),
            "ElbowL": rx(-12), "ElbowR": rx(-12), "Hips": ("t", (0, 1.75 + 0.02 * S(u, 2), 0))}


def walk(u):
    sw = S(u)
    return {"LegL": rx(-28 * sw), "LegR": rx(28 * sw), "KneeL": rx(max(0, 35 * S(u, 1, .25))), "KneeR": rx(max(0, 35 * S(u, 1, .75))),
            "ShoulderL": qmul(rz(8), rx(22 * sw)), "ShoulderR": qmul(rz(-8), rx(-22 * sw)), "ElbowL": rx(-20), "ElbowR": rx(-20),
            "Chest": qmul(rx(7), ry(6 * sw)), "Head": rx(-4), "Hips": ("t", (0, 1.75 - 0.08 * abs(S(u, 1, .25)) + 0.04, 0))}


def ease(x):
    x = min(1, max(0, x)); return x * x * (3 - 2 * x)


def attack(u):
    up = ease(u / 0.45)
    down = ease((u - 0.45) / 0.15)
    back = ease((u - 0.75) / 0.25)
    raise_ = -165 * up * (1 - down) - 55 * down * (1 - back)
    lean = -10 * up * (1 - down) + 22 * down * (1 - back)
    return {"ShoulderL": qmul(rz(10 * (1 - up)), rx(raise_)), "ShoulderR": qmul(rz(-10 * (1 - up)), rx(raise_)),
            "ElbowL": rx(-35 * up * (1 - down) - 10), "ElbowR": rx(-35 * up * (1 - down) - 10),
            "Chest": rx(lean), "Head": rx(-lean * 0.4), "Hips": ("t", (0, 1.75 - 0.15 * down * (1 - back), 0)),
            "LegL": rx(-8 * down * (1 - back)), "LegR": rx(12 * down * (1 - back)), "KneeL": rx(15 * down * (1 - back)), "KneeR": rx(15 * down * (1 - back))}


def warn(u):
    a = ease(u / 0.3) * (1 - ease((u - 0.8) / 0.2))
    shake = 3 * S(u, 9) * a
    return {"Chest": rx(-12 * a + shake), "Head": rx(-28 * a), "ShoulderL": qmul(rz(70 * a + 6), rx(-30 * a)), "ShoulderR": qmul(rz(-70 * a - 6), rx(-30 * a)),
            "ElbowL": rx(-50 * a), "ElbowR": rx(-50 * a), "Hips": ("t", (0, 1.75, 0))}


def death(u):
    k = ease(u / 0.35)          # knees give way
    f = ease((u - 0.3) / 0.55)  # topple forward
    return {"KneeL": rx(70 * k), "KneeR": rx(70 * k), "LegL": rx(-50 * k), "LegR": rx(-50 * k),
            "Hips": ("t", (0, 1.75 - 0.75 * k - 0.55 * f, 0.4 * f)), "Root": rx(80 * f),
            "Chest": rx(15 * k), "Head": rx(20 * f), "ShoulderL": rz(25 * f), "ShoulderR": rz(-25 * f)}


CLIPS = [clip("Idle", 2.4, 15, idle), clip("Walk", 1.3, 20, walk), clip("Attack", 1.5, 24, attack),
         clip("Warn", 1.8, 20, warn), clip("Death", 2.0, 20, death, loop=False)]

# ----------------------------------------------------------------- write GLB
blob = bytearray(); views = []; accs = []


def add(arr, comp, typ, target=None, minmax=False):
    arr = np.ascontiguousarray(arr)
    while len(blob) % 4:
        blob.append(0)
    off = len(blob); blob.extend(arr.tobytes())
    v = {"buffer": 0, "byteOffset": off, "byteLength": arr.nbytes}
    if target:
        v["target"] = target
    views.append(v)
    a = {"bufferView": len(views) - 1, "componentType": comp, "count": int(arr.shape[0]), "type": typ}
    if minmax:
        a["min"] = arr.min(0).tolist() if arr.ndim > 1 else [float(arr.min())]
        a["max"] = arr.max(0).tolist() if arr.ndim > 1 else [float(arr.max())]
    accs.append(a)
    return len(accs) - 1


prims = []
for m, d in parts.items():
    if not d["pos"]:
        continue
    pos = np.array(d["pos"], np.float32); nrm = np.array(d["nrm"], np.float32); col = np.array(d["col"], np.float32)
    jnt = np.zeros((len(pos), 4), np.uint16); jnt[:, 0] = d["jnt"]
    wgt = np.zeros((len(pos), 4), np.float32); wgt[:, 0] = 1
    prims.append({"attributes": {"POSITION": add(pos, 5126, "VEC3", 34962, True), "NORMAL": add(nrm, 5126, "VEC3", 34962),
                                 "COLOR_0": add(col, 5126, "VEC4", 34962), "JOINTS_0": add(jnt, 5123, "VEC4", 34962),
                                 "WEIGHTS_0": add(wgt, 5126, "VEC4", 34962)}, "material": m})

materials = [
    {"name": "Stone", "pbrMetallicRoughness": {"baseColorFactor": [0.62, 0.56, 0.47, 1], "metallicFactor": 0, "roughnessFactor": 0.95}},
    {"name": "DarkStone", "pbrMetallicRoughness": {"baseColorFactor": [0.36, 0.33, 0.29, 1], "metallicFactor": 0, "roughnessFactor": 0.95}},
    {"name": "Copper", "pbrMetallicRoughness": {"baseColorFactor": [0.72, 0.42, 0.24, 1], "metallicFactor": 0.85, "roughnessFactor": 0.4}},
    {"name": "GlowGold", "emissiveFactor": [1.0, 0.72, 0.25], "pbrMetallicRoughness": {"baseColorFactor": [1.0, 0.8, 0.35, 1], "metallicFactor": 0, "roughnessFactor": 0.5}},
]

nodes = []
for name, parent, off in BONES:
    nodes.append({"name": name, "translation": list(map(float, off))})
for i, (name, parent, off) in enumerate(BONES):
    if parent:
        nodes[IDX[parent]].setdefault("children", []).append(i)
mesh_node = len(nodes)
nodes.append({"name": "GuardianMesh", "mesh": 0, "skin": 0})
scene_root = len(nodes)
nodes.append({"name": "Guardian", "children": [0, mesh_node]})

ibm = np.zeros((len(BONES), 16), np.float32)
for i, (name, _, _) in enumerate(BONES):
    m = np.eye(4); m[:3, 3] = -bind_pos(name)
    ibm[i] = m.T.reshape(-1)
skin = {"joints": list(range(len(BONES))), "skeleton": 0, "inverseBindMatrices": add(ibm, 5126, "MAT4")}

animations = []
for name, times, tracks in CLIPS:
    t_acc = add(np.array(times, np.float32), 5126, "SCALAR", minmax=True)
    samplers, channels = [], []
    for bone, vals in tracks.items():
        if isinstance(vals[0], tuple) and vals[0][0] == "t":
            data = np.array([v[1] for v in vals], np.float32); path = "translation"; typ = "VEC3"
        else:
            data = np.array(vals, np.float32); path = "rotation"; typ = "VEC4"
        samplers.append({"input": t_acc, "output": add(data, 5126, typ), "interpolation": "LINEAR"})
        channels.append({"sampler": len(samplers) - 1, "target": {"node": IDX[bone], "path": path}})
    animations.append({"name": name, "samplers": samplers, "channels": channels})

gltf = {"asset": {"version": "2.0", "generator": "The Tenth Seal original guardian"}, "scene": 0, "scenes": [{"nodes": [scene_root]}],
        "nodes": nodes, "meshes": [{"name": "Guardian", "primitives": prims}], "skins": [skin], "materials": materials,
        "animations": animations, "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
js = json.dumps(gltf, separators=(",", ":")).encode()
js += b" " * ((4 - len(js) % 4) % 4)
while len(blob) % 4:
    blob.append(0)
out = sys.argv[1] if len(sys.argv) > 1 else "guardian.glb"
with open(out, "wb") as f:
    f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
    f.write(struct.pack("<II", len(js), 0x4E4F534A)); f.write(js)
    f.write(struct.pack("<II", len(blob), 0x004E4942)); f.write(blob)
print("wrote", out, sum(len(d["pos"]) for d in parts.values()) // 3, "triangles")

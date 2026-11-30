"""Jeepney Jam character sculpts, rigging and glTF export.

Run headless from this directory's parent:
    blender -b --python art/characters.py
Options via environment:
    JJ_ONLY=male_avg,husband   build only these models
    JJ_PREVIEW=/tmp/dir        also write Workbench preview sheets

Each model is one .glb in assets/characters/ holding the eleven-bone rig and
many named mesh pieces (body chunks, heads, hair, tops, bottoms, footwear,
hats and props). The game picks pieces per person and recolours the
materials skin, hair, shirt, shirt2, pants, shoes and accent. Materials named
`fixed_RRGGBB_finish` keep their colour. Objects whose name ends in `#noink`
get no ink outline. Body chunks are named `body~a,b,c`: the chunk is hidden
when any listed piece is worn (it is fully covered by it).
"""
import sys
import os
import math
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402
import bpy  # noqa: E402
from sdf import (Field, F, vec, normalize, rot_x, rot_y, rot_z, smin, smax, Sphere, Ellipsoid, Cone, Capsule, Box,  # noqa: E402
                 Torus, Union, Fn, polygonize)
import anatomy as A  # noqa: E402
import shapes as S  # noqa: E402
import bl  # noqa: E402
import bake  # noqa: E402
import builder  # noqa: E402
import headmesh as HM  # noqa: E402

OUT = os.path.normpath(os.path.join(HERE, "..", "assets", "characters"))
PREVIEW = os.environ.get("JJ_PREVIEW")
ONLY = [s for s in os.environ.get("JJ_ONLY", "").split(",") if s]
H_BODY = 0.0048
H_HEAD = 0.0022


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# Smooth normals for sculpted meshes, keyed by the vertex array they belong to.
NORMALS = {}


# Scales every decimation target: the sculpt grids hold far more detail than
# the original budgets kept. JJ_DETAIL=1 restores the old low-poly budgets.
DETAIL = float(os.environ.get("JJ_DETAIL", "1"))
ATLAS = int(os.environ.get("JJ_ATLAS", "1024"))
# Atlas texel density by surface kind, relative to the body.
DENSITY = {"head": 3.2, "skin": 1.0, "hand": 1.6, "hair": 1.1, "cloth": 0.6}


def field_mesh(field, target):
    """Polygonise, decimate and remember gradient normals so low-poly meshes shade smoothly."""
    V, Q = polygonize(field)
    if len(Q) == 0:
        return None, np.zeros((0, 3), dtype=np.int64)
    V, T = bl.decimate(V, Q, int(target * DETAIL))
    g = field.gradient(V)
    n = np.linalg.norm(g, axis=1, keepdims=True)
    NORMALS[id(V)] = (V, g / np.maximum(n, 1e-9))
    return V, T


class Piece:
    """A named mesh piece: parts of (verts, tris, material per face) and how it is skinned."""

    def __init__(self, name, bone=None, paint=None, ink=True):
        self.name, self.bone, self.paint, self.ink = name, bone, paint, ink
        self.parts = []
        # Detail-atlas baking: what kind of surface, its analytic distance field, its face build.
        self.kind, self.sdf, self.build = None, None, None

    def add(self, V, T, mat, N=None):
        if V is None or len(T) == 0:
            return self
        if N is None and id(V) in NORMALS and NORMALS[id(V)][0] is V:
            N = NORMALS[id(V)][1]
        mats = [mat] * len(T) if isinstance(mat, str) else list(mat)
        T = np.asarray(T, np.int64)
        if N is None:
            N = np.full((len(V), 3), np.nan)
            # Parametric parts are closed: wind them so their signed volume is positive.
            P = np.asarray(V, float)
            a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
            if np.einsum("ij,ij->i", a, np.cross(b, c)).sum() < 0:
                T = T[:, ::-1].copy()
        self.parts.append((np.asarray(V, float), np.asarray(T, np.int64), mats, np.asarray(N, float)))
        return self

    def merged(self):
        Vs, Ts, Ms, Ns, off = [], [], [], [], 0
        for V, T, M, N in self.parts:
            Vs.append(V)
            Ts.append(T + off)
            Ms += M
            Ns.append(N)
            off += len(V)
        return np.vstack(Vs), np.vstack(Ts), Ms, np.vstack(Ns)


# --- Builds -------------------------------------------------------------------

def builds():
    male = dict(head=1.0)
    female = dict(female=True, height=1.57, hip_y=0.81, hip_x=0.09, knee_y=0.448, ankle_y=0.074, neck_y=1.3,
                  shoulder_x=0.176, shoulder_drop=0.036, upper=0.25, fore=0.225, thigh=(0.09, 0.055),
                  shin=(0.05, 0.032), arm=(0.042, 0.034), forearm=(0.035, 0.026), chest=(0.128, 0.15, 0.095),
                  waist=(0.112, 0.11, 0.086), hips=(0.152, 0.1, 0.104), pecs=0.0, bust=1.0, glutes=1.12,
                  neck=0.05, trap=0.8, head=0.96, hands=0.94, feet=0.9, jaw=0.88, chin=0.85, nose=0.85, brow=0.6,
                  cheeks=1.05, lips=1.0, eye=1.08)
    out = {
        "male_slim": A.Build("male_slim", **{**male, "height": 1.7, "chest": (0.132, 0.165, 0.096),
                                             "waist": (0.118, 0.12, 0.088), "hips": (0.135, 0.1, 0.098),
                                             "thigh": (0.08, 0.052), "shin": (0.05, 0.033), "arm": (0.043, 0.035),
                                             "forearm": (0.037, 0.028), "neck": 0.053, "shoulder_x": 0.19,
                                             "pecs": 0.7, "face_long": 1.04, "jaw": 0.95}),
        "male_avg": A.Build("male_avg", **{**male, "hips": (0.138, 0.1, 0.102)}),
        "male_heavy": A.Build("male_heavy", **{**male, "chest": (0.168, 0.175, 0.125), "waist": (0.16, 0.13, 0.12),
                                               "hips": (0.165, 0.11, 0.12), "thigh": (0.1, 0.064), "shin": (0.06, 0.04),
                                               "arm": (0.056, 0.046), "forearm": (0.046, 0.035), "neck": 0.064,
                                               "shoulder_x": 0.215, "belly": 1.0, "head": 1.04, "jaw": 1.1,
                                               "cheeks": 1.15, "double_chin": 0.6, "hip_x": 0.1, "glutes": 1.15}),
        # The driver: a heavy frame with a modest beer belly rather than a big
        # round one.
        "driver": A.Build("driver", **{**male, "chest": (0.165, 0.172, 0.122), "waist": (0.14, 0.125, 0.1),
                                       "hips": (0.158, 0.108, 0.114), "thigh": (0.098, 0.062), "shin": (0.059, 0.039),
                                       "arm": (0.054, 0.044), "forearm": (0.045, 0.034), "neck": 0.062,
                                       "shoulder_x": 0.212, "belly": 0.4, "head": 1.03, "jaw": 1.08,
                                       "cheeks": 1.12, "double_chin": 0.45, "hip_x": 0.1, "glutes": 1.1}),
        "female_slim": A.Build("female_slim", **{**female, "height": 1.58, "waist": (0.104, 0.11, 0.08),
                                                 "hips": (0.145, 0.1, 0.098), "thigh": (0.084, 0.052),
                                                 "chest": (0.122, 0.15, 0.09), "bust": 0.9}),
        "female_avg": A.Build("female_avg", **female),
        "female_heavy": A.Build("female_heavy", **{**female, "chest": (0.15, 0.16, 0.115), "waist": (0.145, 0.12, 0.112),
                                                   "hips": (0.175, 0.11, 0.122), "thigh": (0.104, 0.064),
                                                   "shin": (0.06, 0.04), "arm": (0.054, 0.044),
                                                   "forearm": (0.043, 0.032), "neck": 0.052, "shoulder_x": 0.195,
                                                   "belly": 0.8, "bust": 1.3, "cheeks": 1.2, "double_chin": 0.5,
                                                   "hip_x": 0.098, "glutes": 1.25, "jaw": 0.98}),
        "husband": A.Build("husband", **{**male, "height": 1.82, "hip_y": 0.9, "knee_y": 0.5, "ankle_y": 0.08,
                                         "neck_y": 1.5, "upper": 0.29, "fore": 0.26, "chest": (0.19, 0.19, 0.14),
                                         "waist": (0.19, 0.15, 0.15), "hips": (0.185, 0.12, 0.135),
                                         "thigh": (0.11, 0.07), "shin": (0.066, 0.045), "arm": (0.064, 0.052),
                                         "forearm": (0.052, 0.04), "neck": 0.071, "shoulder_x": 0.245, "belly": 1.0,
                                         "head": 1.1, "jaw": 1.12, "nose": 1.3, "cheeks": 1.25, "double_chin": 1.0,
                                         "hip_x": 0.11, "hands": 1.12, "feet": 1.12, "glutes": 1.1, "ears": 1.15,
                                         "brow": 1.2, "face_long": 1.05}),
    }
    return out


# Face variants per model: overrides of the build's face parameters.
FACES = {
    "male": {"head_a": dict(), "head_b": dict(jaw=1.12, nose=1.15, cheeks=1.12, brow=1.15, face_long=0.96),
             "head_old": dict(nose=1.2, cheeks=0.95, brow=1.2, double_chin=0.4, ears=1.12, lids=0.35)},
    "female": {"head_a": dict(), "head_b": dict(cheeks=1.2, nose=0.95, jaw=0.94, face_long=0.96, lips=1.3),
               "head_old": dict(cheeks=1.15, nose=1.0, double_chin=0.45, lids=0.3, lips=0.6)},
}


# --- Shared context per body --------------------------------------------------

class Kit:
    def __init__(self, b):
        t0 = time.time()
        self.b = b
        self.prims = A.body_prims(b)
        lo, hi = A.body_bounds(b)
        self.F = Field(lo, hi, H_BODY)
        for p, k in self.prims:
            self.F.union(p, k)
        self.X, self.Y, self.Z = self.F.axes()
        self.body_sdf = bake.analytic(self.prims)
        shape = tuple(self.F.n)
        groups = {"torso": {"torso", "pelvis"}, "chest": {"torso"}, "pelvis": {"pelvis"}, "neck": {"head"},
                  "arm": {"arm_l", "arm_r"}, "fore": {"forearm_l", "forearm_r"}, "thigh": {"thigh_l", "thigh_r"},
                  "shin": {"shin_l", "shin_r"}}
        self.D = {}
        for name, gs in groups.items():
            d = np.full(shape, 1.0, dtype=F)
            for p, _k in self.prims:
                if p.group in gs:
                    sl = self.F.window(p.lo, p.hi, 0.12)
                    d[sl] = np.minimum(d[sl], self.F.eval(p, sl))
            self.D[name] = d
        D = self.D
        # Thighs only compete below the hip joints, so shirts reach the hips.
        thigh_low = D["thigh"] + np.maximum(self.Y - b.hip_y + 0.06, 0) * 8
        self.dom_torso = D["torso"] - np.minimum(np.minimum(D["arm"], D["fore"]), np.minimum(np.minimum(thigh_low, D["shin"]), D["neck"] + 0.01))
        self.dom_arm = D["arm"] - np.minimum(D["torso"], D["fore"])
        self.dom_low = np.minimum(np.minimum(D["pelvis"], D["thigh"]), D["shin"]) - np.minimum(D["arm"], D["fore"])
        # Distance along each arm from its shoulder.
        tl = (self.X - b.shoulder[1][0]) * b.armdir[1][0] + (self.Y - b.shoulder[1][1]) * b.armdir[1][1]
        tr = (self.X - b.shoulder[-1][0]) * b.armdir[-1][0] + (self.Y - b.shoulder[-1][1]) * b.armdir[-1][1]
        self.t_arm = np.where(self.X > 0, tl, tr).astype(F)
        # Head field on its own finer grid, large enough for long hair and hats.
        c, u = A.head_frame(b)
        k = u / 0.1
        self.c, self.k = c, k
        self.HF = Field(c - vec(0.36, 0.46, 0.3) * k, c + vec(0.36, 0.26, 0.32) * k, H_HEAD)
        self.head_ops = A.head_prims(b)
        for p, kk, op in self.head_ops:
            (self.HF.union if op == "union" else self.HF.subtract)(p, kk)
        hx, hy, hz = self.HF.axes()
        self.hx, self.hy, self.hz = (hx - c[0]) / k, (hy - c[1]) / k, (hz - c[2]) / k
        print(f"  kit {b.name}: body {self.F.n}, head {self.HF.n} in {time.time() - t0:.1f}s")

    # Head-local position to game frame.
    def at(self, x, y, z):
        return self.c + vec(x, y * self.b.face_long, z) * self.k

    def garment(self, region, t, k=0.004, extra=None, target=900):
        f = smax(self.F.f - t, region, k)
        g = self.F.copy()
        g.f = f.astype(F)
        if extra:
            for p, kk in extra:
                g.union(p, kk)
        return g

    def blank(self):
        g = self.F.copy()
        g.f = np.full_like(g.f, 1.0)
        return g

    def mesh(self, g, target):
        return field_mesh(g, target)

    def neck_hole(self, r, low, front_drop=0.0, back=0.0):
        b = self.b
        X, Y, Z = self.X, self.Y, self.Z
        radial = np.sqrt(X * X + ((Z + 0.012) * 1.1) ** 2)
        y_low = b.neck_y + low - front_drop * smoothstep(-0.02, 0.09, Z) + back * smoothstep(0.0, -0.08, Z)
        return np.minimum(r - radial, Y - y_low)

    def head_garment(self, region, t, k=0.003):
        g = self.HF.copy()
        g.f = smax(self.HF.f - t, region, k).astype(F)
        return g


# --- Pieces: body -------------------------------------------------------------

def body_piece(kit, covers):
    """The skin body split into chunks by which garments fully cover them."""
    V, T = kit.mesh(kit.F, 1800)
    N = NORMALS[id(V)][1]
    tri_c = V[T].mean(1)
    sig = [set() for _ in range(len(T))]
    for name, g in covers.items():
        inside_v = g.sample(V) < -0.0035
        inside_c = g.sample(tri_c) < -0.0035
        hit = inside_v[T].all(1) & inside_c
        for i in np.nonzero(hit)[0]:
            sig[i].add(name)
    keys = {}
    for i, s in enumerate(sig):
        keys.setdefault(",".join(sorted(s)), []).append(i)
    pieces = []
    for key, idx in sorted(keys.items()):
        p = Piece("body~" + key, paint=True)
        sub = T[idx]
        used = np.unique(sub)
        remap = -np.ones(len(V), dtype=np.int64)
        remap[used] = np.arange(len(used))
        p.add(V[used], remap[sub], "skin", N[used])
        p.kind, p.sdf = "skin", kit.body_sdf
        pieces.append(p)
    return pieces


def hands_pieces(kit):
    b = kit.b
    out = []
    for s, grip in ((1, False), (-1, False), (-1, True)):
        lo, hi = A.hand_bounds(b, s)
        f = Field(lo, hi, 0.0019)
        for p, k in A.hand_prims(b, s, grip):
            f.union(p, k)
        V, T = field_mesh(f, 210 if not grip else 240)
        name = "hand_l" if s > 0 else ("hand_r_grip" if grip else "hand_r")
        piece = Piece(name, bone="forearm_l" if s > 0 else "forearm_r").add(V, T, "skin")
        piece.kind, piece.sdf = "hand", bake.analytic(A.hand_prims(b, s, grip))
        out.append(piece)
    return out


# --- Pieces: heads and faces --------------------------------------------------

def surface_point(field, x, y, z_from=0.3, z_to=-0.1, step=0.0008):
    """First point along -Z at (x, y) where the field turns negative."""
    zs = np.arange(z_from, z_to, -step)
    P = np.stack([np.full_like(zs, x), np.full_like(zs, y), zs], 1)
    d = field.sample(P)
    i = int(np.argmax(d < 0))
    return P[i]


def head_piece(kit, name, face):
    b = A.Build(kit.b.name, **{**kit.b.kw, **face})
    ops = A.head_prims(b)
    f = Field(A.head_bounds(b)[0] - 0.03, A.head_bounds(b)[1] + 0.02, H_HEAD)
    c, u = A.head_frame(b)
    k = u / 0.1

    def at(x, y, z):
        return c + vec(x, y * b.face_long, z) * k

    for p, kk, op in ops:
        (f.union if op == "union" else f.subtract)(p, kk)
    lm = A.head_landmarks(b)
    eyes = {s: at(s * lm["eye"], lm["eye_y"], lm["eye_z"]) for s in (1, -1)}
    # The head is the shared base mesh retopologised onto this face's sculpt
    # (headmesh.py); ears are separate small meshes set into it, as is common
    # in game heads.
    V, faces, _tmpl = HM.head_mesh(b)
    T = HM.triangulate(V, faces)
    skin_field = bake.analytic(A.head_prims(b, ears=False))
    e = 0.0004
    g = np.stack([(skin_field(V + np.eye(3)[i] * e) - skin_field(V - np.eye(3)[i] * e)) / (2 * e) for i in range(3)], 1)
    NORMALS[id(V)] = (V, g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9))
    # Toon faces shade from smoothed proxy normals, as cel-shaded games do: the
    # face's normals lean toward an ellipsoid's, so light and shadow bands fall
    # in clean shapes instead of breaking up around the nose, lips and sockets.
    # Relief comes back through the detail atlas and occlusion.
    q = (V - c) / k
    grad = (q - np.array([0.0, -0.012, -0.004])) / np.array([0.074, 0.104, 0.094]) ** 2
    grad /= np.linalg.norm(grad, axis=1, keepdims=True)
    own = NORMALS[id(V)][1]
    w = 0.6 * smoothstep(0.0, 0.05, q[:, 2]) * smoothstep(-0.16, -0.11, q[:, 1]) * (1 - smoothstep(0.06, 0.075, np.abs(q[:, 0])))
    blend = own * (1 - w[:, None]) + grad * w[:, None]
    NORMALS[id(V)] = (V, blend / np.linalg.norm(blend, axis=1, keepdims=True))
    # Lips, brows, lashes and blush are painted into the detail atlas (bake.py);
    # only the eyes are modelled separately.
    p = Piece(name, bone="head").add(V, T, "skin")
    # Ears get their own UV island: planar, beside the head's cylinder.
    ear_ids, ear_uv = [], []
    for side in (1, -1):
        e = _tmpl.ears[side]
        _v, _f, uv = HM.ear_mesh(b, side)
        ear_ids += list(range(e["base"], e["centre"] + 1))
        ear_uv += [(u_ * 0.08 + (0.62 if side > 0 else 0.72), v_ * 0.08) for u_, v_ in uv]
    p.uv_override = (np.array(ear_ids), np.array(ear_uv))
    p.kind, p.build, p.sdf = "head", b, bake.analytic(A.head_prims(b, ears=False))
    feats = Piece(name + "#noink", bone="head")
    r = lm["eye_r"] * k
    for s in (1, -1):
        e = eyes[s]
        Vw, Tw = S.ellipsoid(e, vec(r, r, r), rings=8, sides=12)
        feats.add(Vw, Tw, "eyes_white")
        # Iris and pupil sit on the front of the eyeball, gazing slightly inward.
        look = normalize(vec(-s * 0.06, -0.02, 1.0))
        ic = e + look * (r * 0.93)
        Vi, Ti = S.ellipsoid(ic, vec(0.0059, 0.0059, 0.0016) * k, rings=4, sides=12)
        feats.add(Vi, Ti, "iris")
        Vp, Tp = S.ellipsoid(ic + look * 0.0006 * k, vec(0.0026, 0.0026, 0.0012) * k, rings=3, sides=10)
        feats.add(Vp, Tp, "eyes_dark")
    return [p, feats], eyes, f


# --- Pieces: hair -------------------------------------------------------------

def hairline(kit, front=0.05, nape=-0.085, temple=-0.01, ears=True):
    hx, hy, hz = kit.hx, kit.hy, kit.hz
    line = np.interp(hz, [-0.12, -0.04, 0.0, 0.045, 0.08], [nape, nape + 0.02, temple, front - 0.01, front])
    # Higher on the temples than at the centre of the forehead.
    line = line + 0.018 * smoothstep(0.03, 0.075, np.abs(hx)) * smoothstep(0.02, 0.07, hz)
    clip = (line - hy).astype(F)
    if ears:
        for s in (1, -1):
            ear = np.sqrt((hx - s * 0.092) ** 2 + (hy + 0.012) ** 2 * 0.7 + (hz + 0.008) ** 2)
            clip = np.maximum(clip, 0.036 - ear)
    return clip


def hair_piece(kit, style):
    """Hair as a shell over the scalp plus style volumes, in the head field's frame."""
    hx, hy, hz = kit.hx, kit.hy, kit.hz
    top = smoothstep(-0.02, 0.09, hy)
    k = kit.k
    extra = []
    at = kit.at
    accent = None
    if style == "buzz":
        clip, t = hairline(kit, front=0.055, nape=-0.07), 0.0035 + 0.002 * top
    elif style == "high_tight":
        clip, t = hairline(kit, front=0.055, nape=-0.06), 0.0025 + 0.005 * smoothstep(0.05, 0.1, hy)
    elif style in ("short", "spiky", "messy"):
        clip = hairline(kit, front=0.052)
        # Real short hair: a few millimetres at the sides, more volume on top.
        t = 0.004 + 0.009 * top + 0.004 * smoothstep(0.0, 0.08, hz) * top
        if style == "short":
            # Side-parted, swept a little to one side at the front.
            extra += [(Ellipsoid(at(-0.015, 0.098, 0.05), vec(0.045, 0.016, 0.03) * k, rot_z(0.3)), 0.02),
                      (Ellipsoid(at(0.025, 0.104, 0.025), vec(0.04, 0.016, 0.04) * k), 0.02)]
        elif style == "spiky":
            for i, (x, z) in enumerate([(-0.05, 0.05), (0.0, 0.07), (0.05, 0.05), (-0.06, -0.01), (0.0, 0.01),
                                        (0.06, -0.01), (-0.04, -0.06), (0.04, -0.06), (0.0, -0.05)]):
                base = at(x, 0.08 - 0.25 * (x * x + z * z) / 0.01 * 0.01, z)
                tip = base + normalize(vec(x * 1.2, 0.9, z * 1.4 + 0.25)) * 0.055 * k
                extra.append((Cone(base, tip, 0.02 * k, 0.003 * k), 0.012))
        else:
            rng = np.random.default_rng(7)
            for i in range(11):
                a = rng.uniform(-math.pi, math.pi)
                h = rng.uniform(0.02, 0.1)
                p = at(math.sin(a) * 0.085 * (1.1 - h * 3), h, math.cos(a) * 0.09 * (1.1 - h * 3))
                extra.append((Ellipsoid(p, vec(rng.uniform(0.02, 0.035), 0.016, rng.uniform(0.025, 0.04)) * k,
                                        rot_y(a) @ rot_x(rng.uniform(-0.6, 0.6))), 0.02))
    elif style == "bald":
        clip = np.maximum(np.maximum(hairline(kit, front=0.2, nape=-0.075, temple=-0.025), hy - 0.03 + 0.25 * np.maximum(hz, 0)),
                          hz - 0.03).astype(F)
        t = 0.004 + 0.002 * smoothstep(0.0, -0.08, hz)
    elif style in ("long", "bun", "bob", "ponytail", "dreads", "styled"):
        clip = hairline(kit, front=0.05, ears=style not in ("long", "bob", "styled"))
        t = 0.007 + 0.009 * top if style in ("long", "bob", "styled") else 0.0055 + 0.005 * top
        if style in ("long", "styled"):
            fall = -0.27 if style == "long" else -0.22
            extra += [(Ellipsoid(at(0, -0.06, -0.06), vec(0.098, 0.15, 0.07) * k), 0.04),
                      (Cone(at(0, -0.05, -0.075), at(0, fall, -0.07), 0.085 * k, 0.06 * k), 0.05)]
            for s in (1, -1):
                extra.append((Cone(at(s * 0.088, 0.0, 0.0), at(s * 0.09, fall + 0.05, 0.005), 0.026 * k, 0.018 * k), 0.035))
            # Side-swept bangs.
            extra.append((Ellipsoid(at(0.02, 0.075, 0.075), vec(0.075, 0.024, 0.035) * k, rot_z(-0.25)), 0.03))
            if style == "styled":
                # Blow-dried volume, a deep side part and ends flipped outward.
                extra.append((Ellipsoid(at(0.01, 0.09, -0.005), vec(0.105, 0.05, 0.108) * k), 0.035))
                extra.append((Ellipsoid(at(-0.035, 0.07, 0.07), vec(0.07, 0.03, 0.04) * k, rot_z(0.45)), 0.03))
                for s in (1, -1):
                    extra.append((Ellipsoid(at(s * 0.1, -0.2, -0.03), vec(0.035, 0.028, 0.075) * k, rot_z(s * 0.6)), 0.04))
                extra.append((Ellipsoid(at(0, -0.21, -0.1), vec(0.09, 0.03, 0.04) * k, rot_x(-0.5)), 0.04))
        elif style == "bob":
            extra += [(Fn(lambda X, Y, Z: np.maximum(Ellipsoid(at(0, -0.02, -0.012), vec(0.114, 0.115, 0.118) * k).dist(X, Y, Z),
                                                     np.maximum(at(0, -0.088, 0)[1] - Y, Z - at(0, 0, 0.045)[2])),
                          at(0, 0, 0) - 0.14 * k, at(0, 0, 0) + 0.14 * k), 0.02),
                      (Ellipsoid(at(0, 0.07, 0.074), vec(0.08, 0.026, 0.035) * k), 0.03)]
        elif style == "bun":
            extra += [(Sphere(at(0, 0.075, -0.1), 0.045 * k), 0.02)]
            accent = Torus(at(0, 0.045, -0.088), 0.03 * k, 0.008 * k, rot_x(-1.0))
        elif style == "ponytail":
            extra += [(Cone(at(0, 0.02, -0.11), at(0, -0.1, -0.15), 0.028 * k, 0.034 * k), 0.02),
                      (Cone(at(0, -0.1, -0.15), at(0, -0.26, -0.12), 0.034 * k, 0.01 * k), 0.03)]
            accent = Torus(at(0, 0.015, -0.112), 0.022 * k, 0.008 * k, rot_x(-1.3))
        elif style == "dreads":
            rng = np.random.default_rng(3)
            for i in range(18):
                a = -math.pi * 0.85 + (i / 17.0) * math.pi * 1.7
                base = at(math.sin(a) * 0.085, 0.03 - 0.02 * math.cos(a), -0.02 + math.cos(a) * -0.085)
                mid = base + vec(math.sin(a) * 0.03, -0.1, -0.03 + math.cos(a) * -0.02) * k
                end = mid + vec(rng.uniform(-0.03, 0.03), -rng.uniform(0.12, 0.2), -0.03) * k
                extra.append((Cone(base, mid, 0.013 * k, 0.012 * k), 0.012))
                extra.append((Cone(mid, end, 0.012 * k, 0.009 * k), 0.006))
            cy = kit.c[1]
            accent = Fn(lambda X, Y, Z: np.maximum(np.abs((Y - cy) / k - 0.04 - 0.24 * (Z - kit.c[2]) / k) * k - 0.011 * k,
                                                   Ellipsoid(at(0, 0.012, -0.012), vec(0.106, 0.116, 0.118) * k).dist(X, Y, Z)),
                        at(0, 0, 0) - 0.15 * k, at(0, 0, 0) + 0.15 * k)
    else:
        raise ValueError(style)
    g = kit.head_garment(clip, t, 0.004)
    for p, kk in extra:
        g.union(p, kk)
    # Never cover the face.
    g.f = np.where((kit.hz > 0.072) & (kit.hy < 0.05), np.maximum(g.f, 0.003), g.f).astype(F)
    V, T = field_mesh(g, {"buzz": 280, "high_tight": 280, "bald": 200}.get(style, 420 if style != "dreads" else 500))
    p = Piece("hair_" + style, bone="head").add(V, T, "hair")
    if accent is not None:
        a = kit.HF.copy()
        a.f = np.full_like(a.f, 1.0)
        a.union(accent, 0)
        Va, Ta = field_mesh(a, 160)
        p.add(Va, Ta, "accent")
    return p


# --- Pieces: tops -------------------------------------------------------------

def tops(kit, styles):
    b = kit.b
    X, Y, Z = kit.X, kit.Y, kit.Z
    out, covers = [], {}
    hem = b.hip_y + 0.0
    for style in styles:
        t = 0.0075
        extra = []
        parts2 = []  # (field, material) secondary garment parts
        noink = []
        sleeve = 0.14 if not b.female else 0.11
        neck = kit.neck_hole(b.neck + 0.014, -0.05, front_drop=0.035)
        if style in ("tee", "jersey", "uniform", "polo", "rolled", "floral", "blouse", "linen", "layers"):
            arm_in = np.maximum(kit.dom_arm, kit.t_arm - sleeve)
        else:
            arm_in = np.full_like(X, 1.0)
        region = np.minimum(kit.dom_torso, arm_in)
        h = hem - 0.02
        if style in ("floral", "linen", "layers"):
            h = hem - 0.07
            t = 0.012 + 0.012 * smoothstep(b.hip_y + 0.25, b.hip_y - 0.05, Y)
        if style == "floral":
            sleeve = 0.16
            arm_in = np.maximum(kit.dom_arm, kit.t_arm - sleeve)
            region = np.minimum(kit.dom_torso, arm_in)
            neck = kit.neck_hole(b.neck + 0.02, -0.06, front_drop=0.08)
            t = t + 0.008 * smoothstep(0.02, 0.18, kit.t_arm) * (kit.dom_arm < 0)
        if style == "linen":
            sleeve = 0.3
            arm_in = np.maximum(kit.dom_arm, kit.t_arm - sleeve)
            region = np.minimum(kit.dom_torso, arm_in)
            neck = kit.neck_hole(b.neck + 0.018, -0.06, front_drop=0.12)
        if style == "sando" or style == "jersey":
            # Wide armholes and a scooped neck.
            holes = None
            for s in (1, -1):
                sh = b.shoulder[s]
                d = np.sqrt(((X - sh[0] + s * 0.02) * 1.1) ** 2 + ((Y - sh[1] + 0.07) * 0.75) ** 2 + (Z - sh[2]) ** 2)
                hole = 0.095 + (0.012 if style == "jersey" else 0.0) - d
                holes = hole if holes is None else np.maximum(holes, hole)
            region = np.maximum(region, holes)
            neck = kit.neck_hole(b.neck + 0.03, -0.065, front_drop=0.05)
            if style == "jersey":
                t = 0.009 + 0.006 * smoothstep(b.neck_y - 0.3, b.hip_y, Y)
                h = hem - 0.06
        if style == "rolled":
            # Rolled up over the belly: the shirt starts at the chest.
            h = b.hip_y + 0.3 + 0.03 * b.belly
            t = 0.009
        if style == "blouse":
            sleeve = 0.09
            arm_in = np.maximum(kit.dom_arm, kit.t_arm - sleeve)
            region = np.minimum(kit.dom_torso, arm_in)
            t = 0.006 + 0.01 * smoothstep(0.02, 0.09, kit.t_arm) * (kit.dom_arm < 0)
            neck = kit.neck_hole(b.neck + 0.016, -0.05, front_drop=0.06)
        if style == "layers":
            # Fitted tank underneath, open overshirt above (shirt2).
            tank_holes = None
            for s in (1, -1):
                sh = b.shoulder[s]
                d = np.sqrt(((X - sh[0]) * 1.1) ** 2 + ((Y - sh[1] + 0.06) * 0.75) ** 2 + (Z - sh[2]) ** 2)
                hole = 0.09 - d
                tank_holes = hole if tank_holes is None else np.maximum(tank_holes, hole)
            tank = np.maximum(np.maximum(np.maximum(kit.dom_torso, tank_holes), hem - 0.03 - Y), kit.neck_hole(b.neck + 0.03, -0.07, 0.05))
            g = kit.garment(tank, 0.006)
            over_region = np.maximum(np.maximum(np.minimum(kit.dom_torso, np.maximum(kit.dom_arm, kit.t_arm - 0.24)),
                                                hem - 0.1 - Y), kit.neck_hole(b.neck + 0.03, -0.07, 0.05))
            # Open front.
            over_region = np.maximum(over_region, np.minimum(0.05 - np.abs(X), Z))
            over = kit.garment(over_region, 0.016 + 0.01 * smoothstep(b.hip_y + 0.3, b.hip_y - 0.1, Y))
            parts2.append((over, "shirt2", 380))
            region = None
        if style in ("uniform",):
            h = b.hip_y + 0.04  # tucked in
        elif style not in ("rolled", "layers"):
            # Untucked: flare out over the waistband and belt.
            t = t + 0.009 * smoothstep(b.hip_y + 0.16, b.hip_y + 0.06, Y)
        if region is not None:
            region = np.maximum(np.maximum(region, h - Y), neck)
            g = kit.garment(region, t, extra=extra)
        if style == "rolled":
            # The roll itself: a fat band around the chest.
            band = np.maximum(np.abs(Y - h - 0.012) - 0.018, kit.dom_torso)
            r = kit.garment(band, 0.018, k=0.012)
            parts2.append((r, "shirt", 260))
        if style in ("polo", "uniform", "blouse", "floral", "linen"):
            # Collar: a folded band standing up around the neck and lying on the shoulders.
            nb = b.neck + 0.014
            ring = Fn(lambda Xa, Ya, Za, nb=nb: np.maximum(
                np.abs(np.sqrt(Xa * Xa + ((Za + 0.012) * 1.1) ** 2) - nb - 0.012) - 0.011,
                np.abs(Ya - (b.neck_y - 0.035 + 0.035 * np.clip(-Za / 0.06, -1, 1) * 0.3)) - 0.018) - 0.0,
                vec(-0.12, b.neck_y - 0.12, -0.12), vec(0.12, b.neck_y + 0.04, 0.14))
            front_gap = 0.012 if style in ("polo", "uniform", "blouse") else 0.035
            collar = kit.blank()
            collar.union(ring, 0)
            collar.f = np.maximum(collar.f, np.minimum(front_gap - np.abs(X), Z - 0.02)).astype(F)
            parts2.append((collar, "shirt2" if style in ("blouse",) else "shirt", 130))
        if style in ("polo", "uniform"):
            # Placket and buttons.
            for i in range(3 if style == "polo" else 6):
                y = b.neck_y - 0.075 - i * 0.055
                p = surface_on(kit, 0.0, y)
                if p is not None:
                    noink.append((S.ellipsoid(p + vec(0, 0, 0.0095), vec(0.0055, 0.0055, 0.003), rings=4, sides=8), "fixed_f4f1e8_plastic"))
        if style == "jersey":
            # A contrast number front and back.
            num = number_field(kit, "23", t)
            parts2.append((num, "shirt2", 140, True))
        mats = "shirt"
        if style != "layers":
            V, T = kit.mesh(g, 540 if style not in ("floral", "linen") else (900 if style == "floral" else 600))
            if style == "floral":
                mats = pattern_mats(V, T, "shirt", seed=4, count=30, size=0.04)
        else:
            V, T = kit.mesh(g, 340)
        piece = Piece("top_" + style, paint=True).add(V, T, mats)
        ni = Piece("top_" + style + "#noink", paint=True)
        for part in parts2:
            f2, m2, n2 = part[0], part[1], part[2]
            V2, T2 = kit.mesh(f2, n2) if f2 is not None else (None, [])
            (ni if len(part) > 3 else piece).add(V2, T2, m2)
        for (Vn, Tn), m in noink:
            ni.add(Vn, Tn, m)
        out.append(piece)
        if ni.parts:
            out.append(ni)
        covers["top_" + style] = g
    return out, covers


def surface_on(kit, x, y, z_from=0.4):
    zs = np.arange(z_from, -0.1, -0.002)
    P = np.stack([np.full_like(zs, x), np.full_like(zs, y), zs], 1)
    d = kit.F.sample(P)
    if not (d < 0).any():
        return None
    return P[int(np.argmax(d < 0))]


SEGMENTS = {  # seven-segment strokes in a unit cell (x 0..1, y 0..2)
    "2": [((0, 2), (1, 2)), ((1, 2), (1, 1)), ((1, 1), (0, 1)), ((0, 1), (0, 0)), ((0, 0), (1, 0))],
    "3": [((0, 2), (1, 2)), ((1, 2), (1, 0)), ((0.2, 1), (1, 1)), ((0, 0), (1, 0))],
    "7": [((0, 2), (1, 2)), ((1, 2), (0.4, 0))],
    "1": [((0.5, 2), (0.5, 0))],
}


def number_field(kit, text, t):
    """Jersey numbers as raised patches on the chest and back."""
    b = kit.b
    X, Y, Z = kit.X, kit.Y, kit.Z
    w, hgt, stroke = 0.045, 0.06, 0.012
    d = np.full(X.shape[0:1] + Y.shape[1:2] + Z.shape[2:3], 1.0, dtype=F)
    for side, cy in ((1, b.neck_y - 0.2), (-1, b.neck_y - 0.17)):
        for i, ch in enumerate(text):
            ox = (i - (len(text) - 1) / 2) * (w + 0.022) * side
            for (a, c) in SEGMENTS[ch]:
                ax = ox + (a[0] - 0.5) * w * side
                cx = ox + (c[0] - 0.5) * w * side
                ay = cy + (a[1] - 1) * hgt / 2
                cyy = cy + (c[1] - 1) * hgt / 2
                # 2D capsule distance in the XY plane, only on this side of the body.
                px, py = X - ax, Y - ay
                bx, by = cx - ax, cyy - ay
                hh = np.clip((px * bx + py * by) / max(bx * bx + by * by, 1e-9), 0, 1)
                dd = np.sqrt((px - bx * hh) ** 2 + (py - by * hh) ** 2) - stroke / 2
                dd = np.maximum(dd, -side * Z)
                d = np.minimum(d, dd).astype(F)
    g = kit.F.copy()
    g.f = smax(kit.F.f - t - 0.0025, np.maximum(d, kit.dom_torso), 0.0).astype(F)
    return g


def pattern_mats(V, T, base, seed, count, size, petals=5):
    """Per-face materials scattering flower-like `accent` motifs over a garment mesh."""
    rng = np.random.default_rng(seed)
    centres = V[rng.choice(len(V), size=min(count * 6, len(V)), replace=False)]
    keep = []
    for p in centres:
        if all(np.linalg.norm(p - q) > size * 2.2 for q in keep):
            keep.append(p)
        if len(keep) >= count:
            break
    C = V[T].mean(1)
    hit = np.zeros(len(T), dtype=bool)
    for p in keep:
        d = C - p
        r = np.linalg.norm(d, axis=1)
        ang = np.arctan2(d[:, 1], d[:, 0] + d[:, 2])
        hit |= r < size * (0.62 + 0.38 * np.abs(np.cos(ang * petals / 2)))
    return ["accent" if h else base for h in hit]


# --- Pieces: bottoms ----------------------------------------------------------

def bottoms(kit, styles):
    b = kit.b
    X, Y, Z = kit.X, kit.Y, kit.Z
    out, covers = [], {}
    waist = b.hip_y + 0.1 - 0.05 * b.belly * smoothstep(0.0, 0.1, Z)
    for style in styles:
        parts2 = []
        noink = []
        if style == "jeans":
            hem, t = b.ankle_y + 0.012, 0.008 + 0.004 * smoothstep(b.knee_y, b.ankle_y, Y)
        elif style == "shorts":
            hem = b.knee_y + 0.07
            t = 0.008 + 0.022 * smoothstep(b.hip_y - 0.05, hem, Y)
        elif style == "cargo":
            hem = b.knee_y + 0.0
            t = 0.01 + 0.026 * smoothstep(b.hip_y - 0.05, hem, Y)
        elif style == "elephant":
            hem = b.ankle_y + 0.015
            t = (0.012 + 0.055 * smoothstep(b.hip_y - 0.05, b.knee_y - 0.1, Y)) * (0.35 + 0.65 * smoothstep(hem, hem + 0.09, Y))
        elif style == "skirt" or style == "long_skirt":
            hem = b.knee_y + 0.03 if style == "skirt" else b.ankle_y + 0.12
            t = 0.008
        else:
            raise ValueError(style)
        region = np.maximum(np.maximum(kit.dom_low, Y - waist), hem - Y)
        if style in ("skirt", "long_skirt"):
            top = np.maximum(np.maximum(kit.dom_low, Y - waist), b.hip_y - 0.02 - Y)
            g = kit.garment(top, t)
            R0 = b.hips[0] + 0.018
            flare = 0.2 if style == "skirt" else 0.16
            zc = -0.01
            cone = np.sqrt(X * X + ((Z - zc) * 1.28) ** 2) - (R0 + flare * np.maximum(b.hip_y + 0.05 - Y, 0))
            cone = np.maximum(np.maximum(cone, hem - Y), Y - (b.hip_y + 0.06))
            g.f = smin(g.f, cone, 0.03).astype(F)
        else:
            g = kit.garment(region, t)
        if style == "cargo":
            pockets = kit.blank()
            for s in (1, -1):
                c = vec(s * (b.hip_x + b.thigh[0] * 0.95 + 0.012), (b.hip_y + b.knee_y) / 2 - 0.02, 0.005)
                pockets.union(Box(c, (0.016, 0.06, 0.05), 0.012), 0)
            pockets.f = smax(pockets.f, -(kit.F.f - 0.005), 0.0).astype(F)
            parts2.append((pockets, "pants", 300))
        if style == "elephant":
            pass
        V, T = kit.mesh(g, 480 if style not in ("elephant", "long_skirt") else (900 if style == "elephant" else 600))
        mats = pattern_mats(V, T, "pants", seed=11, count=34, size=0.032, petals=3) if style == "elephant" else "pants"
        piece = Piece("bottom_" + style, paint=True).add(V, T, mats)
        ni = Piece("bottom_" + style + "#noink", paint=True)
        for part in parts2:
            if part[0] is None:
                continue
            V2, T2 = kit.mesh(part[0], part[2])
            (ni if len(part) > 3 else piece).add(V2, T2, part[1])
        for (Vn, Tn), m in noink:
            ni.add(Vn, Tn, m)
        out.append(piece)
        if ni.parts:
            out.append(ni)
        covers["bottom_" + style] = g
    # A belt and buckle, worn with tucked-in tops.
    bg = kit.garment(np.maximum(np.abs(Y - waist + 0.016) - 0.014, kit.dom_low), 0.0125, k=0.002)
    belt = Piece("acc_belt", paint=True)
    V2, T2 = kit.mesh(bg, 160)
    belt.add(V2, T2, "fixed_3a2a1e_plastic")
    buckle = surface_on(kit, 0.0, b.hip_y + 0.085 - 0.05 * b.belly)
    if buckle is not None:
        Vb, Tb = S.box(buckle + vec(0, 0, 0.014), (0.02, 0.016, 0.004))
        belt.add(Vb, Tb, "fixed_c9a24a_metal")
    out.append(belt)
    return out, covers


# --- Pieces: footwear ---------------------------------------------------------

def footwear(kit, styles):
    b = kit.b
    X, Y, Z = kit.X, kit.Y, kit.Z
    out, covers = [], {}
    feet = np.maximum(Y - b.ankle_y - 0.05, kit.D["shin"] - np.minimum(kit.D["thigh"], kit.D["fore"]))
    for style in styles:
        piece = Piece("feet_" + style, paint=True)
        soles = kit.blank()
        for s in (1, -1):
            an = b.ankle[s]
            yaw = rot_y(s * 0.1)
            mid = an + yaw @ vec(0, 0, 0.055) * b.feet
            soles.union(Box(vec(mid[0], 0.009, mid[2]), vec(0.05, 0.009, 0.135) * vec(b.feet, 1, b.feet), 0.008, yaw), 0)
        if style == "slippers":
            # Thong straps hugging the top of the foot.
            straps = None
            for s in (1, -1):
                an = b.ankle[s]
                yaw = rot_y(s * 0.1)
                toe = an + yaw @ vec(s * -0.012, 0, 0.13) * b.feet
                for side in (1, -1):
                    end = an + yaw @ vec(side * 0.045, 0, 0.055) * b.feet
                    px, pz = X - toe[0], Z - toe[2]
                    bx, bz = end[0] - toe[0], end[2] - toe[2]
                    hh = np.clip((px * bx + pz * bz) / (bx * bx + bz * bz), 0, 1)
                    dd = np.sqrt((px - bx * hh) ** 2 + (pz - bz * hh) ** 2) - 0.008
                    straps = dd if straps is None else np.minimum(straps, dd)
            sg = kit.garment(np.maximum(straps, np.maximum(Y - b.ankle_y, feet)).astype(F), 0.004, k=0.002)
            Vs, Ts = kit.mesh(sg, 130)
            piece.add(Vs, Ts, "shoes")
            Vo, To = kit.mesh(soles, 110)
            piece.add(Vo, To, "shoes")
            covers["feet_" + style] = soles
        elif style in ("sneakers", "boots"):
            top = b.ankle_y + (0.03 if style == "sneakers" else 0.09)
            g = kit.garment(np.maximum(feet, Y - top), 0.009 + 0.004 * smoothstep(0.03, 0.0, Y))
            V, T = kit.mesh(g, 240)
            piece.add(V, T, "shoes")
            sole = soles.copy()
            sole.f = np.maximum(smin(sole.f, g.f, 0.01), Y - 0.024).astype(F)
            Vo, To = kit.mesh(sole, 120)
            piece.add(Vo, To, "fixed_efece6_plastic" if style == "sneakers" else "fixed_2a2420_plastic")
            covers["feet_" + style] = g
        elif style == "socks_sandals":
            socks = kit.garment(np.maximum(kit.D["shin"] - np.minimum(kit.D["thigh"], kit.D["fore"]), Y - b.ankle_y - 0.13),
                                0.004)
            Vs, Ts = kit.mesh(socks, 180)
            piece.add(Vs, Ts, "fixed_f4f2ee_cloth")
            straps = None
            for s in (1, -1):
                an = b.ankle[s]
                for zz in (0.09, 0.02):
                    p = an + rot_y(s * 0.1) @ vec(0, 0, zz) * b.feet
                    dd = np.abs((Z - p[2]) + (X - p[0]) * 0.1 * s) - 0.011
                    dd = np.maximum(dd, np.abs(X - p[0]) - 0.06)
                    straps = dd if straps is None else np.minimum(straps, dd)
                back = np.maximum(np.abs(Y - b.ankle_y + 0.01) - 0.008, np.abs(X - an[0]) - 0.07)
                straps = np.minimum(straps, back)
            sg = kit.garment(np.maximum(straps, feet).astype(F), 0.009, k=0.002)
            Vg, Tg = kit.mesh(sg, 160)
            piece.add(Vg, Tg, "shoes")
            Vo, To = kit.mesh(soles, 260)
            piece.add(Vo, To, "shoes")
            covers["feet_" + style] = socks
        out.append(piece)
    return out, covers


# --- Pieces: hats and head accessories ------------------------------------------

def cap_field(kit, tall=False):
    hx, hy, hz = kit.hx, kit.hy, kit.hz
    line = 0.02 + 0.3 * hz
    g = kit.head_garment((line - hy).astype(F), 0.024 + (0.012 * smoothstep(0.0, 0.1, hz) * smoothstep(0.03, 0.1, hy) if tall else 0))
    at = kit.at
    k = kit.k
    brim = Fn(lambda X, Y, Z: np.maximum(Ellipsoid(at(0, 0.062, 0.115), vec(0.085, 0.009, 0.075) * k, rot_x(0.18)).dist(X, Y, Z),
                                         -(Z - at(0, 0, 0.06)[2])),
              at(0, 0.06, 0.1) - 0.1 * k, at(0, 0.06, 0.1) + 0.1 * k)
    g.union(brim, 0.008)
    g.union(Sphere(at(0, 0.142 + (0.01 if tall else 0), -0.012), 0.008 * k), 0.003)
    return g


def hats(kit, styles):
    out = []
    k = kit.k
    at = kit.at
    for style in styles:
        p = Piece("hat_" + style, bone="head")
        if style in ("cap", "unit_cap", "face_cap"):
            g = cap_field(kit, tall=style == "unit_cap")
            V, T = field_mesh(g, 320)
            mat = "fixed_1c2742_cloth" if style == "unit_cap" else "accent"
            if style == "face_cap":
                # Tipped down over the face for a nap: rotate about a point above the ears.
                # Scaled up slightly and lifted clear of the brow and nose so
                # the crown doesn't sink into the face.
                pivot = at(0, 0.03, -0.02)
                R = rot_x(0.85)
                N = NORMALS[id(V)][1] @ R.T
                V = (V - pivot) @ R.T * 1.07 + pivot + vec(0, 0.004, 0.034)
                p.add(V, T, mat, N)
            else:
                p.add(V, T, mat)
            if style == "unit_cap":
                patch = kit.HF.copy()
                patch.f = smax(g.f - 0.0018, np.maximum(np.abs(kit.hx) - 0.045, np.maximum(np.abs(kit.hy - 0.085) - 0.016, 0.05 - kit.hz)), 0).astype(F)
                Vp, Tp = field_mesh(patch, 200)
                out.append(Piece("hat_unit_cap#noink", bone="head").add(Vp, Tp, "fixed_e8b830_cloth"))
        elif style == "salakot":
            top = at(0, 0.13, 0)
            prof = [(0.0, 0.17), (0.03, 0.165), (0.09, 0.115), (0.2, 0.035), (0.29, -0.01), (0.3, -0.022), (0.28, -0.02),
                    (0.19, 0.02), (0.085, 0.09), (0.0, 0.1)]
            V, T = S.lathe([(r * k, h * k) for r, h in prof], sides=20, center=at(0, 0.0, 0.0) + vec(0, 0.045, 0) * k,
                           R=rot_x(-0.05))
            p.add(V, T, "fixed_d9b36c_wood")
            Vk, Tk = S.ellipsoid(at(0, 0.0, 0) + vec(0, 0.215, 0.008) * k, vec(0.022, 0.03, 0.022) * k, rings=6, sides=10)
            p.add(Vk, Tk, "fixed_a8823e_wood")
        elif style == "towel":
            hx, hy, hz = kit.hx, kit.hy, kit.hz
            region = np.maximum(0.005 - hy + 0.4 * np.maximum(hz - 0.04, 0), -0.0 * hy)
            g = kit.head_garment(region.astype(F), 0.016)
            g.union(Box(at(0, -0.04, -0.105), vec(0.1, 0.085, 0.012) * k, 0.01 * k, rot_x(0.2)), 0.02)
            V, T = field_mesh(g, 380)
            p.add(V, T, "fixed_f2efe6_cloth")
        else:
            raise ValueError(style)
        out.insert(0, p)
    return out


def head_accessories(kit, styles, eyes):
    out = []
    k = kit.k
    at = kit.at
    for style in styles:
        if style in ("aviators", "glasses"):
            p = Piece("acc_" + style, bone="head")
            lens_mat = "fixed_20262e_glass" if style == "aviators" else "fixed_d8e4ea_glass"
            frame = "fixed_d4a84a_metal" if style == "aviators" else "fixed_2a2422_plastic"
            for s in (1, -1):
                e = eyes[s]
                c = e + vec(s * 0.002, -0.004 if style == "aviators" else 0, 0.022) * k
                rad = vec(0.024, 0.021 if style == "aviators" else 0.016, 0.004) * k
                V, T = S.ellipsoid(c, rad, rot_y(s * 0.12) @ rot_z(s * (0.15 if style == "aviators" else 0)), rings=4, sides=10)
                p.add(V, T, lens_mat)
                # Rim and temple arm.
                ring = [c + rot_y(s * 0.12) @ vec(math.cos(a) * rad[0] * 1.08, math.sin(a) * rad[1] * 1.08, 0.002)
                        for a in np.linspace(0, 2 * math.pi, 11)]
                V, T = S.tube(ring, 0.0016 * k, sides=4, caps=False)
                p.add(V, T, frame)
                ear = at(s * 0.093, 0.004, -0.01)
                V, T = S.tube([c + vec(s * rad[0], 0.004, -0.004), ear + vec(s * 0.004, 0, 0.02 * k), ear], 0.0016 * k, sides=4)
                p.add(V, T, frame)
            V, T = S.tube([eyes[1] + vec(-0.017, 0.006, 0.026) * k, at(0, 0.005, 0.118), eyes[-1] + vec(0.017, 0.006, 0.026) * k],
                          0.0018 * k, sides=5)
            p.add(V, T, frame)
            out.append(p)
        elif style == "cigar":
            p = Piece("acc_cigar", bone="head")
            m = at(0.02, -0.074, 0.1)
            tip = m + normalize(vec(0.35, -0.25, 1)) * 0.11 * k
            V, T = S.tube([m - vec(0, 0, 0.01), tip], [0.0075 * k, 0.0085 * k], sides=10)
            p.add(V, T, "fixed_6a4a2a_wood")
            V, T = S.ellipsoid(tip, vec(0.0085, 0.0085, 0.004) * k, rings=4, sides=10)
            p.add(V, T, "fixed_ff5a1e_plastic")
            out.append(p)
        elif style == "earrings":
            p = Piece("acc_earrings#noink", bone="head")
            for s in (1, -1):
                V, T = S.ellipsoid(at(s * 0.098, -0.045, -0.002), vec(0.006, 0.006, 0.006) * k, rings=5, sides=8)
                p.add(V, T, "fixed_e8c050_metal")
            out.append(p)
    return out


# --- Pieces: body accessories and props ---------------------------------------

def body_accessories(kit, styles):
    b = kit.b
    X, Y, Z = kit.X, kit.Y, kit.Z
    out = []
    for style in styles:
        if style == "lanyard":
            p = Piece("acc_lanyard", paint=True)
            # A cord around the neck ending in an ID card on the chest.
            card = surface_on(kit, 0.0, b.neck_y - 0.27)
            pts = []
            for a in np.linspace(-math.pi * 0.95, math.pi * 0.95, 15):
                x = math.sin(a) * (b.neck + 0.022)
                z = -0.012 - math.cos(a) * (b.neck + 0.022) * 0.95
                y = b.neck_y - 0.035 + 0.01 * math.cos(a)
                pts.append((x, y, z))
            front = surface_on(kit, 0.0, b.neck_y - 0.2)
            loop = [vec(*pts[-1]), front + vec(0.01, 0, 0.016)] if front is not None else []
            loop_l = [front + vec(-0.01, 0, 0.016), vec(*pts[0])] if front is not None else []
            V, T = S.tube(loop_l + pts + loop, 0.004, sides=5, flat=0.5)
            p.add(V, T, "accent")
            if card is not None:
                V, T = S.box(card + vec(0, -0.005, 0.02), (0.03, 0.042, 0.003), rot_x(-0.1))
                p.add(V, T, "fixed_f6f6f2_plastic")
                V, T = S.box(card + vec(0, 0.002, 0.024), (0.02, 0.016, 0.0015), rot_x(-0.1))
                out.append(Piece("acc_lanyard#noink", paint=True).add(V, T, "fixed_3a6ad8_plastic"))
            out.insert(0, p)
        elif style == "necktie":
            p = Piece("acc_necktie", paint=True)
            top = surface_on(kit, 0.0, b.neck_y - 0.045)
            if top is not None:
                knot = top + vec(0, -0.005, 0.016)
                V, T = S.ellipsoid(knot, (0.014, 0.012, 0.008), rings=5, sides=8)
                p.add(V, T, "accent")
                pts = [knot]
                for i in range(1, 6):
                    q = surface_on(kit, 0.0, knot[1] - i * 0.045)
                    pts.append(q + vec(0, 0, 0.016) if q is not None else pts[-1] + vec(0, -0.04, 0))
                V, T = S.tube(pts, [0.009, 0.012, 0.016, 0.019, 0.02, 0.006], sides=4, flat=0.2)
                p.add(V, T, "accent")
            out.append(p)
        elif style == "towel":
            # Towel slung over the right shoulder, hanging front and back.
            p = Piece("acc_towel", bone="torso")
            sh = b.shoulder[-1]
            pts = []
            for i, a in enumerate(np.linspace(-1.0, 1.0, 9)):
                z = a * 0.12
                y = sh[1] + 0.045 - 0.2 * max(abs(a) - 0.45, 0) * 1.6 - 0.02 * a * a
                pts.append(vec(sh[0] * 0.62, y, -0.01 + z * (1.15 if a > 0 else 1.0)))
            pts = [pts[0] + vec(0, -0.09, -0.012)] + pts + [pts[-1] + vec(0, -0.12, 0.015)]
            V, T = S.tube(pts, 0.045, sides=10, flat=0.18)
            p.add(V, T, "fixed_f4f2ec_cloth")
            out.append(p)
        elif style == "bracelets":
            p = Piece("acc_bracelets", paint=True)
            for s in (1, -1):
                w = b.wrist[s] - b.armdir[s] * 0.035
                for j, off in enumerate((0.0, 0.014, 0.026)):
                    c = w - b.armdir[s] * off
                    R = rot_z(s * A.ARM_OUT)
                    r = b.forearm[1] + 0.006 + 0.001 * j
                    ring = [c + R @ vec(math.cos(a) * r, 0.002 * math.sin(3 * a), math.sin(a) * r) for a in np.linspace(0, 2 * math.pi, 11)]
                    V, T = S.tube(ring, 0.0045, sides=4, caps=False)
                    p.add(V, T, "accent" if j != 1 else "fixed_f2e6c8_wood")
            out.append(p)
        elif style == "crossbody":
            # Woven bag on a strap across the chest (free spirit).
            p = Piece("acc_crossbody", paint=True)
            a = surface_on(kit, -0.1, b.neck_y - 0.05)
            pts = []
            for i in range(9):
                t = i / 8.0
                x = -0.13 + 0.26 * t
                y = b.neck_y - 0.03 - 0.36 * t
                q = surface_on(kit, x, y)
                if q is not None:
                    pts.append(q + vec(0, 0, 0.012))
            back = [vec(pts[-1][0] + 0.02, pts[-1][1], -0.08), vec(-0.13, b.neck_y - 0.02, -0.09)]
            V, T = S.tube([vec(-0.13, b.neck_y - 0.01, -0.07)] + pts, 0.007, sides=5, flat=0.4)
            p.add(V, T, "fixed_7a5230_cloth")
            bag_c = vec(b.hips[0] + 0.05, b.hip_y + 0.02, 0.02)
            V, T = S.ellipsoid(bag_c, (0.035, 0.09, 0.11), rot_x(0.05), rings=8, sides=14)
            p.add(V, T, "fixed_c49a5a_wood")
            V, T = S.tube([bag_c + vec(0.03, 0.06, -0.09), bag_c + vec(0.03, 0.04, 0.0), bag_c + vec(0.03, 0.06, 0.09)],
                          0.012, sides=6, flat=0.3)
            p.add(V, T, "accent")
            out.append(p)
    return out


def props(kit, styles):
    b = kit.b
    g = A.grip_point(b, -1)
    out = []
    R = rot_z(-A.ARM_OUT)
    for style in styles:
        p = Piece("prop_" + style, bone="forearm_r")
        if style in ("umbrella", "umbrella_pink"):
            # J handle in the fist, shaft rising in front of the arm, scalloped canopy above the head.
            hook = [g + R @ vec(0.0, 0.0, -0.03), g + R @ vec(0.0, -0.02, -0.01), g + R @ vec(0, -0.02, 0.012),
                    g + R @ vec(0, 0.0, 0.028)]
            V, T = S.tube(hook, 0.009, sides=8)
            p.add(V, T, "fixed_5a3a24_wood")
            top = vec(g[0] - 0.02, b.neck_y + 0.62, g[2] + 0.2)
            V, T = S.tube([g + R @ vec(0, 0.0, 0.028), g + vec(0, 0.08, 0.04), top], 0.0055, sides=6)
            p.add(V, T, "fixed_2a2a2e_metal")
            up = normalize(top - g)
            Rq = rotation_to(vec(0, 1, 0), up)
            prof = [(0.0, 0.0), (0.12, -0.03), (0.3, -0.11), (0.46, -0.24), (0.47, -0.255), (0.44, -0.245), (0.28, -0.125),
                    (0.1, -0.05), (0.0, -0.03)]
            wob = lambda a: 1.0 - 0.06 * (abs(math.sin(a * 4)) ** 0.5)
            V, T = S.lathe(prof, sides=16, center=top, R=Rq, wobble=wob)
            p.add(V, T, "fixed_ff5fae_cloth" if style == "umbrella_pink" else "accent")
            V, T = S.ellipsoid(top + up * 0.01, (0.012, 0.03, 0.012), Rq, rings=4, sides=8)
            p.add(V, T, "fixed_2a2a2e_metal")
        elif style == "bag":
            # Plastic grocery bag: handles in the fist, a bulging sack below.
            c = g + R @ vec(0.0, -0.2, 0.0)
            for s in (1, -1):
                V, T = S.tube([g + R @ vec(0.0, 0.0, s * 0.012), c + R @ vec(0, 0.1, s * 0.07)], 0.007, sides=5, flat=0.4)
                p.add(V, T, "accent")
            V, T = S.ellipsoid(c, (0.06, 0.12, 0.095), R, rings=7, sides=10)
            # Gathered toward the handles, sagging at the bottom.
            up = np.clip((V[:, 1] - c[1]) / 0.12, -1, 1)
            pinch = 1 - 0.55 * np.clip(up, 0, 1) ** 1.5
            V[:, 0] = c[0] + (V[:, 0] - c[0]) * pinch
            V[:, 2] = c[2] + (V[:, 2] - c[2]) * pinch * (1 + 0.12 * np.clip(-up, 0, 1))
            p.add(V, T, "accent")
            V, T = S.ellipsoid(c + vec(0.01, 0.07, 0.03), (0.04, 0.04, 0.035), R, rings=6, sides=10)
            p.add(V, T, "fixed_2fa84a_plastic")
        elif style == "handbag":
            # Structured handbag hung on the left forearm.
            p = Piece("prop_handbag", bone="forearm_l")
            el = b.elbow[1] + b.armdir[1] * 0.09
            c = el + vec(0.06, -0.12, 0.04)
            V, T = S.box(c, (0.045, 0.075, 0.12))
            V, T = rounded(V, T, c, (0.045, 0.075, 0.12))
            p.add(V, T, "accent")
            arc = [c + vec(0.0, 0.06, -0.08), el + vec(0.0, 0.0, -0.03), el + vec(-0.0, 0.05, 0.0), el + vec(0.0, 0.0, 0.03),
                   c + vec(0.0, 0.06, 0.08)]
            V, T = S.tube(arc, 0.008, sides=6)
            p.add(V, T, "fixed_c89a3a_metal")
            V, T = S.box(c + vec(0.047, 0.04, 0), (0.004, 0.012, 0.02))
            p.add(V, T, "fixed_e8c050_metal")
        elif style == "phone":
            c = g + R @ vec(0.0, -0.035, 0.03)
            V, T = S.box(c, (0.005, 0.075, 0.037), R @ rot_x(0.3))
            p.add(V, T, "fixed_202024_plastic")
            V, T = S.box(c + R @ rot_x(0.3) @ vec(-0.0055, 0, 0), (0.0008, 0.066, 0.031), R @ rot_x(0.3))
            out.append(Piece("prop_phone#noink", bone="forearm_r").add(V, T, "fixed_7ad8ff_glass"))
        elif style == "fan":
            c = g + R @ vec(0.0, 0.0, 0.0)
            V, T = S.tube([c + R @ vec(0, 0.02, 0), c + R @ vec(0, -0.08, 0.04)], 0.006, sides=6)
            p.add(V, T, "fixed_a8823e_wood")
            fan_c = c + R @ vec(0, -0.08, 0.04)
            pts, tris = [fan_c], []
            for i in range(13):
                a = math.radians(-70 + i * 140 / 12)
                pts.append(fan_c + R @ (rot_x(0.5) @ vec(0, -math.cos(a) * 0.17, math.sin(a) * 0.17)))
            P = np.array(pts)
            n = len(P)
            top = P + R @ vec(0.003, 0, 0)
            bot = P - R @ vec(0.003, 0, 0)
            V = np.vstack([top, bot])
            T = []
            for i in range(1, n - 1):
                T += [(0, i, i + 1), (n, n + i + 1, n + i)]
                T += [(i, n + i, n + i + 1), (i, n + i + 1, i + 1)]
            T += [(0, n, n + 1), (0, n + 1, 1), (0, n - 1, n + n - 1), (0, 2 * n - 1, n)]
            p.add(V, np.array(T), "accent")
        elif style == "bilao":
            # Woven tray held by its rim against the hip.
            c = g + vec(-0.03, -0.12, 0.12)
            prof = [(0.0, -0.01), (0.2, -0.008), (0.24, 0.02), (0.23, 0.024), (0.19, -0.0), (0.0, 0.002)]
            V, T = S.lathe(prof, sides=24, center=c, R=rot_z(-1.35) @ rot_x(0.2))
            p.add(V, T, "fixed_c8a058_wood")
            V, T = S.ellipsoid(c + vec(-0.035, 0.0, 0.0), (0.02, 0.14, 0.14), rot_z(-1.35) @ rot_x(0.2), rings=6, sides=12)
            p.add(V, T, "fixed_f0e8d0_cloth")
        else:
            raise ValueError(style)
        out.insert(0, p)
    return out


def rounded(V, T, c, half):
    """Spherify a box towards a rounded pillow (subdivide by re-meshing as an ellipsoid blend)."""
    E, ET = S.ellipsoid(c, np.asarray(half) * 1.12, rings=8, sides=16)
    # Squash the ellipsoid toward the box faces for a structured bag.
    d = (E - c) / (np.asarray(half) * 1.12)
    m = np.max(np.abs(d), axis=1, keepdims=True)
    boxy = d / np.maximum(m, 1e-6)
    P = c + (0.55 * boxy + 0.45 * d) * np.asarray(half)
    return P, ET


def rotation_to(a, b):
    a, b = normalize(a), normalize(b)
    v = np.cross(a, b)
    c = a @ b
    if np.linalg.norm(v) < 1e-9:
        return np.eye(3)
    K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + K + K @ K * (1 / (1 + c))


def back_props(kit, styles):
    b = kit.b
    out = []
    for style in styles:
        p = Piece("prop_" + style, bone="torso")
        top = b.neck_y
        if style == "backpack":
            # Oversized trekking pack with a lid, side bottle and a rolled mat underneath.
            c = vec(0, top - 0.25, -0.24)
            f = Field(c - vec(0.32, 0.5, 0.3), c + vec(0.32, 0.45, 0.3), 0.006)
            f.union(Box(c, (0.19, 0.31, 0.13), 0.06), 0)
            f.union(Box(c + vec(0, 0.3, 0.01), (0.17, 0.07, 0.12), 0.05), 0.03)
            f.union(Box(c + vec(0, -0.05, -0.12), (0.13, 0.14, 0.04), 0.03), 0.02)
            V, T = field_mesh(f, 380)
            p.add(V, T, "fixed_2f8a5a_cloth")
            V, T = S.tube([c + vec(-0.25, -0.36, 0.0), c + vec(0.25, -0.36, 0.0)], 0.075, sides=14)
            p.add(V, T, "accent")
            for s in (1, -1):
                sh = b.shoulder[s]
                strap = [c + vec(s * 0.11, 0.25, 0.12), vec(s * 0.11, top + 0.01, -0.06), vec(s * 0.12, top - 0.02, 0.06),
                         vec(s * 0.13, top - 0.18, 0.1 + 0.02 * b.belly), vec(s * 0.15, top - 0.36, 0.06), c + vec(s * 0.17, -0.25, 0.12)]
                strap = [project_out(kit, q, 0.012) for q in strap]
                V, T = S.tube(strap, 0.02, sides=6, flat=0.25)
                p.add(V, T, "fixed_1c3a2c_cloth")
            V, T = S.tube([c + vec(0.2, -0.1, 0.0), c + vec(0.2, 0.08, 0.0)], 0.035, sides=10)
            p.add(V, T, "fixed_e8f0f4_plastic")
        elif style == "hammock":
            c = vec(0, top - 0.22, -0.2)
            f = Field(c - vec(0.28, 0.4, 0.25), c + vec(0.28, 0.4, 0.25), 0.006)
            f.union(Box(c, (0.15, 0.2, 0.09), 0.05), 0)
            f.union(Box(c + vec(0, -0.04, -0.09), (0.11, 0.1, 0.03), 0.025), 0.015)
            V, T = field_mesh(f, 320)
            p.add(V, T, "fixed_6a5236_cloth")
            # The hammock: a lumpy, tattered roll strapped across the top.
            pts = [c + vec(x, 0.24 + 0.01 * math.sin(x * 40), 0.01 * math.cos(x * 30)) for x in np.linspace(-0.27, 0.27, 9)]
            rad = [0.06 + 0.012 * math.sin(i * 1.9) for i in range(9)]
            V, T = S.tube(pts, rad, sides=8)
            p.add(V, T, "accent")
            for x in (-0.12, 0.12):
                ring = [c + vec(x, 0.24, 0) + vec(0, math.cos(a) * 0.068, math.sin(a) * 0.068) for a in np.linspace(0, 2 * math.pi, 13)]
                V, T = S.tube(ring, 0.006, sides=4, caps=False)
                p.add(V, T, "fixed_2a2420_cloth")
            # Frayed ends.
            for i, x in enumerate((-0.3, 0.3)):
                for j in range(4):
                    a = j * 1.6
                    V, T = S.tube([c + vec(x, 0.24, 0) + vec(0, math.cos(a) * 0.03, math.sin(a) * 0.03),
                                   c + vec(x * 1.18, 0.2 - 0.03 * j, 0.0) + vec(0, 0, math.sin(a) * 0.04)], [0.008, 0.003], sides=4)
                    p.add(V, T, "accent")
            for s in (1, -1):
                strap = [c + vec(s * 0.09, 0.17, 0.09), vec(s * 0.11, top + 0.01, -0.05), vec(s * 0.12, top - 0.03, 0.06),
                         vec(s * 0.13, top - 0.2, 0.09), c + vec(s * 0.15, -0.18, 0.09)]
                strap = [project_out(kit, q, 0.01) for q in strap]
                V, T = S.tube(strap, 0.016, sides=6, flat=0.25)
                p.add(V, T, "fixed_4a3a2a_cloth")
        out.append(p)
    return out


def project_out(kit, q, gap):
    """Push a point out of the body along the field gradient so straps sit on the surface."""
    q = np.asarray(q, float)
    for _ in range(12):
        d = kit.F.sample(q[None])[0]
        if d >= gap:
            break
        gr = kit.F.gradient(q[None])[0]
        n = np.linalg.norm(gr)
        if n < 1e-6:
            break
        q = q + gr / n * (gap - d + 0.001)
    return q


# --- Models -------------------------------------------------------------------

def model_spec(name):
    """Which pieces each model file carries."""
    female = name.startswith("female")
    spec = dict(
        heads=FACES["female" if female else "male"],
        hair=["long", "bun", "bob", "ponytail"] if female else ["short", "buzz", "spiky"],
        tops=["tee", "polo", "jersey", "uniform", "sando"],
        bottoms=["jeans", "shorts", "skirt"] if female else ["jeans", "shorts"],
        feet=["slippers", "sneakers"],
        hats=["cap", "salakot", "towel"],
        head_acc=["glasses"] + (["earrings"] if female else []),
        body_acc=["lanyard", "necktie"],
        props=["umbrella", "bag", "phone", "fan", "bilao"],
        back=[],
        special_heads={},
    )
    if name == "male_heavy":
        spec["tops"] += ["rolled"]
        spec["bottoms"] += ["cargo"]
        spec["hair"] += ["high_tight"]
        spec["hats"] += ["unit_cap", "face_cap"]
        spec["head_acc"] += ["aviators", "cigar"]
        spec["body_acc"] += ["towel"]
        spec["feet"] += ["boots"]
        spec["special_heads"] = {"head_driver": dict(jaw=1.15, cheeks=1.2, nose=1.2, lids=0.45, double_chin=0.5, brow=1.1),
                                 "head_veteran": dict(jaw=1.25, chin=1.3, nose=1.25, brow=1.4, cheeks=0.9, face_long=1.06,
                                                      double_chin=0.2, ears=1.1)}
        spec["hats"] += []
    if name == "driver":
        # Only what the driver wears, at the finish and at the wheel.
        spec.update(hair=["buzz"], tops=["rolled"], bottoms=["shorts"], feet=["slippers"], hats=["cap", "face_cap"],
                    head_acc=[], body_acc=["towel"], props=[], back=[])
        spec["special_heads"] = {"head_driver": dict(jaw=1.15, cheeks=1.2, nose=1.2, lids=0.45, double_chin=0.5, brow=1.1)}
    if name == "male_slim":
        spec["hair"] += ["messy"]
        spec["tops"] += ["linen"]
        spec["bottoms"] += ["elephant"]
        spec["body_acc"] += ["bracelets"]
        spec["back"] += ["backpack"]
        spec["special_heads"] = {"head_backpacker": dict(nose=1.25, jaw=1.05, face_long=1.08, cheeks=0.85, brow=1.0, lids=0.15)}
    if name == "female_slim":
        spec["hair"] += ["styled", "dreads"]
        spec["tops"] += ["blouse", "layers"]
        spec["bottoms"] += ["long_skirt"]
        spec["props"] += ["umbrella_pink", "handbag"]
        spec["body_acc"] += ["bracelets", "crossbody"]
        spec["back"] += ["hammock"]
        spec["special_heads"] = {"head_wife": dict(lips=1.4, cheeks=1.1, brow=0.8, eye=1.1),
                                 "head_freespirit": dict(nose=1.1, face_long=1.05, cheeks=0.9, jaw=0.9, lids=0.15)}
    if name == "husband":
        spec = dict(heads={}, hair=["bald"], tops=["floral"], bottoms=["cargo"], feet=["socks_sandals"], hats=[],
                    head_acc=[], body_acc=[], props=[], back=[],
                    special_heads={"head_husband": dict(lids=0.3)})
    return spec


DEFAULT_OUTFITS = {
    "male_avg": ["head_a", "hair_short", "top_polo", "bottom_jeans", "feet_slippers", "hand_l", "hand_r_grip", "prop_bag"],
    "male_slim": ["head_backpacker", "hair_messy", "top_linen", "bottom_elephant", "feet_slippers", "hand_l", "hand_r_grip",
                  "prop_phone", "prop_backpack", "acc_bracelets"],
    "male_heavy": ["head_driver", "hair_short", "top_rolled", "bottom_shorts", "feet_slippers", "hand_l", "hand_r",
                   "hat_cap", "acc_towel"],
    "female_slim": ["head_wife", "hair_styled", "top_blouse", "bottom_jeans", "feet_slippers", "hand_l", "hand_r_grip",
                    "prop_umbrella_pink", "prop_handbag", "acc_earrings"],
    "female_avg": ["head_a", "hair_ponytail", "top_uniform", "bottom_skirt", "feet_sneakers", "hand_l", "hand_r",
                   "acc_necktie"],
    "female_heavy": ["head_old", "hair_bun", "top_tee", "bottom_skirt", "feet_slippers", "hand_l", "hand_r_grip",
                     "prop_umbrella", "acc_glasses"],
    "husband": ["head_husband", "hair_bald", "top_floral", "bottom_cargo", "feet_socks_sandals", "hand_l", "hand_r"],
}


def surface_kind(name):
    """Which detail-atlas treatment a piece gets, by its name (None: left out)."""
    if name.endswith("#noink"):
        return None
    for prefix, kind in (("body~", "skin"), ("hand_", "hand"), ("hair_", "hair"), ("top_", "cloth"),
                         ("bottom_", "cloth"), ("feet_", "cloth"), ("hat_", "cloth")):
        if name.startswith(prefix):
            return kind
    return None


def build_model(name, b, spec=None):
    print(f"model {name}")
    t0 = time.time()
    bl.reset()
    kit = Kit(b)
    spec = spec or model_spec(name)
    pieces = []
    covers = {}
    eyes = None
    for hname, face in {**spec["heads"], **spec["special_heads"]}.items():
        hp, eyes_h, _f = head_piece(kit, hname, face)
        pieces += hp
        eyes = eyes or eyes_h
    print(f"  heads {time.time() - t0:.1f}s")
    pieces += hands_pieces(kit)
    for style in spec["hair"]:
        pieces.append(hair_piece(kit, style))
    print(f"  hair {time.time() - t0:.1f}s")
    tp, tc = tops(kit, spec["tops"])
    bp, bc = bottoms(kit, spec["bottoms"])
    fp, fc = footwear(kit, spec["feet"])
    pieces += tp + bp + fp
    covers.update(tc)
    covers.update(bc)
    covers.update(fc)
    print(f"  clothes {time.time() - t0:.1f}s")
    pieces += hats(kit, spec["hats"])
    pieces += head_accessories(kit, spec["head_acc"], eyes)
    pieces += body_accessories(kit, spec["body_acc"])
    pieces += props(kit, spec["props"])
    pieces += back_props(kit, spec["back"])
    pieces = body_piece(kit, covers) + pieces
    print(f"  pieces {time.time() - t0:.1f}s")
    # Rig and export.
    rig = bl.armature(b.pivots(), A.BONES, A.PARENT)
    objs = []
    stats = {}
    atlas, plain = [], []
    for p in pieces:
        if not p.parts:
            continue
        V, T, M, N = p.merged()
        if p.bone:
            W = A.rigid(len(V), p.bone)
        else:
            W = A.paint_weights(V, kit.prims)
        ob = bl.rigged_piece(p.name, V, T, M, W, rig, A.BONES, normals=N)
        objs.append(ob.name)
        stats[p.name] = len(T)
        kind = p.kind or surface_kind(p.name)
        if kind:
            own = [p.sdf] if p.sdf else []
            ao = [kit.F.sample] + own if kind == "head" else [kit.F.sample, kit.HF.sample] + own
            atlas.append(dict(ob=ob, kind=kind, sdf=p.sdf, build=p.build, center=kit.c, ao=ao,
                              uv_override=getattr(p, "uv_override", None)))
        else:
            plain.append(ob)
    t1 = time.time()
    bake.unwrap([(e["ob"], DENSITY[e["kind"]]) for e in atlas],
                heads={e["ob"]: ((A.head_frame(e["build"])[0], e.get("uv_override")) if e["kind"] == "head" else (kit.c, None))
                       for e in atlas if e["kind"] in ("head", "hair")})
    for ob in plain:
        bake.neutral_uvs(ob)
    os.makedirs(OUT, exist_ok=True)
    size = ATLAS * (2 if name == "driver" else 1)
    bake.bake(atlas, size, os.path.join(OUT, name + ".png"))
    print(f"  atlas {size}px in {time.time() - t1:.1f}s")
    path = os.path.join(OUT, name + ".glb")
    bl.export(path)
    print(f"  exported {path} ({len(objs)} pieces) in {time.time() - t0:.1f}s")
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        outfit = DEFAULT_OUTFITS.get(name) or ["head_a", "hair_" + spec["hair"][0], "top_tee", "bottom_jeans",
                                                "feet_slippers", "hand_l", "hand_r"]
        shown = [o for o in objs if o.split("#")[0] in outfit or (o.startswith("body~") and
                                                                  not (set(o[5:].split(",")) & set(outfit)))]
        tris = sum(stats[o] for o in shown)
        print(f"  preview outfit tris: {tris}", {o: stats[o] for o in shown})
        bl.preview(os.path.join(PREVIEW, name + ".png"), shown, views=((0, 0), (35, 8), (90, 0), (180, 0)),
                   size=(560, 1000), center=(0, b.height / 2, 0), ortho=b.height * 1.12)
        bl.preview(os.path.join(PREVIEW, name + "_face.png"), shown, views=((0, 0), (35, 0), (90, 0)),
                   size=(600, 600), center=tuple(kit.c), ortho=0.36)
        bake.shade_materials(os.path.join(OUT, name + ".png"))
        bake.preview_shaded(os.path.join(PREVIEW, name + "_shaded.png"), shown, center=(0, b.height / 2, 0),
                            ortho=b.height * 1.12, views=((0, 0), (35, 8)), size=(500, 900))
        heads = [o for o in objs if o.startswith("head_")]
        for h in [o for o in heads if "#" not in o]:
            keep = [o for o in shown if not o.startswith("head_")] + [h, h + "#noink"]
            bake.preview_shaded(os.path.join(PREVIEW, name + "_" + h + ".png"), keep, center=tuple(kit.c),
                                ortho=0.3, views=((0, 0), (30, 0), (90, 0)))
    return stats


CROWD = int(os.environ.get("JJ_CROWD", "5"))
ROLES = ["driver", "husband", "male_slim", "male_heavy", "female_slim"]


def crowd():
    """Random passers-by from the character builder: CROWD bodies per sex spread
    across the weight range, each carrying three faces and an older one."""
    import random
    out = []
    for female in (False, True):
        rng = random.Random(7100 + int(female))
        weights = np.linspace(-0.8, 1.2, CROWD)
        weights = list(weights)
        rng.shuffle(weights)
        for i in range(CROWD):
            s = builder.sample(rng, female, builder.BODY, weight=weights[i] + rng.uniform(-0.12, 0.12), age=rng.uniform(0.05, 0.5))
            name = f"crowd_{'f' if female else 'm'}{i}"
            b = builder.body_build(name, female, s)
            faces = {}
            for head in ("head_a", "head_b", "head_c", "head_old"):
                f = builder.sample(rng, female, builder.FACE)
                faces[head] = builder.face_build(female, f, weight=s["weight"],
                                                 age=0.88 if head == "head_old" else s["age"])
            spec = model_spec("female_avg" if female else "male_avg")
            spec["heads"] = faces
            out.append(dict(name=name, build=b, spec=spec, female=female, sliders=s, girth=builder.girth(s)))
    return out


def main():
    import json
    t0 = time.time()
    all_builds = builds()
    report = {}
    for name in ROLES:
        if ONLY and name not in ONLY:
            continue
        report[name] = build_model(name, all_builds[name])
    people = crowd()
    for c in people:
        if ONLY and c["name"] not in ONLY:
            continue
        print("  sliders:", builder.describe(c["sliders"]))
        report[c["name"]] = build_model(c["name"], c["build"], c["spec"])
    if not ONLY:
        manifest = [dict(name=c["name"], female=c["female"], girth=round(c["girth"], 3),
                         stature=round(c["sliders"]["stature"], 3), head_scale=round(c["build"].head, 4),
                         neck=round(c["build"].neck, 4)) for c in people]
        with open(os.path.join(OUT, "crowd.json"), "w") as f:
            json.dump(manifest, f, indent=1)
    for name, stats in report.items():
        print(name, "pieces:", len(stats), "total tris:", sum(stats.values()))
    print(f"done in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    main()

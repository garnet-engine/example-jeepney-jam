"""Morphing people: one model per sex, skin, eyes, hands, clothes, hair and
accessories all sharing one ordered list of morph targets.

For each sex this writes:

* `people_<sex>.glb`: every piece as its own node (skin chunks `body~<covers>`,
  `eyes#noink`, `hand_l`, `hand_r`, `hand_r_grip`, `top_<style>`,
  `bottom_<style>`, `feet_<style>`, `hat_<style>`, `hair_<style>`,
  `acc_<style>`, with `#noink` companions for small details and
  `hair_<style>#cards` hair cards, material `hair_card`, whose uvs map into the
  shared `hair_strands.png`; see haircards.py), skinned to the
  eleven-bone rig (inverse bind matrices at the base pivots). Every mesh
  carries the same morph targets in the same order, named in
  `meshes[i].extras.targetNames`: each face field toward its 99th (`+`) and
  1st (`-`) percentile, then each body slider likewise. Targets a piece
  doesn't respond to are stored as zero accessors (no bufferView); sparse
  ones as sparse accessors;
* `people_<sex>.png`: one detail atlas (linear RGBA: R relief 0.5 + h / 6 mm,
  G occlusion, B redness, A ink) baked on the base person, which every
  piece's TEXCOORD_0 points into;
* `people.json`: per sex the targets (field, from, to, kind), the face-field
  and body-slider distributions, the elder and heavy face overrides, the base
  pivots and each target's pivot deltas, and the pieces with what covers each
  skin chunk.

A person with face fields f and body sliders s is
base + sum over targets of (value - from) / (to - from) x target (using the
`+` target above the mean, the `-` one below), and likewise the pivots.

    blender -b --python art/people.py
    JJ_PEOPLE_JOBS=8         worker processes
    JJ_PEOPLE_ONLY=male      one sex
    JJ_PEOPLE_CACHE=dir      cache the sculpt placements between runs
    JJ_PEOPLE_ATLAS=2048     atlas size
    JJ_PEOPLE_OUT=dir        write the models, atlases and people.json there
    JJ_PEOPLE_PIECES=a,b     build only these pieces (plus skin, eyes, hands)
    JJ_PEOPLE_FULL=1         skip decimation (the full-resolution build)
    JJ_PEOPLE_MEASURE=0      skip the before/after shape-error measurement

Every piece is built at full resolution (its procedural template), evaluated
on every frame and unwrapped and baked; then decimated (lowpoly.py) to a
budget that favours the face, the head and the upper body. Decimation keeps a
subset of the vertices, so morph targets, skin weights, normals and uvs carry
over exactly. Small detail meshes (laces, jersey numbers, prints, pocket and
rivet patches) are not exported: they are baked into the atlas of the piece
under them as relief, occlusion and ink (`DECALS`).
"""
import hashlib
import json
import math
import multiprocessing
import os
import pickle
import struct
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402

import anatomy as A  # noqa: E402
import bodies as BD  # noqa: E402
import builder  # noqa: E402
import heads as HD  # noqa: E402
import lowpoly as LP  # noqa: E402
import meshkit as MK  # noqa: E402
import personbase as PB  # noqa: E402

OUT = os.environ.get("JJ_PEOPLE_OUT") or os.path.normpath(os.path.join(HERE, "..", "assets", "characters"))
ATLAS = int(os.environ.get("JJ_PEOPLE_ATLAS", "2048"))
CACHE = os.environ.get("JJ_PEOPLE_CACHE")
# Face fields that become targets. The neck's thickness is a body slider
# (and follows weight and muscle) here, so it is not also a face field.
FIELDS = [f for f in HD.FIELDS if f != "neck"]
SLIDERS = list(BD.SLIDERS)
# Atlas texel density by surface, relative to the body.
DENSITY = {"head": 3.0, "skin": 1.0, "hand": 1.7, "foot": 1.0, "hair": 1.0, "cloth": 0.55}
FULL = os.environ.get("JJ_PEOPLE_FULL") == "1"
# The sculpt's belly (anatomy Build.belly, 0 flat) at the belly slider's 99th
# and 1st percentiles. The game blends this target whatever the weight, on top
# of the belly the weight target already carries, so it stays a modest paunch
# (about +2 cm of abdominal depth, the spread at one weight) or a flatter
# stomach; rangecheck.py checks the sums stay humanly possible.
BELLY = {"+": 0.55, "-": -0.3}
MEASURE = os.environ.get("JJ_PEOPLE_MEASURE", "1") != "0"

# Detail meshes baked into the piece under them instead of exported:
# name suffix -> (ink, relief metres, occlusion at the rim).
DECALS = {
    "#laces#noink": (0.85, 0.0007, 0.7),
    "top_jersey#noink": (0.7, 0.0003, 0.9),
    "top_floral#noink": (0.5, 0.0002, 1.0),
    "bottom_elephant#noink": (0.55, 0.0002, 1.0),
    "bottom_cargo#noink": (0.0, 0.0009, 0.65),
    "bottom_jeans#noink": (0.45, 0.0004, 0.8),
    "bottom_shorts#noink": (0.45, 0.0004, 0.8),
}


def decal_of(name):
    for k, v in DECALS.items():
        if name.endswith(k):
            return v
    return None


# Triangle budgets (after decimation) by piece; see budget().
def budget(name, tris):
    """Target triangles for a piece with `tris` triangles at full resolution."""
    base = name.split("#")[0]
    if name == "skin":
        return 4300
    if name == "eyes#noink":
        return tris                          # rebuilt at lower resolution (EyesPart)
    if name.startswith("hand_"):
        return 200
    if name.startswith("top_"):
        if name.endswith("#noink"):
            return max(12, tris // 4)        # buttons: a few faceted discs
        return 1200 if base == "top_layers" else 1000
    if name.startswith("bottom_"):
        return 380 if "skirt" in base else 450
    if name.startswith("feet_"):
        if name.endswith("#tongue"):
            return 40
        if name.endswith("#sandal"):
            return 140
        return {"feet_slippers": 320, "feet_socks_sandals": 300}.get(base, 380)
    if name.startswith("hat_"):
        if name.endswith("#noink") or base in ("hat_cap", "hat_face_cap", "hat_unit_cap"):
            return tris                      # built to budget (outfits.baseball_cap)
        return 550
    if name.startswith("acc_"):
        if base in ("acc_glasses", "acc_aviators"):
            return 250
        return {"acc_earrings": 60, "acc_cigar": 60, "acc_belt": 90, "acc_bracelets": 120, "acc_crossbody": 140,
                "acc_necktie": 120, "acc_lanyard": 140, "acc_towel": 160}.get(base, max(4, tris // 2)) if \
            not name.endswith("#noink") or base == "acc_earrings" else max(4, tris // 2)
    if name.startswith("prop_"):
        return min(tris, 160 if name.endswith("#noink") or base == "prop_phone" else 500)
    if name.startswith("hair_"):
        if name.endswith("#cards"):
            return 1100 if base == "hair_high_tight" else 1600
        return {"hair_bald": 400, "hair_buzz": 450, "hair_high_tight": 400, "hair_bun": 750, "hair_ponytail": 650,
                "hair_dreads": 1800}.get(base, 380)
    return tris


def decimate_opts(name):
    """Per-piece decimation settings: lower-body pieces give up creases and
    corners sooner; every piece stops before a collapse costs more than
    `max_err` (metres, after importance)."""
    if name.startswith(("bottom_", "feet_")):
        return dict(crease_cos=0.0, corner_cos=-0.2, max_err=0.012)
    if name.startswith("hand_"):
        return dict(max_err=0.012)
    if name.endswith("#cards"):
        return dict(max_err=0.02)
    if name.startswith("hair_dreads"):
        return dict(max_err=0.015)
    if name.startswith("acc_") and name.split("#")[0] not in ("acc_glasses", "acc_aviators"):
        return dict(max_err=0.02)
    return dict(max_err=0.009)


def inflates(name):
    """Pieces worn over skin (or another layer) whose decimated chords must
    not sink toward what they cover (lowpoly.sag_offsets)."""
    if name.endswith("#cards") or "#noink" in name or name in ("hat_cap", "hat_face_cap", "hat_unit_cap"):
        return False
    return name.startswith(("top_", "bottom_", "feet_", "hat_", "hair_", "acc_"))


def held_mask(p):
    """Vertices a piece's builders asked to keep (meshkit.hold): hem and sole rings."""
    m = np.zeros(p.n, bool)
    held = getattr(p, "held", None)
    if held:
        m[[v for v in held if v < p.n]] = True
    return m


def importance(ctx, name, P):
    """Cost multipliers by where a vertex is: the face most, then the head,
    neck, shoulders and chest; the legs and feet least."""
    piv = ctx.base.piv
    hy = float(piv["head"][1])
    py = float(piv["pelvis"][1])
    ky = float(piv["shin_l"][1])
    y = P[:, 1]
    imp = np.interp(y, [ky - 0.3, ky, py, py + 0.15, hy - 0.2, hy - 0.05, hy + 0.02],
                    [0.3, 0.35, 0.6, 1.0, 1.8, 2.2, 3.0])
    if name == "skin":
        head = ctx.kind == "head"
        Q = ctx.Q
        face = head & (Q[:, 2] > -0.02) & (Q[:, 1] < 0.075)
        imp = np.where(head, 1.6, imp)               # skull: smooth and round (bald)
        imp = np.where(face, 4.0, imp)
        imp = np.where(ctx.kind == "arm", np.minimum(imp, 0.8), imp)
    elif name.startswith("hand_"):
        imp = np.ones(len(P))
    return imp


# --- Targets ------------------------------------------------------------------------

def target_specs(female):
    """Base build inputs and the list of targets: (name, kind, key, from, to, sliders, fields)."""
    dist = BD.population(female)
    fields = {k: v for k, v in HD.population(female).items() if k in FIELDS}
    base_s = BD.base_sliders(female, dist)
    base_f = {k: d["mean"] for k, d in fields.items()}
    specs = []
    for f in FIELDS:
        d = fields[f]
        for sign, end in (("+", d["hi"]), ("-", d["lo"])):
            if abs(end - d["mean"]) < 1e-4:
                continue
            specs.append((f + sign, "face", f, d["mean"], end, base_s, {**base_f, f: end}))
    for k in SLIDERS:
        d = dist[k]
        for sign, end in (("+", d["hi"]), ("-", d["lo"])):
            if abs(end - d["mean"]) < 1e-4:
                continue
            if k == "belly":
                # builder caps the belly by weight, which at the mean weight
                # pins it flat: the targets set the sculpt's own belly instead
                # (a paunch, a flatter stomach), added to whatever the weight gives.
                specs.append((k + sign, "body", k, d["mean"], end, base_s, {**base_f, "belly": BELLY[sign]}))
                continue
            specs.append((k + sign, "body", k, d["mean"], end, {**base_s, k: end}, base_f))
    return dist, fields, base_s, base_f, specs


def _source_hash():
    h = hashlib.sha1()
    for name in ("anatomy.py", "builder.py", "bodymesh.py", "headmesh.py", "heads.py", "sdf.py", "personbase.py"):
        with open(os.path.join(HERE, name), "rb") as f:
            h.update(f.read())
    return h.hexdigest()[:12]


def run_jobs(jobs, pool):
    """Geometry for each job, from the cache where possible. The cache is a
    local scratch directory this script writes itself (JJ_PEOPLE_CACHE), keyed
    by a hash of the sculpt sources, so unpickling it is safe."""
    out = [None] * len(jobs)
    todo = []
    keys = []
    src = _source_hash() if CACHE else ""
    for i, job in enumerate(jobs):
        key = None
        if CACHE:
            key = hashlib.sha1(repr((src, job[0], sorted(job[1].items()), sorted(job[2].items()), job[3])).encode()).hexdigest()
            path = os.path.join(CACHE, key + ".pkl")
            if os.path.exists(path):
                with open(path, "rb") as f:
                    out[i] = pickle.load(f)
                continue
        todo.append(i)
        keys.append(key)
    if todo:
        res = pool.map(PB.geometry, [jobs[i] for i in todo]) if pool else [PB.geometry(jobs[i]) for i in todo]
        for i, key, r in zip(todo, keys, res):
            out[i] = r
            if CACHE:
                os.makedirs(CACHE, exist_ok=True)
                with open(os.path.join(CACHE, key + ".pkl"), "wb") as f:
                    pickle.dump(r, f)
    return out


# --- Built-in pieces -------------------------------------------------------------------

class SkinPart(MK.Part):
    def __init__(self, skin):
        super().__init__("skin", "skin")
        self.block(skin.n, lambda fr, P, Nn: (fr.S, fr.N), [([i], [1.0]) for i in range(skin.n)])
        self.add_faces(skin.faces)
        self.kind = "skin"

    def normals(self, frame, P):
        return frame.N


class EyesPart(MK.Part):
    """Eye whites, irises and pupils: per eye and material an ellipsoid
    (heads.py's), rebuilt at lower resolution with single-vertex poles on the
    same centre and radii, frame by frame (`EYE_RES`)."""

    def __init__(self, base):
        super().__init__("eyes#noink", "eyes_white")
        import shapes as SH
        self.order = ("eyes_white", "iris", "eyes_dark")
        self.comps = []          # (material, original vertex slice, unit grid extents)
        off = 0
        for m in self.order:
            V, T, _N = base.eyes[m]
            half = len(V) // 2
            rings, sides = HEADS_EYE_RES[m]
            ext = np.abs(SH.ellipsoid((0, 0, 0), (1, 1, 1), rings=rings, sides=sides)[0]).max(0)
            for s in (0, 1):
                Vu, Fu = MK.ellipsoid_mesh(*EYE_RES[m])
                self.comps.append((m, slice(s * half, (s + 1) * half), ext, Vu, off))
                self.add_faces(MK.shift(Fu, off), m)
                off += len(Vu)
        count = off

        def place(fr, P, Nn):
            return self._place(fr)[0], np.zeros((count, 3))
        self.block(count, place, [([0], [1.0])] * count)
        self.rigid = "head"
        self.kind = None
        # Outward winding.
        P = self._place(base)[0]
        for m, sl, ext, Vu, o in self.comps:
            c = P[o:o + len(Vu)].mean(0)
            for fi, f in enumerate(self.faces):
                if not (o <= f[0] < o + len(Vu)):
                    continue
                a, b_, cc = P[f[0]], P[f[1]], P[f[2]]
                if np.cross(b_ - a, cc - a) @ (a + b_ + cc - 3 * c) < 0:
                    self.faces[fi] = f[::-1]

    def _place(self, fr):
        out = []
        nrm = []
        for m, sl, ext, Vu, o in self.comps:
            V0 = np.asarray(fr.eyes[m][0])[sl]
            c = V0.mean(0)
            r = np.abs(V0 - c).max(0) / ext
            out.append(c + Vu * r)
            nrm.append(MK.unit(Vu / np.maximum(r, 1e-9)))
        return np.vstack(out), np.vstack(nrm)

    def normals(self, frame, P):
        return self._place(frame)[1]


# heads.py's eye ellipsoids (rings, sides), and the resolution they are rebuilt at.
HEADS_EYE_RES = {"eyes_white": (8, 12), "iris": (4, 12), "eyes_dark": (3, 10)}
EYE_RES = {"eyes_white": (5, 10), "iris": (3, 10), "eyes_dark": (2, 8)}


class HandPart(MK.Part):
    def __init__(self, name, base):
        super().__init__(name, "skin")
        h = base.hands[name]
        n = len(h["V"])
        ring = list(h["ring"])
        bind = [(ring, [1.0 / len(ring)] * len(ring))] * n
        bset = {int(v): int(r) for v, r in zip(h["boundary"], h["ring"])}
        bind = [([bset[i]], [1.0]) if i in bset else bind[i] for i in range(n)]
        self.block(n, lambda fr, P, Nn, name=name: (fr.hands[name]["V"], np.zeros((n, 3))), bind)
        faces = MK_outward(h["faces"], h["V"])
        self.add_faces(faces)
        self.kind = "hand"

    def normals(self, frame, P):
        h = frame.hands[self.name]
        N = PB.mesh_normals(P, self.faces)
        N[h["boundary"]] = h["ringN"]
        return N


# Props carried as people pieces (characters.py's builders), so the baked
# slim models are no longer needed: hand props ride the forearm, back props the torso.
HAND_PROPS = ["umbrella_pink", "handbag", "phone"]
BACK_PROPS = ["backpack", "hammock"]


class PropPart(MK.Part):
    """A characters.py prop as a rigid piece on its bone, carried along by the
    point it hangs from (the fist, the forearm, the upper back) on every frame."""

    def __init__(self, piece, anchor):
        super().__init__(piece.name, "accent")
        V, T, mats, N = piece.merged()
        self.V0 = np.asarray(V, float)
        nan = np.isnan(N).any(1)
        Nm = PB.mesh_normals(self.V0, [list(t) for t in T])
        N = np.where(nan[:, None], Nm, N)
        self.N0 = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
        self.anchor = anchor
        self.a0 = None
        n = len(self.V0)
        self.block(n, lambda fr, P, Nn: (self.V0 + self._shift(fr), self.N0), [([0], [1.0])] * n)
        for t, m in zip(T, mats):
            self.add_faces([list(t)], m)
        self.rigid = piece.bone or "torso"
        self.kind = None

    def _shift(self, frame):
        a = np.asarray(self.anchor(frame), float)
        if self.a0 is None:
            self.a0 = a
        return a - self.a0

    def normals(self, frame, P):
        return self.N0


def prop_pieces(ctx):
    """The props on the base person, each with the anchor it rides."""
    import characters as CH
    from sdf import Field
    b = ctx.b

    class _Kit:
        pass
    kit = _Kit()
    kit.b = b
    lo, hi = A.body_bounds(b)
    kit.F = Field(lo, hi, CH.H_BODY)
    for q, kk in A.body_prims(b):
        kit.F.union(q, kk)
    out = []
    grip = lambda fr: A.grip_point(fr.b, -1)
    elbow = lambda fr: np.asarray(fr.b.elbow[1], float) + np.asarray(fr.b.armdir[1], float) * 0.09
    back_c = np.array([0.0, b.neck_y - 0.22, -0.2])
    torso = np.nonzero(ctx.kind == "torso")[0]
    bv = int(torso[np.argmin(np.linalg.norm(ctx.P0[torso] - back_c, axis=1))])
    back = lambda fr: fr.S[bv]
    for pc in CH.props(kit, HAND_PROPS):
        out.append(PropPart(pc, elbow if pc.name == "prop_handbag" else grip))
    for pc in CH.back_props(kit, BACK_PROPS):
        out.append(PropPart(pc, back))
    for p in out:
        p._shift(ctx.base)
    return out


def MK_outward(faces, V):
    import extremities as X
    return X.outward([list(f) for f in faces], np.asarray(V))


# --- Atlas ------------------------------------------------------------------------------

def skin_detail(b):
    """Redness on elbows, knees and knuckles; a little on the heels and toes."""
    import bake

    def fn(P, N):
        red = np.zeros(len(P))
        h = np.zeros(len(P))
        for s in (1, -1):
            el = np.asarray(b.elbow[s], float) + np.array([0.0, -0.01, -0.03])
            red += 0.28 * np.exp(-np.sum((P - el) ** 2, 1) / 0.022 ** 2)
            kn = np.asarray(b.knee[s], float) + np.array([0.0, -0.01, 0.045])
            red += 0.22 * np.exp(-np.sum((P - kn) ** 2, 1) / 0.03 ** 2)
            an = np.asarray(b.ankle[s], float)
            heel = an + np.array([0.0, -0.06, -0.05])
            red += 0.2 * np.exp(-np.sum((P - heel) ** 2, 1) / 0.03 ** 2)
        return h, np.clip(red, 0, 0.5), np.zeros(len(P))
    return fn


def hand_detail(b, part_name):
    """Knuckles: redness and creases over the joints of the fingers."""
    import extremities as X

    def fn(P, N):
        s = 1 if part_name == "hand_l" else -1
        grip = part_name.endswith("grip")
        o, R = X.hand_frame(b, s)
        q = (P - o) @ np.linalg.inv(R).T            # hand-local
        red = np.zeros(len(P))
        h = np.zeros(len(P))
        for f, (z, length) in enumerate(X.FINGERS):
            base = np.array([0.0, -0.092, z])
            curl = [0.18 + 0.05 * f, 0.32 + 0.05 * f, 0.3] if not grip else [1.25, 1.45, 1.05]
            p, ang = base, 0.0
            joints = [base + np.array([0.012, 0.004, 0])]
            for j, seg in enumerate((0.44, 0.32)):
                ang += curl[j]
                d = np.array([-math.sin(ang), -math.cos(ang), 0])
                p = p + d * length * seg
                joints.append(p.copy())
            for j, c in enumerate(joints):
                dist = np.linalg.norm(q - c, axis=1)
                red += (0.3 if j == 0 else 0.22) * np.exp(-(dist / 0.011) ** 2) * (q[:, 0] > c[0] - 0.004)
                # Skin creases across the back of each finger joint.
                h -= 0.00025 * np.exp(-(dist / 0.007) ** 2) * (0.5 + 0.5 * np.sin(q[:, 1] * 1800))
        # Palm creases.
        palm = (q[:, 0] < -0.008) & (q[:, 1] < -0.02) & (q[:, 1] > -0.09)
        h -= 0.0003 * palm * np.exp(-((q[:, 1] + 0.06 - 0.25 * q[:, 2]) / 0.002) ** 2)
        return h, np.clip(red, 0, 0.45), np.zeros(len(P))
    return fn


def foot_detail(b):
    """Toes: grooves between them and nails, on the mitten of the foot."""
    def fn(P, N):
        h = np.zeros(len(P))
        ink = np.zeros(len(P))
        red = np.zeros(len(P))
        for s in (1, -1):
            an = np.asarray(b.ankle[s], float)
            yaw = s * 0.1
            fwd = np.array([math.sin(yaw), 0.0, math.cos(yaw)])
            out = np.array([math.cos(yaw) * s, 0.0, -math.sin(yaw) * s])
            q = P - an
            z = q @ fwd
            x = q @ out
            f = b.feet
            toes = (z > 0.15 * f) & (np.abs(x) < 0.06 * f) & (P[:, 1] < 0.06)
            # Grooves between five toes (the big toe on the inside, x < 0).
            for g in (-0.022, -0.004, 0.012, 0.026):
                gx = g * f
                h -= 0.0012 * toes * np.exp(-((x - gx) / 0.0025) ** 2) * smooth(0.15 * f, 0.17 * f, z)
            # Nails on top of the toe ends.
            for cx, w in ((-0.033, 0.009), (-0.013, 0.006), (0.004, 0.005), (0.019, 0.0045), (0.032, 0.004)):
                nail = np.exp(-(((x - cx * f) / w) ** 2 + ((z - 0.205 * f) / 0.008) ** 2)) * (N[:, 1] > 0.1)
                h += 0.0004 * nail
                red += 0.12 * nail
            red += 0.15 * toes * smooth(0.18 * f, 0.21 * f, z)
        return h, np.clip(red, 0, 0.4), ink
    return fn


def hair_flow(ctx):
    """Strands running down from the crown: fine grooves round a vertical axis
    through the crown, gathered into clumps, wavering a little along their length."""
    import bake
    k = ctx.hk
    crown = ctx.hc + np.array([0.0, 0.1, -0.035]) * k

    def fn(P, N):
        d = P - crown
        az = np.arctan2(d[:, 0], d[:, 2])
        fall = np.hypot(d[:, 0], d[:, 2]) - d[:, 1] * 0.6
        wob = 0.35 * bake._noise(P, 0.03, 4)
        u = az * 0.085 + 0.004 * np.sin(fall * 60) + 0.003 * wob
        drift = 0.006 * bake._noise(P * np.array([1.0, 0.25, 1.0]), 0.02, 7)
        strands = np.sin((u + 0.3 * drift) * 2 * np.pi / 0.0028)
        clumps = np.sin((u + drift) * 2 * np.pi / 0.0125 + 2 * wob)
        # Gentle: the cards above carry the strands; the cap only must not read as smooth.
        h = 0.00008 * strands + 0.0001 * clumps - 0.00008 * np.clip(-clumps - 0.5, 0, 1) + 0.00008 * wob
        # Calm round the whorl, where the strands would bunch into rings.
        h = h * smooth(0.01, 0.045, np.hypot(d[:, 0], d[:, 2]))
        return h, np.zeros(len(P)), np.zeros(len(P))
    return fn


def cloth_soft():
    """Soft folds and a little slub in the weave."""
    import bake

    def fn(P, N):
        h = 0.0005 * bake._noise(P, 0.06, 1) + 0.00012 * bake._noise(P, 0.012, 2)
        return h, np.zeros(len(P)), np.zeros(len(P))
    return fn


def smooth(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def unwrap_and_bake(ctx, pieces, path, decals=None):
    """UV-unwrap every baked piece into one atlas and bake it on the base person.
    Returns {piece name: per-face corner uv arrays}."""
    import bpy
    import bmesh
    import bake
    import bl
    skin = ctx.skin
    base = ctx.base
    b = base.b
    bl.reset()
    objs = []          # (object, density, piece, face indices into piece.faces)
    # The skin as three objects: head (its own cylindrical chart), body
    # (seams down the inner arms and legs and the sides of the torso) and feet.
    sp = next(p for p in pieces if p.name == "skin")
    hf0, hf1 = skin.head_face_range
    groups = {"head": list(range(hf0, hf1)), "body": list(range(0, skin.body_faces)),
              "feet": [i for s in (1, -1) for i in range(*skin.feet[s]["face_range"])]}
    created = {}
    for gname, fids in groups.items():
        ob = _object(f"skin_{gname}", base.S, [sp.faces[i] for i in fids])
        created[gname] = (ob, fids)
    # Seams on the body object.
    ob, fids = created["body"]
    seam_edges = _body_seams(ctx)
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    vmap = ob["vmap"]
    inv = {int(v): i for i, v in enumerate(vmap)}
    for e in bm.edges:
        a, c = vmap[e.verts[0].index], vmap[e.verts[1].index]
        if (min(a, c), max(a, c)) in seam_edges:
            e.seam = True
    bm.to_mesh(me)
    bm.free()
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="CONFORMAL", margin=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    entries = [(created["body"][0], DENSITY["skin"]), (created["feet"][0], DENSITY["foot"])]
    smart = [created["feet"][0]]
    piece_objs = {}
    for p in pieces:
        if p.name == "skin" or getattr(p, "kind", None) is None:
            continue
        P = p.eval(base)
        o = _object("p_" + p.name, P, p.faces)
        piece_objs[p.name] = o
        entries.append((o, DENSITY[p.kind]))
        smart.append(o)
    # Smart project the rest.
    bpy.ops.object.select_all(action="DESELECT")
    for o in smart:
        o.select_set(True)
    bpy.context.view_layer.objects.active = smart[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(80), island_margin=0.0, area_weight=0.0, correct_aspect=True,
                             scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    # The head: heads.py's chart (face whole, seam at the back, ears beside it).
    hob = created["head"][0]
    _head_chart(ctx, hob)
    entries.append((hob, DENSITY["head"]))
    allobs = [o for o, _d in entries]
    bpy.ops.object.select_all(action="DESELECT")
    for o in allobs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = allobs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    for o, dens in entries:
        uv = o.data.uv_layers.active
        cc = np.zeros(len(uv.data) * 2)
        uv.data.foreach_get("uv", cc)
        uv.data.foreach_set("uv", cc * dens)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=0.003, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    # Bake.
    # The arms swing in the game: they don't occlude what they hang beside.
    body_ao = bake.analytic([q for q in A.body_prims(b) if not q[0].group.startswith(("arm", "forearm"))])
    head_ao = bake.analytic(A.head_prims(b, ears=False))
    bentries = [dict(ob=hob, kind="head", sdf=head_ao, build=b, center=ctx.hc, ao=[head_ao, body_ao], ao_strength=0.9),
                dict(ob=created["body"][0], kind="skin", detail=skin_detail(b), ao=[body_ao, head_ao], ao_strength=0.5),
                dict(ob=created["feet"][0], kind="skin", detail=foot_detail(b), ao=[body_ao], ao_strength=0.6)]
    for p in pieces:
        o = piece_objs.get(p.name)
        if o is None:
            continue
        if p.kind == "hand":
            bentries.append(dict(ob=o, kind="skin", detail=hand_detail(b, p.name), ao=[body_ao], ao_strength=0.6))
        elif p.kind == "hair":
            # A style may paint its own scalp (stubble); else strands from the crown.
            detail = getattr(p, "detail", None) or hair_flow(ctx)
            bentries.append(dict(ob=o, kind="plain", detail=detail, ao=[head_ao], ao_strength=0.8))
        else:
            # Garments paint their own fabric, seams, folds and occlusion (clothfx).
            detail = getattr(p, "detail", None) or cloth_soft()
            for V, T, (ink, relief, occ) in (decals or {}).get(p.name.split("#")[0], []):
                detail = LP.bake_decal(V, T, ink=ink, relief=relief, ao=occ, base=detail)
            bentries.append(dict(ob=o, kind="plain", detail=detail, ao=[body_ao, head_ao], ao_strength=0.6))
    bake.bake(bentries, ATLAS, path)
    # Read back corner UVs per piece face.
    out = {}
    corner = {}
    for gname, (o, fids) in created.items():
        cu = _corner_uvs(o)
        for k, fi in enumerate(fids):
            corner[fi] = cu[k]
    out["skin"] = [corner[i] for i in range(len(sp.faces))]
    for name, o in piece_objs.items():
        out[name] = _corner_uvs(o)
    return out, piece_objs, created


def _object(name, V, faces):
    """A Blender mesh object over the vertices the faces use; remembers the map."""
    import bl
    used = sorted({v for f in faces for v in f})
    loc = {v: i for i, v in enumerate(used)}
    ob = bl.mesh_object(name, np.asarray(V)[used], [[loc[v] for v in f] for f in faces])
    ob["vmap"] = used
    ob.data.uv_layers.new(name="UVMap")
    for poly in ob.data.polygons:
        poly.use_smooth = True
    return ob


def _corner_uvs(ob):
    me = ob.data
    uv = np.zeros(len(me.loops) * 2)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    out = []
    for poly in me.polygons:
        out.append(uv[poly.loop_start:poly.loop_start + poly.loop_total].copy())
    return out


def _body_seams(ctx):
    """Seam edges (skin vertex pairs) of the body: the weld and ankle rings, the
    armscyes and leg lines, down the inner arms and legs, up the sides of the torso."""
    import bodymesh as BM
    skin = ctx.skin
    bt = skin.bt
    seams = set()

    def loop(vs, closed=True):
        n = len(vs)
        for i in range(n if closed else n - 1):
            a, c = int(vs[i]), int(vs[(i + 1) % n])
            seams.add((min(a, c), max(a, c)))
    loop(bt.top)
    for s in (1, -1):
        loop(bt.arms[s][0])
        loop(bt.legs[s][0])
        loop(bt.legs[s][-1])
        rings = bt.arms[s]
        # The inner arm: between the psi = 258.75 and 281.25 columns -> column 15 (281.25).
        j = 14
        loop([r[j] for r in rings], closed=False)
        rings = bt.legs[s]
        loop([r[18] for r in rings], closed=False)
        # Up the side of the torso: column 8 (left) or 24 (right), below and above the arm hole.
        k = 8 if s > 0 else 24
        idx = bt.index
        loop([idx[("t", r, k)] for r in range(0, BM.ROW_ARMPIT + 1)], closed=False)
        top_i = 14 if s > 0 else -14
        upper = [idx[("t", r, k)] for r in range(BM.ROW_ARMPIT + BM.HOLE_ROWS, BM.NROWS)]
        upper += [idx[("n", top_i)], idx[("top", top_i)]]
        loop(upper, closed=False)
    return seams


def _head_chart(ctx, ob):
    """heads.chart_uvs on the head object's faces."""
    import headmesh as HM
    skin = ctx.skin
    b = ctx.base.b
    me = ob.data
    vmap = list(ob["vmap"])
    # Head template ids of the object's vertices (weld ring -> head row 2).
    inv_h = {}
    for hid, sid in zip(skin.head_keep, skin.head_ids):
        inv_h[int(sid)] = int(hid)
    for c, sid in enumerate(skin.bt.top):
        inv_h[int(sid)] = skin.weld_head[c]
    hv = np.array([inv_h[v] for v in vmap])
    # Head geometry in template order for the chart (base person).
    H = np.zeros((len(skin.ht.chart), 3))
    H[[inv_h[v] for v in vmap]] = ctx.base.S[vmap]
    pivot = np.asarray(b.headp, float)
    tris, polys = [], []
    for poly in me.polygons:
        vs = [hv[poly.vertices[i]] for i in range(poly.loop_total)]
        polys.append(vs)
    # chart_uvs works on triangles; build one triangle fan per polygon corner set.
    T = []
    owner = []
    for pi, vs in enumerate(polys):
        for i in range(1, len(vs) - 1):
            T.append([vs[0], vs[i], vs[i + 1]])
            owner.append((pi, (0, i, i + 1)))
    T = np.array(T)
    UV = HD.chart_uvs(H - pivot, T, skin.ht, b)
    corner = {}
    for (pi, cs), uvs in zip(owner, UV):
        for c, uv in zip(cs, uvs):
            corner[(pi, c)] = uv
    uvl = me.uv_layers.active
    data = np.zeros((len(me.loops), 2))
    for pi, poly in enumerate(me.polygons):
        for c in range(poly.loop_total):
            data[poly.loop_start + c] = corner[(pi, c)]
    uvl.data.foreach_set("uv", data.ravel())


# --- Export -------------------------------------------------------------------------------

class GLB:
    def __init__(self):
        self.blob = bytearray()
        self.views, self.accessors = [], []
        self.zeros = {}

    def view(self, arr, target=None):
        arr = np.ascontiguousarray(arr)
        while len(self.blob) % 4:
            self.blob.append(0)
        off = len(self.blob)
        self.blob.extend(arr.tobytes())
        v = dict(buffer=0, byteOffset=off, byteLength=arr.nbytes)
        if target:
            v["target"] = target
        self.views.append(v)
        return len(self.views) - 1

    def add(self, arr, comp, kind, target=None, minmax=False):
        arr = np.ascontiguousarray(arr)
        acc = dict(bufferView=self.view(arr, target), componentType=comp, count=len(arr), type=kind)
        if minmax:
            acc["min"] = arr.min(0).tolist()
            acc["max"] = arr.max(0).tolist()
        self.accessors.append(acc)
        return len(self.accessors) - 1

    def delta(self, d, minmax, eps):
        """A morph target accessor: none, sparse or dense, by how much moves."""
        d = np.asarray(d, np.float32)
        moving = np.nonzero(np.abs(d).max(1) > eps)[0]
        acc = dict(componentType=5126, count=len(d), type="VEC3")
        if len(moving) == 0:
            # One shared all-zero accessor (no bufferView) per vertex count.
            key = (len(d), minmax)
            if key in self.zeros:
                return self.zeros[key]
            if minmax:
                acc["min"] = [0.0, 0.0, 0.0]
                acc["max"] = [0.0, 0.0, 0.0]
            self.accessors.append(acc)
            self.zeros[key] = len(self.accessors) - 1
            return self.zeros[key]
        elif len(moving) < 0.4 * len(d):
            vals = d[moving]
            acc["sparse"] = dict(count=int(len(moving)),
                                 indices=dict(bufferView=self.view(moving.astype(np.uint32)), componentType=5125),
                                 values=dict(bufferView=self.view(vals)))
            if minmax:
                acc["min"] = np.minimum(vals.min(0), 0).tolist()
                acc["max"] = np.maximum(vals.max(0), 0).tolist()
        else:
            dd = d.copy()
            dd[np.abs(dd).max(1) <= eps] = 0
            acc["bufferView"] = self.view(dd)
            if minmax:
                acc["min"] = dd.min(0).tolist()
                acc["max"] = dd.max(0).tolist()
        self.accessors.append(acc)
        return len(self.accessors) - 1

    def write(self, path, doc):
        doc["buffers"] = [dict(byteLength=len(self.blob))]
        doc["bufferViews"] = self.views
        doc["accessors"] = self.accessors
        js = json.dumps(doc, separators=(",", ":")).encode()
        js += b" " * ((4 - len(js) % 4) % 4)
        while len(self.blob) % 4:
            self.blob.append(0)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(self.blob)))
            f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
            f.write(struct.pack("<II", len(self.blob), 0x004E4942) + bytes(self.blob))


def triangulate_corners(faces, uvs, P):
    """Triangles of polygons with their corner uvs."""
    T, U = [], []
    for f, uv in zip(faces, uvs):
        if len(f) == 4:
            a, b_, c, d = f
            if np.linalg.norm(P[a] - P[c]) <= np.linalg.norm(P[b_] - P[d]):
                tris = ((0, 1, 2), (0, 2, 3))
            else:
                tris = ((0, 1, 3), (1, 2, 3))
        else:
            tris = [(0, i, i + 1) for i in range(1, len(f) - 1)]
        for t in tris:
            T.append([f[i] for i in t])
            U.append([uv[i] for i in t] if uv is not None else [(0.5 / 4096, 0.5 / 4096)] * 3)
    return np.array(T, np.int64), np.array(U, float)


def export(path, nodes, names, pivots):
    """nodes: [dict(name, prims=[dict(material, P, N, UV, T, J, W, targets=[(dP, dN)])])]."""
    g = GLB()
    gl_nodes, meshes, materials = [], [], []
    mat_index = {}
    for nd in nodes:
        prims = []
        for pr in nd["prims"]:
            m = pr["material"]
            if m not in mat_index:
                mat_index[m] = len(materials)
                materials.append(dict(name=m))
            attrs = dict(POSITION=g.add(pr["P"].astype(np.float32), 5126, "VEC3", 34962, True),
                         NORMAL=g.add(pr["N"].astype(np.float32), 5126, "VEC3", 34962),
                         TEXCOORD_0=g.add(pr["UV"].astype(np.float32), 5126, "VEC2", 34962),
                         JOINTS_0=g.add(pr["J"].astype(np.uint8), 5121, "VEC4", 34962),
                         WEIGHTS_0=g.add(pr["W"].astype(np.float32), 5126, "VEC4", 34962))
            tg = [dict(POSITION=g.delta(dp, True, 2e-4), NORMAL=g.delta(dn, False, 0.03)) for dp, dn in pr["targets"]]
            prims.append(dict(attributes=attrs, indices=g.add(pr["T"].astype(np.uint32).ravel(), 5125, "SCALAR", 34963),
                              material=mat_index[m], targets=tg))
        meshes.append(dict(name=nd["name"], primitives=prims, weights=[0.0] * len(names), extras=dict(targetNames=names)))
        gl_nodes.append(dict(name=nd["name"], mesh=len(meshes) - 1, skin=0))
    jidx = {}
    for name in A.BONES:
        jidx[name] = len(gl_nodes)
        parent = A.PARENT[name]
        rel = pivots[name] - (pivots[parent] if parent else 0.0)
        gl_nodes.append(dict(name=name, translation=[float(x) for x in rel]))
    for name in A.BONES:
        kids = [jidx[c] for c in A.BONES if A.PARENT[c] == name]
        if kids:
            gl_nodes[jidx[name]]["children"] = kids
    ibm = np.zeros((len(A.BONES), 16), np.float32)
    for i, name in enumerate(A.BONES):
        m = np.eye(4)
        m[:3, 3] = -pivots[name]
        ibm[i] = m.T.ravel()
    skin = dict(name="rig", joints=[jidx[n] for n in A.BONES], skeleton=jidx["pelvis"],
                inverseBindMatrices=g.add(ibm, 5126, "MAT4"))
    doc = dict(asset=dict(version="2.0", generator="jeepney-jam people.py"), scene=0,
               scenes=[dict(nodes=list(range(len(nodes))) + [jidx["pelvis"]])], nodes=gl_nodes, meshes=meshes,
               skins=[skin], materials=materials)
    g.write(path, doc)


def split_prims(P, N, faces, mats, uvs, J, W, deltas):
    """Per material: vertices split where their uvs differ (seams), triangles,
    and per-target deltas gathered for the split vertices."""
    T, U = triangulate_corners(faces, uvs, P)
    tri_mats = []
    for f, m in zip(faces, mats):
        tri_mats += [m] * (2 if len(f) == 4 else len(f) - 2)
    tri_mats = np.array(tri_mats)
    prims = []
    for m in sorted(set(mats)):
        sel = np.nonzero(tri_mats == m)[0]
        key = {}
        src, uv_out = [], []
        Tn = np.zeros((len(sel), 3), np.int64)
        for k, ti in enumerate(sel):
            for c in range(3):
                v = int(T[ti, c])
                kk = (v, round(float(U[ti, c, 0]), 5), round(float(U[ti, c, 1]), 5))
                if kk not in key:
                    key[kk] = len(src)
                    src.append(v)
                    uv_out.append(U[ti, c])
                Tn[k, c] = key[kk]
        src = np.array(src)
        uv_out = np.array(uv_out)
        uv_gl = np.stack([uv_out[:, 0], 1 - uv_out[:, 1]], 1)
        prims.append(dict(material=m, P=P[src], N=N[src], UV=uv_gl, T=Tn, J=J[src], W=W[src],
                          targets=[(dp[src], dn[src]) for dp, dn in deltas]))
    return prims


def streams(Wfull):
    order = np.argsort(-Wfull, axis=1)[:, :4]
    w = np.take_along_axis(Wfull, order, 1)
    w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
    j = np.where(w > 0, order, 0)
    return j, w


def skin_weight_matrix(ctx):
    """Eleven-bone weights of every skin vertex: painted from the body sculpt,
    rigid head above the neck (blended down the weld rows), shins for the feet."""
    skin = ctx.skin
    b = ctx.base.b
    W = A.paint_weights(ctx.P0, A.body_prims(b))
    hb = A.BONES.index("head")
    wv = skin.w
    hid = skin.head_ids
    ring_mean = W[skin.bt.top].mean(0)
    W[hid] = wv[hid, None] * ring_mean[None] + (1 - wv[hid, None]) * np.eye(len(A.BONES))[hb][None]
    return A.limit4(W)


# --- Driver ----------------------------------------------------------------------------------

def build(female, pool):
    import garments as G
    sel = [x for x in os.environ.get("JJ_PEOPLE_PIECES", "").split(",") if x]
    G.ONLY = sel or None
    tag = "female" if female else "male"
    t0 = time.time()
    dist, fields, base_s, base_f, specs = target_specs(female)
    skin = PB.Skin()
    jobs = [(female, base_s, base_f, True)]
    for name, kind, key, frm, to, sl, fl in specs:
        jobs.append((female, sl, fl, kind == "body"))
    res = run_jobs(jobs, pool)
    print(f"{tag}: {len(jobs)} placements in {time.time() - t0:.1f}s")
    base = PB.assemble(skin, res[0], None, "base")
    frames = [base]
    for (name, kind, *_r), r in zip(specs, res[1:]):
        frames.append(PB.assemble(skin, r, res[0], kind))
    print(f"{tag}: frames in {time.time() - t0:.1f}s")
    ctx = MK.Ctx(skin, base)
    ctx.W = skin_weight_matrix(ctx)
    pieces = [SkinPart(skin), EyesPart(base)] + [HandPart(n, base) for n in ("hand_l", "hand_r", "hand_r_grip")]
    pieces += G.all_pieces(ctx)
    if not G.ONLY or any(x.startswith("prop_") for x in G.ONLY):
        pieces += [q for q in prop_pieces(ctx) if not G.ONLY or q.name.split("#")[0] in G.ONLY]
    decals = {}
    if not FULL:
        kept = []
        for p in pieces:
            d = decal_of(p.name)
            if d is None:
                kept.append(p)
                continue
            V = p.eval(base)
            T, _U = triangulate_corners(p.faces, [None] * len(p.faces), V)
            decals.setdefault(p.name.split("#")[0], []).append((V, T, d))
        pieces = kept
    print(f"{tag}: {len(pieces)} pieces built in {time.time() - t0:.1f}s ({sum(len(v) for v in decals.values())} decals)")
    names = [s[0] for s in specs]
    # Evaluate every piece on every frame.
    evals = {}
    for p in pieces:
        Ps = [p.eval(fr) for fr in frames]
        Ns = [_normals(p, fr, P) for fr, P in zip(frames, Ps)]
        evals[p.name] = (Ps, Ns)
    print(f"{tag}: pieces evaluated in {time.time() - t0:.1f}s")
    # Decimate every piece but the skin before unwrapping, so the atlas charts
    # are cut on the reduced mesh (the skin keeps its own charts and is
    # decimated at export, seams held).
    full_stats, errors = {}, {}
    if not FULL:
        for p in pieces:
            if p.name == "skin":
                continue
            Ps, _Ns = evals[p.name]
            T, _U = triangulate_corners(p.faces, [None] * len(p.faces), Ps[0])
            full_stats[p.name] = len(T)
            tgt = budget(p.name, len(T))
            if tgt >= len(T):
                continue
            mat_names = sorted(set(p.mats))
            L = np.array([mat_names.index(m) for f, m in zip(p.faces, p.mats)
                          for _ in range(2 if len(f) == 4 else len(f) - 2)], np.int64)
            U = None
            if hasattr(p, "corner_uvs"):
                # Hair cards: strand-texture uvs per vertex; a card's end stays put.
                U = np.array([[p.uv_gl[v] for v in t] for t in T])
            T2, _U2, L2, _keep, _c = LP.decimate(np.stack(Ps), T, U, L, target=tgt,
                                                 imp=importance(ctx, p.name, Ps[0]), normals=_Ns[0],
                                                 lock=held_mask(p), **decimate_opts(p.name),
                                                 lock_boundary=p.name.startswith("hand_"),
                                                 verbose=f"{p.name} (held {int(held_mask(p).sum())})")
            P_full = list(Ps)
            if inflates(p.name):
                # Lift the reduced garment back over where it was, on every frame
                # alike (so the targets keep their shape), or the body under its
                # chords shows through.
                off = LP.sag_offsets(Ps[0], _Ns[0], T, T2)
                if p.name.startswith("feet_") and p.name != "feet_socks_sandals":
                    off[Ps[0][:, 1] < 0.035] = 0.0      # an upper's edge stays inside its sole
                for f in range(len(Ps)):
                    Nf = _Ns[f] / np.maximum(np.linalg.norm(_Ns[f], axis=1, keepdims=True), 1e-12)
                    Ps[f] = Ps[f] + off[:, None] * Nf
                print(f"    {p.name}: lifted {int((off > 0).sum())} vertices, at most {off.max() * 1000:.1f} mm")
            if MEASURE:
                errors[p.name] = measure(ctx, p.name, P_full, T, T2, Ps2=Ps)
            p.faces = [[int(v) for v in t] for t in T2]
            p.mats = [mat_names[int(l)] for l in L2]
        print(f"{tag}: pieces decimated in {time.time() - t0:.1f}s")
    os.makedirs(OUT, exist_ok=True)
    atlas = os.path.join(OUT, f"people_{tag}.png")
    uvs, _objs, _created = unwrap_and_bake(ctx, pieces, atlas, decals)
    print(f"{tag}: atlas in {time.time() - t0:.1f}s")
    # Skin chunks by what covers each face.
    cover = [set() for _ in skin.faces]
    for p in pieces:
        for fi in p.covers:
            cover[fi].add(p.name.split("#")[0])
    chunks = {}
    for fi, c in enumerate(cover):
        chunks.setdefault(",".join(sorted(c)), []).append(fi)
    nodes, stats = [], {}
    piv0 = {k: np.asarray(v, float) for k, v in base.piv.items()}
    chunk_keys = sorted(chunks)
    chunk_of = np.zeros(len(skin.faces), np.int64)
    for ci, key in enumerate(chunk_keys):
        chunk_of[chunks[key]] = ci
    for p in pieces:
        Ps, Ns = evals[p.name]
        P0, N0 = Ps[0], Ns[0]
        deltas = [(P - P0, N - N0) for P, N in zip(Ps[1:], Ns[1:])]
        if p.rigid:
            Wf = A.rigid(p.n, p.rigid)
        else:
            Wf = p.skin_weights(ctx.W)
        J, W = streams(Wf)
        uv = uvs.get(p.name)
        if uv is None and hasattr(p, "corner_uvs"):
            uv = p.corner_uvs()          # hair cards: into the shared strand texture
        # Triangles with their corner uvs and a label (material, skin chunk).
        T, U = triangulate_corners(p.faces, uv if uv is not None else [None] * len(p.faces), P0)
        mat_names = sorted(set(p.mats))
        fl = []
        for fi, f in enumerate(p.faces):
            lab = mat_names.index(p.mats[fi]) + (len(mat_names) * int(chunk_of[fi]) if p.name == "skin" else 0)
            fl += [lab] * (2 if len(f) == 4 else len(f) - 2)
        L = np.array(fl, np.int64)
        T2, U2, L2 = T, U, L
        if not FULL and p.name == "skin":
            tgt = budget(p.name, len(T))
            if tgt < len(T):
                T2, U2, L2, _keep, _c = LP.decimate(
                    np.stack(Ps), T, U, L, target=tgt, imp=importance(ctx, p.name, P0), normals=N0,
                    lock_boundary=p.name == "skin" or p.name.startswith("hand_"), verbose=p.name)
                if MEASURE:
                    errors[p.name] = measure(ctx, p.name, Ps, T, T2)
        tri_faces = [list(t) for t in T2]
        tri_mats = [mat_names[int(l) % len(mat_names)] for l in L2]
        if p.name == "skin":
            for ci, key in enumerate(chunk_keys):
                sel = np.nonzero(L2 // len(mat_names) == ci)[0]
                nm = "body~" + key
                full_stats[nm] = int(np.sum(L // len(mat_names) == ci))
                if not len(sel):
                    continue
                prims = split_prims(P0, N0, [tri_faces[i] for i in sel], [tri_mats[i] for i in sel],
                                    [U2[i] for i in sel], J, W, deltas)
                nodes.append(dict(name=nm, prims=prims))
                stats[nm] = sum(len(pr["T"]) for pr in prims)
            continue
        prims = split_prims(P0, N0, tri_faces, tri_mats, list(U2), J, W, deltas)
        nodes.append(dict(name=p.name, prims=prims))
        stats[p.name] = sum(len(pr["T"]) for pr in prims)
        full_stats.setdefault(p.name, len(T))
    path = os.path.join(OUT, f"people_{tag}.glb")
    export(path, nodes, names, piv0)
    global _SKIN_FACES
    _SKIN_FACES = skin.faces
    clips = clip_check(pieces, evals, specs, fields, dist, female)
    tot = sum(v["outside"] for v in clips.values())
    chk = sum(v["checked"] for v in clips.values())
    print(f"{tag}: clip check: {tot} of {chk} covered skin vertices outside their garment",
          {k: v["outside"] for k, v in clips.items() if v["outside"]})
    size = os.path.getsize(path)
    print(f"{tag}: {len(nodes)} nodes, {len(names)} targets, {size / 1e6:.1f} MB in {time.time() - t0:.1f}s")
    # Metadata.
    targets = {}
    pivot_deltas = {}
    for (name, kind, key, frm, to, *_r), fr in zip(specs, frames[1:]):
        targets[name] = {"field": key, "from": frm, "to": to, "kind": kind}
        pivot_deltas[name] = {k: [round(float(x), 6) for x in np.asarray(fr.piv[k]) - piv0[k]] for k in A.BONES}
    covers = {"body~" + k: (k.split(",") if k else []) for k in chunks}
    meta = dict(
        targets=targets, fields=fields, sliders=dist, base_sliders=base_s, base_fields=base_f,
        elder=dict(crease=0.75, lids=0.35, cheek_full=-0.12),
        heavy=dict(double_chin=0.7, cheek_full=0.15, jaw=0.03),
        pivots={k: [round(float(x), 6) for x in piv0[k]] for k in A.BONES}, pivot_deltas=pivot_deltas,
        pieces=sorted(n["name"] for n in nodes), covers={k: v for k, v in covers.items() if k in stats},
        triangles=stats, triangles_full=full_stats, shape_error=errors, clip_check=clips,
        groups=G.GROUPS,
    )
    return meta, dict(ctx=ctx, pieces=pieces, frames=frames, specs=specs, evals=evals, uvs=uvs)


def measure(ctx, name, Ps, T, T2, Ps2=None):
    """Shape error (mm) of a decimated piece against its full mesh: on the base
    person and on the frame that moves it most; the skin by region."""
    disp = [np.abs(P - Ps[0]).max() for P in Ps]
    far = int(np.argmax(disp))
    out = {}
    regions = {"all": None}
    if name == "skin":
        hy = float(ctx.base.piv["head"][1])
        py = float(ctx.base.piv["pelvis"][1])
        hc, hk = ctx.hc, ctx.hk
        regions = {
            "face": lambda S: (((S - hc) / hk)[:, 2] > -0.02) & (S[:, 1] > hy + 0.03) & (((S - hc) / hk)[:, 1] < 0.075),
            "head": lambda S: S[:, 1] > hy - 0.02,
            "upper": lambda S: (S[:, 1] > py + 0.1) & (S[:, 1] <= hy - 0.02),
            "lower": lambda S: S[:, 1] <= py + 0.1,
        }
    for f, tagf in ((0, "base"), (far, "extreme")):
        if f == 0 and tagf == "extreme":
            continue
        for rn, rf in regions.items():
            d = LP.surface_distance(Ps[f], T, (Ps2 or Ps)[f], T2, region=rf)
            out[f"{rn}_{tagf}"] = {k: round(v * 1000, 3) for k, v in d.items()}
    return out


def clip_check(pieces, evals, specs, meta_fields, meta_sliders, female, n=20, seed=97):
    """For random people (random face fields and body sliders, blended from
    the targets exactly as the game does, with every other person at an
    extreme), count skin vertices hidden under a garment that end up outside
    it: the skin vertex against the garment vertex built over it, along the
    skin's normal."""
    import random
    rng = random.Random(seed + female)
    Ps, Ns = evals["skin"]
    S0, NS0 = Ps[0], Ns[0]
    dS = [P - S0 for P in Ps[1:]]
    dN = [N - NS0 for N in Ns[1:]]
    out = {}
    worst = {}
    for i in range(n):
        body = builder.sample(rng, female, builder.BODY)
        if i % 2:
            for k_, d in meta_sliders.items():
                if rng.random() < 0.5:
                    body[k_] = d["hi"] if rng.random() < 0.5 else d["lo"]
        face = {k_: min(max(rng.gauss(d["mean"], d["sd"] * (1.6 if i % 2 else 1.0)), d["lo"]), d["hi"])
                for k_, d in meta_fields.items()}
        w = []
        for (name, kind, key, frm, to, *_r) in specs:
            v = (face if kind == "face" else body).get(key)
            d = (v - frm) if v is not None else 0.0
            w.append(d / (to - frm) if v is not None and (d > 0) == (to > frm) else 0.0)
        S = S0 + sum(wi * d for wi, d in zip(w, dS) if wi)
        NS = NS0 + sum(wi * d for wi, d in zip(w, dN) if wi)
        NS /= np.linalg.norm(NS, axis=1, keepdims=True)
        for p in pieces:
            shells = getattr(p, "shells", None)
            if not shells or not p.covers:
                continue
            Gs = evals[p.name][0]
            G = Gs[0] + sum(wi * (g - Gs[0]) for wi, g in zip(w, Gs[1:]) if wi)
            hidden = {v for fi in p.covers for v in p_faces_skin(fi)}
            bad = 0
            for sh in shells:
                for v in hidden:
                    li = sh.loc.get(v)
                    if li is None:
                        continue
                    gap = (G[sh.ids[li]] - S[v]) @ NS[v]
                    if gap < 0.0005:
                        bad += 1
            out.setdefault(p.name, [0, 0])
            out[p.name][0] += bad
            out[p.name][1] += len(hidden)
    return {k: dict(outside=v[0], checked=v[1]) for k, v in out.items()}


_SKIN_FACES = None


def p_faces_skin(fi):
    return _SKIN_FACES[fi]


def _normals(p, frame, P):
    if hasattr(p, "normals"):
        return p.normals(frame, P)
    return PB.mesh_normals(P, p.faces)


def main():
    jobs = int(os.environ.get("JJ_PEOPLE_JOBS", min(os.cpu_count() or 1, 8)))
    only = os.environ.get("JJ_PEOPLE_ONLY")
    import bodymesh as BM
    import headmesh as HM
    BM.template()
    HM.template()
    pool = multiprocessing.get_context("fork").Pool(jobs) if jobs > 1 else None
    path = os.path.join(OUT, "people.json")
    out = json.load(open(path)) if os.path.exists(path) and only else {}
    try:
        for female in (False, True):
            tag = "female" if female else "male"
            if only and only != tag:
                continue
            out[tag], _dbg = build(female, pool)
    finally:
        if pool:
            pool.close()
    with open(path, "w") as f:
        json.dump(out, f, indent=1)


if __name__ == "__main__":
    main()

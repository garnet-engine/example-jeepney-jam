"""Morphing heads: one base head per sex plus a morph target per face field.

Character creators keep a single base mesh and move its vertices with morph
targets driven by sliders. This writes, for each sex:

* `heads_<sex>.glb`: the base head (skin with ears, and the eyeballs) at the
  population's average face, with glTF morph targets (position and normal
  deltas) for each face field toward the top (`+`) and bottom (`-`) of its
  range;
* `heads_<sex>.png`: the detail atlas baked once on the base head (relief,
  occlusion, lip and blush redness, brow and lash ink), shared by every face;
* `heads.json`: per target the field and the value range it spans, and per
  field the population distribution to sample from.

Every variant comes from the same base-mesh template (headmesh.py), so vertex
order is identical and the deltas are exact. Coordinates are relative to the
head bone's pivot.

    blender -b --python art/heads.py
"""
import json
import math
import os
import random
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402

import anatomy as A  # noqa: E402
import bake  # noqa: E402
import bl  # noqa: E402
import builder  # noqa: E402
import headmesh as HM  # noqa: E402
import shapes as S  # noqa: E402
from sdf import normalize, vec  # noqa: E402

OUT = os.path.normpath(os.path.join(HERE, "..", "assets", "characters"))
ATLAS = int(os.environ.get("JJ_HEAD_ATLAS", "1024"))

# Face fields that become morph targets (Build fields, after builder.face_build).
FIELDS = ["face_wide", "jaw", "jaw_angle", "chin", "chin_out", "chin_wide", "cheeks", "cheek_y", "cheek_full", "brow",
          "brow_y", "eye", "eye_gap", "eye_tilt", "lids", "nose", "nose_len", "nose_bridge", "nose_wide", "nose_tip",
          "mouth_wide", "lip_up", "lip_low", "philtrum", "ears", "ear_out", "double_chin", "crease", "skull_long",
          "skull_wide", "face_long", "neck"]


def population(female, n=3000):
    """Per-field distributions of the builder's sampled people."""
    rng = random.Random(11 + female)
    rows = {f: [] for f in FIELDS}
    for _ in range(n):
        s = builder.sample(rng, female, builder.BODY)
        face = builder.face_build(female, builder.sample(rng, female, builder.FACE), s["weight"], s["age"])
        b = builder.body_build("p", female, s, face)
        for f in FIELDS:
            rows[f].append(float(getattr(b, f)))
    out = {}
    for f, v in rows.items():
        v = np.array(v)
        out[f] = dict(mean=float(v.mean()), sd=float(v.std()), lo=float(np.percentile(v, 1)),
                      hi=float(np.percentile(v, 99)))
    return out


def base_build(female, fields):
    """The average body of a sex with the population's mean face."""
    sl = {s.name: (s.female if female else s.male)[0] for s in builder.BODY}
    b = builder.body_build("base", female, sl)
    kw = {**b.kw, **{f: d["mean"] for f, d in fields.items()}}
    return A.Build("base", **kw)


def variant(b, **change):
    return A.Build("v", **{**b.kw, **change})


def head_geometry(b):
    """Skin (head, neck, ears) and eyeball parts for a build, pivot-relative.
    Returns {material: (V, T, N)} with identical topology for every build."""
    V, faces, t = HM.head_mesh(b)
    T = HM.triangulate(V, faces)
    c, u = A.head_frame(b)
    k = u / 0.1
    field = bake.analytic(A.head_prims(b, ears=False))
    e = 0.0004
    g = np.stack([(field(V + np.eye(3)[i] * e) - field(V - np.eye(3)[i] * e)) / (2 * e) for i in range(3)], 1)
    N = g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
    # Ears are off the sculpt: their normals come from the mesh.
    ear = np.isin(t.tag, [6, -6])
    if ear.any():
        Nm = mesh_normals(V, T)
        N[ear] = Nm[ear]
    # Toon faces shade from normals leaning toward an ellipsoid (see characters.head_piece).
    q = (V - c) / k
    grad = (q - np.array([0.0, -0.022, -0.012])) / np.array([0.074, 0.13, 0.094]) ** 2
    grad /= np.linalg.norm(grad, axis=1, keepdims=True)
    sm = lambda a, b_, x: np.clip((x - a) / (b_ - a), 0, 1) ** 2 * (3 - 2 * np.clip((x - a) / (b_ - a), 0, 1))
    w = 0.88 * sm(-0.01, 0.045, q[:, 2]) * sm(-0.16, -0.11, q[:, 1]) * (1 - sm(0.062, 0.078, np.abs(q[:, 0])))
    w[ear] = 0
    N = N * (1 - w[:, None]) + grad * w[:, None]
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    parts = {"skin": (V, T, N, t)}
    lm = A.head_landmarks(b)

    def at(x, y, z):
        return c + vec(x, y * b.face_long, z) * k

    r = lm["eye_r"] * k
    eyes = {m: ([], []) for m in ("eyes_white", "iris", "eyes_dark")}
    for s in (1, -1):
        ec = at(s * lm["eye"], lm["eye_y"], lm["eye_z"])
        look = normalize(vec(-s * 0.06, -0.02, 1.0))
        ic = ec + look * (r * 0.93)
        for m, (Ve, Te) in (("eyes_white", S.ellipsoid(ec, vec(r, r, r), rings=8, sides=12)),
                            ("iris", S.ellipsoid(ic, vec(0.0059, 0.0059, 0.0016) * k, rings=4, sides=12)),
                            ("eyes_dark", S.ellipsoid(ic + look * 0.0006 * k, vec(0.0026, 0.0026, 0.0012) * k, rings=3, sides=10))):
            eyes[m][0].append(np.asarray(Ve, float))
            eyes[m][1].append(np.asarray(Te, np.int64))
    for m, (Vs, Ts) in eyes.items():
        off, TT = 0, []
        for Vv, Tt in zip(Vs, Ts):
            TT.append(Tt + off)
            off += len(Vv)
        Vm, Tm = np.vstack(Vs), np.vstack(TT)
        parts[m] = (Vm, Tm, mesh_normals(Vm, Tm), None)
    pivot = np.asarray(b.headp, float)
    return {m: (Vv - pivot, Tt, Nn, tt) for m, (Vv, Tt, Nn, tt) in parts.items()}


def mesh_normals(V, T):
    N = np.zeros_like(V)
    fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    for i in range(3):
        np.add.at(N, T[:, i], fn)
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


def chart_uvs(V, T, t, b):
    """Per-corner UVs: the head unwrapped round its axis (seam at the back),
    ears as their own islands. Returns (corner uv (nT,3,2))."""
    c = np.asarray(A.head_frame(b)[0], float) - np.asarray(b.headp, float)
    P = V - c
    ang = np.arctan2(P[:, 0], P[:, 2])
    U = np.stack([ang * 0.085, P[:, 1]], 1)
    UV = U[T].copy()
    span = 2 * np.pi * 0.085
    for i in range(len(T)):
        us = UV[i, :, 0]
        if us.max() - us.min() > span / 2:
            UV[i, us < 0, 0] += span
    for s in (1, -1):
        e = t.ears[s]
        ids = np.arange(e["base"], e["centre"] + 1)
        _v, _f, euv = HM.ear_mesh(b, s)
        lookup = -np.ones(len(V), np.int64)
        lookup[ids] = np.arange(len(ids))
        for i, tri in enumerate(T):
            if all(lookup[v] >= 0 for v in tri):
                UV[i] = euv[lookup[tri]] * 0.075 + np.array([span * 0.5 + 0.03 + (0.0 if s > 0 else 0.085), -0.24])
    # Fit everything into the unit square, keeping aspect.
    lo = UV.reshape(-1, 2).min(0)
    hi = UV.reshape(-1, 2).max(0)
    scale = 0.98 / (hi - lo).max()
    return (UV - lo) * scale + 0.01


def split_corners(T, UV):
    """Unique (vertex, uv) pairs, so seams get their own vertices."""
    key = {}
    src, uvs, Tn = [], [], np.zeros_like(T)
    for i, tri in enumerate(T):
        for j, v in enumerate(tri):
            kk = (int(v), round(float(UV[i, j, 0]), 6), round(float(UV[i, j, 1]), 6))
            if kk not in key:
                key[kk] = len(src)
                src.append(int(v))
                uvs.append(UV[i, j])
            Tn[i, j] = key[kk]
    return np.array(src), np.array(uvs), Tn


def write_glb(path, prims, names):
    """A minimal glTF binary: one mesh, one primitive per material, morph targets."""
    blob = bytearray()
    views, accessors = [], []

    def add(arr, comp, kind, target=None, minmax=False):
        arr = np.ascontiguousarray(arr)
        while len(blob) % 4:
            blob.append(0)
        off = len(blob)
        blob.extend(arr.tobytes())
        view = dict(buffer=0, byteOffset=off, byteLength=arr.nbytes)
        if target:
            view["target"] = target
        views.append(view)
        acc = dict(bufferView=len(views) - 1, componentType=comp, count=len(arr), type=kind)
        if minmax:
            acc["min"] = arr.min(0).tolist()
            acc["max"] = arr.max(0).tolist()
        accessors.append(acc)
        return len(accessors) - 1

    materials, primitives = [], []
    for mat, d in prims.items():
        materials.append(dict(name=mat))
        attrs = dict(POSITION=add(d["P"].astype(np.float32), 5126, "VEC3", 34962, True),
                     NORMAL=add(d["N"].astype(np.float32), 5126, "VEC3", 34962))
        if "UV" in d:
            attrs["TEXCOORD_0"] = add(d["UV"].astype(np.float32), 5126, "VEC2", 34962)
        targets = [dict(POSITION=add(dp.astype(np.float32), 5126, "VEC3", None, True),
                        NORMAL=add(dn.astype(np.float32), 5126, "VEC3"))
                   for dp, dn in d["targets"]]
        primitives.append(dict(attributes=attrs, indices=add(d["T"].astype(np.uint32).ravel(), 5125, "SCALAR", 34963),
                               material=len(materials) - 1, targets=targets))
    doc = dict(asset=dict(version="2.0", generator="jeepney-jam heads.py"), scene=0, scenes=[dict(nodes=[0])],
               nodes=[dict(name="head", mesh=0)],
               meshes=[dict(name="head", primitives=primitives, weights=[0.0] * len(names),
                            extras=dict(targetNames=names))],
               materials=materials, buffers=[dict(byteLength=len(blob))], bufferViews=views, accessors=accessors)
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    while len(blob) % 4:
        blob.append(0)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


def bake_atlas(b, P, T, UV, path):
    """Bake the shared detail atlas on the base head through a Blender object."""
    bl.reset()
    c = np.asarray(b.headp, float)
    ob = bl.mesh_object("head", P + c, T)
    uv = ob.data.uv_layers.new(name="UVMap")
    loops = np.zeros(len(ob.data.loops), np.int64)
    ob.data.loops.foreach_get("vertex_index", loops)
    uv.data.foreach_set("uv", UV[loops][:, :].ravel())
    me = ob.data
    field = bake.analytic(A.head_prims(b, ears=False))
    entry = dict(ob=ob, kind="head", sdf=field, build=b, center=A.head_frame(b)[0], ao=[field])
    bake.bake([entry], ATLAS, path)


def build(female):
    tag = "female" if female else "male"
    t0 = __import__("time").time()
    fields = population(female)
    b = base_build(female, fields)
    base = head_geometry(b)
    V, T, N, tmpl = base["skin"]
    UVc = chart_uvs(V, T, tmpl, b)
    src, uvs, Ts = split_corners(T, UVc)
    # glTF uv origin is top-left.
    uvs_gl = np.stack([uvs[:, 0], 1 - uvs[:, 1]], 1)
    prims = {"skin": dict(P=V[src], N=N[src], UV=uvs_gl, T=Ts, targets=[]),
             **{m: dict(P=Vv, N=Nn, T=Tt, targets=[]) for m, (Vv, Tt, Nn, _t) in base.items() if m != "skin"}}
    names, meta = [], {}
    for f in FIELDS:
        d = fields[f]
        for sign, end in (("+", d["hi"]), ("-", d["lo"])):
            if abs(end - d["mean"]) < 1e-4:
                continue
            g = head_geometry(variant(b, **{f: end}))
            for m, pr in prims.items():
                Vv, _t, Nn, _x = g[m]
                Vb, _tb, Nb, _xb = base[m]
                dP, dN = np.nan_to_num(Vv - Vb), np.nan_to_num(Nn - Nb)
                if m == "skin":
                    dP, dN = dP[src], dN[src]
                pr["targets"].append((dP, dN))
            names.append(f + sign)
            meta[f + sign] = dict(field=f, **{"from": d["mean"], "to": end})
        print(f"  {tag} {f}: {time_since(t0)}")
    os.makedirs(OUT, exist_ok=True)
    write_glb(os.path.join(OUT, f"heads_{tag}.glb"), prims, names)
    bake_atlas(b, V[src], Ts, uvs, os.path.join(OUT, f"heads_{tag}.png"))
    print(f"{tag}: {len(src)} skin vertices, {len(names)} targets in {time_since(t0)}")
    return dict(targets=meta, fields=fields,
                elder=dict(crease=0.75, lids=0.35, cheek_full=-0.12),
                heavy=dict(double_chin=0.7, cheek_full=0.15, jaw=0.03))


def time_since(t0):
    return f"{__import__('time').time() - t0:.1f}s"


def main():
    out = {}
    for female in (False, True):
        out["female" if female else "male"] = build(female)
    with open(os.path.join(OUT, "heads.json"), "w") as f:
        json.dump(out, f, indent=1)


if __name__ == "__main__":
    main()

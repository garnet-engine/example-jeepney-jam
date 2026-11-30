"""Morphing bodies: one base body per sex plus a morph target per body slider.

Like heads.py for faces, this writes for each sex:

* `bodies_<sex>.glb`: the base-mesh body (bodymesh.py) placed on the
  population's average body (every body slider at its mean), skinned to the
  eleven-bone rig (JOINTS_0 / WEIGHTS_0, a skin with inverse bind matrices,
  as the character glbs carry it), with glTF morph targets (position and
  normal deltas) toward the 99th (`<slider>+`) and 1st (`<slider>-`)
  percentile of each body slider, the others held at their means;
* `bodies.json`: per target its slider and the value range it spans, per
  slider the population distribution (mean, sd, 1st and 99th percentile),
  the joint pivots of the base body and, per target, how far each pivot
  moves, so the skeleton morphs with the body; and the template rings the
  head, hands and feet attach to.

A body for slider values s is base + sum over sliders of
(s - mean) / (to - from) times the `+` or `-` target, and its pivots likewise.

Every variant is the same template placed on a different sculpt, so vertex
order is identical and the deltas are exact. Positions are in the game frame
(metres, +Y up, +Z forward, +X the character's left).

    blender -b --python art/bodies.py
    JJ_BODY_JOBS=4    worker processes (default: CPU count, at most 8)
"""
import json
import multiprocessing
import os
import random
import struct
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402

import anatomy as A  # noqa: E402
import bodymesh as BM  # noqa: E402
import builder  # noqa: E402

OUT = os.path.normpath(os.path.join(HERE, "..", "assets", "characters"))
# Body sliders that become morph targets (builder.BODY names).
SLIDERS = ["stature", "weight", "muscle", "legs", "arms", "shoulders", "hips", "bust", "belly", "glutes", "neck",
           "posture", "age"]


def population(female, n=4000):
    """Per-slider distributions of the builder's sampled people."""
    rng = random.Random(23 + female)
    rows = {k: [] for k in SLIDERS}
    for _ in range(n):
        s = builder.sample(rng, female, builder.BODY)
        for k in SLIDERS:
            rows[k].append(s[k])
    out = {}
    for k, v in rows.items():
        v = np.array(v)
        out[k] = dict(mean=float(v.mean()), sd=float(v.std()), lo=float(np.percentile(v, 1)),
                      hi=float(np.percentile(v, 99)))
    return out


def base_sliders(female, dist):
    """Every body slider at its mean (the skull sliders too, which are not targets)."""
    s = {sl.name: (sl.female if female else sl.male)[0] for sl in builder.BODY}
    s.update({k: d["mean"] for k, d in dist.items()})
    return s


def geometry(job):
    """Placed body for one set of slider values: (V, N, pivots)."""
    female, sliders = job
    b = builder.body_build("v", female, sliders)
    V, _faces, _t, region, F = BM.body_mesh(b)
    N = BM.normals(V, F, region)
    piv = {k: np.asarray(v, float) for k, v in b.pivots().items()}
    return V, N, piv


def write_glb(path, V, N, T, joints, weights, pivots, targets, names):
    """glTF binary: one skinned mesh node `body`, the rig's joint nodes, morph targets."""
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

    attrs = dict(POSITION=add(V.astype(np.float32), 5126, "VEC3", 34962, True),
                 NORMAL=add(N.astype(np.float32), 5126, "VEC3", 34962),
                 JOINTS_0=add(joints.astype(np.uint8), 5121, "VEC4", 34962),
                 WEIGHTS_0=add(weights.astype(np.float32), 5126, "VEC4", 34962))
    tg = [dict(POSITION=add(dp.astype(np.float32), 5126, "VEC3", None, True), NORMAL=add(dn.astype(np.float32), 5126, "VEC3"))
          for dp, dn in targets]
    prim = dict(attributes=attrs, indices=add(T.astype(np.uint32).ravel(), 5125, "SCALAR", 34963), material=0, targets=tg)
    # Joint nodes: rest pose is a pure translation from each bone's parent.
    nodes = [dict(name="body", mesh=0, skin=0)]
    jidx = {}
    for name in A.BONES:
        jidx[name] = len(nodes)
        parent = A.PARENT[name]
        rel = pivots[name] - (pivots[parent] if parent else 0.0)
        nodes.append(dict(name=name, translation=[float(x) for x in rel]))
    for name in A.BONES:
        kids = [jidx[c] for c in A.BONES if A.PARENT[c] == name]
        if kids:
            nodes[jidx[name]]["children"] = kids
    ibm = np.zeros((len(A.BONES), 16), np.float32)
    for i, name in enumerate(A.BONES):
        m = np.eye(4)
        m[:3, 3] = -pivots[name]
        ibm[i] = m.T.ravel()      # column-major
    skin = dict(name="rig", joints=[jidx[n] for n in A.BONES], skeleton=jidx["pelvis"],
                inverseBindMatrices=add(ibm, 5126, "MAT4"))
    doc = dict(asset=dict(version="2.0", generator="jeepney-jam bodies.py"), scene=0,
               scenes=[dict(nodes=[0, jidx["pelvis"]])], nodes=nodes,
               meshes=[dict(name="body", primitives=[prim], weights=[0.0] * len(names), extras=dict(targetNames=names))],
               skins=[skin], materials=[dict(name="skin")], buffers=[dict(byteLength=len(blob))], bufferViews=views,
               accessors=accessors)
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    while len(blob) % 4:
        blob.append(0)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


def skin_streams(V, b):
    """JOINTS_0 / WEIGHTS_0 (four influences) from the base body's tagged sculpt."""
    W = A.limit4(A.paint_weights(V, A.body_prims(b)))
    order = np.argsort(-W, axis=1)[:, :4]
    w = np.take_along_axis(W, order, 1)
    w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
    j = np.where(w > 0, order, 0)
    return j, w


def build(female, pool):
    tag = "female" if female else "male"
    t0 = time.time()
    dist = population(female)
    base = base_sliders(female, dist)
    jobs, meta = [(female, base)], []
    for k in SLIDERS:
        d = dist[k]
        for sign, end in (("+", d["hi"]), ("-", d["lo"])):
            if abs(end - d["mean"]) < 1e-4:
                continue
            jobs.append((female, {**base, k: end}))
            meta.append((k + sign, k, d["mean"], end))
    results = pool.map(geometry, jobs) if pool else [geometry(j) for j in jobs]
    V0, N0, P0 = results[0]
    t = BM.template()
    T = BM.triangulate(V0, t.faces)
    b0 = builder.body_build("base", female, base)
    joints, weights = skin_streams(V0, b0)
    targets, names, info, pivot_deltas = [], [], {}, {}
    for (name, slider, frm, to), (V, N, P) in zip(meta, results[1:]):
        targets.append((V - V0, N - N0))
        names.append(name)
        info[name] = {"slider": slider, "from": frm, "to": to}
        pivot_deltas[name] = {k: [round(float(x), 6) for x in P[k] - P0[k]] for k in A.BONES}
    os.makedirs(OUT, exist_ok=True)
    write_glb(os.path.join(OUT, f"bodies_{tag}.glb"), V0, N0, T, joints, weights, P0, targets, names)
    print(f"{tag}: {len(V0)} vertices, {len(T)} triangles, {len(names)} targets in {time.time() - t0:.1f}s")
    return dict(
        sliders=dist, targets=info, base_sliders={k: base[k] for k in base},
        pivots={k: [round(float(x), 6) for x in P0[k]] for k in A.BONES}, pivot_deltas=pivot_deltas,
        vertices=len(V0), triangles=len(T),
        rings=dict(weld=t.top, weld_head_phi=BM.WELD_PHI, wrist_l=t.arms[1][-1], wrist_r=t.arms[-1][-1],
                   ankle_l=t.legs[1][-1], ankle_r=t.legs[-1][-1]),
    )


def main():
    jobs = int(os.environ.get("JJ_BODY_JOBS", min(os.cpu_count() or 1, 8)))
    BM.template()
    pool = multiprocessing.get_context("fork").Pool(jobs) if jobs > 1 else None
    out = {}
    try:
        for female in (False, True):
            out["female" if female else "male"] = build(female, pool)
    finally:
        if pool:
            pool.close()
    with open(os.path.join(OUT, "bodies.json"), "w") as f:
        json.dump(out, f, indent=1)


if __name__ == "__main__":
    main()

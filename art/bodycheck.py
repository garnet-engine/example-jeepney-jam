"""Looks at and measures the body base mesh.

Renders clay-and-wireframe sheets (front, three-quarter, side, back, and
close-ups of the shoulder and armpit, hip and crotch, elbow and knee) and
checks the topology (folded or twisted quads, spikes, uneven spacing) and
basic anthropometrics against Southeast Asian adult norms.

    blender -b --python art/bodycheck.py                 # from bodies_<sex>.glb
    JJ_BODY_DIRECT=1 blender -b --python art/bodycheck.py   # place the template directly
    JJ_BODY_OUT=/some/dir  JJ_BODY_RANDOM=6  ...

With the glb, the base bodies are rendered as stored and random population
bodies are made by setting the imported shape keys from builder samples,
so the sheets show exactly what the game will morph.
"""
import json
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402
import bpy  # noqa: E402

import anatomy as A  # noqa: E402
import bl  # noqa: E402
import builder  # noqa: E402
import bodymesh as BM  # noqa: E402

ASSETS = os.path.normpath(os.path.join(HERE, "..", "assets", "characters"))
OUT = os.environ.get("JJ_BODY_OUT", "/tmp/jj_body")
RANDOM = int(os.environ.get("JJ_BODY_RANDOM", "4"))
DIRECT = bool(os.environ.get("JJ_BODY_DIRECT"))

# Norms (metres): (male, female, tolerance). Breadths and depths are the
# population means rangecheck.py derives from the AIST survey (which also
# checks girths and the morph ranges); the rest are ratios of stature from
# anthropometric surveys.
NORMS = {
    "biacromial": (0.382, 0.347, 0.02),
    "bideltoid": (0.44, 0.39, 0.03),
    "hip breadth": (0.32, 0.321, 0.02),
    "chest breadth": (0.28, 0.261, 0.02),
    "waist breadth": (0.262, 0.236, 0.02),
    "chest depth": (0.215, 0.218, 0.02),
    "crotch height / stature": (0.465, 0.46, 0.02),
    "upper arm / stature": (0.172, 0.172, 0.012),
    "forearm / stature": (0.157, 0.152, 0.012),
    "thigh / stature": (0.235, 0.24, 0.015),
    "shank / stature": (0.235, 0.235, 0.015),
}


# --- Scene --------------------------------------------------------------------

def clay_material():
    m = bpy.data.materials.get("clay") or bpy.data.materials.new("clay")
    m.diffuse_color = (0.72, 0.6, 0.52, 1)
    return m


def wire_material():
    m = bpy.data.materials.get("wire") or bpy.data.materials.new("wire")
    m.diffuse_color = (0.05, 0.05, 0.06, 1)
    return m


def show(ob, wire=True):
    """Give a mesh object clay shading and, optionally, a wireframe twin."""
    ob.data.materials.clear()
    ob.data.materials.append(clay_material())
    for p in ob.data.polygons:
        p.use_smooth = True
    out = [ob.name]
    if wire:
        w = bpy.data.objects.new(ob.name + "_wire", ob.data.copy())
        bpy.context.scene.collection.objects.link(w)
        w.data.materials.clear()
        w.data.materials.append(wire_material())
        mod = w.modifiers.new("wire", "WIREFRAME")
        mod.thickness = 0.0011
        mod.use_replace = True
        mod.use_even_offset = False
        out.append(w.name)
    return out


def render(path, names, views, center, ortho, size=(520, 900)):
    bl.preview(path, names, views=views, size=size, center=center, ortho=ortho)
    print("wrote", path)


def sheets(tag, names, b):
    os.makedirs(OUT, exist_ok=True)
    H = b.height
    render(os.path.join(OUT, f"{tag}.png"), names, ((0, 0), (35, 8), (90, 0), (180, 0)), (0, H * 0.45, 0), H * 1.0)
    sh = np.asarray(b.shoulder[1], float)
    render(os.path.join(OUT, f"{tag}_shoulder.png"), names, ((20, 10), (70, 5), (120, 5), (90, -40)),
           tuple(sh + np.array([-0.04, -0.06, 0.0])), 0.36, size=(560, 560))
    render(os.path.join(OUT, f"{tag}_hip.png"), names, ((0, 0), (40, -15), (180, 0), (0, -55)),
           (0.0, b.hip_y - 0.02, 0.0), 0.5, size=(560, 560))
    el = np.asarray(b.elbow[1], float)
    render(os.path.join(OUT, f"{tag}_elbow.png"), names, ((0, 0), (90, 0), (180, 0)), tuple(el), 0.24, size=(500, 560))
    kn = np.asarray(b.knee[1], float)
    render(os.path.join(OUT, f"{tag}_knee.png"), names, ((0, 0), (90, 0), (180, 0)), tuple(kn), 0.3, size=(500, 560))
    render(os.path.join(OUT, f"{tag}_torso.png"), names, ((0, 0), (35, 8), (90, 0), (180, 0)),
           (0.0, (b.hip_y + b.neck_y) / 2 + 0.05, 0.0), 0.8, size=(600, 700))


# --- Checks -------------------------------------------------------------------

def quality(V, faces, N):
    """Folded, twisted or spiky quads and spacing evenness."""
    F = np.array(faces)
    P = V[F]
    # Each corner's normal from its two edges; compare to the vertex normal.
    bad_fold, twist = 0, []
    for i in range(4):
        a, b_, c = P[:, i - 1], P[:, i], P[:, (i + 1) % 4]
        n = np.cross(c - b_, a - b_)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        dot = np.einsum("ij,ij->i", n, N[F[:, i]])
        bad_fold += int((dot < 0).sum())
        twist.append(dot)
    twist = np.min(np.stack(twist, 1), 1)
    edges = np.concatenate([np.linalg.norm(P[:, i] - P[:, (i + 1) % 4], axis=1) for i in range(4)])
    diag = np.stack([np.linalg.norm(P[:, 0] - P[:, 2], axis=1), np.linalg.norm(P[:, 1] - P[:, 3], axis=1)], 1)
    aspect = np.max(np.stack([np.linalg.norm(P[:, i] - P[:, (i + 1) % 4], axis=1) for i in range(4)], 1), 1) / \
        np.maximum(np.min(np.stack([np.linalg.norm(P[:, i] - P[:, (i + 1) % 4], axis=1) for i in range(4)], 1), 1), 1e-9)
    # Spikes: a vertex far from its neighbours' average along its normal.
    nb = {}
    for f in faces:
        for a, b_ in zip(f, f[1:] + f[:1]):
            nb.setdefault(a, set()).add(b_)
            nb.setdefault(b_, set()).add(a)
    spike = np.array([abs(np.dot(V[v] - V[list(ns)].mean(0), N[v])) / max(np.mean(np.linalg.norm(V[list(ns)] - V[v], axis=1)), 1e-9)
                      for v, ns in sorted(nb.items())])
    return dict(folded_corners=bad_fold, worst_corner_dot=float(twist.min()),
                corners_below_0_5=int((twist < 0.5).sum()), edge_mm=(float(edges.min() * 1000), float(np.median(edges) * 1000),
                                                                      float(edges.max() * 1000)),
                aspect_p99=float(np.percentile(aspect, 99)), aspect_max=float(aspect.max()),
                spike_max=float(spike.max()), spikes_over_0_6=int((spike > 0.6).sum()))


def measure(V, t, b):
    """Anthropometrics measured on the mesh itself."""
    out = {}
    stature = b.height
    lm = A.body_landmarks(b)
    torso = t.kind == "torso"
    arm = t.kind == "arm"
    # Biacromial is skeletal: between the acromions the sculpt is built on.
    # On the skin, the shoulder's breadth just under the acromion's top.
    out["biacromial"] = float(2 * lm["acromion_x"])
    at = np.abs(V[:, 1] - (lm["acromion"] - 0.015)) < 0.01
    out["skin breadth at acromion"] = float(V[at, 0].max() - V[at, 0].min())
    band = np.abs(V[:, 1] - (b.shoulder[1][1] - 0.05)) < 0.03
    out["bideltoid"] = float(V[band & arm, 0].max() - V[band & arm, 0].min())
    hb = (V[:, 1] > b.hip_y - 0.06) & (V[:, 1] < b.hip_y + 0.03) & (t.kind != "arm")
    out["hip breadth"] = float(V[hb, 0].max() - V[hb, 0].min())
    cb = np.abs(V[:, 1] - lm["nipple"]) < 0.02
    out["chest breadth"] = float(V[cb & torso, 0].max() - V[cb & torso, 0].min())
    out["chest depth"] = float(V[cb & torso, 2].max() - V[cb & torso, 2].min())
    wb = np.abs(V[:, 1] - lm["waist"]) < 0.02
    out["waist breadth"] = float(V[wb & torso, 0].max() - V[wb & torso, 0].min())
    out["crotch height / stature"] = float(V[t.crotch, 1].max() / stature)
    out["upper arm / stature"] = float(b.upper / stature)
    out["forearm / stature"] = float(b.fore / stature)
    out["thigh / stature"] = float((b.hip_y - b.knee_y) / stature)
    out["shank / stature"] = float((b.knee_y - b.ankle_y) / stature)
    out["neck ring radius"] = float(np.linalg.norm(V[t.top][:, [0, 2]] - V[t.top][:, [0, 2]].mean(0), axis=1).mean())
    # Wrist and ankle rings against the pivots they should surround.
    for s in (1,):
        w = V[t.arms[s][-1]].mean(0)
        out["wrist ring to wrist pivot"] = float(np.linalg.norm(w - b.wrist[s]))
        a = V[t.legs[s][-1]].mean(0)
        out["ankle ring to ankle pivot"] = float(np.linalg.norm(a - b.ankle[s]))
    return out


def weld_gap(V, t, b):
    """Distance from the body's top ring to the head mesh's matching neck ring
    (headmesh row PHI = WELD_PHI) for the same build: mean and max."""
    import headmesh as HM
    Vh, _f, _t = HM.head_mesh(b)
    r = HM.PHI.index(BM.WELD_PHI)
    ring = Vh[r * HM.NC:(r + 1) * HM.NC]
    d = np.linalg.norm(ring - V[t.top], axis=1)
    return float(d.mean()), float(d.max())


def report(tag, b, V, faces, t, N):
    q = quality(V, faces, N)
    m = measure(V, t, b)
    if DIRECT:
        m["weld gap to head ring (mean)"], m["weld gap to head ring (max)"] = weld_gap(V, t, b)
    female = bool(b.female)
    print(f"== {tag}: {len(V)} verts, {len(faces)} quads, {2 * len(faces)} tris")
    for k, v in q.items():
        print(f"   {k}: {v}")
    for k, v in m.items():
        norm = NORMS.get(k)
        if norm:
            want, tol = norm[1 if female else 0], norm[2]
            flag = "ok" if abs(v - want) <= tol else "OFF"
            print(f"   {k}: {v:.3f}  (norm {want:.3f} +/- {tol:.3f}) {flag}")
        else:
            print(f"   {k}: {v:.3f}")
    return dict(quality=q, measures=m)


# --- Sources ------------------------------------------------------------------

def direct_bodies():
    """Base male and female placed straight from the template."""
    out = []
    for female in (False, True):
        sl = {s.name: (s.female if female else s.male)[0] for s in builder.BODY}
        b = builder.body_build("base", female, sl)
        V, faces, t, region, F = BM.body_mesh(b)
        N = BM.normals(V, F, region)
        out.append(("female" if female else "male", b, V, faces, t, N))
    return out


def glb_bodies():
    """Base bodies and random population blends from bodies_<sex>.glb."""
    meta = json.load(open(os.path.join(ASSETS, "bodies.json")))
    t = BM.template()
    out = []
    for female in (False, True):
        tag = "female" if female else "male"
        info = meta[tag]
        bpy.ops.import_scene.gltf(filepath=os.path.join(ASSETS, f"bodies_{tag}.glb"))
        ob = next(o for o in bpy.context.scene.objects if o.type == "MESH" and o.name.startswith("body")
                  and not o.get("jj_seen"))
        ob["jj_seen"] = True
        keys = ob.data.shape_keys.key_blocks
        sl = dict(info["base_sliders"])
        rng = random.Random(5 + female)
        people = [("base", sl)]
        for i in range(RANDOM):
            s = builder.sample(rng, female, builder.BODY)
            if i == 0:
                s.update(weight=1.2, muscle=0.0)
            if i == 1:
                s.update(weight=-0.8, stature=info["sliders"]["stature"]["lo"])
            people.append((f"rand{i}", s))
        for name, s in people:
            for kb in keys[1:]:
                kb.value = 0.0
            for slider, d in info["sliders"].items():
                v = s.get(slider, d["mean"]) - d["mean"]
                plus, minus = info["targets"].get(slider + "+"), info["targets"].get(slider + "-")
                if v > 0 and plus:
                    keys[slider + "+"].value = v / (plus["to"] - plus["from"])
                elif v < 0 and minus:
                    keys[slider + "-"].value = v / (minus["to"] - minus["from"])
            dg = bpy.context.evaluated_depsgraph_get()
            me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
            Vb = np.zeros(len(me.vertices) * 3)
            me.vertices.foreach_get("co", Vb)
            V = bl.from_blender(Vb.reshape(-1, 3))
            b = builder.body_build(name, female, s)
            # The glb splits vertices only at the weld-free seams: it keeps template order.
            V = V[:len(t)]
            faces = t.faces
            N = mesh_normals(V, faces)
            obj = bl.mesh_object(f"{tag}_{name}", V, faces)
            out.append((f"{tag}_{name}", b, V, faces, t, N, obj, s))
        ob.hide_render = True
    return out


def mesh_normals(V, faces):
    N = np.zeros_like(V)
    for f in faces:
        P = V[f]
        n = np.cross(P[2] - P[0], P[3] - P[1])
        for v in f:
            N[v] += n
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


def main():
    bl.reset()
    results = {}
    if DIRECT or not os.path.exists(os.path.join(ASSETS, "bodies.json")):
        for tag, b, V, faces, t, N in direct_bodies():
            results[tag] = report(tag, b, V, faces, t, N)
            ob = bl.mesh_object(tag, V, faces)
            names = show(ob)
            sheets(tag, names, b)
            for n_ in names:
                bpy.data.objects[n_].hide_render = True
    else:
        for tag, b, V, faces, t, N, ob, s in glb_bodies():
            print("  sliders:", builder.describe(s))
            results[tag] = report(tag, b, V, faces, t, N)
            names = show(ob)
            if tag.endswith("_base"):
                sheets(tag, names, b)
            else:
                render(os.path.join(OUT, f"{tag}.png"), names, ((0, 0), (35, 8), (90, 0), (180, 0)),
                       (0, b.height * 0.45, 0), b.height * 1.0)
            for n_ in names:
                bpy.data.objects[n_].hide_render = True
    with open(os.path.join(OUT, "bodycheck.json"), "w") as f:
        json.dump(results, f, indent=1)


if __name__ == "__main__":
    main()

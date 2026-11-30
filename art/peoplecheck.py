"""Looks at and checks the morphing people (people_<sex>.glb).

Reads the glb back with its own reader (dense, sparse and zero accessors),
blends people from random face fields and body sliders the way the game does,
picks outfits, and renders clay-and-wireframe sheets (topology) and shaded
EEVEE sheets with the atlas, plus close-ups of the neck weld, garment edges and
the hands. It also counts, for random people in random outfits, skin vertices
hidden under a garment that end up outside it (clipping).

    blender -b --python art/peoplecheck.py
    JJ_CHECK_OUT=dir  JJ_CHECK_RANDOM=6  JJ_CHECK_CLIP=20  JJ_CHECK_ONLY=male
    JJ_CHECK_SHEETS=0   only the clipping count
    JJ_CHECK_ASSETS=dir read people_<sex>.glb and people.json from there
    JJ_CHECK_SKIP=a,b   leave these pieces out of random outfits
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
import bpy  # noqa: E402

import bl  # noqa: E402
import builder  # noqa: E402

ASSETS = os.environ.get("JJ_CHECK_ASSETS") or os.path.normpath(os.path.join(HERE, "..", "assets", "characters"))
OUT = os.environ.get("JJ_CHECK_OUT", "/tmp/jj_people")
RANDOM = int(os.environ.get("JJ_CHECK_RANDOM", "6"))
CLIP = int(os.environ.get("JJ_CHECK_CLIP", "20"))
SHEETS = os.environ.get("JJ_CHECK_SHEETS", "1") != "0"

COMP = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
SIZE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        data = open(path, "rb").read()
        jl = struct.unpack("<I", data[12:16])[0]
        self.doc = json.loads(data[20:20 + jl])
        b0 = 20 + jl
        bl_ = struct.unpack("<I", data[b0:b0 + 4])[0]
        self.bin = data[b0 + 8:b0 + 8 + bl_]

    def view(self, i, comp, count, width, off=0):
        v = self.doc["bufferViews"][i]
        start = v.get("byteOffset", 0) + off
        return np.frombuffer(self.bin, COMP[comp], count * width, start).reshape(count, width)

    def acc(self, i):
        a = self.doc["accessors"][i]
        w = SIZE[a["type"]]
        if "bufferView" in a:
            out = self.view(a["bufferView"], a["componentType"], a["count"], w, a.get("byteOffset", 0)).astype(np.float64)
        else:
            out = np.zeros((a["count"], w))
        sp = a.get("sparse")
        if sp:
            idx = self.view(sp["indices"]["bufferView"], sp["indices"]["componentType"], sp["count"], 1).ravel()
            vals = self.view(sp["values"]["bufferView"], a["componentType"], sp["count"], w)
            out = out.copy()
            out[idx.astype(np.int64)] = vals
        return out

    def meshes(self):
        """{node name: [prim dict(material, P, N, UV, T, dP list, dN list)]}, target names."""
        doc = self.doc
        mats = [m["name"] for m in doc["materials"]]
        out, names = {}, None
        for nd in doc["nodes"]:
            if "mesh" not in nd:
                continue
            m = doc["meshes"][nd["mesh"]]
            names = m["extras"]["targetNames"]
            prims = []
            for pr in m["primitives"]:
                at = pr["attributes"]
                prims.append(dict(material=mats[pr["material"]], P=self.acc(at["POSITION"]), N=self.acc(at["NORMAL"]),
                                  UV=self.acc(at["TEXCOORD_0"]), T=self.acc(pr["indices"]).astype(np.int64).reshape(-1, 3),
                                  dP=[self.acc(t["POSITION"]) for t in pr["targets"]],
                                  dN=[self.acc(t["NORMAL"]) for t in pr["targets"]]))
            out[nd["name"]] = prims
        return out, names


def weights_for(meta, face, body):
    """Target weights for face field values and body slider values."""
    w = {}
    for name, t in meta["targets"].items():
        src = face if t["kind"] == "face" else body
        v = src.get(t["field"])
        if v is None:
            continue
        d = v - t["from"]
        if (d > 0) == (t["to"] > t["from"]) and abs(t["to"] - t["from"]) > 1e-9:
            w[name] = d / (t["to"] - t["from"])
    return w


def sample_person(rng, meta, female, extreme=False):
    body = builder.sample(rng, female, builder.BODY)
    body = {k: body[k] for k in meta["sliders"]}
    face = {}
    for k, d in meta["fields"].items():
        v = rng.gauss(d["mean"], d["sd"] * (1.6 if extreme else 1.0))
        face[k] = min(max(v, d["lo"]), d["hi"])
    if extreme:
        for k, d in meta["sliders"].items():
            if rng.random() < 0.5:
                body[k] = d["hi"] if rng.random() < 0.5 else d["lo"]
    return face, body


def outfit(rng, groups, female):
    tops = groups["tops"]
    bottoms = [b for b in groups["bottoms"] if female or "skirt" not in b]
    pick = [rng.choice(g) for g in (tops, bottoms, groups["feet"], groups["hair"]) if g]
    if groups["hats"] and rng.random() < 0.35:
        pick.append(rng.choice(groups["hats"]))
    for a in groups["accessories"]:
        if rng.random() < 0.15:
            pick.append(a)
    pick += ["hand_l", "hand_r" if rng.random() < 0.6 else "hand_r_grip"]
    return pick


def resolve(nodes, chosen):
    s = set(chosen) | {"eyes"}
    out = []
    for k in nodes:
        if k.startswith("body~"):
            cov = [c for c in k[5:].split(",") if c]
            if not any(c in s for c in cov):
                out.append(k)
        elif k.split("#")[0] in s:
            out.append(k)
    return out


def blend(prims, names, w):
    idx = {n: i for i, n in enumerate(names)}
    out = []
    for pr in prims:
        P = pr["P"].copy()
        N = pr["N"].copy()
        for n, v in w.items():
            i = idx.get(n)
            if i is None or v == 0:
                continue
            P += v * pr["dP"][i]
            N += v * pr["dN"][i]
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        out.append((pr["material"], P, N, pr["UV"], pr["T"]))
    return out


def make_object(name, parts):
    Vs, Ts, Ms, UVs, Ns = [], [], [], [], []
    off = 0
    for mat, P, N, UV, T in parts:
        Vs.append(P)
        Ns.append(N)
        UVs.append(UV)
        Ts.append(T + off)
        Ms += [mat] * len(T)
        off += len(P)
    V = np.vstack(Vs)
    T = np.vstack(Ts)
    ob = bl.mesh_object(name, V, T.tolist())
    me = ob.data
    names = sorted(set(Ms))
    for n in names:
        me.materials.append(bl.material(n))
    me.polygons.foreach_set("material_index", np.array([names.index(m) for m in Ms], np.int32))
    me.polygons.foreach_set("use_smooth", np.ones(len(T), bool))
    uv = me.uv_layers.new(name="UVMap")
    UV = np.vstack(UVs)
    loops = np.zeros(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", loops)
    uv.data.foreach_set("uv", np.stack([UV[loops, 0], 1 - UV[loops, 1]], 1).ravel())
    me.normals_split_custom_set_from_vertices([tuple(n) for n in bl.to_blender(np.vstack(Ns))])
    me.update()
    return ob, V, T


# --- Clipping -----------------------------------------------------------------------

WHERE = []


def clip_count(nodes, names, w, chosen, covers):
    """Skin vertices hidden under worn garments that lie outside them: rays from
    each along its normal must first meet a garment from the inside."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    worn = set(chosen)
    garments = [k for k in nodes if k.split("#")[0] in worn and "#" not in k and not k.startswith("hand")]
    hidden = [k for k in nodes if k.startswith("body~") and any(c in worn for c in covers.get(k, []))]
    if not hidden or not garments:
        return 0, 0, {}
    GV, GT = [], []
    off = 0
    owner = []
    for g in garments:
        for mat, P, N, UV, T in blend(nodes[g], names, w):
            GV.append(P)
            GT.append(T + off)
            owner += [g] * len(T)
            off += len(P)
    GV = np.vstack(GV)
    GT = np.vstack(GT)
    tree = BVHTree.FromPolygons([Vector(v) for v in GV], [tuple(map(int, t)) for t in GT], epsilon=0.0)
    bad, total = 0, 0
    per = {}
    for k in hidden:
        for mat, P, N, UV, T in blend(nodes[k], names, w):
            used = np.unique(T)
            for v in used:
                total += 1
                o = Vector(P[v] - N[v] * 0.0005)
                d = Vector(N[v])
                hit, nrm, fi, dist = tree.ray_cast(o, d, 0.25)
                ok = hit is not None and nrm.dot(d) > 0
                if not ok:
                    bad += 1
                    WHERE.append((k, tuple(np.round(P[v], 3)), "miss" if hit is None else "front"))
                    # Which garment covers it (for the report).
                    c = [x for x in covers.get(k, []) if x in worn]
                    key = c[0] if c else k
                    per[key] = per.get(key, 0) + 1
    return bad, total, per


# --- Sheets ---------------------------------------------------------------------------

def clear():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)


def sheet(tag, nodes, names, w, chosen, atlas, height, views_full=True, closeups=False, pivots=None):
    import bodycheck as BC
    import bake
    clear()
    shown = resolve(nodes.keys(), chosen)
    objs = []
    for k in shown:
        ob, _V, _T = make_object(k, blend(nodes[k], names, w))
        objs.append(ob)
    clay = []
    for ob in objs:
        cp = ob.copy()
        cp.data = ob.data.copy()
        cp.name = ob.name + "_clay"
        bpy.context.scene.collection.objects.link(cp)
        # Show the quads the triangles came from.
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(cp.data)
        bmesh.ops.join_triangles(bm, faces=bm.faces, angle_face_threshold=math.radians(40),
                                 angle_shape_threshold=math.radians(60))
        bm.to_mesh(cp.data)
        bm.free()
        clay += BC.show(cp)
    H = height
    bl.preview(os.path.join(OUT, f"{tag}_clay.png"), clay, views=((0, 0), (35, 8), (90, 0), (180, 0)),
               size=(460, 900), center=(0, H / 2, 0), ortho=H * 1.08)
    if closeups and pivots is not None:
        neck = pivots["head"]
        bl.preview(os.path.join(OUT, f"{tag}_neck.png"), clay, views=((0, 0), (40, 0), (90, 0), (180, 0)),
                   size=(500, 500), center=(0, neck[1] - 0.02, 0), ortho=0.36)
        el = np.asarray(pivots["forearm_l"])
        bl.preview(os.path.join(OUT, f"{tag}_sleeve.png"), clay, views=((0, 0), (90, 0), (180, 0), (60, -35)),
                   size=(500, 500), center=tuple(el + np.array([0, 0.12, 0])), ortho=0.34)
        hp = np.asarray(pivots["pelvis"])
        bl.preview(os.path.join(OUT, f"{tag}_waist.png"), clay, views=((0, 0), (45, 0), (90, 0), (180, 0), (20, -40)),
                   size=(500, 500), center=(0, hp[1] - 0.05, 0), ortho=0.6)
        kn = np.asarray(pivots["shin_l"])
        bl.preview(os.path.join(OUT, f"{tag}_hem.png"), clay, views=((0, 0), (45, 0), (90, 0), (0, -45)),
                   size=(500, 500), center=(0, kn[1] + 0.02, 0), ortho=0.6)
        wr = el + (el - np.asarray(pivots["arm_l"])) * 0.95
        bl.preview(os.path.join(OUT, f"{tag}_hand.png"), clay, views=((90, 0), (0, 0), (-90, 0), (180, 0), (60, -40)),
                   size=(500, 500), center=tuple(wr + np.array([0, -0.07, 0])), ortho=0.25)
        sh = np.asarray(pivots["shin_l"])
        bl.preview(os.path.join(OUT, f"{tag}_feet.png"), clay, views=((0, 0), (40, 15), (90, 0), (180, 0)),
                   size=(500, 400), center=(0, 0.06, 0.03), ortho=0.42)
    for n in clay:
        bpy.data.objects[n].hide_render = True
    bake.shade_materials(atlas)
    bake.preview_shaded(os.path.join(OUT, f"{tag}_shaded.png"), [o.name for o in objs], center=(0, H / 2, 0),
                        ortho=H * 1.08, views=((0, 0), (35, 8), (90, 0), (180, 0)), size=(460, 900))
    if closeups and pivots is not None:
        head = np.asarray(pivots["head"]) + np.array([0, 0.12, 0])
        bake.preview_shaded(os.path.join(OUT, f"{tag}_face.png"), [o.name for o in objs], center=tuple(head),
                            ortho=0.34, views=((0, 0), (35, 0), (90, 0)), size=(500, 500))


def stack(paths, out):
    """Paste sheets one under another."""
    imgs = []
    for p in paths:
        im = bpy.data.images.load(p)
        w, h = im.size
        px = np.zeros(w * h * 4, dtype=np.float32)
        im.pixels.foreach_get(px)
        imgs.append(px.reshape(h, w, 4))
        bpy.data.images.remove(im)
    W = max(i.shape[1] for i in imgs)
    imgs = [np.pad(i, ((0, 0), (0, W - i.shape[1]), (0, 0))) for i in imgs]
    sheet = np.concatenate(imgs[::-1], axis=0)
    h, w = sheet.shape[:2]
    img = bpy.data.images.new("stack", w, h, alpha=True)
    img.pixels.foreach_set(sheet.ravel())
    img.filepath_raw = out
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    for p in paths:
        os.remove(p)


def gallery(tag, nodes, names, outfits, atlas, centre, ortho, views, size=(360, 360), shaded=True, w=None):
    """One row of views per outfit, stacked."""
    import bake
    import bodycheck as BC
    rows = []
    for i, chosen in enumerate(outfits):
        clear()
        objs = [make_object(k, blend(nodes[k], names, w or {}))[0] for k in resolve(nodes.keys(), chosen)]
        path = os.path.join(OUT, f"_{tag}_{i}.png")
        if shaded:
            bake.shade_materials(atlas)
            bake.preview_shaded(path, [o.name for o in objs], center=centre, ortho=ortho, views=views, size=size)
        else:
            names_ = []
            for ob in objs:
                names_ += BC.show(ob)
            bl.preview(path, names_, views=views, size=size, center=centre, ortho=ortho)
        rows.append(path)
    for c in range(0, len(rows), 3):
        stack(rows[c:c + 3], os.path.join(OUT, f"{tag}_{c // 3}.png"))


def show_clips(tag, nodes, names, w, chosen, pts):
    """Clay views of a person with each clipped skin vertex marked in red."""
    import bodycheck as BC
    clear()
    shown = []
    for k in resolve(nodes.keys(), chosen):
        ob = make_object(k, blend(nodes[k], names, w))[0]
        shown += BC.show(ob, wire=False)
    mat = bpy.data.materials.get("marker") or bpy.data.materials.new("marker")
    mat.diffuse_color = (1, 0, 0, 1)
    for i, p in enumerate(pts):
        bpy.ops.mesh.primitive_ico_sphere_add(radius=0.006, location=tuple(bl.to_blender([p])[0]))
        o = bpy.context.active_object
        o.name = f"m{i}"
        o.data.materials.append(mat)
        o.show_in_front = True
        shown.append(o.name)
    c = pts.mean(0)
    bl.preview(os.path.join(OUT, tag + ".png"), shown, views=((0, 0), (90, 0), (180, 0), (270, 0)), size=(500, 700),
               center=tuple(c), ortho=0.7)
    print("wrote", tag, chosen)


def main():
    os.makedirs(OUT, exist_ok=True)
    meta_all = json.load(open(os.path.join(ASSETS, "people.json")))
    only = os.environ.get("JJ_CHECK_ONLY")
    report = {}
    for tag in ("male", "female"):
        if only and only != tag or tag not in meta_all:
            continue
        female = tag == "female"
        meta = meta_all[tag]
        glb = Glb(os.path.join(ASSETS, f"people_{tag}.glb"))
        nodes, names = glb.meshes()
        atlas = os.path.join(ASSETS, f"people_{tag}.png")
        skip = set(filter(None, os.environ.get("JJ_CHECK_SKIP", "").split(",")))
        groups = {k: [p for p in v if p not in skip and (p in nodes or any(n.split("#")[0] == p for n in nodes))]
                  for k, v in meta["groups"].items()}
        piv0 = {k: np.asarray(v) for k, v in meta["pivots"].items()}
        bl.reset()
        rng = random.Random(41 + female)
        H0 = meta["base_sliders"]["stature"]
        if SHEETS:
            env = os.environ.get("JJ_CHECK_OUTFIT")
            default = env.split(",") if env else ([groups["tops"][0], groups["bottoms"][0], groups["feet"][0]] +
                                                  (groups["hair"][:1]) + ["hand_l", "hand_r"])
            sheet(f"{tag}_base", nodes, names, {}, default, atlas, H0, closeups=True, pivots=piv0)
            sheet(f"{tag}_nude", nodes, names, {}, ["hand_l", "hand_r"], atlas, H0)
            if os.environ.get("JJ_CHECK_GALLERY", "1") != "0":
                head = tuple(np.asarray(piv0["head"]) + np.array([0, 0.13, 0]))
                hv = ((0, 0), (40, 0), (90, 0), (180, 0))
                gallery(f"{tag}_hair", nodes, names, [[h] for h in groups["hair"]], atlas, head, 0.55, hv, size=(440, 440))
                gallery(f"{tag}_hats", nodes, names, [[h, "hair_short"] for h in groups["hats"]], atlas, head, 0.55, hv,
                        size=(440, 440))
                acc = [[a, "hair_short"] for a in groups["accessories"]]
                gallery(f"{tag}_acc", nodes, names, acc, atlas, (0, H0 * 0.68, 0), H0 * 0.62, ((0, 0), (40, 0), (90, 0)),
                        size=(440, 440))
                tops = [[t, "bottom_jeans", "hand_l", "hand_r"] for t in groups["tops"]]
                gallery(f"{tag}_tops", nodes, names, tops, atlas, (0, H0 * 0.7, 0), H0 * 0.42, ((0, 0), (40, 0), (90, 0), (180, 0)),
                        size=(440, 440))
                bots = [["top_tee", b_, "feet_slippers", "hand_l", "hand_r"] for b_ in groups["bottoms"]]
                gallery(f"{tag}_bottoms", nodes, names, bots, atlas, (0, H0 * 0.33, 0), H0 * 0.7, ((0, 0), (40, 0), (90, 0), (180, 0)),
                        size=(330, 420))
                feet = [[f_, "bottom_shorts"] for f_ in groups["feet"]]
                gallery(f"{tag}_feet", nodes, names, feet, atlas, (0, 0.08, 0.03), 0.5, ((0, 0), (40, 15), (90, 0), (180, 0)),
                        size=(440, 340))
            for i in range(RANDOM):
                face, body = sample_person(rng, meta, female)
                w = weights_for(meta, face, body)
                chosen = outfit(rng, groups, female)
                piv = {k: piv0[k] + sum(v * np.asarray(meta["pivot_deltas"][n][k]) for n, v in w.items()) for k in piv0}
                print(f"{tag} rand{i}: {chosen} stature={body['stature']:.2f} weight={body['weight']:.2f}")
                sheet(f"{tag}_rand{i}", nodes, names, w, chosen, atlas, body["stature"], closeups=(i < 2), pivots=piv)
        # Clipping.
        crng = random.Random(97 + female)
        tot_bad = tot = 0
        shown = 0
        per_all = {}
        for i in range(CLIP):
            face, body = sample_person(crng, meta, female, extreme=(i % 2 == 1))
            w = weights_for(meta, face, body)
            chosen = outfit(crng, groups, female)
            bad, total, per = clip_count(nodes, names, w, chosen, meta["covers"])
            tot_bad += bad
            tot += total
            for k, v in per.items():
                per_all[k] = per_all.get(k, 0) + v
            print(f"  clip {tag} {i}: {bad}/{total} {per}")
            if os.environ.get("JJ_CHECK_SHOWCLIP") and bad > 20 and shown < 3:
                shown += 1
                pts = np.array([w_[1] for w_ in WHERE[-bad:]])
                show_clips(f"{tag}_clip{i}", nodes, names, w, chosen, pts)
        report[tag] = dict(clipped=tot_bad, checked=tot, by_piece=per_all)
        if os.environ.get("JJ_CHECK_WHERE"):
            import collections
            for k, n in collections.Counter((w_[0], w_[2]) for w_ in WHERE).most_common(25):
                ys = [w_[1] for w_ in WHERE if (w_[0], w_[2]) == k]
                ys = np.array(ys)
                print("   where", k, n, "y", ys[:, 1].min(), ys[:, 1].max(), "x", np.abs(ys[:, 0]).min(), np.abs(ys[:, 0]).max(),
                      "z", ys[:, 2].min(), ys[:, 2].max())
        WHERE.clear()
        print(f"{tag}: clipped {tot_bad} of {tot} hidden skin vertices", per_all)
    with open(os.path.join(OUT, "clip.json"), "w") as f:
        json.dump(report, f, indent=1)


if __name__ == "__main__":
    main()

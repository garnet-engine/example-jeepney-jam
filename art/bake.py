"""Detail atlas baking: the fine detail a medium-poly character mesh can't carry.

Every character model gets one RGBA atlas that the runtime `person` shader
reads (linear data, glTF uv convention):

* R  height relief, 0.5 + h / 6 mm: the analytic sculpt's surface minus the
     decimated mesh's (so creases, lids, lips and knuckles survive decimation),
     plus procedural detail (lid creases, age lines, hair strands, cloth).
     The shader bump-maps from it.
* G  ambient occlusion from the body's distance fields.
* B  redness: lips 1.0, blush on cheeks, nose and ears.
* A  ink: eyebrows, lashes and the lip line, painted rather than modelled.

Pieces are unwrapped with Blender's smart UV project and packed into one atlas
with more texels for faces than for clothes. Pieces left out (eyes, small
props) map to the neutral corner texel.
"""
import math
import struct
import zlib

import bpy
import numpy as np

import anatomy as A
from sdf import smin, smax
import bl

RANGE = 0.003
NEUTRAL = (0.5, 1.0, 0.0, 0.0)


def analytic(ops):
    """Distance function of an ordered list of (prim, k[, op]) at points P (N, 3)."""
    def dist(P):
        X, Y, Z = P[:, 0], P[:, 1], P[:, 2]
        d = np.full(len(P), 1.0)
        for item in ops:
            p, k = item[0], item[1]
            op = item[2] if len(item) > 2 else "union"
            if p.lo is not None and p.hi is not None:
                pad = 1.5 * k + 0.01
                near = np.all((P > p.lo - pad) & (P < p.hi + pad), axis=1)
                if not near.any():
                    continue
            else:
                near = np.ones(len(P), bool)
            v = np.broadcast_to(p.dist(X[near], Y[near], Z[near]), (int(near.sum()),))
            d[near] = smin(d[near], v, k) if op == "union" else smax(d[near], -v, k)
        return d
    return dist


def _g(x, c, s):
    return np.exp(-((x - c) / s) ** 2)


def _ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _noise(P, scale, seed=0):
    """Cheap smooth 3D value noise in -1..1."""
    q = P / scale + seed * 17.13
    i = np.floor(q)
    f = q - i
    f = f * f * (3 - 2 * f)

    def h(o):
        n = (i + o) @ np.array([127.1, 311.7, 74.7])
        return np.modf(np.sin(n) * 43758.5453)[0]

    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                out = out + w * h(np.array([dx, dy, dz]))
    return out * 2 - 1


# --- Unwrap -------------------------------------------------------------------

def cylinder_uvs(ob, center, override=None):
    """A head unwrapped around its vertical axis: one island with the face whole
    and the seam at the back of the head, scaled in metres."""
    me = ob.data
    loops = np.zeros(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", loops)
    co = np.zeros(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    P = bl.from_blender(co.reshape(-1, 3)) - np.asarray(center, float)
    ang = np.arctan2(P[:, 0], P[:, 2])
    u_v = ang * 0.085
    v_v = P[:, 1]
    U = np.stack([u_v[loops], v_v[loops]], 1)
    # Faces straddling the seam: move their back-left corners round by a turn.
    span = 2 * np.pi * 0.085
    for poly in me.polygons:
        ids = list(range(poly.loop_start, poly.loop_start + poly.loop_total))
        us = U[ids, 0]
        if us.max() - us.min() > span / 2:
            for i in ids:
                if U[i, 0] < 0:
                    U[i, 0] += span
    if override is not None:
        # Vertices with their own island (the ears), set beside the cylinder.
        ids, uv = override
        lookup = -np.ones(len(me.vertices), np.int64)
        lookup[ids] = np.arange(len(ids))
        hit = lookup[loops] >= 0
        U[hit] = uv[lookup[loops[hit]]] + np.array([span * 0.75, 0.0])
    me.uv_layers.active.data.foreach_set("uv", U.ravel())


def unwrap(entries, margin=0.004, heads=()):
    """UV-unwrap and pack the objects in `entries` [(object, density)] into one atlas;
    returns nothing, leaving the packed UVs in each object's active layer. Objects
    in `heads` ({object: centre}) get a cylindrical unwrap instead."""
    objs = [ob for ob, _ in entries]
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(80), island_margin=0.0, area_weight=0.0,
                             correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for ob, (center, override) in dict(heads).items():
        cylinder_uvs(ob, center, override)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    # More texels where they are seen up close.
    for ob, density in entries:
        uv = ob.data.uv_layers.active
        c = np.zeros(len(uv.data) * 2)
        uv.data.foreach_get("uv", c)
        uv.data.foreach_set("uv", c * density)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=margin, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")


def neutral_uvs(ob):
    uv = ob.data.uv_layers.active
    uv.data.foreach_set("uv", np.full(len(uv.data) * 2, 0.5 / 4096))


# --- Rasterize ----------------------------------------------------------------

def samples(ob, size):
    """Texels covered by an object's packed UVs: (pixel indices, positions, normals)."""
    me = ob.data
    me.calc_loop_triangles()
    nt = len(me.loop_triangles)
    LT = np.zeros(nt * 3, np.int64)
    me.loop_triangles.foreach_get("loops", LT)
    LT = LT.reshape(-1, 3)
    VT = np.zeros(nt * 3, np.int64)
    me.loop_triangles.foreach_get("vertices", VT)
    VT = VT.reshape(-1, 3)
    co = np.zeros(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    P = bl.from_blender(co.reshape(-1, 3))
    cn = np.zeros(len(me.loops) * 3)
    me.corner_normals.foreach_get("vector", cn)
    CN = bl.from_blender(cn.reshape(-1, 3))
    uv = np.zeros(len(me.loops) * 2)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    # Pixel space with row 0 at the top (glTF v = 1 - Blender v).
    px = np.stack([uv[:, 0] * size - 0.5, (1 - uv[:, 1]) * size - 0.5], 1)
    idx, pos, nor = [], [], []
    for t in range(nt):
        l = LT[t]
        a, b, c = px[l[0]], px[l[1]], px[l[2]]
        lo = np.floor(np.minimum(np.minimum(a, b), c) - 0.5).astype(int)
        hi = np.ceil(np.maximum(np.maximum(a, b), c) + 0.5).astype(int)
        lo = np.clip(lo, 0, size - 1)
        hi = np.clip(hi, 0, size - 1)
        xs, ys = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        xs, ys = xs.ravel(), ys.ravel()
        v0, v1 = b - a, c - a
        den = v0[0] * v1[1] - v1[0] * v0[1]
        if abs(den) < 1e-12:
            continue
        dx, dy = xs - a[0], ys - a[1]
        w1 = (dx * v1[1] - v1[0] * dy) / den
        w2 = (v0[0] * dy - dx * v0[1]) / den
        w0 = 1 - w1 - w2
        # Conservative: half a texel beyond the edge, so seams get covered.
        tol = 0.7 / max(np.sqrt(abs(den)), 1e-6)
        keep = (w0 > -tol) & (w1 > -tol) & (w2 > -tol)
        if not keep.any():
            continue
        W = np.clip(np.stack([w0[keep], w1[keep], w2[keep]], 1), 0, None)
        W /= W.sum(1, keepdims=True)
        v = VT[t]
        flat = W @ P[v]
        # Phong tessellation: the smooth surface the interpolated normals imply.
        # Height is baked relative to it, so the bump adds only the detail the
        # shading normals don't already carry.
        proj = 0
        for j in range(3):
            n = CN[l[j]]
            proj = proj + W[:, j:j + 1] * (flat - ((flat - P[v[j]]) @ n)[:, None] * n)
        idx.append(ys[keep] * size + xs[keep])
        pos.append(0.25 * flat + 0.75 * proj)
        nor.append(W @ CN[l])
    if not idx:
        return np.zeros(0, np.int64), np.zeros((0, 3)), np.zeros((0, 3))
    N = np.vstack(nor)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    return np.concatenate(idx), np.vstack(pos), N


# --- Channels -----------------------------------------------------------------

def occlusion(P, N, fields):
    """Distance-field ambient occlusion: 1 open, 0 enclosed."""
    occ = np.zeros(len(P))
    total = 0.0
    for h, w in ((0.005, 0.5), (0.012, 0.8), (0.022, 0.6), (0.036, 0.4)):
        Q = P + N * h
        d = np.full(len(P), 1.0)
        for f in fields:
            d = np.minimum(d, f(Q))
        occ += w * np.clip((h - d) / h, 0, 1)
        total += w
    return np.clip(1 - 0.9 * occ / total, 0, 1)


def head_detail(P, N, b):
    """Painted and procedural face detail for a head built from `b`.
    Returns (height, redness, ink)."""
    c, u = A.head_frame(b)
    k = u / 0.1
    q = (P - c) / k
    L = A.face_length(b)
    lm = A.head_landmarks(b)
    fem = lm["female"]
    ax = np.abs(q[:, 0])
    z = q[:, 2]
    yl = q[:, 1] / L
    lower = A.lower_face_scale(b)
    yr = np.where(yl < A.LOWER_FACE, A.LOWER_FACE + (yl - A.LOWER_FACE) / lower, yl)
    ya = q[:, 1] / b.face_long
    front = _ss(0.03, 0.06, z)
    h = np.zeros(len(P))
    red = np.zeros(len(P))
    ink = np.zeros(len(P))
    # Lips: an upper lip with a cupid's bow over a fuller lower lip.
    mw, my = lm["mouth_w"], lm["mouth_y"]
    across = np.clip(1 - (ax / mw) ** 2, 0, 1)
    full = 1 + 0.35 * b.lips
    hu = 0.0058 * b.lip_up * full * across ** 0.55 - 0.0011 * _g(ax, 0.0, 0.0032) + 0.0004 * _g(ax, 0.0055, 0.002)
    hl = 0.0074 * b.lip_low * full * np.clip(1 - (ax / (mw * 0.96)) ** 2, 0, 1) ** 0.6
    inside = np.minimum(yr - (my - hl), (my + hu) - yr)
    lips = _ss(-0.0003, 0.0007, inside) * (ax < mw * 1.02) * _ss(0.06, 0.08, z)
    red = np.maximum(red, lips)
    ink = np.maximum(ink, 0.8 * _g(yr, my, 0.0006) * np.clip(1 - (ax / (mw * 1.04)) ** 2, 0, 1) ** 0.3 * front)
    # Mouth corners tuck in.
    h -= 0.0004 * _g(ax, mw, 0.0018) * _g(yr, my, 0.0018) * front
    # Blush: cheeks, nose tip, ears, a little on the chin.
    blush = 0.35 * _g(ax, 0.046 * b.face_wide, 0.016) * _g(yr, -0.04, 0.016) * front
    blush += 0.22 * _g(ax, 0.0, 0.009) * _g(yr, A.nose_y(b, -0.030), 0.005) * _ss(0.09, 0.105, z)
    blush += 0.3 * _ss(0.066, 0.075, ax) * _g(yl, -0.014, 0.03) * _ss(-0.05, -0.03, z) * (1 - _ss(0.02, 0.04, z))
    blush += 0.12 * _g(ax, 0.0, 0.016) * _g(yr, -0.097, 0.01) * front
    red = np.maximum(red, np.clip(blush, 0, 0.45))
    # Nostrils: shadowed openings.
    nx, ny = 0.0062 * b.nose * b.nose_wide, A.nose_y(b, -0.041)
    nost = ((ax - nx) / (0.0036 * b.nose_wide)) ** 2 + ((yr - ny) / 0.0019) ** 2
    ink = np.maximum(ink, 0.5 * _ss(1.0, 0.4, nost) * (N[:, 1] < -0.2) * (z > 0.08))
    for s in (1, -1):
        ex = s * lm["eye"]
        side = (q[:, 0] * s > 0)
        # Eyebrows: thick at the head, arched, tapering to the tail.
        t = np.clip((ax - 0.012) / 0.046, 0, 1)
        arch = (0.0045 + 0.0035 * fem) * b.brow_arch
        yb = lm["brow_y"] + arch * np.sin(np.pi * (0.15 + 0.7 * t)) - 0.003 * t
        half = (0.0066 - 0.0038 * t) * (1 - 0.2 * fem) * b.brow_thick
        band = _ss(half, half * 0.4, np.abs(yl - yb))
        ends = _ss(0.009, 0.016, ax) * _ss(0.064, 0.054, ax)
        hairs = 0.85 + 0.15 * np.sin((q[:, 0] * 1500 + (yl - yb) * 900 * s))
        ink = np.maximum(ink, 0.92 * band * ends * hairs * front * side)
        h += 0.00025 * band * ends * front * side
        # Lashes along the upper lid edge, heavier toward the outer corner; a
        # faint lower lash line.
        hl_ = 0.0152 * (0.97 + 0.03 * b.eye)
        te = (q[:, 0] - ex) * s / hl_
        inlid = (np.abs(te) < 1.08) & side
        root = np.sqrt(np.clip(1 - te * te, 0, 1))
        edge = lm["upper_lid"] * root + lm["tilt"] * te
        lash_w = 0.0007 + 0.0009 * np.clip((te + 1) / 2, 0, 1)
        dy = ya - edge
        lash = _ss(-0.0005, 0.0, dy) * _ss(lash_w + 0.0004, lash_w, dy) * inlid
        ink = np.maximum(ink, lash * _ss(0.05, 0.062, z))
        low = -lm["lower_lid"] * root + lm["tilt"] * te
        ink = np.maximum(ink, 0.35 * _g(ya, low - 0.0003, 0.0004) * inlid * _ss(0.05, 0.062, z) * _ss(1.0, 0.6, np.abs(te)))
        # Upper lid crease (shallower with heavy lids) and a hint of lower-lid fold.
        crease_y = edge + 0.0042 + 0.0012 * root
        h -= 0.00045 * (1 - 0.8 * b.lids) * _g(ya, crease_y, 0.0007) * _ss(1.05, 0.7, np.abs(te)) * side
        h -= 0.0002 * _g(ya, low - 0.0035, 0.0012) * _ss(1.0, 0.5, np.abs(te)) * side
        # Crow's feet with age.
        cf = _g(q[:, 0] * s, lm["eye"] + 0.02, 0.004) * _g(ya, 0.0, 0.01)
        h -= 0.00025 * b.crease * cf * (0.5 + 0.5 * np.sin(ya * 2200))
    # Forehead lines with age.
    h -= 0.0003 * b.crease * _ss(0.032, 0.04, yl) * _ss(0.085, 0.07, yl) * front * (0.5 + 0.5 * np.sin(yl * 900))
    return h, red, ink


def hair_detail(P, center):
    """Strands and clumps running down and back from the crown."""
    d = P - center
    ang = np.arctan2(d[:, 0], d[:, 2] + 1e-9)
    r = np.hypot(d[:, 0], d[:, 2])
    u = ang * np.maximum(r, 0.04)
    wob = 0.004 * _noise(P, 0.02, 5)
    strands = np.sin((u + wob) * 2 * np.pi / 0.0045)
    clumps = np.sin((u + 2 * wob) * 2 * np.pi / 0.014)
    return 0.0002 * strands + 0.0005 * clumps + 0.0003 * _noise(P, 0.02, 9)


def cloth_detail(P):
    """Soft wrinkles and a little weave noise."""
    return 0.0006 * _noise(P, 0.03, 1) + 0.00015 * _noise(P, 0.01, 2)


# --- Atlas --------------------------------------------------------------------

def write_png(path, rgba):
    h, w, _ = rgba.shape
    raw = b"".join(b"\x00" + rgba[y].tobytes() for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def dilate(img, filled, steps=6):
    """Bleed island colours outward so mip levels and seams don't pick up neutral."""
    for _ in range(steps):
        acc = np.zeros_like(img)
        cnt = np.zeros(filled.shape)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            sf = np.roll(np.roll(filled, dy, 0), dx, 1)
            si = np.roll(np.roll(img, dy, 0), dx, 1)
            acc += si * sf[..., None]
            cnt += sf
        grow = (~filled) & (cnt > 0)
        img[grow] = acc[grow] / cnt[grow][:, None]
        filled = filled | grow
    return img


def bake(entries, size, path):
    """Bake the atlas for packed objects. `entries` are dicts with keys
    ob, kind ('head', 'skin', 'hair', 'cloth'), sdf (callable or None),
    build (for heads), center (for hair), ao (distance functions that occlude)."""
    img = np.zeros((size * size, 4))
    img[:] = NEUTRAL
    hits = np.zeros(size * size)
    acc = np.zeros((size * size, 4))
    for e in entries:
        idx, P, N = samples(e["ob"], size)
        if len(idx) == 0:
            continue
        if e["kind"] == "hair":
            # The cylindrical unwrap folds the hair's inner shell onto its outer
            # one; only the outside is baked.
            r = P - np.asarray(e["center"], float)
            out = N[:, 0] * r[:, 0] + N[:, 2] * r[:, 2] > -0.002
            idx, P, N = idx[out], P[out], N[out]
        h = np.zeros(len(P))
        red = np.zeros(len(P))
        ink = np.zeros(len(P))
        # The mesh's shading normals already follow the sculpt (they come from
        # its distance field), so the relief channel carries authored detail only.
        if e["kind"] == "head" and e.get("build") is not None:
            dh, red, ink = head_detail(P, N, e["build"])
            h += dh
        elif e["kind"] == "hair":
            h += hair_detail(P, e["center"])
        elif e["kind"] == "cloth":
            h += cloth_detail(P)
        ao_mul = None
        if e.get("detail") is not None:
            # Piece-specific painted detail: (relief, redness, ink[, occlusion
            # multiplier]); clothes add their own occlusion in folds and under
            # collars and hems.
            res = e["detail"](P, N)
            dh, dred, dink = res[:3]
            h += dh
            red = np.maximum(red, dred)
            ink = np.maximum(ink, dink)
            if len(res) > 3:
                ao_mul = res[3]
        ao = occlusion(P, N, e["ao"])
        if e.get("ao_strength") is not None:
            ao = 1 - (1 - ao) * e["ao_strength"]
        if ao_mul is not None:
            ao = ao * np.clip(ao_mul, 0, 1)
        vals = np.stack([0.5 + np.clip(h, -RANGE, RANGE) / (2 * RANGE), ao, np.clip(red, 0, 1), np.clip(ink, 0, 1)], 1)
        np.add.at(acc, idx, vals)
        np.add.at(hits, idx, 1)
        print(f"    baked {e['ob'].name}: {len(idx)} texels")
    filled = hits > 0
    img[filled] = acc[filled] / hits[filled][:, None]
    img = dilate(img.reshape(size, size, 4), filled.reshape(size, size))
    img[:4, :4] = NEUTRAL
    write_png(path, np.clip(np.round(img * 255), 0, 255).astype(np.uint8))
    return path


# --- Preview ------------------------------------------------------------------

def shade_materials(image_path):
    """Give every material a node graph that reads the atlas like the game shader
    does (for EEVEE previews only; the glTF export ignores these graphs)."""
    img = bpy.data.images.load(image_path, check_existing=True)
    img.colorspace_settings.name = "Non-Color"
    for m in bpy.data.materials:
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        base = tuple(bsdf.inputs["Base Color"].default_value)
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(tex.outputs["Color"], sep.inputs["Color"])
        # Redness toward a lip tone derived from the base colour.
        red = nt.nodes.new("ShaderNodeMix")
        red.data_type = "RGBA"
        red.inputs["A"].default_value = base
        red.inputs["B"].default_value = (base[0] * 0.92, base[1] * 0.55, base[2] * 0.55, 1)
        nt.links.new(sep.outputs["Blue"], red.inputs["Factor"])
        alpha = nt.nodes.new("ShaderNodeSeparateColor")
        # Ink from alpha.
        ink = nt.nodes.new("ShaderNodeMix")
        ink.data_type = "RGBA"
        nt.links.new(red.outputs["Result"], ink.inputs["A"])
        ink.inputs["B"].default_value = (0.02, 0.012, 0.01, 1)
        nt.links.new(tex.outputs["Alpha"], ink.inputs["Factor"])
        ao = nt.nodes.new("ShaderNodeMix")
        ao.data_type = "RGBA"
        ao.blend_type = "MULTIPLY"
        ao.inputs["Factor"].default_value = 1.0
        nt.links.new(ink.outputs["Result"], ao.inputs["A"])
        gray = nt.nodes.new("ShaderNodeCombineColor")
        for ch in ("Red", "Green", "Blue"):
            nt.links.new(sep.outputs["Green"], gray.inputs[ch])
        nt.links.new(gray.outputs["Color"], ao.inputs["B"])
        nt.links.new(ao.outputs["Result"], bsdf.inputs["Base Color"])
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Distance"].default_value = 2 * RANGE
        nt.links.new(sep.outputs["Red"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
        del alpha
        bsdf.inputs["Roughness"].default_value = 0.55


def preview_shaded(path, objects, center, ortho, views=((0, 0), (35, 0), (90, 0)), size=(600, 600)):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = size
    world = scene.world or bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.6, 0.65, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    for ob in scene.objects:
        if ob.type == "MESH":
            ob.hide_render = ob.name not in objects
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.0
    sob = bpy.data.objects.new("sun", sun)
    sob.rotation_euler = (math.radians(50), 0, math.radians(30))
    scene.collection.objects.link(sob)
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    from mathutils import Vector
    paths = []
    for i, (yaw, pitch) in enumerate(views):
        a, p = math.radians(yaw), math.radians(pitch)
        c = np.array(center, float)
        eye = c + np.array([math.sin(a) * math.cos(p), math.sin(p), math.cos(a) * math.cos(p)]) * 3.0
        cam.location = tuple(bl.to_blender([eye])[0])
        cam.rotation_euler = Vector(bl.to_blender([c - eye])[0]).to_track_quat("-Z", "Y").to_euler()
        out = path.replace(".png", f"_{i}.png")
        scene.render.filepath = out
        bpy.ops.render.render(write_still=True)
        paths.append(out)
    bl.combine(paths, path)
    bpy.data.objects.remove(cam)
    bpy.data.objects.remove(sob)

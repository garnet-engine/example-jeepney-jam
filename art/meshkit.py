"""Pieces built on the welded skin's topology and evaluated per frame.

A `Part` is a mesh whose vertices are computed, stage by stage, from a frame
(personbase.Frame): the first stage binds vertices to skin vertices (a
weighted blend of skin positions plus an offset along the blended skin
normal), later stages add hems, extensions, collars and the like relative to
vertices already placed. Evaluating a part on each morph target's frame gives
its morph deltas, so every garment follows every face and body target.

`Ctx` holds the base frame and per-vertex facts about the skin (which part of
the template, ring and column, head-local position) that garments select
their regions with.
"""
import math

import numpy as np

import anatomy as A
import bodymesh as BM
import personbase as PB


def unit(v, axis=-1):
    return v / np.maximum(np.linalg.norm(v, axis=axis, keepdims=True), 1e-12)


def smooth(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Ctx:
    """The base person and facts about its skin vertices."""

    def __init__(self, skin, base):
        self.skin, self.base = skin, base
        self.b = base.b
        bt, ht = skin.bt, skin.ht
        n = skin.n
        self.P0 = base.S.copy()
        self.N0 = base.N.copy()
        kind = np.array(["foot"] * n, dtype=object)
        kind[:skin.nb] = bt.kind
        kind[skin.head_ids] = "head"
        self.kind = kind
        self.side = np.zeros(n, int)
        self.row = np.full(n, -1)
        self.col = np.full(n, -1)
        self.side[:skin.nb] = bt.side
        self.row[:skin.nb] = bt.row
        self.col[:skin.nb] = bt.col
        for s, fd in skin.feet.items():
            self.side[fd["ids"]] = s
        self.head_tag = np.full(n, -99)
        self.head_tag[skin.head_ids] = ht.tag[skin.head_keep]
        self.head_tag[bt.top] = 0
        c, u = A.head_frame(self.b)
        self.hc, self.hk = np.asarray(c, float), u / 0.1
        self.Q = (self.P0 - self.hc) / self.hk          # head-local coordinates (base)
        self.faces = skin.faces
        nb = [set() for _ in range(n)]
        for f in skin.faces:
            for a, b_ in zip(f, f[1:] + f[:1]):
                nb[a].add(b_)
                nb[b_].add(a)
        self.nbr = [sorted(x) for x in nb]
        # Torso vertex lookup.
        self.torso = {}
        for i in range(skin.nb):
            if bt.kind[i] == "torso" and bt.row[i] < BM.NROWS:
                self.torso[(int(bt.row[i]), int(bt.col[i]))] = i
        self.arm_rings = {s: [np.array(r) for r in bt.arms[s]] for s in (1, -1)}
        self.leg_rings = {s: [np.array(r) for r in bt.legs[s]] for s in (1, -1)}
        # Signed torso column (-16..16) per torso vertex; the neck and weld rings
        # (rows 17, 18) have the head's 44 columns, mapped onto the same scale.
        self.scol = np.where(self.col <= BM.NT // 2, self.col, self.col - BM.NT).astype(float)
        hi = (self.row >= BM.NROWS) & np.isin(self.kind, ["torso", "top"])
        self.scol[hi] = self.col[hi] * (BM.NT // 2) / 22.0
        # Skin weights (eleven bones) of every skin vertex.
        self.W = None

    def faces_where(self, pred):
        """Skin faces (as vertex lists) whose every vertex satisfies pred(ids array) -> bool array."""
        out = []
        for fi, f in enumerate(self.faces):
            if pred(np.array(f)).all():
                out.append(fi)
        return out


class Part:
    """A mesh evaluated per frame. Stages fill vertex blocks in order."""

    def __init__(self, name, material="shirt"):
        self.name = name
        self.n = 0
        self.faces = []
        self.mats = []
        self.stages = []
        self.bind_idx = []     # per vertex: skin vertex ids (for skin weights)
        self.bind_w = []
        self.default_mat = material
        self.rigid = None      # bone name for a rigid part
        self.covers = set()    # skin face indices this part hides (when worn)

    def block(self, count, fn, bind):
        ids = np.arange(self.n, self.n + count)
        self.n += count
        self.stages.append((ids, fn))
        for idx, w in bind:
            self.bind_idx.append(list(idx))
            self.bind_w.append(list(w))
        return ids

    def add_faces(self, faces, mat=None):
        for f in faces:
            self.faces.append([int(v) for v in f])
            self.mats.append(mat or self.default_mat)

    def eval(self, frame):
        P = np.zeros((self.n, 3))
        Nn = np.zeros((self.n, 3))
        for ids, fn in self.stages:
            p, nn = fn(frame, P, Nn)
            P[ids] = p
            Nn[ids] = nn
        return P

    def skin_weights(self, W):
        """Eleven-bone weights blended from the bound skin vertices."""
        out = np.zeros((self.n, W.shape[1]))
        for i, (idx, w) in enumerate(zip(self.bind_idx, self.bind_w)):
            out[i] = np.asarray(w) @ W[np.asarray(idx)]
        return A.limit4(out)


# --- Shells ------------------------------------------------------------------------

class Shell:
    """A layer over skin faces: each skin vertex of the region becomes a shell
    vertex offset along its normal by a per-vertex thickness. Boundary loops can
    then be smoothed, extended (hanging hems, brims) and hemmed."""

    def __init__(self, part, ctx, face_ids, thickness, smooth_boundary=0):
        self.part, self.ctx = part, ctx
        skin_faces = [ctx.faces[i] for i in face_ids]
        sv = sorted({v for f in skin_faces for v in f})
        self.sv = np.array(sv)
        loc = {v: i for i, v in enumerate(sv)}
        self.loc = loc
        faces = [[loc[v] for v in f] for f in skin_faces]
        t = np.asarray(thickness(self.sv) if callable(thickness) else np.full(len(sv), thickness), float)
        self.t = t
        # Binding: identity, then boundary smoothing blends along the loop.
        idx = [[v] for v in sv]
        wts = [[1.0] for _ in sv]
        self.face_ids = list(face_ids)
        self.local_faces = faces
        loops = boundary_loops(faces)
        P0 = ctx.P0[self.sv]
        for loop in loops:
            iters = smooth_boundary(P0[loop], loops, P0) if callable(smooth_boundary) else smooth_boundary
            for _ in range(iters):
                m = len(loop)
                new = {}
                for i, v in enumerate(loop):
                    a, c = loop[i - 1], loop[(i + 1) % m]
                    acc = {}
                    for src, k in ((v, 0.5), (a, 0.25), (c, 0.25)):
                        for j, w in zip(idx[src], wts[src]):
                            acc[j] = acc.get(j, 0) + w * k
                    new[v] = acc
                for v, acc in new.items():
                    idx[v] = list(acc)
                    wts[v] = list(acc.values())
        # A smoothed edge runs on chords between skin vertices, which on a
        # curved body dip under the skin: thicken there by the dip.
        S0, N0 = ctx.P0, ctx.N0
        for i, v in enumerate(sv):
            if len(idx[i]) > 1:
                q = np.asarray(wts[i]) @ S0[np.asarray(idx[i])]
                dip = -(q - S0[v]) @ N0[v]
                if dip > 0:
                    t[i] += 1.25 * dip
        K = max(len(x) for x in idx)
        I = np.zeros((len(sv), K), np.int64)
        Wt = np.zeros((len(sv), K))
        for i, (a, b_) in enumerate(zip(idx, wts)):
            I[i, :len(a)] = a
            I[i, len(a):] = a[0]
            Wt[i, :len(b_)] = b_
        self.I, self.Wt = I, Wt
        tt = t

        def place(frame, P, Nn, I=I, Wt=Wt, tt=tt):
            S = (frame.S[I] * Wt[..., None]).sum(1)
            Nb = unit((frame.N[I] * Wt[..., None]).sum(1))
            return S + Nb * tt[:, None], Nb
        self.ids = part.block(len(sv), place, [(a, b_) for a, b_ in zip(idx, wts)])
        part.add_faces([[self.ids[v] for v in f] for f in faces])
        # Faces the shell hides: those with no vertex on its boundary.
        bset = {v for loop in loops for v in loop}
        self.inner_faces = [fi for fi, f in zip(face_ids, faces) if not (set(f) & bset)]
        self.parent = {}
        nb = {}
        for f in faces:
            for a, b_ in zip(f, f[1:] + f[:1]):
                nb.setdefault(a, set()).add(b_)
                nb.setdefault(b_, set()).add(a)
        for loop in loops:
            for v in loop:
                inner = [w for w in nb[v] if w not in bset]
                cand = inner or sorted(nb[v] - set(loop)) or sorted(nb[v])
                self.parent[int(self.ids[v])] = [int(self.ids[w]) for w in cand]
        self.loops = [[int(self.ids[v]) for v in loop] for loop in loops]

    def loop_where(self, pred):
        """The boundary loop whose vertices' base skin positions satisfy pred (mostly)."""
        best, score = None, -1
        for loop in self.loops:
            sk = self.sv[[np.nonzero(self.ids == v)[0][0] for v in loop]]
            s = np.mean(pred(sk))
            if s > score:
                best, score = loop, s
        return best


def boundary_loops(faces):
    """Directed boundary loops (in face winding) of a polygon list."""
    directed = set()
    for f in faces:
        for a, b_ in zip(f, f[1:] + f[:1]):
            directed.add((a, b_))
    nxt = {}
    for a, b_ in directed:
        if (b_, a) not in directed:
            nxt.setdefault(a, []).append(b_)
    loops, seen = [], set()
    for start in sorted(nxt):
        if start in seen:
            continue
        loop, v = [], start
        while v not in seen:
            seen.add(v)
            loop.append(v)
            v = nxt[v][0]
        if len(loop) > 2:
            loops.append(loop)
    return loops


def ring_faces(prev, new, closed=True):
    """Faces between a directed boundary loop `prev` and a ring `new` built off
    it (same order), wound to continue the surface."""
    m = len(prev)
    out = []
    for i in range(m if closed else m - 1):
        a, b_ = prev[i], prev[(i + 1) % m]
        na, nb_ = new[i], new[(i + 1) % m]
        out.append([b_, a, na, nb_])
    return out


def extend(part, loop, parent, fn, closed=True, mat=None, bind_from=None, tangent=False):
    """A ring of new vertices off a boundary loop. fn(frame, P, Nn, loop, away)
    -> (positions, normals) of the new ring, where `away` points from each
    loop vertex's parent toward it (or, with `tangent`, straight off the
    edge in the surface: right for a strap one face wide, whose parents lie
    on its other edge). Returns the new ring's ids (new boundary)."""
    loop = list(loop)
    par = [parent.get(v, [v]) for v in loop]

    def stage(frame, P, Nn, loop=loop, par=par):
        Lp = P[loop]
        pp = np.array([P[p].mean(0) for p in par])
        away = unit(Lp - pp)
        if tangent and closed:
            tg = np.roll(Lp, -1, 0) - np.roll(Lp, 1, 0)
            at = unit(np.cross(tg, Nn[loop]))
            away = at * (1.0 if np.einsum("ij,ij->i", at, away).sum() >= 0 else -1.0)
        # Even the direction out along the loop: a cut across the grid's
        # stair-steps would otherwise give the edge teeth.
        for _ in range(3):
            if closed:
                away = unit(0.5 * away + 0.25 * (np.roll(away, 1, 0) + np.roll(away, -1, 0)))
            else:
                away[1:-1] = unit(0.5 * away[1:-1] + 0.25 * (away[:-2] + away[2:]))
        nrm = Nn[loop]
        away = away - nrm * np.einsum("ij,ij->i", away, nrm)[:, None]
        away = unit(away)
        return fn(frame, P, Nn, loop, away)
    bind = []
    for v in loop:
        bind.append((part.bind_idx[v], part.bind_w[v]))
    ids = part.block(len(loop), stage, bind)
    part.add_faces(ring_faces(loop, list(ids), closed), mat)
    for v, w in zip(ids, loop):
        parent[int(v)] = [int(w)]
    return [int(v) for v in ids]


def hold(part, ids):
    """Mark vertices the decimation must keep (hem rings, sole rings): parallel
    rings decimated apart would zigzag through each other."""
    if not hasattr(part, "held"):
        part.held = set()
    part.held.update(int(v) for v in ids)


def hem(part, loop, parent, depth=0.007, lip=0.0012, tuck=0.0035, closed=True, mat=None):
    """Finish an open edge: a slight rolled lip, then the cloth turning in
    toward the body (its thickness shows; you never see inside the garment)."""
    def rim(frame, P, Nn, loop, away):
        return P[loop] + away * lip + Nn[loop] * 0.0008, Nn[loop]

    r = extend(part, loop, parent, rim, closed, mat)

    def turn(frame, P, Nn, loop_, away, src=list(loop)):
        base = P[src]
        n = Nn[src]
        return base - n * tuck - away * depth, -n
    t = extend(part, r, parent, turn, closed, mat)
    hold(part, list(loop) + list(r) + list(t))
    return t


# --- Drape: cloth spanning hollows ----------------------------------------------------

def inplace(part, ids, fn):
    """A stage that re-places vertices already placed: fn(frame, P, Nn) ->
    (positions, normals) of `ids` (no new vertices)."""
    part.stages.append((np.asarray(ids, np.int64), fn))


def convex_hull_2d(Q):
    """Indices of the convex hull of 2D points Q (counter-clockwise, monotone chain)."""
    order = np.lexsort((Q[:, 1], Q[:, 0]))

    def cross(o, a, b_):
        return (a[0] - o[0]) * (b_[1] - o[1]) - (a[1] - o[1]) * (b_[0] - o[0])
    lower, upper = [], []
    for i in order:
        while len(lower) >= 2 and cross(Q[lower[-2]], Q[lower[-1]], Q[i]) <= 0:
            lower.pop()
        lower.append(int(i))
    for i in order[::-1]:
        while len(upper) >= 2 and cross(Q[upper[-2]], Q[upper[-1]], Q[i]) <= 0:
            upper.pop()
        upper.append(int(i))
    return lower[:-1] + upper[:-1]


def hull_radii(Q, c):
    """For 2D points Q round a centre c inside their hull: the distance from c
    to the hull along the ray through each point (>= the point's own distance)."""
    d = Q - c
    r = np.linalg.norm(d, axis=1)
    if len(Q) < 3:
        return r
    h = convex_hull_2d(Q)
    A_, B_ = Q[h], Q[np.roll(h, -1)]
    u = d / np.maximum(r, 1e-12)[:, None]
    E = B_ - A_                                     # (m, 2)
    AC = A_ - c                                     # (m, 2)
    # Solve c + t u = A + s E for every (point, edge): t = cross(AC, E) / cross(u, E).
    den = u[:, None, 0] * E[None, :, 1] - u[:, None, 1] * E[None, :, 0]
    tn = AC[None, :, 0] * E[None, :, 1] - AC[None, :, 1] * E[None, :, 0]
    sn = AC[None, :, 0] * u[:, None, 1] - AC[None, :, 1] * u[:, None, 0]
    with np.errstate(divide="ignore", invalid="ignore"):
        t = tn / den
        s_ = sn / den
    ok = (np.abs(den) > 1e-12) & (s_ >= -1e-6) & (s_ <= 1 + 1e-6) & (t > 0)
    t = np.where(ok, t, 0.0).max(1)
    return np.maximum(t, r)


def upper_hull_1d(x, y):
    """The upper convex hull of the points (x, y) (x increasing), evaluated at x."""
    pts = []
    for i in range(len(x)):
        while len(pts) >= 2:
            a, b_ = pts[-2], pts[-1]
            if (x[b_] - x[a]) * (y[i] - y[a]) - (y[b_] - y[a]) * (x[i] - x[a]) >= 0:
                pts.pop()
            else:
                break
        pts.append(i)
    return np.interp(x, x[pts], y[pts])


# --- Small parametric meshes ---------------------------------------------------------

def tube_mesh(n_path, sides, closed_ring=True, caps=True):
    """Faces of a tube with n_path rings of `sides` vertices (ring-major), plus cap fans."""
    F = []
    for i in range(n_path - 1):
        for j in range(sides):
            a, b_ = i * sides + j, i * sides + (j + 1) % sides
            F.append([a, b_, b_ + sides, a + sides])
    extra = 0
    if caps:
        c0, c1 = n_path * sides, n_path * sides + 1
        extra = 2
        for j in range(sides):
            F.append([c0, (j + 1) % sides, j])
            o = (n_path - 1) * sides
            F.append([c1, o + j, o + (j + 1) % sides])
    return F, extra


def tube_points(P, radii, sides, up=None, flat=1.0):
    """Ring vertices swept along polyline P (n, 3); returns (n*sides (+2 caps), 3)."""
    P = np.asarray(P, float)
    n = len(P)
    r = np.broadcast_to(np.asarray(radii, float), (n,))
    tang = np.zeros_like(P)
    tang[1:-1] = P[2:] - P[:-2]
    tang[0] = P[1] - P[0]
    tang[-1] = P[-1] - P[-2]
    tang = unit(tang)
    ref = np.array([0.0, 0.0, 1.0]) if up is None else np.asarray(up, float)
    out = []
    for i in range(n):
        a = unit(np.cross(tang[i], ref) if abs(tang[i] @ ref) < 0.97 else np.cross(tang[i], [1.0, 0, 0]))
        bb = np.cross(tang[i], a)
        for j in range(sides):
            ang = 2 * math.pi * j / sides
            out.append(P[i] + (a * math.cos(ang) * flat + bb * math.sin(ang)) * r[i])
    out.append(P[0])
    out.append(P[-1])
    return np.array(out)


def ellipsoid_mesh(rings=6, sides=10):
    """Unit sphere (rings+1 rows incl. poles collapsed into single verts) -> (V, quads/tris)."""
    V = [(0.0, 1.0, 0.0)]
    for i in range(1, rings):
        ph = math.pi * i / rings
        for j in range(sides):
            th = 2 * math.pi * j / sides
            V.append((math.sin(ph) * math.cos(th), math.cos(ph), math.sin(ph) * math.sin(th)))
    V.append((0.0, -1.0, 0.0))
    V = np.array(V)
    F = []
    for j in range(sides):
        F.append([0, 1 + (j + 1) % sides, 1 + j])
    for i in range(rings - 2):
        for j in range(sides):
            a = 1 + i * sides + j
            b_ = 1 + i * sides + (j + 1) % sides
            F.append([a, b_, b_ + sides, a + sides])
    last = len(V) - 1
    o = 1 + (rings - 2) * sides
    for j in range(sides):
        F.append([last, o + j, o + (j + 1) % sides])
    return V, F


def frame_at(frame, i, j=None):
    """A local frame at skin vertex i: (position, normal, up-ish tangent, side tangent)."""
    p = frame.S[i]
    n = frame.N[i]
    up = np.array([0.0, 1.0, 0.0]) - n * n[1]
    up = unit(up)
    side = np.cross(up, n)
    return p, n, up, side


def surface_point(ctx, x, y, front=True, kinds=("torso", "top")):
    """The skin vertex nearest (x, y) on the front (or back) of the torso, base pose."""
    P = ctx.P0
    ok = np.isin(ctx.kind, kinds) & ((P[:, 2] > 0) if front else (P[:, 2] < 0))
    d = (P[:, 0] - x) ** 2 + (P[:, 1] - y) ** 2
    d[~ok] = 1e9
    return int(np.argmin(d))


class Anchor:
    """A point fixed on the skin surface: barycentric on a skin triangle
    (found on the base person) plus an offset along the normal."""

    def __init__(self, ctx, p, off=0.0, kinds=None):
        P = ctx.P0
        ok = np.ones(len(P), bool) if kinds is None else np.isin(ctx.kind, kinds)
        d = np.linalg.norm(P - p, axis=1)
        d[~ok] = 1e9
        v = int(np.argmin(d))
        # Best triangle among the faces round v.
        best = None
        for f in ctx.faces:
            if v not in f:
                continue
            tris = [(f[0], f[i], f[i + 1]) for i in range(1, len(f) - 1)]
            for tri in tris:
                w = _bary(P[list(tri)], p)
                err = np.sum(np.minimum(w, 0) ** 2)
                if best is None or err < best[0]:
                    best = (err, tri, np.clip(w, 0, 1) / max(np.clip(w, 0, 1).sum(), 1e-9))
        self.idx = np.array(best[1])
        self.w = best[2]
        self.off = off

    def at(self, frame):
        p = self.w @ frame.S[self.idx]
        n = unit(self.w @ frame.N[self.idx])
        return p + n * self.off, n


def _bary(T, p):
    a, b_, c = T
    v0, v1, v2 = b_ - a, c - a, p - a
    d00, d01, d11 = v0 @ v0, v0 @ v1, v1 @ v1
    d20, d21 = v2 @ v0, v2 @ v1
    den = d00 * d11 - d01 * d01
    if abs(den) < 1e-14:
        return np.array([1.0, 0, 0])
    v = (d11 * d20 - d01 * d21) / den
    w = (d00 * d21 - d01 * d20) / den
    return np.array([1 - v - w, v, w])


def shift(faces, off):
    """Polygons (any sizes) with every index moved by off."""
    off = int(off)
    return [[int(v) + off for v in f] for f in faces]

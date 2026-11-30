"""Shape-preserving decimation of morphing pieces (people.py).

Every piece is evaluated on the base person and on every morph target's frame,
so a decimation that keeps a *subset* of the original vertices keeps every
morph target, skin weight, normal and uv of the kept vertices exactly: only the
triangles change. `decimate` is quadric half-edge collapse (Garland-Heckbert,
the removed vertex moving onto a neighbour) with:

* one quadric per frame and the cost the worst over the frames, so a collapse
  that is harmless on the base person but folds a face target or a heavy body
  is refused (and flips are checked on the most displaced frames too);
* area-normalised costs (an RMS distance in metres) scaled per vertex by an
  importance, so the budget goes where the eye goes (the face, the chest and
  collars) and the legs and feet give way first;
* feature lines (open boundaries, uv seams, material and skin-chunk borders,
  creases sharper than 60 degrees such as hem rims and collar edges)
  kept: a vertex on one may only slide along it, corners and junctions stay,
  and boundary planes hold the line's shape; uvs follow the kept vertex in the
  removed vertex's own chart (wedges);
* the link condition, no flipped or sliver triangles.

`sag_offsets` lifts a decimated garment back over its original surface (its
chords would otherwise sink toward the body), `surface_distance` measures the
result (both ways, sampled), `bake_decal`
turns dropped detail geometry (laces, prints, pockets) into atlas relief,
occlusion and ink on the piece under it.
"""
import heapq
import math

import numpy as np


def _plane_quadrics(P, T):
    """Area-weighted plane quadrics of triangles over frames: P (F, n, 3), T (m, 3)
    -> (F, m, 4, 4) and the base areas (m,)."""
    a, b, c = P[:, T[:, 0]], P[:, T[:, 1]], P[:, T[:, 2]]
    n = np.cross(b - a, c - a)
    ln = np.linalg.norm(n, axis=2)
    area = 0.5 * ln
    nu = n / np.maximum(ln, 1e-15)[..., None]
    d = -np.einsum("fmi,fmi->fm", nu, a)
    p = np.concatenate([nu, d[..., None]], 2)
    K = area[..., None, None] * p[..., :, None] * p[..., None, :]
    return K, area[0]


def _edge_quadric(P, a, b, t_third, weight):
    """Quadrics (F, 4, 4) of the plane through edge a-b perpendicular to its triangle."""
    e = P[:, b] - P[:, a]
    tn = np.cross(e, P[:, t_third] - P[:, a])
    n = np.cross(e, tn)
    ln = np.linalg.norm(n, axis=1)
    nu = n / np.maximum(ln, 1e-15)[:, None]
    d = -np.einsum("fi,fi->f", nu, P[:, a])
    p = np.concatenate([nu, d[:, None]], 1)
    el = np.linalg.norm(e, axis=1)
    w = weight * el[:, None, None] ** 2
    return w * p[:, :, None] * p[:, None, :]


def _tri_normals(P, T):
    a, b, c = P[..., T[:, 0], :], P[..., T[:, 1], :], P[..., T[:, 2], :]
    return np.cross(b - a, c - a)


def _quality(P, T):
    """4 sqrt3 area / sum of squared edges (1 equilateral, 0 degenerate), base frame."""
    a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
    ar = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)
    s = np.sum((b - a) ** 2, 1) + np.sum((c - b) ** 2, 1) + np.sum((a - c) ** 2, 1)
    return 4 * math.sqrt(3) * ar / np.maximum(s, 1e-20)


def decimate(Ps, T, U=None, labels=None, target=None, imp=None, lock=None, max_err=np.inf, lock_boundary=False,
             corner_cos=-0.5, crease_cos=0.5, check_frames=6, normals=None, normal_weight=0.6, boundary_weight=1.0, min_quality=0.12, verbose=None):
    """Collapse to `target` triangles (or until the next collapse would cost more
    than max_err). Ps: (F, n, 3) frames, frame 0 the base. T (m, 3) triangles,
    U (m, 3, 2) corner uvs or None, labels (m,) ints (material, chunk...).
    imp (n,) cost multipliers, lock (n,) bool vertices that must stay.
    normals (n, 3) the shading normals the kept vertices carry (base): a
    collapse between vertices whose normals disagree costs more, and no new
    triangle may face far from its corners' normals (the shading would smear).
    Returns (T', U', labels', kept vertex mask, last cost)."""
    Ps = np.asarray(Ps, float)
    if Ps.ndim == 2:
        Ps = Ps[None]
    F, n, _ = Ps.shape
    T = np.array(T, np.int64)
    m = len(T)
    U = np.zeros((m, 3, 2)) if U is None else np.array(U, float)
    labels = np.zeros(m, np.int64) if labels is None else np.asarray(labels, np.int64)
    imp = np.ones(n) if imp is None else np.asarray(imp, float)
    lock = np.zeros(n, bool) if lock is None else np.asarray(lock, bool).copy()
    if target is None:
        target = 0
    # Frames that move this piece at all, and the few that move it most (flip checks).
    disp = np.array([np.abs(Ps[f] - Ps[0]).max() for f in range(F)])
    use = np.nonzero((disp > 2e-4) | (np.arange(F) == 0))[0]
    Ps = Ps[use]
    disp = disp[use]
    F = len(Ps)
    order = np.argsort(-disp)
    chk = [0] + [int(f) for f in order if f != 0][:check_frames]
    P0 = Ps[0]
    NV = None
    if normals is not None:
        NV = np.asarray(normals, float)
        NV = NV / np.maximum(np.linalg.norm(NV, axis=1, keepdims=True), 1e-12)

    # Drop degenerate (repeated-vertex) triangles up front.
    good = (T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 0] != T[:, 2])
    alive = good.copy()
    vt = [set() for _ in range(n)]
    for t in np.nonzero(alive)[0]:
        for v in T[t]:
            vt[v].add(int(t))
    used = np.array([len(s) > 0 for s in vt])

    # Quadrics per vertex per frame.
    Q = np.zeros((n, F, 4, 4))
    A = np.zeros(n)
    Ta = T[alive]
    for f in range(F):
        Kt, area_t = _plane_quadrics(Ps[f:f + 1], Ta)
        Kt = Kt[0].reshape(len(Ta), 16)
        Qf = np.zeros((n, 16))
        for c in range(3):
            for k in range(16):
                Qf[:, k] += np.bincount(Ta[:, c], Kt[:, k], minlength=n)
        Q[:, f] = Qf.reshape(n, 4, 4)
        if f == 0:
            for c in range(3):
                A += np.bincount(Ta[:, c], area_t, minlength=n)

    uvkey = lambda x: (round(float(x[0]), 5), round(float(x[1]), 5))

    def corner(t, v):
        r = T[t]
        return 0 if r[0] == v else (1 if r[1] == v else 2)

    def edges_of(u):
        """{w: [triangles with edge u-w]} round u."""
        out = {}
        for t in vt[u]:
            for w in T[t]:
                if w != u:
                    out.setdefault(int(w), []).append(t)
        return out

    def is_feature(u, w, ts):
        if len(ts) != 2:
            return True
        t0, t1 = ts
        if labels[t0] != labels[t1]:
            return True
        if uvkey(U[t0, corner(t0, u)]) != uvkey(U[t1, corner(t1, u)]):
            return True
        if uvkey(U[t0, corner(t0, w)]) != uvkey(U[t1, corner(t1, w)]):
            return True
        if crease_cos is not None:
            n2 = _tri_normals(P0, T[[t0, t1]])
            c = n2[0] @ n2[1] / max(np.linalg.norm(n2[0]) * np.linalg.norm(n2[1]), 1e-30)
            if c < crease_cos:
                return True
        return False

    # Feature-line constraint quadrics, from the original mesh.
    mean_area = max(float(np.mean(A[used])) if used.any() else 1e-6, 1e-12)
    for u in range(n):
        if not used[u]:
            continue
        for w, ts in edges_of(u).items():
            if w < u:
                continue
            if len(ts) > 2:
                lock[u] = lock[w] = True
                continue
            if is_feature(u, w, ts):
                if lock_boundary and len(ts) == 1:
                    lock[u] = lock[w] = True
                t = ts[0]
                third = [x for x in T[t] if x != u and x != w][0]
                Kq = _edge_quadric(Ps, u, w, third, boundary_weight)
                Q[u] += Kq
                Q[w] += Kq

    def classify(u):
        """Feature neighbours of u, or None when u may not move at all."""
        eu = edges_of(u)
        feats = []
        for w, ts in eu.items():
            if len(ts) > 2:
                return None, eu
            if is_feature(u, w, ts):
                feats.append(w)
        if not feats:
            return [], eu
        if len(feats) != 2:
            return None, eu
        a, b = feats
        d1 = P0[a] - P0[u]
        d2 = P0[b] - P0[u]
        cs = d1 @ d2 / max(np.linalg.norm(d1) * np.linalg.norm(d2), 1e-15)
        if cs > corner_cos:
            return None, eu
        return feats, eu

    def costs(u, cands):
        cands = np.asarray(cands)
        Qs = Q[u][None] + Q[cands]                          # (k, F, 4, 4)
        p = np.concatenate([Ps[:, cands].transpose(1, 0, 2), np.ones((len(cands), F, 1))], 2)
        e = np.einsum("kfi,kfij,kfj->kf", p, Qs, p).max(1)
        ar = A[u] + A[cands]
        c = np.sqrt(np.maximum(e, 0) / np.maximum(ar, 1e-15))
        if NV is not None:
            el = np.linalg.norm(P0[cands] - P0[u], axis=1)
            c = c + normal_weight * el * (1 - NV[cands] @ NV[u])
        return c * np.maximum(imp[u], imp[cands])

    def valid(u, v, eu=None):
        """The new triangles and uvs of collapsing u onto v, or None."""
        eu = eu if eu is not None else edges_of(u)
        shared = eu.get(v)
        if not shared:
            return None
        nu = set(eu)
        nv = set()
        for t in vt[v]:
            nv.update(int(x) for x in T[t])
        nv.discard(v)
        opp = set()
        for t in shared:
            opp.update(int(x) for x in T[t] if x != u and x != v)
        if (nu & nv) != opp:
            return None
        rest = [t for t in vt[u] if t not in shared]
        if not rest:
            return None
        # Wedges: v's uv in each of u's charts.
        vuv = {}
        for t in shared:
            k = (labels[t], uvkey(U[t, corner(t, u)]))
            vuv[k] = U[t, corner(t, v)]
        newT = T[rest].copy()
        newU = U[rest].copy()
        for i, t in enumerate(rest):
            c = corner(t, u)
            k = (labels[t], uvkey(U[t, c]))
            if k not in vuv:
                return None
            newT[i, c] = v
            newU[i, c] = vuv[k]
        # No flips or slivers.
        for f in chk:
            n_old = _tri_normals(Ps[f], T[rest])
            n_new = _tri_normals(Ps[f], newT)
            lo = np.linalg.norm(n_old, axis=1)
            ln = np.linalg.norm(n_new, axis=1)
            if np.any(ln < 1e-14):
                return None
            cs = np.einsum("ij,ij->i", n_old, n_new) / np.maximum(lo * ln, 1e-30)
            if np.any(cs < 0.2):
                return None
        if NV is not None:
            def cone(TT):
                fn = _tri_normals(P0, TT)
                fn = fn / np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-30)
                return min(float(np.einsum("ij,ij->i", NV[TT[:, c]], fn).min()) for c in range(3))
            if cone(newT) < min(0.35, cone(T[rest]) - 0.05):
                return None
        q_old = _quality(P0, T[rest]).min()
        q_new = _quality(P0, newT).min()
        if q_new < min(min_quality, 0.5 * q_old):
            return None
        return rest, newT, newU, shared

    ver = np.zeros(n, np.int64)
    heap = []

    def push(u):
        if lock[u] or not vt[u]:
            return
        feats, eu = classify(u)
        if feats is None:
            return
        cands = feats if feats else list(eu)
        if not cands:
            return
        cs = costs(u, cands)
        for k in np.argsort(cs):
            v = int(cands[k])
            if valid(u, v, eu) is not None:
                heapq.heappush(heap, (float(cs[k]), u, v, int(ver[u])))
                return

    for u in range(n):
        if used[u]:
            push(u)
    count = int(alive.sum())
    last = 0.0
    while heap and count > target:
        cost, u, v, vv = heapq.heappop(heap)
        if vv != ver[u] or not vt[u]:
            continue
        if cost > max_err:
            heapq.heappush(heap, (cost, u, v, vv))
            break
        res = valid(u, v)
        if res is None:
            ver[u] += 1
            push(u)
            continue
        rest, newT, newU, shared = res
        last = cost
        for t in shared:
            alive[t] = False
            for x in T[t]:
                vt[x].discard(t)
        for i, t in enumerate(rest):
            T[t] = newT[i]
            U[t] = newU[i]
            vt[v].add(t)
        vt[u] = set()
        Q[v] += Q[u]
        A[v] += A[u]
        count -= len(shared)
        ring = {v}
        for t in vt[v]:
            ring.update(int(x) for x in T[t])
        for x in ring:
            ver[x] += 1
        for x in ring:
            push(x)
    keep = np.zeros(n, bool)
    keep[np.unique(T[alive])] = True
    if verbose:
        print(f"    {verbose}: {int(good.sum())} -> {count} triangles, last cost {last * 1000:.2f} mm")
    return T[alive], U[alive], labels[alive], keep, last


# --- Measuring ---------------------------------------------------------------------------

def _sample(P, T, per_m2=4e5, rng=None, cap=60000):
    rng = rng or np.random.default_rng(3)
    a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
    ar = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)
    k = min(cap, max(200, int(ar.sum() * per_m2)))
    if ar.sum() <= 0:
        return a
    t = rng.choice(len(T), k, p=ar / ar.sum())
    r1, r2 = rng.random(k), rng.random(k)
    s = np.sqrt(r1)
    w = np.stack([1 - s, s * (1 - r2), s * r2], 1)
    pts = w[:, :1] * a[t] + w[:, 1:2] * b[t] + w[:, 2:] * c[t]
    return np.vstack([pts, P[np.unique(T)]])


def surface_distance(PA, TA, PB, TB, region=None):
    """Distances from samples of surface A to surface B and back (metres).
    Returns dict(mean, p95, max) over both directions; with `region`
    (a function of points -> bool), only samples it accepts."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree

    def one(P1, T1, P2, T2):
        tree = BVHTree.FromPolygons([Vector(v) for v in P2], [tuple(map(int, t)) for t in T2], epsilon=0.0)
        S = _sample(P1, T1)
        if region is not None:
            S = S[region(S)]
        d = np.zeros(len(S))
        for i, p in enumerate(S):
            hit = tree.find_nearest(Vector(p))
            d[i] = hit[3] if hit[0] is not None else 0.0
        return d
    d = np.concatenate([one(PA, TA, PB, TB), one(PB, TB, PA, TA)])
    if not len(d):
        return dict(mean=0.0, p95=0.0, max=0.0)
    return dict(mean=float(d.mean()), p95=float(np.percentile(d, 95)), max=float(d.max()))


# --- Detail geometry into the atlas -----------------------------------------------------

def bake_decal(V, T, ink=0.8, relief=0.0008, reach=0.012, ao=0.75, base=None):
    """An atlas detail function (people.py's `detail`) painting a dropped mesh
    (V, T in the base pose) onto the surface under it: ink and raised relief
    where a ray along the surface normal meets it (within `reach`), occlusion
    in a soft ring round it. Chains onto `base` (another detail function)."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons([Vector(v) for v in V], [tuple(map(int, t)) for t in T], epsilon=0.0)

    def fn(P, N):
        if base is not None:
            res = list(base(P, N))
        else:
            res = [np.zeros(len(P)), np.zeros(len(P)), np.zeros(len(P))]
        h, red, ik = res[0], res[1], res[2]
        occ = res[3] if len(res) > 3 else np.ones(len(P))
        cov = np.zeros(len(P))
        near = np.full(len(P), 1e9)
        for i in range(len(P)):
            p = Vector(P[i])
            hit = False
            for s in (1.0, -1.0):
                o = Vector(P[i] - s * N[i] * 0.002)
                loc, _n, _f, d = tree.ray_cast(o, Vector(s * N[i]), reach)
                if loc is not None:
                    hit = True
                    break
            if hit:
                cov[i] = 1.0
            else:
                nf = tree.find_nearest(p, 0.006)
                if nf[0] is not None:
                    near[i] = nf[3]
        ring = np.exp(-(np.minimum(near, 0.01) / 0.0025) ** 2) * (cov == 0)
        h = h + relief * cov
        ik = np.maximum(ik, ink * cov)
        occ = occ * (1 - (1 - ao) * ring)
        return h, red, ik, occ
    return fn


def sag_offsets(P, N, T_full, T_dec, limit=0.008):
    """Outward offsets (n,) along the vertex normals N that bring a decimated
    surface back over its original: a chord across a convex stretch dips under
    the vertices it dropped, which on a garment would let the body show
    through. Each dropped vertex left outside the decimated surface by d asks
    the three corners of the triangle under it for the least offsets that lift
    that point by d; a corner takes the largest it is asked."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    P = np.asarray(P, float)
    tree = BVHTree.FromPolygons([Vector(v) for v in P], [tuple(map(int, t)) for t in T_dec], epsilon=0.0)
    kept = np.zeros(len(P), bool)
    kept[np.unique(T_dec)] = True
    dropped = np.setdiff1d(np.unique(T_full), np.nonzero(kept)[0])
    off = np.zeros(len(P))
    for v in dropped:
        loc, nrm, fi, _d = tree.find_nearest(Vector(P[v]))
        if loc is None:
            continue
        t = T_dec[fi]
        a, b, c = P[t]
        n = np.cross(b - a, c - a)
        ln = np.linalg.norm(n)
        if ln < 1e-14:
            continue
        n /= ln
        loc = np.asarray(loc)
        d = (P[v] - loc) @ n
        if d <= 0 or d > limit:
            continue
        w = np.clip(_bary3(a, b, c, loc), 0, 1)
        w = w / max(w.sum(), 1e-9)
        for i in range(3):
            # Along the corner's own normal, which may lean off the face's.
            lift = max(N[t[i]] @ n, 0.3)
            o = d * w[i] / max(np.sum(w ** 2), 1e-9) / lift
            off[t[i]] = max(off[t[i]], min(o, limit))
    return off


def _bary3(a, b, c, p):
    v0, v1, v2 = b - a, c - a, p - a
    d00, d01, d11 = v0 @ v0, v0 @ v1, v1 @ v1
    d20, d21 = v2 @ v0, v2 @ v1
    den = d00 * d11 - d01 * d01
    if abs(den) < 1e-20:
        return np.array([1.0, 0, 0])
    y = (d11 * d20 - d01 * d21) / den
    z = (d00 * d21 - d01 * d20) / den
    return np.array([1 - y - z, y, z])

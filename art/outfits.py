"""Hair, hats and accessories on the welded skin.

Hair is a scalp cap, a shell offset from the scalp faces of the head mesh
(so it inherits every face and body target) hemmed just inside the hairline,
plus hair cards groomed over it (haircards.py, `hair_<style>#cards`). A bun,
a ponytail's tie and dreadlocks are geometry that follows the skull through
an affine fit of skull vertices per frame (`Fit`), so a longer or wider skull
carries them along; hanging locks are kept clear of the neck and shoulders of
the frame they are evaluated on.

Hats are shells over the cranium (cap, towel) or fitted shapes (salakot,
brims). Accessories are built per frame from skin landmarks: glasses from
the eyes and the roots of the ears, earrings from the ear lobes, a necktie
down the front of the chest, and so on.
"""
import math

import numpy as np

import anatomy as A
import bodymesh as BM
import meshkit as MK
from garments import Garment, Part, Shell, cached, extend, flare_out, hem, smooth, unit, merge_parts


def pieces(ctx, only=None):
    import garments as G
    out = []
    for s in G.HAIR:
        if only and "hair_" + s not in only:
            continue
        for p in hair(ctx, s):
            p.kind = "hair" if "#" not in p.name else None
            out.append(p)
    for s in G.HATS:
        if only and "hat_" + s not in only:
            continue
        for p in hat(ctx, s):
            p.kind = "cloth" if not p.name.endswith("#noink") else None
            out.append(p)
    for s in G.ACCESSORIES:
        if only and "acc_" + s not in only:
            continue
        for p in accessory(ctx, s):
            orient_components(p, ctx)
            p.kind = "cloth" if (not p.name.endswith("#noink") and s in ("towel", "belt", "crossbody", "lanyard",
                                                                          "necktie")) else None
            out.append(p)
    return out


# --- Fitting -------------------------------------------------------------------------

class Fit:
    """An affine map from the base person to a frame, least-squares over a set
    of skin vertices (the skull, say): shapes built on the base person ride it."""

    def __init__(self, ctx, ids):
        self.ids = np.asarray(ids)
        X = np.hstack([ctx.P0[self.ids], np.ones((len(self.ids), 1))])
        self.pinv = np.linalg.pinv(X)
        self._cache = {}

    def A(self, frame):
        k = id(frame)
        if k not in self._cache:
            self._cache[k] = self.pinv @ frame.S[self.ids]
        return self._cache[k]

    def apply(self, frame, V):
        V = np.atleast_2d(V)
        return np.hstack([V, np.ones((len(V), 1))]) @ self.A(frame)


def skull_fit(ctx):
    Q = ctx.Q
    ids = np.nonzero((ctx.kind == "head") & (Q[:, 1] > -0.01) & (Q[:, 2] < 0.06) & (np.abs(ctx.head_tag) < 6))[0]
    return Fit(ctx, ids)


def orient_components(part, ctx, a0=0, a1=None):
    """Wind each connected group of faces (a0..a1) outward: flip a group whose
    signed volume about its own centre is negative (base pose)."""
    a1 = len(part.faces) if a1 is None else a1
    P = part.eval(ctx.base)
    parent = {}

    def find(x):
        while parent.setdefault(x, x) != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x
    for fi in range(a0, a1):
        f = part.faces[fi]
        for v in f[1:]:
            ra, rb = find(f[0]), find(v)
            if ra != rb:
                parent[ra] = rb
    groups = {}
    for fi in range(a0, a1):
        groups.setdefault(find(part.faces[fi][0]), []).append(fi)
    for fis in groups.values():
        vs = np.unique(np.concatenate([np.asarray(part.faces[i]) for i in fis]))
        c = P[vs].mean(0)
        vol = 0.0
        for i in fis:
            q = P[part.faces[i]] - c
            for j in range(1, len(q) - 1):
                vol += q[0] @ np.cross(q[j], q[j + 1])
        if vol < 0:
            for i in fis:
                part.faces[i] = part.faces[i][::-1]


def fitted(part, fit, V, faces, mat=None, rigid="head", closed=True, ctx=None):
    """Add base-pose geometry V (faces) that rides `fit`."""
    V = np.asarray(V, float)
    if closed:
        F = [list(f) for f in faces]
        c = V.mean(0)
        vol = sum((V[f[0]] - c) @ np.cross(V[f[j]] - c, V[f[j + 1]] - c) for f in F for j in range(1, len(f) - 1))
        if vol < 0:
            faces = [f[::-1] for f in F]

    def place(frame, P, Nn, V=V):
        return fit.apply(frame, V), np.zeros_like(V)
    ids = part.block(len(V), place, [([int(fit.ids[0])], [1.0])] * len(V))
    part.add_faces(MK.shift(faces, ids[0]), mat)
    if rigid:
        part.rigid = rigid
    return ids


def push_clear(P, frame, ids, margin):
    """Move points out of the skin (vertices `ids`) to at least `margin` above it."""
    S = frame.S[ids]
    N = frame.N[ids]
    out = P.copy()
    for _ in range(2):
        d2 = ((out[:, None, :] - S[None]) ** 2).sum(2)
        k = np.argsort(d2, axis=1)[:, :4]
        n = unit(N[k].mean(1))
        s = S[k].mean(1)
        h = np.einsum("ij,ij->i", out - s, n)
        push = np.maximum(margin - h, 0)
        out += n * push[:, None]
    return out


# --- Hair ------------------------------------------------------------------------------

def hairline(Q, front=0.05, nape=-0.085, temple=-0.01, ears=True):
    """1 where head-local points are under the hair (characters.hairline)."""
    hx, hy, hz = Q[:, 0], Q[:, 1], Q[:, 2]
    line = np.interp(hz, [-0.12, -0.04, 0.0, 0.045, 0.08], [nape, nape + 0.02, temple, front - 0.01, front])
    line = line + 0.018 * smooth(0.03, 0.075, np.abs(hx)) * smooth(0.02, 0.07, hz)
    ok = hy > line
    if ears:
        for s in (1, -1):
            ear = np.sqrt((hx - s * 0.088) ** 2 + (hy + 0.012) ** 2 * 0.7 + (hz + 0.008) ** 2)
            ok &= ear > 0.036
    ok &= ~((hz > 0.068) & (hy < 0.05))
    return ok


def chain_where(loop, keep):
    """The longest contiguous run of a closed loop where keep(i) holds (in loop order)."""
    n = len(loop)
    flags = [bool(keep(v)) for v in loop]
    if all(flags):
        return list(loop)
    start = flags.index(False)
    best, cur = [], []
    for i in range(1, n + 1):
        j = (start + i) % n
        if flags[j]:
            cur.append(loop[j])
        else:
            if len(cur) > len(best):
                best = cur
            cur = []
    if len(cur) > len(best):
        best = cur
    return best


def hair(ctx, style):
    """The scalp cap `hair_<style>` (a shell over the scalp faces, hemmed at the
    hairline, carrying strand relief in the atlas) and, for most styles, its
    hair cards `hair_<style>#cards` (haircards.py). The cap is thin where cards
    give the volume; a bun, a ponytail's tie and dreadlocks are geometry."""
    import haircards as HC
    Q = ctx.Q
    p = Garment("hair_" + style, "hair")
    head = ctx.kind == "head"
    fit = skull_fit(ctx)
    hz, hy = Q[:, 2], Q[:, 1]
    top = smooth(-0.02, 0.09, hy)
    if style == "buzz":
        mask = hairline(Q, front=0.055, nape=-0.07)
        t = 0.0018 + 0.0008 * top
    elif style == "high_tight":
        # High and tight: the sides and back clipped to the skin, hair on top.
        mask = hairline(Q, front=0.055, nape=-0.06) & (hy > 0.028 + 0.06 * smooth(0.0, -0.08, hz))
        t = 0.0014 + 0.0016 * smooth(0.04, 0.1, hy)
    elif style in ("short", "spiky", "messy"):
        mask = hairline(Q, front=0.052)
        t = 0.0014 + 0.0012 * top
    elif style == "bald":
        mask = hairline(Q, front=0.2, nape=-0.075, temple=-0.025) & (hy < 0.03 - 0.3 * np.maximum(hz + 0.01, 0)) & (hz < 0.02)
        t = 0.0014 + 0.0008 * smooth(0.0, -0.08, hz)
    elif style == "dreads":
        mask = hairline(Q, front=0.05)
        t = 0.004 + 0.004 * top
    else:
        mask = hairline(Q, front=0.05)
        t = 0.0018 + 0.0012 * top
    if style in ("short", "spiky", "messy", "long", "bob", "styled"):
        # Hairline wisps (cards) make the edge: the cap stops short of it.
        front = 0.052 if style in ("short", "spiky", "messy") else 0.05
        mask = mask & (HC.margin(Q, front=front) > HC.SHELL_INSET)
    mask = mask & head & (np.abs(ctx.head_tag) < 6)
    # Hair thins toward the hairline instead of ending in a step.
    line = np.interp(hz, [-0.12, -0.04, 0.0, 0.045, 0.08], [-0.085, -0.065, -0.01, 0.04, 0.05])
    margin = hy - line
    t = t * (0.3 + 0.7 * smooth(0.0, 0.03, margin))

    def ok(ids):
        return mask[ids]
    fids = ctx.faces_where(ok)
    shell = Shell(p, ctx, fids, lambda sv: t[sv], smooth_boundary=4)
    p.covers = set(shell.inner_faces)
    p.shells = [shell]
    p.refresh(ctx)
    par = shell.parent
    loop = max(shell.loops, key=len)
    if style not in ("short", "spiky", "messy", "long", "bob", "styled"):
        hem(p, loop, par, depth=0.0025, lip=0.0004, tuck=0.0015)
    # (Under cards the cap just thins out at its edge: a hem would draw a line.)
    p.refresh(ctx)
    cached(p)
    out = [p]
    if style == "bun":
        V, F = MK.ellipsoid_mesh(7, 12)
        c = ctx.hc + HC.BUN_CENTRE * ctx.hk
        fitted(p, fit, c + V * HC.BUN_RADII * ctx.hk, F)
        band = torus(ctx.hc + (HC.GATHER_BUN + np.array([0, -0.004, -0.006])) * ctx.hk, 0.019 * ctx.hk,
                     0.0055 * ctx.hk, tilt=-0.6)
        fitted(p, fit, band[0], band[1], mat="accent")
    if style == "ponytail":
        tie = torus(ctx.hc + (HC.GATHER_PONY + np.array([0, -0.006, -0.012])) * ctx.hk, 0.015 * ctx.hk,
                    0.0055 * ctx.hk, tilt=-1.2)
        fitted(p, fit, tie[0], tie[1], mat="accent")
    if style == "dreads":
        dreads(p, ctx, fit, shell)
    if style in ("buzz", "bald", "high_tight"):
        p.detail = stubble(ctx, 0.8 if style == "bald" else 1.0)
    p.rigid = "head"
    cards = HC.groom(ctx, style, fit)
    if cards is not None:
        out.append(cards)
    return out


def stubble(ctx, strength=1.0):
    """Atlas relief for close-cropped hair: a fine stipple of hair ends over
    short strokes running down and back from the crown."""
    import bake
    crown = ctx.hc + np.array([0.0, 0.1, -0.04]) * ctx.hk

    def fn(P, N):
        d = P - crown
        az = np.arctan2(d[:, 0], d[:, 2])
        fall = np.hypot(d[:, 0], d[:, 2]) - d[:, 1] * 0.6
        strokes = np.sin(az * 260 + 3 * bake._noise(P, 0.01, 5)) * np.sin(fall * 900)
        dots = bake._noise(P, 0.0016, 9)
        h = strength * (0.00012 * dots + 0.00007 * strokes + 0.0001 * bake._noise(P, 0.02, 4))
        return h, np.zeros(len(P)), np.zeros(len(P))
    return fn


def torus(c, R, r, tilt=0.0, n=16, m=6):
    V, F = [], []
    rot = A_rot_x(tilt)
    for i in range(n):
        a = 2 * math.pi * i / n
        for j in range(m):
            b_ = 2 * math.pi * j / m
            p = np.array([(R + r * math.cos(b_)) * math.cos(a), r * math.sin(b_), (R + r * math.cos(b_)) * math.sin(a)])
            V.append(c + rot @ p)
    for i in range(n):
        for j in range(m):
            a, b_ = i * m + j, i * m + (j + 1) % m
            c2, d = ((i + 1) % n) * m + (j + 1) % m, ((i + 1) % n) * m + j
            F.append([a, b_, c2, d])
    return np.array(V), F


def A_rot_x(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def orient_tube(p, ctx, a0, a1):
    """Wind a closed tube outward."""
    orient_components(p, ctx, a0, a1)


def dreads(p, ctx, fit, shell):
    """Locks from roots over the scalp (haircards.dread_guides), lumpy tubes
    tapering to their ends, riding the skull's fit and kept clear of the neck
    and shoulders."""
    import haircards as HC
    body = np.nonzero(np.isin(ctx.kind, ["head", "torso", "top", "arm"]))[0]
    sides = 5
    for C, r, ph in HC.dread_guides(ctx):
        npts = len(C)
        t = np.linspace(0, 1, npts)
        radii = r * (1.0 - 0.35 * t ** 1.5) * (1 + 0.2 * np.sin(t * 29 + ph))
        radii[0] *= 0.8
        radii[-1] *= 0.55

        def place(frame, P, Nn, C=C, radii=radii):
            pts = fit.apply(frame, C)
            pts[3:] = push_clear(pts[3:], frame, body, 0.012)
            V = MK.tube_points(pts, radii, sides, up=np.array([0, 0, 1.0]))
            return V, np.zeros_like(V)
        ids = p.block(npts * sides + 2, place, [([int(fit.ids[0])], [1.0])] * (npts * sides + 2))
        F, _ = MK.tube_mesh(npts, sides)
        a0 = len(p.faces)
        p.add_faces(MK.shift(F, ids[0]))
        orient_tube(p, ctx, a0, len(p.faces))


# --- Hats -----------------------------------------------------------------------------

# --- Baseball cap -------------------------------------------------------------------

CAP_COLS = 24              # round the crown (four per panel)
CAP_FRONT = 5              # crown columns either side of the front carrying the brim


def cap_band_y(az):
    """Head-local height of the cap's lower edge by azimuth (0 front): mid
    forehead at the front, just above the ears at the sides, above the nape."""
    return 0.03 + 0.021 * np.cos(az)


def baseball_cap(p, ctx, fit, tall=False):
    """A six-panel baseball cap, built head-local over the skull and riding the
    skull fit: a structured front rising above the forehead, a crown hugging
    the skull at the sides and back, a sweatband turned in at the edge, an
    arched stiff brim about 7 cm long with real thickness, a button on top and
    the adjustable strap across the back. Seams, eyelets, the back opening and
    the snaps are painted (clothfx.hat_detail). Returns the crown's band ids
    (base) and the skin faces it hides."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    k = ctx.hk
    c = np.asarray(ctx.hc, float)
    Q = ctx.Q
    head = (ctx.kind == "head") & (np.abs(ctx.head_tag) < 6)
    hfaces = [f for f in ctx.faces if head[f].all()]
    tris = [(f[0], f[i], f[i + 1]) for f in hfaces for i in range(1, len(f) - 1)]
    tree = BVHTree.FromPolygons([Vector(v) for v in Q], tris, epsilon=0.0)
    O = np.array([0.0, 0.0, -0.008])

    def skull(d):
        hit = tree.ray_cast(Vector(O), Vector(d), 0.3)
        if hit[0] is None:
            return 0.09
        return hit[3]

    def dirn(az, el):
        return np.array([np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el)])

    def clear(az, el):
        # Room for close-cropped hair; the front panels stand up off the brow.
        front = np.cos(az) ** 2 * (np.cos(az) > 0)
        rise = (0.012 if not tall else 0.022) * front * smooth(0.15, 0.7, el) * (1 - smooth(1.05, 1.45, el))
        return 0.008 + 0.004 * smooth(0.3, 1.2, el) + rise

    def point(az, el, extra=0.0):
        d = dirn(az, el)
        return O + d * (skull(d) + clear(az, el) + extra)

    def band_el(az):
        lo, hi = -0.9, 1.2
        for _ in range(30):
            mid = 0.5 * (lo + hi)
            if point(az, mid)[1] < cap_band_y(az):
                lo = mid
            else:
                hi = mid
        return 0.5 * (lo + hi)

    azs = np.arange(CAP_COLS) * 2 * np.pi / CAP_COLS
    el0 = np.array([band_el(a) for a in azs])
    fr = [0.0, 0.16, 0.36, 0.58, 0.8]          # of the way from the band to the top, denser low
    top_el = 1.5
    rows = [np.array([point(a, e0 + f * (top_el - e0)) for a, e0 in zip(azs, el0)]) for f in fr]
    apex = point(0.0, np.pi / 2) + np.array([0, -0.002, 0.004])
    V = list(np.vstack(rows)) + [apex]
    n = CAP_COLS
    F = []
    for r in range(len(rows) - 1):
        for i in range(n):
            j = (i + 1) % n
            F.append([r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i])
    ia = len(V) - 1
    last = (len(rows) - 1) * n
    for i in range(n):
        F.append([last + i, last + (i + 1) % n, ia])
    # Sweatband: the edge's thickness, then the band turned in and up.
    s1 = len(V)
    out_n = [unit(rows[0][i] - O) for i in range(n)]
    for i in range(n):
        V.append(rows[0][i] - out_n[i] * 0.003 + np.array([0, -0.001, 0]))
    s2 = len(V)
    for i in range(n):
        V.append(point(azs[i], el0[i] + 0.16, -0.004))
    for i in range(n):
        j = (i + 1) % n
        F.append([s1 + i, s1 + j, j, i])
        F.append([s2 + i, s2 + j, s1 + j, s1 + i])
    crown_ids = fitted(p, fit, c + np.asarray(V) * k, F, closed=False)
    # Wind the crown outward.
    Pc = c + np.asarray(V) * k
    f0 = p.faces[-len(F)]
    a, b_, cc = Pc[f0[0] - crown_ids[0]], Pc[f0[1] - crown_ids[0]], Pc[f0[2] - crown_ids[0]]
    if np.cross(b_ - a, cc - a) @ (a - (c + O * k)) < 0:
        for i in range(len(p.faces) - len(F), len(p.faces)):
            p.faces[i] = p.faces[i][::-1]

    # The brim: an arched, pitched, 4.5 mm thick bill off the front of the band.
    cols = [(-CAP_FRONT + i) % n for i in range(2 * CAP_FRONT + 1)]
    inner = np.array([rows[0][i] + np.array([0, 0.0015, 0]) for i in cols])
    phis = np.linspace(-np.pi / 2, np.pi / 2, len(cols))
    zf = rows[0][0][2]
    yf = rows[0][0][1]
    side = 0.5 * (abs(inner[0][0]) + abs(inner[-1][0]))
    zc = 0.5 * (inner[0][2] + inner[-1][2])
    ax, azl = side * 1.06, (zf + 0.072) - zc
    outer = np.stack([ax * np.sin(phis), yf - 0.016 - 0.016 * np.sin(phis) ** 2, zc + azl * np.cos(phis)], 1)
    ts = [0.0, 0.3, 0.62, 1.0]
    top = []
    for t in ts:
        row = inner + (outer - inner) * t
        # A gentle crown across the bill and a slight downward curve to its tip.
        row[:, 1] += 0.004 * t * (1 - t) * 4 * (1 - np.sin(phis) ** 2) - 0.003 * t * t
        top.append(row)
    m = len(cols)
    BV = [x for row in top for x in row] + [x + np.array([0, -0.0045, 0]) for row in top for x in row]
    nt = len(ts) * m
    BF = []
    for r in range(len(ts) - 1):
        for i in range(m - 1):
            a0, a1, b0, b1 = r * m + i, r * m + i + 1, (r + 1) * m + i, (r + 1) * m + i + 1
            BF.append([a0, b0, b1, a1])                      # top (faces up)
            BF.append([nt + a0, nt + a1, nt + b1, nt + b0])  # underside
    lt = (len(ts) - 1) * m
    for i in range(m - 1):
        BF.append([lt + i, lt + nt + i, lt + nt + i + 1, lt + i + 1])     # front edge
        BF.append([i + 1, nt + i + 1, nt + i, i])                         # back edge (under the band)
    for r in range(len(ts) - 1):
        for i in (0, m - 1):
            q = [r * m + i, (r + 1) * m + i, nt + (r + 1) * m + i, nt + r * m + i]   # faces +x
            BF.append(q if i == m - 1 else q[::-1])
    bids = fitted(p, fit, c + np.asarray(BV) * k, BF, closed=False)
    Pb = c + np.asarray(BV) * k
    fb = BF[0]
    if np.cross(Pb[fb[1]] - Pb[fb[0]], Pb[fb[2]] - Pb[fb[0]])[1] < 0:
        for i in range(len(p.faces) - len(BF), len(p.faces)):
            p.faces[i] = p.faces[i][::-1]
    # The button on top.
    Vb, Fb = MK.ellipsoid_mesh(3, 6)
    fitted(p, fit, c + (apex + np.array([0, 0.002, 0]) + Vb * np.array([0.0075, 0.0035, 0.0075])) * k, Fb)
    # The strap across the back opening, lying on the crown.
    back = [(n // 2 + d) % n for d in range(-2, 3)]
    SV = []
    for i in back:
        for f in (0.03, 0.2):
            e = el0[i] + f * (top_el - el0[i])
            SV.append(point(azs[i], e, 0.0018))
    SF = [[2 * q, 2 * q + 2, 2 * q + 3, 2 * q + 1] for q in range(len(back) - 1)]
    sids = fitted(p, fit, c + np.asarray(SV) * k, SF, mat="fixed_2b2a28_cloth", closed=False)
    Ps_ = c + np.asarray(SV) * k
    f = SF[0]
    nrm = np.cross(Ps_[f[1]] - Ps_[f[0]], Ps_[f[2]] - Ps_[f[0]])
    if nrm @ (Ps_[f[0]] - (c + O * k)) < 0:
        for i in range(len(p.faces) - len(SF), len(p.faces)):
            p.faces[i] = p.faces[i][::-1]
    # Skin it hides: head faces well inside the band.
    az_v = np.arctan2(Q[:, 0], Q[:, 2])
    inside = head & (Q[:, 1] > cap_band_y(az_v) + 0.01)
    covers = set(ctx.faces_where(lambda ids: inside[ids]))
    badge = None
    if tall:
        # A uniform cap's badge, laid on the front of the crown.
        BVs = []
        for f in (0.3, 0.62):
            for a in np.linspace(-0.42, 0.42, 6):
                e0 = band_el(a)
                BVs.append(c + point(a, e0 + f * (top_el - e0), 0.0016) * k)
        badge = (np.asarray(BVs), [[i, i + 1, i + 7, i + 6] for i in range(5)])
    p.cap = dict(apex=c + apex * k, badge=badge, back=[c + point(azs[i], el0[i] + 0.12 * (top_el - el0[i])) * k for i in back],
                 O=c + O * k)
    return covers

def hat(ctx, style):
    fit = skull_fit(ctx)
    k = ctx.hk
    c = ctx.hc
    p = Garment("hat_" + style, "accent" if style != "unit_cap" else "fixed_1c2742_cloth")
    out = [p]
    if style in ("cap", "unit_cap", "face_cap"):
        p.covers = baseball_cap(p, ctx, fit, tall=style == "unit_cap")
        p.refresh(ctx)
        if style == "face_cap":
            # Tipped down over the face for a nap: the whole cap, rotated about a
            # point above the ears and lifted clear of the brow and nose.
            base = p.eval(ctx.base)
            pivot = c + np.array([0, 0.03, -0.02]) * k
            R = A_rot_x(0.85)
            Vr = (base - pivot) @ R.T * 1.07 + pivot + np.array([0, 0.004, 0.034])
            q = Garment("hat_face_cap", "accent")
            fitted(q, fit, Vr, p.faces, closed=False)
            q.mats = list(p.mats)
            q.covers = set()
            out = [q]
            p = q
        if style == "unit_cap":
            ni = Part("hat_unit_cap#noink", "fixed_e8b830_cloth")
            Vb, Fb = p.cap["badge"]
            fitted(ni, fit, Vb, Fb, closed=False)
            orient_components(ni, ctx)
            out.append(ni)
    elif style == "salakot":
        prof = [(0.0, 0.17), (0.03, 0.165), (0.09, 0.115), (0.2, 0.035), (0.29, -0.01), (0.3, -0.022), (0.28, -0.02),
                (0.19, 0.02), (0.085, 0.09), (0.0, 0.1)]
        V, F = lathe([(r * k, h * k) for r, h in prof], 24, c + np.array([0, 0.045, 0]) * k)
        fitted(p, fit, V, F, mat="fixed_d9b36c_wood")
        V, F = MK.ellipsoid_mesh(6, 10)
        fitted(p, fit, c + np.array([0, 0.215, 0.008]) * k + V * np.array([0.022, 0.03, 0.022]) * k, F,
               mat="fixed_a8823e_wood")
        # The chin strap's ends as a thin band under the brim, at the temples.
        p.covers = set()
    elif style == "towel":
        Q = ctx.Q
        head = (ctx.kind == "head") & (np.abs(ctx.head_tag) < 6)
        mask = head & (Q[:, 1] > 0.005 + 0.4 * np.maximum(Q[:, 2] - 0.04, 0))
        fids = ctx.faces_where(lambda ids: mask[ids])
        shell = Shell(p, ctx, fids, 0.029, smooth_boundary=3)
        p.covers = set(shell.inner_faces)
        p.refresh(ctx)
        # The towel's folded edge: a fat roll round the head.
        hem(p, max(shell.loops, key=len), shell.parent, depth=0.012, lip=0.006, tuck=0.012)
        # The knot where the ends are tucked, at the back.
        V, F = MK.ellipsoid_mesh(5, 10)
        fitted(p, fit, c + np.array([0, 0.02, -0.11]) * k + V * np.array([0.03, 0.022, 0.02]) * k, F)
        p.mats = ["fixed_f2efe6_cloth"] * len(p.faces)
    p.refresh(ctx)
    if style != "face_cap":
        import clothfx
        clothfx.hat_detail(ctx, p, style)
    for q in out:
        q.rigid = "head"
    return out


def lathe(prof, sides, centre):
    V = []
    for r, h in prof:
        for j in range(sides):
            a = 2 * math.pi * j / sides
            V.append(centre + np.array([math.cos(a) * r, h, math.sin(a) * r]))
    F = []
    n = len(prof)
    for i in range(n - 1):
        for j in range(sides):
            a = i * sides + j
            b_ = i * sides + (j + 1) % sides
            F.append([a, a + sides, b_ + sides, b_])
    return np.array(V), F


def flap(c, w, h, d, tilt):
    """A rounded slab (towel flap): a box of 4 x 3 x 1 cells."""
    R = A_rot_x(tilt)
    xs, ys = np.linspace(-1, 1, 5), np.linspace(-1, 1, 4)
    V, F = [], []
    grid = {}
    for side in (1, -1):
        for i, x in enumerate(xs):
            for j, y in enumerate(ys):
                grid[side, i, j] = len(V)
                bulge = 1 - 0.3 * (x * x)
                V.append(c + R @ np.array([x * w, y * h, side * d * bulge]))
    for side in (1, -1):
        for i in range(4):
            for j in range(3):
                q = [grid[side, i, j], grid[side, i + 1, j], grid[side, i + 1, j + 1], grid[side, i, j + 1]]
                F.append(q if side > 0 else q[::-1])
    for i in range(4):
        for j in (0, 3):
            q = [grid[1, i, j], grid[-1, i, j], grid[-1, i + 1, j], grid[1, i + 1, j]]
            F.append(q if j == 0 else q[::-1])
    for j in range(3):
        for i in (0, 4):
            q = [grid[1, i, j], grid[1, i, j + 1], grid[-1, i, j + 1], grid[-1, i, j]]
            F.append(q if i == 0 else q[::-1])
    return np.array(V), F


# --- Accessories -------------------------------------------------------------------------

def torso_path(ctx, waypoints, n):
    """Skin bindings for n points along a polyline in torso (row, column)
    coordinates: each point blends the four torso vertices round it."""
    W = np.array(waypoints, float)
    seg = np.linalg.norm(np.diff(W, axis=0), axis=1)
    u = np.concatenate([[0], np.cumsum(seg)])
    out = []
    for t in np.linspace(0, u[-1], n):
        r = np.interp(t, u, W[:, 0])
        c = np.interp(t, u, W[:, 1])
        r0 = int(min(max(math.floor(r), 0), BM.NROWS - 2))
        fr = min(max(r - r0, 0.0), 1.0)
        c0 = math.floor(c)
        fc = c - c0
        ids, ws = [], []
        for dr, wr in ((0, 1 - fr), (1, fr)):
            for dc, wc in ((0, 1 - fc), (1, fc)):
                v = ctx.torso.get((r0 + dr, (c0 + dc) % BM.NT))
                if v is None:
                    continue
                ids.append(v)
                ws.append(wr * wc + 1e-6)
        ws = np.array(ws) / np.sum(ws)
        out.append((ids, list(ws)))
    return out


def path_points(frame, binds, off):
    P = np.array([np.asarray(w) @ frame.S[i] for i, w in binds])
    N = unit(np.array([np.asarray(w) @ frame.N[i] for i, w in binds]))
    return P + N * off


def eye_centres(frame):
    V = frame.eyes["eyes_white"][0]
    h = len(V) // 2
    return V[:h].mean(0), V[h:].mean(0)


def nearest(ctx, p, kinds=None, mask=None):
    d = np.linalg.norm(ctx.P0 - p, axis=1)
    if kinds is not None:
        d[~np.isin(ctx.kind, kinds)] = 1e9
    if mask is not None:
        d[~mask] = 1e9
    return int(np.argmin(d))


def tube_part(p, pts_fn, n, radius, sides, mat, bind, up=None, flat=1.0, caps=True):
    """A tube whose centreline is pts_fn(frame) (n points)."""
    def place(frame, P, Nn):
        C = pts_fn(frame, P)
        V = MK.tube_points(C, radius, sides, up=up, flat=flat)
        if not caps:
            V = V[:-2]
        return V, np.zeros_like(V)
    count = n * sides + (2 if caps else 0)
    ids = p.block(count, place, [bind] * count)
    F, _ = MK.tube_mesh(n, sides, caps=caps)
    a0 = len(p.faces)
    p.add_faces(MK.shift(F, ids[0]), mat)
    return a0, len(p.faces)


def accessory(ctx, style):
    b = ctx.b
    k = ctx.hk
    c = ctx.hc
    fit = skull_fit(ctx)
    if style in ("glasses", "aviators"):
        p = Part("acc_" + style, "fixed_2a2422_plastic" if style == "glasses" else "fixed_d4a84a_metal")
        lens_mat = "fixed_d8e4ea_glass" if style == "glasses" else "fixed_20262e_glass"
        frame_mat = p.default_mat
        ear_root = {}
        for s in (1, -1):
            ear = (ctx.kind == "head") & (ctx.head_tag == 6 * s)
            ids = np.nonzero(ear)[0]
            top = ids[np.argsort(-ctx.P0[ids, 1])[:6]]
            ear_root[s] = [int(v) for v in top]
        bridge = nearest(ctx, c + np.array([0, 0.004, 0.12]) * k, ["head"])
        rad = (np.array([0.024, 0.021, 0.004]) if style == "aviators" else np.array([0.023, 0.016, 0.004])) * k
        Vs, Fs = MK.ellipsoid_mesh(4, 12)
        for si, s in enumerate((1, -1)):
            def lens(frame, P, Nn, s=s, si=si):
                e = eye_centres(frame)[si]
                ctr = e + np.array([s * 0.002, -0.004 if style == "aviators" else 0.0, 0.022]) * k
                V = ctr + Vs * rad
                return V, np.zeros_like(V)
            ids = p.block(len(Vs), lens, [([bridge], [1.0])] * len(Vs))
            p.add_faces(MK.shift(Fs, ids[0]), lens_mat)

            def rim(frame, P, Nn, s=s, si=si):
                e = eye_centres(frame)[si]
                ctr = e + np.array([s * 0.002, -0.004 if style == "aviators" else 0.0, 0.0235]) * k
                a = np.linspace(0, 2 * math.pi, 14)
                return ctr + np.stack([np.cos(a) * rad[0] * 1.06, np.sin(a) * rad[1] * 1.08, np.zeros(14)], 1), None
            tube_part(p, lambda fr, P, rim=rim: rim(fr, P, None)[0], 14, 0.0017 * k, 4, frame_mat, ([bridge], [1.0]))

            def arm(frame, P, Nn_=None, s=s, si=si):
                e = eye_centres(frame)[si]
                ctr = e + np.array([s * 0.002, 0.0, 0.022]) * k
                start = ctr + np.array([s * rad[0], 0.004 * k, -0.004 * k])
                er = frame.S[ear_root[s]].mean(0)
                hinge = np.array([start[0] + s * 0.012 * k, start[1], start[2] - 0.012 * k])
                over = er + np.array([s * 0.004, 0.006, 0.0]) * k
                pts = [start, hinge]
                for t in np.linspace(0.25, 1.0, 4):
                    pts.append(hinge + (over - hinge) * t)
                pts.append(over + np.array([0, -0.02, -0.012]) * k)
                return np.array(pts)
            tube_part(p, arm, 7, 0.0017 * k, 4, frame_mat, ([ear_root[s][0]], [1.0]))

        def bridge_pts(frame, P):
            l, r = eye_centres(frame)
            mid = (l + r) / 2 + np.array([0, 0.006, 0.026]) * k
            return np.array([l + np.array([-0.017, 0.006, 0.026]) * k, mid, r + np.array([0.017, 0.006, 0.026]) * k])
        tube_part(p, bridge_pts, 3, 0.0018 * k, 5, frame_mat, ([bridge], [1.0]))
        p.rigid = "head"
        return [p]
    if style == "earrings":
        p = Part("acc_earrings#noink", "fixed_e8c050_metal")
        Vs, Fs = MK.ellipsoid_mesh(5, 8)
        for s in (1, -1):
            ids = np.nonzero((ctx.kind == "head") & (ctx.head_tag == 6 * s))[0]
            lobe = int(ids[np.argmin(ctx.P0[ids, 1])])

            def place(frame, P, Nn, lobe=lobe):
                q = frame.S[lobe] + frame.N[lobe] * 0.002 + np.array([0, -0.007, 0])
                V = q + Vs * 0.0055
                return V, np.zeros_like(V)
            ids2 = p.block(len(Vs), place, [([lobe], [1.0])] * len(Vs))
            p.add_faces(MK.shift(Fs, ids2[0]))
        p.rigid = "head"
        return [p]
    if style == "cigar":
        p = Part("acc_cigar", "fixed_6a4a2a_wood")
        corner = nearest(ctx, c + np.array([0.02, -0.074, 0.1]) * k, ["head"])

        def pts(frame, P):
            m = frame.S[corner]
            d = unit(np.array([0.35, -0.25, 1.0]))
            return np.array([m - np.array([0, 0, 0.01]) + d * t * 0.11 * k for t in (0.0, 0.5, 1.0)])
        tube_part(p, pts, 3, 0.008 * k, 10, "fixed_6a4a2a_wood", ([corner], [1.0]))
        Vs, Fs = MK.ellipsoid_mesh(4, 10)

        def ember(frame, P, Nn):
            m = frame.S[corner]
            d = unit(np.array([0.35, -0.25, 1.0]))
            V = m - np.array([0, 0, 0.01]) + d * 0.111 * k + Vs * np.array([0.0082, 0.0082, 0.0082]) * k
            return V, np.zeros_like(V)
        ids = p.block(len(Vs), ember, [([corner], [1.0])] * len(Vs))
        p.add_faces(MK.shift(Fs, ids[0]), "fixed_ff5a1e_plastic")
        p.rigid = "head"
        return [p]
    # Body accessories ride the torso's skin.
    neck16 = [ctx.torso[(16, kk)] for kk in range(BM.NT)]
    if style == "lanyard":
        p = Part("acc_lanyard", "accent")
        chest = nearest(ctx, np.array([0.0, b.neck_y - 0.2, 0.2]), ["torso"])
        binds = torso_path(ctx, [(11, 1.0), (14, 2.5), (16, 4.5), (16, 8), (16, 12), (16, 16), (16, 20), (16, 24),
                                 (16, 27.5), (14, 29.5), (11, 31.0)], 26)

        def pts(frame, P):
            # Over the shirt's collar and shoulders, then down to the card on the shirt's front.
            path = path_points(frame, binds, 0.017)
            q = frame.S[chest] + frame.N[chest] * card_off(frame)
            return np.vstack([q + np.array([0.006, 0.018, 0.0]), path, q + np.array([-0.006, 0.018, 0.0])])
        chest_row = int(round(float(ctx.row[chest])))

        def card_off(frame):
            import garments as G
            _y, z = G.chest_front(frame, ctx, list(range(16, max(chest_row - 1, 5), -1)))
            return max(z[-1] - frame.S[chest][2], 0.0) + 0.024
        n = len(binds) + 2
        tube_part(p, pts, n, 0.003, 5, "accent", ([chest], [1.0]), flat=0.5)
        card = Part("acc_lanyard#noink", "fixed_f6f6f2_plastic")
        box(card, ctx, chest, 0.03, 0.042, 0.003, -0.015, card_off, "fixed_f6f6f2_plastic", hang=True)
        box(card, ctx, chest, 0.02, 0.014, 0.0015, -0.008, lambda fr: card_off(fr) + 0.0035, "fixed_3a6ad8_plastic",
            hang=True)
        return [p, card]
    if style == "necktie":
        p = Part("acc_necktie", "accent")
        import garments as G
        rows = list(range(16, 5, -1))
        col = [ctx.torso[(r, 0)] for r in rows]

        def pts(frame, P):
            # The tie hangs on the shirt: across the chest's furthest-forward
            # point and straight down from it, clear of a draped shirt.
            C = frame.S[col].copy()
            y, z = G.chest_front(frame, ctx, rows)
            C[:, 0] = 0.0
            C[1:, 2] = z[1:] + 0.0135
            C[0, 2] = max(C[0, 2] + frame.N[col[0]][2] * 0.02, C[1, 2] - 0.004)
            C[-1, 1] += 0.02
            return C
        # Narrow under the knot, widening to the blade and its point.
        w = np.r_[0.009, np.linspace(0.011, 0.027, len(col) - 2), 0.004]
        tube_part(p, pts, len(col), w, 4, "accent", ([col[0]], [1.0]), up=np.array([1.0, 0, 0]), flat=0.15)
        Vs, Fs = MK.ellipsoid_mesh(5, 8)

        def knot(frame, P, Nn):
            C = pts(frame, P)
            q = C[0] + np.array([0.0, -0.002, 0.002])
            # A four-in-hand knot: a tapered wedge, wider at the top.
            V = q + Vs * np.array([0.015, 0.019, 0.008])
            V[:, 0] *= 1 + 0.35 * np.clip((V[:, 1] - q[1]) / 0.019, -1, 1)
            return V, np.zeros_like(V)
        ids = p.block(len(Vs), knot, [([col[0]], [1.0])] * len(Vs))
        p.add_faces(MK.shift(Fs, ids[0]))
        return [p]
    if style == "towel":
        # Slung over the right shoulder, hanging front and back.
        p = Part("acc_towel", "fixed_f4f2ec_cloth")
        binds = torso_path(ctx, [(7.5, -2.5), (11, -3.5), (14, -4.5), (16, -6), (16, -10), (14, -12), (10, -13),
                                 (6.5, -13.5)], 14)

        def pts(frame, P):
            return path_points(frame, binds, 0.03)
        tube_part(p, pts, len(binds), 0.045, 10, "fixed_f4f2ec_cloth", (binds[6][0], binds[6][1]),
                  up=np.array([1.0, 0, 0]), flat=0.18)
        return [p]
    if style == "belt":
        p = Part("acc_belt", "fixed_3a2a1e_plastic")
        lo = [ctx.torso[(3, kk)] for kk in range(BM.NT)]
        hi = [ctx.torso[(4, kk)] for kk in range(BM.NT)]
        n = BM.NT

        def ring(f, out):
            def fn(frame, P, Nn, f=f, out=out):
                a = frame.S[lo] + frame.N[lo] * 0.012
                bb = frame.S[hi] + frame.N[hi] * 0.012
                V = a + (bb - a) * f
                nn = unit(frame.N[lo] * (1 - f) + frame.N[hi] * f)
                return V + nn * out, nn
            return fn
        rings = []
        for f, out in ((0.05, 0.0), (0.05, 0.004), (0.5, 0.004), (0.5, 0.0)):
            rings.append(list(p.block(n, ring(f, out), [([v], [1.0]) for v in lo])))
        F = []
        order = [rings[0], rings[1], rings[2], rings[3], rings[0]]
        for a, b_ in zip(order, order[1:]):
            for i in range(n):
                F.append([a[i], a[(i + 1) % n], b_[(i + 1) % n], b_[i]])
        p.add_faces(F)
        _orient_ring(p, ctx)
        ni = Part("acc_belt#noink", "fixed_c9a24a_metal")
        box(ni, ctx, lo[0], 0.02, 0.016, 0.003, 0.01, 0.018, "fixed_c9a24a_metal")
        return [p, ni]
    if style == "bracelets":
        p = Part("acc_bracelets", "accent")
        for s in (1, -1):
            for j, ring_i in enumerate((14, 13)):
                ring = list(ctx.arm_rings[s][ring_i])

                def pts(frame, P, ring=ring, j=j):
                    C = frame.S[ring] + frame.N[ring] * (0.006 + 0.002 * j)
                    return np.vstack([C, C[:1]])
                tube_part(p, pts, len(ring) + 1, 0.0035, 4, "accent" if j == 0 else "fixed_f2e6c8_wood",
                          ([ring[0]], [1.0]), caps=False)
        return [p]
    if style == "crossbody":
        p = Part("acc_crossbody", "fixed_7a5230_cloth")
        # From the left shoulder diagonally across the chest to the right hip, and back up behind.
        binds = torso_path(ctx, [(3, 22), (9, 16.5), (14, 12.5), (16, 10.5), (16, 5.5), (13, 2.5), (9, -0.5), (5, -4),
                                 (3, -7)], 24)

        def pts(frame, P):
            # Over the shirt (loose tops drape a couple of centimetres off the body).
            return path_points(frame, binds, 0.026)
        tube_part(p, pts, len(binds), 0.017, 6, "fixed_7a5230_cloth", (binds[0][0], binds[0][1]),
                  up=np.array([1.0, 0, 0]), flat=0.22)
        hip = ctx.torso[(3, BM.NT - 8)]
        Vs, Fs = MK.ellipsoid_mesh(6, 12)

        def bag(frame, P, Nn):
            q = frame.S[hip] + frame.N[hip] * 0.07
            V = q + Vs * np.array([0.035, 0.09, 0.11])
            return V, np.zeros_like(V)
        ids = p.block(len(Vs), bag, [([hip], [1.0])] * len(Vs))
        p.add_faces(MK.shift(Fs, ids[0]), "fixed_c49a5a_wood")
        return [p]
    raise ValueError(style)


def _orient_ring(p, ctx):
    """Outward winding for a closed band round the body."""
    P = p.eval(ctx.base)
    dots = 0
    for f in p.faces:
        q = P[f]
        n = np.cross(q[2] - q[0], q[-1] - q[1])
        c = q.mean(0)
        dots += np.sign(n[0] * c[0] + n[2] * (c[2] - BM.axis_z(ctx.b, c[1])))
    if dots < 0:
        p.faces = [f[::-1] for f in p.faces]


def box(p, ctx, v, w, h, d, dy, off, mat, hang=False):
    """A small box lying on skin vertex v (half sizes w, h, d), dy down, off
    out (metres, or per frame: off(frame)); with `hang`, upright (a card on a cord)."""
    corners = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float)
    F = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]

    def place(frame, P, Nn):
        q, n = frame.S[v], frame.N[v]
        if hang:
            n = unit(n * np.array([1.0, 0.0, 1.0]))
        up = unit(np.array([0, 1.0, 0]) - n * n[1])
        sd = np.cross(up, n)
        ctr = q + n * (off(frame) if callable(off) else off) + up * dy
        V = ctr + corners[:, :1] * sd * w + corners[:, 1:2] * up * h + corners[:, 2:3] * n * d
        return V, np.zeros_like(V)
    ids = p.block(8, place, [([v], [1.0])] * 8)
    a0 = len(p.faces)
    p.add_faces([[ids[i] for i in f] for f in F], mat)
    # Outward winding.
    P = p.eval(ctx.base)
    ctr = P[ids].mean(0)
    f = p.faces[a0]
    q = P[f]
    if np.cross(q[2] - q[0], q[3] - q[1]) @ (q.mean(0) - ctr) < 0:
        for i in range(a0, len(p.faces)):
            p.faces[i] = p.faces[i][::-1]

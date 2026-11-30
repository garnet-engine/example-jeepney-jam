"""Hair cards: alpha-tested strand strips groomed over the scalp.

Each hairstyle `hair_<style>` keeps its scalp-cap shell (outfits.py) and may
add a companion `hair_<style>#cards` with material `hair_card`, whose uvs map
into the shared strand texture (hairstrands.py: four variants across u, root
at v = 0, tip at v = 1).

Grooming happens once, on the base person:

* roots are scattered over the scalp inside the style's hairline (Poisson
  disc per layer, inner layers denser);
* from each root a guide strand is traced in steps: it follows the style's
  flow field (away from the crown whorl and the part, toward a ponytail's
  tie, ...), bends under gravity, and is kept at its layer's height above the
  scalp while it lies on the head; below the skull it falls free, kept clear
  of the face, neck and shoulders;
* each guide becomes a strip 1-3 cm wide with 4-8 segments, lying on the hair
  volume (its plane tangent to the head under it), slightly twisted at random.

Every card vertex is then tied to the scalp: the nearest point on a scalp
triangle (barycentric on its three skin vertices) plus an offset, kept in
the local frame of the scalp there (normal and a tangent) near the scalp and
in the skull's affine frame (`outfits.Fit`) further out. Evaluated on every
morph target's frame, the cards follow each face and body target like the
shell does; hanging cards are pushed back out of the frame's skin if a body
target brings it closer than it was on the base person.
"""
import math

import numpy as np

import anatomy as A
import meshkit as MK
from meshkit import smooth, unit

DENSE, TAPERED, WAVY, WISPY = range(4)
VARIANTS = 4
DOWN = np.array([0.0, -1.0, 0.0])
ROOT_DEPTH = 0.0008       # head units above the skin: inside the scalp cap
# The cap stops this far inside the hairline (outfits.hair); hairline wisps
# cover the band, so the edge of the hair is strands, not the cap's hem.
SHELL_INSET = 0.005


def tris_of(faces):
    T = []
    for f in faces:
        for i in range(1, len(f) - 1):
            T.append((f[0], f[i], f[i + 1]))
    return np.array(T, np.int64)


def bvh(P, T):
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    return BVHTree.FromPolygons([Vector(p) for p in np.asarray(P, float)], [tuple(int(i) for i in t) for t in T],
                                epsilon=0.0)


def tangent(v, n):
    return v - n * (v @ n)


def margin(Q, front=0.05, nape=-0.085, temple=-0.01, ears=True, ear_r=0.036):
    """Signed distance-ish (head units) inside the hairline: positive under the
    hair (outfits.hairline as a margin)."""
    Q = np.atleast_2d(Q)
    hx, hy, hz = Q[:, 0], Q[:, 1], Q[:, 2]
    line = np.interp(hz, [-0.12, -0.04, 0.0, 0.045, 0.08], [nape, nape + 0.02, temple, front - 0.01, front])
    line = line + 0.018 * smooth(0.03, 0.075, np.abs(hx)) * smooth(0.02, 0.07, hz)
    m = hy - line
    if ears:
        for s in (1, -1):
            ear = np.sqrt((hx - s * 0.088) ** 2 + (hy + 0.012) ** 2 * 0.7 + (hz + 0.008) ** 2)
            m = np.minimum(m, ear - ear_r)
    return m


class Head:
    """The base person's head and shoulders for grooming: BVH trees of the
    scalp (for binding) and of the head, neck, torso and upper arms (for
    collisions), in world space; head-local helpers."""

    def __init__(self, ctx):
        self.ctx = ctx
        self.hc, self.k = ctx.hc, ctx.hk
        P = ctx.P0
        kind = ctx.kind
        tag = ctx.head_tag
        head = [f for f in ctx.faces if all(kind[v] == "head" for v in f)]
        scalp = [f for f in head if all(abs(tag[v]) < 6 for v in f)]
        low = self.hc[1] - 0.75 * self.k
        coll = [f for f in ctx.faces if all(kind[v] in ("head", "torso", "top", "arm") for v in f)
                and min(P[v][1] for v in f) > low]
        self.scalp_T = tris_of(scalp)
        self.coll_T = tris_of(coll)
        self.scalp = bvh(P, self.scalp_T)
        self.coll = bvh(P, self.coll_T)
        self.coll_ids = np.unique(self.coll_T)
        self._orient()

    def _orient(self):
        """The skin's winding might face in: make signed distances positive outside."""
        from mathutils import Vector
        top = self.hc + np.array([0, 0.3, 0])
        loc, nrm, _i, _d = self.coll.find_nearest(Vector(top))
        self.sign = 1.0 if (np.asarray(top) - np.asarray(loc)) @ np.asarray(nrm) > 0 else -1.0

    def q(self, X):
        return (np.asarray(X) - self.hc) / self.k

    def w(self, Q):
        return self.hc + np.asarray(Q) * self.k

    def sd(self, X):
        """Signed distance to the head and body, its gradient, and the nearest point."""
        from mathutils import Vector
        loc, nrm, _i, d = self.coll.find_nearest(Vector(X))
        loc = np.asarray(loc)
        nrm = np.asarray(nrm) * self.sign
        r = np.asarray(X) - loc
        s = 1.0 if r @ nrm >= 0 else -1.0
        g = r / d * s if d > 1e-6 else nrm
        return s * d, g, loc

    def on_scalp(self, X):
        """Nearest scalp point, its normal and triangle."""
        from mathutils import Vector
        loc, nrm, i, d = self.scalp.find_nearest(Vector(X))
        return np.asarray(loc), np.asarray(nrm) * self.sign, i

    def sample(self, rng, keep, spacing, n_try=24000):
        """Poisson-disc roots on the scalp where keep(Q) holds: (positions, normals)."""
        P = self.ctx.P0
        T = self.scalp_T
        a, b_, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
        area = 0.5 * np.linalg.norm(np.cross(b_ - a, c - a), axis=1)
        pick = rng.choice(len(T), n_try, p=area / area.sum())
        r1, r2 = rng.random(n_try), rng.random(n_try)
        s = np.sqrt(r1)
        X = a[pick] * (1 - s)[:, None] + b_[pick] * (s * (1 - r2))[:, None] + c[pick] * (s * r2)[:, None]
        N0 = self.ctx.N0
        Nn = unit(N0[T[pick, 0]] * (1 - s)[:, None] + N0[T[pick, 1]] * (s * (1 - r2))[:, None] +
                  N0[T[pick, 2]] * (s * r2)[:, None])
        ok = keep(self.q(X))
        X, Nn = X[ok], Nn[ok]
        cell = spacing * self.k
        grid = {}
        out = []
        for i in range(len(X)):
            key = tuple((X[i] // cell).astype(int))
            near = False
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    for dz in (-1, 0, 1):
                        for j in grid.get((key[0] + dx, key[1] + dy, key[2] + dz), ()):
                            if np.sum((X[i] - X[j]) ** 2) < cell * cell:
                                near = True
                                break
                        if near:
                            break
                    if near:
                        break
                if near:
                    break
            if not near:
                grid.setdefault(key, []).append(i)
                out.append(i)
        return X[out], Nn[out]


# --- Guide strands --------------------------------------------------------------------

class Strand:
    """A traced guide: points, the outward normal of the hair volume at each,
    and the parameters its card is built with."""

    def __init__(self, pts, nrm, width, variant, segs, v_range=(0.0, 1.0), twist=0.0, u_frac=1.0, taper=0.85, beta=0.45,
                 lean=0.12, root_w=0.55):
        self.beta, self.lean, self.root_w = beta, lean, root_w
        self.pts, self.nrm = np.asarray(pts), np.asarray(nrm)
        self.width, self.variant, self.segs = width, variant, segs
        self.v_range, self.twist, self.u_frac, self.taper = v_range, twist, u_frac, taper


def trace(head, root, n_root, length, flow, h, steps=24, grav=0.3, stiff=0.35, hug=None, stop=None, bend=None,
          clear=0.012, post=None):
    """Trace a guide from a scalp root. flow(X, Q, n) -> direction; h(s) -> height
    above the skin at arc fraction s; hug(X, Q, s) -> 0..1 how strongly the
    strand keeps to that height (else it only stays above it); stop(X, Q, s)
    ends it early; bend(X, Q, s, d) -> extra direction (curling under, flips)."""
    k = head.k
    ds = length * k / steps
    # The root is buried in the scalp cap; the strip rises to its layer.
    X = np.asarray(root, float) + n_root * ROOT_DEPTH * k
    h0 = h
    rise = min(0.012 / max(length, 1e-3), 0.3)

    def h(s, h0=h0):
        return ROOT_DEPTH + (h0(s) - ROOT_DEPTH) * smooth(0.0, rise, s)
    Q = head.q(X)
    d = unit(tangent(flow(X, Q, n_root), n_root))
    pts = [X.copy()]
    nrm = [n_root.copy()]
    for i in range(steps):
        s = (i + 0.5) / steps
        dist, g, _loc = head.sd(X)
        Q = head.q(X)
        f = unit(flow(X, Q, g))
        gw = grav(s, Q) if callable(grav) else grav
        target = unit(f * (1 - gw) + DOWN * gw)
        if bend is not None:
            target = unit(target + bend(X, Q, s, d))
        hg = hug(X, Q, s) if hug is not None else 1.0
        if hg > 0:
            target = unit(target - g * (target @ g) * hg)
        d = unit(d * (1 - stiff) + target * stiff)
        Xn = X + d * ds
        hh = h(s) * k
        dist2, g2, _ = head.sd(Xn)
        lim = hh if hg > 0 else max(clear * k, 0.0)
        if dist2 < lim:
            Xn = Xn + g2 * (lim - dist2)
        elif hg > 0 and dist2 > hh:
            Xn = Xn - g2 * (dist2 - hh) * hg
        d = unit(Xn - X)
        X = X + d * ds
        dist3, g3, _ = head.sd(X)
        if dist3 < lim * 0.8:
            X = X + g3 * (lim * 0.8 - dist3)
        if post is not None:
            X = head.w(post(head.q(X)))
        pts.append(X.copy())
        if hg < 1:
            Qx = head.q(X)
            radial = unit(np.array([Qx[0], 0.0, Qx[2] + 0.01]) + 1e-9)
            g3 = unit(g3 * hg + radial * (1 - hg))
        nrm.append(g3)
        if stop is not None and stop(X, head.q(X), (i + 1) / steps):
            break
    P = np.array(pts)
    Nn = np.array(nrm)
    # Smooth the volume normals along the strand.
    for _ in range(3):
        Nn[1:-1] = unit(0.5 * Nn[1:-1] + 0.25 * (Nn[:-2] + Nn[2:]))
    return P, Nn


def resample(P, Nn, m, beta=0.45):
    """m + 1 points along a polyline, spaced by arc length blended with turning
    (more points where it bends), with interpolated normals."""
    seg = np.linalg.norm(np.diff(P, axis=0), axis=1)
    s = np.concatenate([[0], np.cumsum(seg)])
    if s[-1] < 1e-9:
        return np.repeat(P[:1], m + 1, 0), np.repeat(Nn[:1], m + 1, 0)
    d = unit(np.diff(P, axis=0))
    turn = np.zeros(len(P))
    if len(d) > 1:
        ang = np.arccos(np.clip(np.sum(d[1:] * d[:-1], 1), -1, 1))
        turn[1:-1] = ang
    tc = np.cumsum(turn)
    u = (1 - beta) * s / s[-1] + (beta * tc / tc[-1] if tc[-1] > 1e-6 else beta * s / s[-1])
    t = np.linspace(0, 1, m + 1)
    out = np.stack([np.interp(t, u, P[:, j]) for j in range(3)], 1)
    nn = unit(np.stack([np.interp(t, u, Nn[:, j]) for j in range(3)], 1))
    return out, nn


# --- Cards ---------------------------------------------------------------------------

class Cards:
    """Accumulates card strips (base pose) for one style."""

    def __init__(self, head, rng):
        self.head, self.rng = head, rng
        self.V, self.N, self.UV, self.F = [], [], [], []
        self.count = 0
        self.kinked = 0

    def add(self, st, mid=None):
        """A card along strand st (Strand)."""
        k = self.head.k
        C, Nn = resample(st.pts, st.nrm, st.segs, st.beta)
        m = st.segs
        dd = unit(np.diff(C, axis=0))
        if len(dd) > 1 and np.min(np.sum(dd[1:] * dd[:-1], 1)) < 0.34 and not getattr(st, "kinks", False):
            self.kinked += 1
            return      # a kinked guide (folded on a collision): leave it out
        T = np.zeros_like(C)
        T[1:-1] = C[2:] - C[:-2]
        T[0] = C[1] - C[0]
        T[-1] = C[-1] - C[-2]
        T = unit(T)
        Nn = unit(Nn - T * np.sum(Nn * T, 1)[:, None])
        S = unit(np.cross(Nn, T))
        if st.twist:
            # Rotate the strip about its strand a little (volume, not a flat helmet).
            tw = st.twist * smooth(0.1, 0.6, np.linspace(0, 1, m + 1))
            S = unit(S * np.cos(tw)[:, None] + Nn * np.sin(tw)[:, None])
        f = np.linspace(0, 1, m + 1)
        # Narrow where strips crowd at the roots, full width once they fall.
        w = st.width * k * (1 - (1 - st.taper) * f) * (st.root_w + (1 - st.root_w) * smooth(0.0, 0.3, f))
        L = C - S * (w / 2)[:, None]
        R = C + S * (w / 2)[:, None]
        # Normals: the volume's, leaning out to the strip's edges (a rounded clump).
        NL = unit(Nn - st.lean * S)
        NR = unit(Nn + st.lean * S)
        base = self.count
        V = np.empty((2 * (m + 1), 3))
        V[0::2], V[1::2] = L, R
        NV = np.empty_like(V)
        NV[0::2], NV[1::2] = NL, NR
        # Uvs (glTF): the variant's column, a random slice of it across, root to tip down.
        u0 = st.variant / VARIANTS
        span = 1.0 / VARIANTS
        fr = 1.0
        off = self.rng.uniform(0, 1 - fr) if fr < 1 else 0.0
        ua, ub = u0 + span * (off + 0.02), u0 + span * (off + fr - 0.02)
        if self.rng.random() < 0.5:
            ua, ub = ub, ua
        va, vb = st.v_range
        v = va + (vb - va) * f
        UV = np.empty((2 * (m + 1), 2))
        UV[0::2, 0], UV[1::2, 0] = ua, ub
        UV[0::2, 1], UV[1::2, 1] = v, v
        F = []
        for i in range(m):
            a0, b0, a1, b1 = base + 2 * i, base + 2 * i + 1, base + 2 * i + 2, base + 2 * i + 3
            q = [a0, b0, b1, a1]
            # Front faces face along the normals (the shader flips back faces).
            nrm = np.cross(V[2 * i + 1] - V[2 * i], V[2 * i + 2] - V[2 * i])
            if nrm @ Nn[i] < 0:
                q = q[::-1]
            F.append(q)
        self.V.append(V)
        self.N.append(NV)
        self.UV.append(UV)
        self.F += F
        self.count += len(V)

    @property
    def triangles(self):
        return 2 * len(self.F)


class CardPart(MK.Part):
    """`hair_<style>#cards`: the groomed strips, tied to the scalp."""

    def __init__(self, name, ctx, head, cards, fit, hang_from=0.025):
        super().__init__(name, "hair_card")
        self.kind = None
        self.rigid = None
        V = np.vstack(cards.V)
        N0 = np.vstack(cards.N)
        self.uv_gl = np.vstack(cards.UV)
        self.add_faces(cards.F)
        n = len(V)
        self._nc = {}
        # Bind each vertex to its nearest scalp point.
        P0, NS = ctx.P0, ctx.N0
        tri = np.zeros((n, 3), np.int64)
        bary = np.zeros((n, 3))
        for i in range(n):
            loc, _nrm, fi = head.on_scalp(V[i])
            t = head.scalp_T[fi]
            tri[i] = t
            bary[i] = np.clip(MK._bary(P0[t], loc), 0, 1)
            bary[i] /= max(bary[i].sum(), 1e-9)
        A0 = np.einsum("ij,ijk->ik", bary, P0[tri])
        nA = unit(np.einsum("ij,ijk->ik", bary, NS[tri]))
        off = V - A0
        dist = np.linalg.norm(off, axis=1)
        # A reference axis per vertex, the one least along the normal.
        ref = np.argmin(np.abs(nA), axis=1)
        R0 = self._frames(nA, np.eye(3)[ref])
        self.c_off = np.einsum("ijk,ik->ij", R0, off)
        self.c_nrm = np.einsum("ijk,ik->ij", R0, N0)
        self.off, self.n0 = off, N0
        self.tri, self.bary, self.ref = tri, bary, ref
        self.far = smooth(0.02 * head.k, 0.07 * head.k, dist)
        self.fit = fit
        # Rows (strip vertex pairs) away from the scalp may be pushed clear.
        rows = np.arange(n // 2)
        rd = np.minimum(dist[0::2], dist[1::2])
        self.push_rows = rows[rd > hang_from * head.k]
        Cn = 0.5 * (V[0::2] + V[1::2])
        self.margin = np.zeros(len(self.push_rows))
        for j, r in enumerate(self.push_rows):
            d, _g, _l = head.sd(Cn[r])
            self.margin[j] = 0.8 * min(max(d, 0.0), 0.02)
        self.coll_T = head.coll_T
        self.sign = head.sign
        # Skin weights: the head, handing over to the torso down the back.
        Q = head.q(V)
        self.w_head = 1 - 0.6 * smooth(-0.2, -0.42, Q[:, 1])
        self.block(n, self._place, [(list(t), list(b)) for t, b in zip(tri, bary)])
        self.V0 = V

    @staticmethod
    def _frames(n, ref):
        t = unit(ref - n * np.sum(ref * n, 1)[:, None])
        b = np.cross(n, t)
        return np.stack([t, b, n], 1)

    def _place(self, frame, P, Nn):
        S, N = frame.S, frame.N
        A_ = np.einsum("ij,ijk->ik", self.bary, S[self.tri])
        nA = unit(np.einsum("ij,ijk->ik", self.bary, N[self.tri]))
        M = self.fit.A(frame)[:3]
        ref = np.eye(3)[self.ref] @ M
        R = self._frames(nA, ref)
        near = np.einsum("ij,ijk->ik", self.c_off, R)
        far = self.off @ M
        w = self.far[:, None]
        X = A_ + (1 - w) * near + w * far
        Mi = np.linalg.inv(M).T
        nn = unit((1 - w) * np.einsum("ij,ijk->ik", self.c_nrm, R) + w * unit(self.n0 @ Mi.T))
        X = self._push(frame, X)
        return X, nn

    def _push(self, frame, X):
        if not len(self.push_rows):
            return X
        from mathutils import Vector
        tree = bvh(frame.S, self.coll_T)
        C = 0.5 * (X[0::2] + X[1::2])
        for j, r in enumerate(self.push_rows):
            loc, nrm, _i, d = tree.find_nearest(Vector(C[r]))
            if loc is None:
                continue
            rr = C[r] - np.asarray(loc)
            s = 1.0 if rr @ (np.asarray(nrm) * self.sign) >= 0 else -1.0
            sd = s * d
            if sd < self.margin[j]:
                g = rr / d * s if d > 1e-6 else np.asarray(nrm) * self.sign
                mv = g * (self.margin[j] - sd)
                X[2 * r] += mv
                X[2 * r + 1] += mv
        return X

    def eval(self, frame):
        P = np.zeros((self.n, 3))
        Nn = np.zeros((self.n, 3))
        for ids, fn in self.stages:
            p, nn = fn(frame, P, Nn)
            P[ids] = p
            Nn[ids] = nn
        self._nc[id(frame)] = Nn.copy()
        return P

    def normals(self, frame, P):
        if id(frame) not in self._nc:
            self.eval(frame)
        return self._nc[id(frame)]

    def skin_weights(self, W):
        out = np.zeros((self.n, len(A.BONES)))
        out[:, A.BONES.index("head")] = self.w_head
        out[:, A.BONES.index("torso")] = 1 - self.w_head
        return out

    def corner_uvs(self):
        """Per face corner uvs in Blender's convention (v up), as people.py's atlas gives."""
        return [np.stack([self.uv_gl[f, 0], 1 - self.uv_gl[f, 1]], 1) for f in self.faces]


# --- Grooming ----------------------------------------------------------------------------

CROWN = np.array([0.01, 0.103, -0.05])       # the whorl, head-local


def from_crown(Q, n, swirl=0.3, crown=CROWN):
    """Away from the crown whorl along the scalp, turning a little round it."""
    d = tangent(Q - crown, n)
    r = np.linalg.norm(d)
    d = d / max(r, 1e-6)
    sw = swirl * math.exp(-(r / 0.04) ** 2)
    return unit(d + sw * np.cross(n, d))


def part_sweep(Q, n, xp, heavy=(-1.0, -0.15, -0.55), light=(1.0, -0.4, -0.2), width=0.004):
    """Away from a part line at x = xp: the light side combs down, the heavy
    side sweeps across."""
    t = math.tanh((Q[0] - xp) / width)
    h, l_ = np.array(heavy), np.array(light)
    if xp >= 0:
        v = l_ * max(t, 0) + h * max(-t, 0)
    else:
        v = np.array([-l_[0], l_[1], l_[2]]) * max(-t, 0) + np.array([-h[0], h[1], h[2]]) * max(t, 0)
    return unit(tangent(v, n) + 1e-6)


def front_weight(Q, z0=-0.045, z1=-0.01, y0=0.02, y1=0.06):
    """1 in front of the crown on top of the head."""
    return smooth(z0, z1, Q[2]) * smooth(y0, y1, Q[1])


def groom(ctx, style, fit, seed=0):
    """The cards of a style (a CardPart), or None for a style without cards."""
    fn = GROOMS.get(style)
    if fn is None:
        return None
    head = Head(ctx)
    rng = np.random.default_rng(1000 + seed + sum(map(ord, style)))
    cards = Cards(head, rng)
    fn(head, rng, cards)
    if cards.count == 0:
        return None
    if cards.kinked:
        print(f"hair_{style}: left out {cards.kinked} kinked cards")
    part = CardPart("hair_" + style + "#cards", ctx, head, cards, fit)
    part.triangles = cards.triangles
    return part


def _var(rng, choices):
    vs, ps = zip(*choices)
    return int(rng.choice(vs, p=np.array(ps) / sum(ps)))


# Short hair ---------------------------------------------------------------------------

def ear_dist(Q):
    """Head-local distance to the nearer ear's centre."""
    return min(math.sqrt((Q[0] - s * 0.08) ** 2 + (Q[1] + 0.014) ** 2 + (Q[2] + 0.01) ** 2) for s in (1, -1))


def hairline_lift(d, Q, n, front, nape, k=1.3):
    """At the front hairline short hair grows up and back before it sweeps
    (so it covers the cap's edge and never combs down the forehead)."""
    m = margin(Q, front=front, nape=nape)[0]
    # Near the front hairline, and anywhere on the steep front of the scalp.
    w = max(smooth(0.02, 0.06, Q[2]) * smooth(0.01, 0.0, m), 0.3 * smooth(0.05, 0.08, Q[2]) * smooth(0.11, 0.08, Q[1]))
    up = unit(tangent(np.array([0.0, 1.0, -0.5]), n) + 1e-9)
    return unit(d * (1 - w) + up * w * k + 1e-9)


def _short_family(head, rng, cards, flow, length_top=0.085, length_side=0.032, hs=(0.0042, 0.0065),
                  spacing=(0.0145, 0.0185), front=0.052, nape=-0.085, beyond=0.005, grav=0.15, fan=True,
                  keep_extra=None, twist=0.0, width=(0.01, 0.014), messy=0.0, segs=5, top_only=None, lift=0.0):
    """Short hair as games do it: long, narrow cards laid nearly flat along the
    flow and heavily overlapped (the scalp cap under them carries the density),
    tips tapered, normals the head's smoothed ones so the lighting stays smooth;
    plus wisps at the hairline, sparse at its edge and filling in behind it."""
    def keep_fn(inset):
        def keep(Q):
            m = margin(Q, front=front, nape=nape) > inset
            if keep_extra is not None:
                m &= keep_extra(Q)
            return m
        return keep
    for li, h0 in enumerate(hs):
        roots, nr = head.sample(rng, keep_fn(SHELL_INSET + 0.002 + 0.002 * li), spacing[li])
        for X, n in zip(roots, nr):
            Q = head.q(X)
            top = smooth(0.0, 0.085, Q[1])
            L = (length_side + (length_top - length_side) * top) * rng.uniform(0.8, 1.15)
            if top_only is not None:
                L *= top_only(Q)
                if L < 0.008:
                    continue
            h_root = h0 * (0.75 + 0.25 * top) * rng.uniform(0.9, 1.1) + lift * top * rng.random()
            jit = rng.normal(0, 1, 3) * messy

            def fl(Xp, Qp, g, jit=jit):
                return unit(hairline_lift(flow(Qp, g), Qp, g, front, nape) + jit)

            def stop(Xp, Qp, s):
                # Past the hairline: a little at the temples, not down the neck,
                # and never over an ear.
                b = beyond * smooth(-0.07, -0.03, Qp[2]) * (1 - smooth(0.04, 0.07, Qp[2]))
                return margin(Qp, front=front, nape=nape, ears=False)[0] < -b or ear_dist(Qp) < 0.03

            P, Nn = trace(head, X, n, L, fl, lambda s, h_root=h_root: h_root * (1 - 0.15 * s), steps=14,
                          grav=grav, stiff=0.35, stop=stop)
            if len(P) < 3 or np.sum(np.linalg.norm(np.diff(P, axis=0), axis=1)) < 0.008 * head.k:
                continue
            var = DENSE if li == 0 else _var(rng, [(DENSE, 0.35), (TAPERED, 0.65)])
            cards.add(Strand(P, Nn, rng.uniform(*width), var, segs, v_range=(0.1, 1.0),
                             twist=rng.normal(0, twist), taper=0.45, lean=0.0, root_w=0.9))
    if not fan:
        return
    # The hairline: wisps rooted from its very edge (sparse) to inside the cap
    # (denser), lying flat along the flow.
    roots, nr = head.sample(rng, lambda Q: (margin(Q, front=front, nape=nape) > 0.0) &
                            (margin(Q, front=front, nape=nape) < SHELL_INSET + 0.008) &
                            (keep_extra(Q) if keep_extra else True), 0.0065)
    for X, n in zip(roots, nr):
        Q = head.q(X)
        if top_only is not None and top_only(Q) < 0.3:
            continue
        m = margin(Q, front=front, nape=nape)[0]
        if rng.random() > 0.12 + 0.88 * smooth(0.0, SHELL_INSET + 0.006, m) ** 1.5:
            continue        # thinner right at the edge
        back = smooth(-0.03, -0.07, Q[2])

        def stop_fan(Xp, Qp, s):
            return margin(Qp, front=front, nape=nape)[0] < -beyond * smooth(-0.07, -0.03, Qp[2]) * (1 - smooth(0.04, 0.07, Qp[2]))
        jit = rng.normal(0, 0.35, 3)       # not parallel: each wisp leans its own way
        P, Nn = trace(head, X, n, rng.uniform(0.02, 0.045) * (1 - 0.5 * back),
                      lambda Xp, Qp, g, jit=jit: unit(hairline_lift(flow(Qp, g), Qp, g, front, nape) + jit),
                      lambda s: 0.0028,
                      steps=8, grav=grav, stiff=0.45, stop=stop_fan)
        if len(P) < 3:
            continue
        cards.add(Strand(P, Nn, rng.uniform(0.007, 0.01), WISPY if m < 0.004 else TAPERED, 4,
                         v_range=(0.0, 1.0) if m < 0.004 else (0.12, 1.0),
                         twist=0.0, taper=0.5, lean=0.0))


def groom_short(head, rng, cards):
    xp = 0.033

    def flow(Q, n):
        f = front_weight(Q)
        r = from_crown(Q, n)
        sweep = part_sweep(Q, n, xp, heavy=(-1.0, 0.3, -0.6), light=(1.0, 0.0, -0.45))
        side = smooth(0.06, 0.03, Q[1]) * (1 - smooth(0.02, 0.06, Q[2]))   # sides and back: comb down
        down = unit(tangent(np.array([0.0, -1.0, -0.35]), n))
        return unit((r * (1 - f) + sweep * f * 1.4) * (1 - side) + down * side + 1e-6)
    _short_family(head, rng, cards, flow)


def groom_messy(head, rng, cards):
    def flow(Q, n):
        f = front_weight(Q, z0=-0.03, z1=0.02)
        r = from_crown(Q, n, swirl=0.6)
        fwd = unit(tangent(np.array([0.15 * math.sin(Q[0] * 60), -0.3, 1.0]), n))
        return unit(r * (1 - f) + fwd * f * 1.3 + 1e-6)
    _short_family(head, rng, cards, flow, length_top=0.09, length_side=0.05, hs=(0.0042, 0.0065, 0.009),
                  spacing=(0.019, 0.023, 0.027), beyond=0.016, grav=0.25, messy=0.45, twist=0.25,
                  width=(0.009, 0.013), segs=5, lift=0.006)


def groom_high_tight(head, rng, cards):
    def flow(Q, n):
        f = smooth(-0.06, 0.0, Q[2])
        r = from_crown(Q, n)
        fwd = unit(tangent(np.array([0.0, 0.35, 1.0]), n))
        return unit(r * (1 - f) + fwd * f + 1e-6)

    def top(Q):
        return smooth(0.05, 0.075, Q[1])
    _short_family(head, rng, cards, flow, length_top=0.03, length_side=0.012, hs=(0.003, 0.0065),
                  spacing=(0.015, 0.02), front=0.055, nape=-0.06, beyond=0.004, grav=0.05,
                  keep_extra=lambda Q: Q[:, 1] > 0.045, width=(0.009, 0.012), top_only=top, fan=False)


def groom_buzz(head, rng, cards):
    """A close fuzz: tiny wisps lying flat, mostly for a soft silhouette."""
    def flow(Q, n):
        return unit(from_crown(Q, n) + 0.6 * tangent(np.array([0.0, -1.0, 0.0]), n) * smooth(0.06, 0.0, Q[1]) + 1e-6)
    _short_family(head, rng, cards, flow, length_top=0.014, length_side=0.01, hs=(0.0022,), spacing=(0.02,),
                  front=0.055, nape=-0.07, beyond=0.002, grav=0.0, fan=False, twist=0.0, width=(0.016, 0.02),
                  segs=3)


def groom_bald(head, rng, cards):
    """Close-cropped hair round the sides and back of a bald head."""
    def keep(Q):
        return (Q[:, 1] < 0.03 - 0.3 * np.maximum(Q[:, 2] + 0.01, 0)) & (Q[:, 2] < 0.02) & \
            (margin(Q, front=0.2, nape=-0.075, temple=-0.025) > 0.0)

    def flow(Q, n):
        return unit(tangent(np.array([0.0, -1.0, -0.5]), n) + 1e-6)
    _short_family(head, rng, cards, flow, length_top=0.016, length_side=0.014, hs=(0.0022, 0.004),
                  spacing=(0.018, 0.024), front=0.2, nape=-0.075, beyond=0.003, grav=0.1, fan=False,
                  keep_extra=lambda Q: keep(Q) & (margin(Q, front=0.2, nape=-0.075, temple=-0.025) > 0.006),
                  twist=0.0, width=(0.015, 0.02), segs=3)


def groom_spiky(head, rng, cards):
    # Short sides and back first.
    def flow(Q, n):
        return unit(from_crown(Q, n) * 0.5 + tangent(np.array([0.0, -1.0, -0.2]), n) + 1e-6)

    def sides(Q):
        return Q[:, 1] < 0.065
    _short_family(head, rng, cards, flow, length_top=0.04, length_side=0.035, hs=(0.0035, 0.0055),
                  spacing=(0.018, 0.022), keep_extra=sides, grav=0.2, segs=5)
    # Gelled tufts on top: crossed tapered cards standing up and forward.
    roots, nr = head.sample(rng, lambda Q: (margin(Q, front=0.052) > 0.003) & (Q[:, 1] > 0.02), 0.016)
    for X, n in zip(roots, nr):
        Q = head.q(X)
        lean = np.array([0.0, 0.55, 0.35]) + rng.normal(0, 0.18, 3)
        dirn = unit(n + lean)
        L = rng.uniform(0.032, 0.05) * (0.8 + 0.3 * smooth(0.0, 0.1, Q[2]))
        curl = rng.normal(0, 0.15, 3)

        def fl(Xp, Qp, g, dirn=dirn, curl=curl):
            return unit(dirn + curl)
        P, Nn = trace(head, X - n * 0.002 * head.k, n, L, fl, lambda s: 0.0, steps=6, grav=0.08, stiff=0.6,
                      hug=lambda Xp, Qp, s: 0.0, clear=0.002)
        Nn = np.repeat(n[None], len(P), 0)
        base_tw = rng.uniform(0, math.pi)
        for tw in (base_tw, base_tw + math.pi / 2):
            cards.add(Strand(P, unit(Nn * math.cos(tw) + np.cross(unit(P[-1] - P[0]), Nn) * math.sin(tw)),
                             rng.uniform(0.02, 0.026), TAPERED if tw > base_tw else DENSE, 4, v_range=(0.05, 1.0),
                             twist=0.0, u_frac=1.0, taper=0.4))


# Long hair ------------------------------------------------------------------------------

def _long_family(head, rng, cards, flow, y_end, hs=(0.0045, 0.0075, 0.0105), spacing=(0.021, 0.025, 0.029),
                 width=(0.024, 0.032), segs=8, grav=0.55, bend=None, front=0.05, length=0.75, clear=0.012,
                 variants=None, fan=True, keep=None):
    """Layers of long cards: lying on the skull from the root, then falling free
    to y_end(Q_root) (head-local)."""
    variants = variants or [(DENSE, 0.45), (TAPERED, 0.4), (WAVY, 0.0), (WISPY, 0.15)]

    def keepf(inset):
        def kf(Q):
            m = margin(Q, front=front, ears=False) > inset
            if keep is not None:
                m &= keep(Q)
            return m
        return kf

    user_bend = bend

    def bend(Xp, Qp, s, d):
        b = np.array([0.0, 0.0, -1.6]) * smooth(-0.14, -0.22, Qp[1]) * smooth(-0.14, -0.06, Qp[2])
        return b + (user_bend(Xp, Qp, s, d) if user_bend is not None else 0.0)

    def hug(Xp, Qp, s):
        # On the skull above the ears; never round the face or under the jaw.
        face = smooth(0.045, 0.07, Qp[2]) * smooth(0.03, 0.0, Qp[1])
        return smooth(-0.015, 0.02, Qp[1]) * (1 - face)

    g_all = grav

    def grav(s, Qp):
        # Over the forehead the hair's own spring wins: it lifts off the
        # hairline and sweeps aside instead of sliding down the brow.
        return g_all * (1 - 0.85 * smooth(0.02, 0.06, Qp[2]) * smooth(0.0, 0.05, Qp[1]))

    post = face_guard

    for li, h0 in enumerate(hs):
        roots, nr = head.sample(rng, keepf(SHELL_INSET + 0.001 + 0.003 * li), spacing[li])
        for X, n in zip(roots, nr):
            Q0 = head.q(X)
            ye = y_end(Q0) + rng.normal(0, 0.01)
            h_root = h0 * rng.uniform(0.85, 1.15)
            cl = clear + 0.006 * li

            def stop(Xp, Qp, s, ye=ye):
                # The end, or lying out along a shoulder.
                return Qp[1] < ye or (Qp[1] < -0.17 and abs(Qp[0]) > 0.13)

            def hh(s, h_root=h_root):
                return h_root

            jit = rng.normal(0, 0.12, 3)
            env = h_root + 0.012 + 0.004 * li

            def fl(Xp, Qp, g, jit=jit):
                return unit(hairline_lift(flow(Qp, g), Qp, g, front, -0.085) + jit)

            def post_v(Q, env=env):
                return envelope(face_guard(Q), env)

            P, Nn = trace(head, X, n, length, fl, hh, steps=34, grav=grav, stiff=0.3,
                          hug=hug, stop=stop, bend=bend, clear=cl, post=post_v)
            if len(P) < 4:
                continue
            Qs = head.q(P)
            if np.any((Qs[:, 2] > 0.085) & (Qs[:, 1] < 0.03) & (Qs[:, 1] > -0.16) & (np.abs(Qs[:, 0]) < 0.05)):
                continue          # across the face
            var = DENSE if li == 0 else _var(rng, variants)
            cards.add(Strand(P, Nn, rng.uniform(*width), var, segs,
                             v_range=(0.14, 0.95) if li == 0 else (0.14, 1.0),
                             twist=rng.normal(0, 0.2) * (li > 0), taper=0.75, beta=0.72, lean=0.0))
    if not fan:
        return
    # The hairline: wisps from its very edge (sparse, fine) to under the cap
    # (denser, fuller), rising off it and sweeping with the hair.
    roots, nr = head.sample(rng, lambda Q: (margin(Q, front=front, ears=False) > 0.0) &
                            (margin(Q, front=front, ears=False) < SHELL_INSET + 0.008) & (Q[:, 2] > -0.03) &
                            ((keep(Q)) if keep is not None else True), 0.0065)
    for X, n in zip(roots, nr):
        m = margin(head.q(X), front=front, ears=False)[0]
        if rng.random() > 0.12 + 0.88 * smooth(0.0, SHELL_INSET + 0.006, m) ** 1.5:
            continue        # a few fine hairs at the very edge, filling in behind it
        P, Nn = trace(head, X, n, rng.uniform(0.02, 0.03) if m < SHELL_INSET else rng.uniform(0.03, 0.05),
                      lambda Xp, Qp, g: hairline_lift(flow(Qp, g), Qp, g, front, -0.085, 0.5), lambda s: 0.0028,
                      steps=8, grav=lambda s_, Qp: grav(s_, Qp) * 0.5, stiff=0.4, hug=hug, post=post)
        if len(P) < 3:
            continue
        edge = m < SHELL_INSET + 0.002
        cards.add(Strand(P, Nn, rng.uniform(0.008, 0.012), WISPY if edge else TAPERED, 4, root_w=0.9,
                         v_range=(0.0, 1.0) if edge else (0.12, 1.0), taper=0.6, lean=0.0))


def envelope(Q, e):
    """Keep hanging hair inside the style's volume: within an ellipse round
    the skull (grown by e) from the ears down to the shoulders, where strays
    would otherwise stand out as planes."""
    if Q[1] > 0.04 or Q[1] < -0.17:
        return Q
    ax, az = 0.083 + e, 0.103 + e
    x, z = Q[0], Q[2] + 0.005
    r = math.sqrt((x / ax) ** 2 + (z / az) ** 2)
    w = smooth(0.04, 0.0, Q[1]) * smooth(-0.17, -0.12, Q[1])
    if r > 1.0:
        f = 1 + (1 / r - 1) * w
        Q = Q.copy()
        Q[0], Q[2] = x * f, z * f - 0.005
    return Q


def face_guard(Q):
    """Keep hanging hair off the face: beside it, never across it (head-local)."""
    if Q[2] <= 0.0 or Q[1] > 0.03:
        return Q
    xl = np.interp(Q[1], [-0.3, -0.16, -0.12, -0.06, 0.0, 0.065], [0.05, 0.05, 0.062, 0.074, 0.08, 0.075])
    xl *= smooth(0.0, 0.03, Q[2])
    if abs(Q[0]) < xl:
        Q = Q.copy()
        Q[0] = math.copysign(abs(Q[0]) + 0.6 * (xl - abs(Q[0])), Q[0] if abs(Q[0]) > 1e-6 else 1.0)
    return Q


def _long_flow(xp, back=1.0, heavy=(-1.0, -0.3, -0.8), light=(1.0, -0.6, -0.5)):
    def flow(Q, n):
        f = front_weight(Q, z0=-0.06, z1=-0.025, y0=0.0, y1=0.05)
        r = from_crown(Q, n, swirl=0.15)
        sweep = part_sweep(Q, n, xp, heavy=heavy, light=light)
        v = r * (1 - f) + sweep * f * 1.5
        # Below the ears hair falls back behind the shoulders.
        v = v + np.array([0.0, 0.0, -back]) * smooth(0.02, -0.06, Q[1]) * smooth(0.02, 0.06, abs(Q[0]))
        return unit(v + 1e-6)
    return flow


def groom_long(head, rng, cards):
    def y_end(Q):
        # A little longer at the back (a soft V).
        return -0.4 - 0.03 * smooth(0.0, -0.08, Q[2])
    _long_family(head, rng, cards, _long_flow(0.015), y_end)


def groom_bob(head, rng, cards):
    def y_end(Q):
        return -0.112 - 0.012 * smooth(-0.02, 0.05, Q[2])

    def bend(Xp, Qp, s, d):
        # The ends curve under, toward the neck.
        u = smooth(-0.06, -0.105, Qp[1])
        inward = -unit(np.array([Qp[0], 0.0, Qp[2] + 0.01]))
        return (inward * 1.2 + np.array([0, 0.2, 0])) * u
    _long_family(head, rng, cards, _long_flow(0.025, back=0.0, light=(1.0, -0.6, -0.1)), y_end,
                 hs=(0.0055, 0.0095, 0.0135), spacing=(0.02, 0.023, 0.026), width=(0.022, 0.03), segs=6, grav=0.6,
                 bend=bend, length=0.3, clear=0.01)


def groom_styled(head, rng, cards):
    def y_end(Q):
        return -0.27 - 0.02 * smooth(0.0, -0.08, Q[2])

    def bend(Xp, Qp, s, d):
        # Blow-dried: the ends flip out.
        u = smooth(-0.2, -0.26, Qp[1])
        out = unit(np.array([Qp[0], 0.0, Qp[2] + 0.01]))
        return (out * 1.4 + np.array([0, 0.5, 0])) * u
    _long_family(head, rng, cards, _long_flow(0.03, back=0.25, heavy=(-1.0, 0.0, -0.5)), y_end,
                 hs=(0.007, 0.012, 0.017), spacing=(0.022, 0.025, 0.028), width=(0.026, 0.034), segs=8, grav=0.5,
                 bend=bend, length=0.55, clear=0.016,
                 variants=[(DENSE, 0.25), (TAPERED, 0.35), (WAVY, 0.3), (WISPY, 0.1)])


GATHER_PONY = np.array([0.0, 0.035, -0.105])
GATHER_BUN = np.array([0.0, 0.07, -0.095])


def _gathered(head, rng, cards, G, hs=(0.0025, 0.005), spacing=(0.02, 0.025)):
    """Hair pulled back tight to a gather point G (head-local)."""
    def flow(Q, n):
        return unit(tangent(G - Q, n) + 1e-6)

    def stop(Xp, Qp, s):
        return np.linalg.norm(Qp - G) < 0.02

    for li, h0 in enumerate(hs):
        roots, nr = head.sample(rng, lambda Q: (margin(Q, front=0.05) > 0.004 + 0.003 * li) &
                                (np.linalg.norm(Q - G, axis=1) > 0.03), spacing[li])
        for X, n in zip(roots, nr):
            L = np.linalg.norm(head.q(X) - G) * 1.3
            P, Nn = trace(head, X, n, L, lambda Xp, Qp, g: flow(Qp, g), lambda s, h0=h0: h0 * (0.6 + 0.4 * s),
                          steps=12, grav=0.03, stiff=0.5, stop=stop)
            if len(P) < 3:
                continue
            cards.add(Strand(P, Nn, rng.uniform(0.02, 0.026), DENSE if li == 0 else TAPERED, 6,
                             v_range=(0.15, 0.8), twist=0.0, u_frac=rng.uniform(0.8, 1.0), taper=0.6))
    # The hairline wisps, pulled back too.
    roots, nr = head.sample(rng, lambda Q: (margin(Q, front=0.05) > 0.001) & (margin(Q, front=0.05) < 0.01), 0.013)
    for X, n in zip(roots, nr):
        P, Nn = trace(head, X, n, 0.03, lambda Xp, Qp, g: flow(Qp, g), lambda s: 0.0015, steps=6, grav=0.0,
                      stiff=0.5)
        cards.add(Strand(P, Nn, rng.uniform(0.012, 0.016), WISPY, 3, u_frac=0.8, taper=0.8))


def _tail(head, rng, cards, knots, radii, rings=((1.0, 11), (0.55, 7)), width=1.7, variant=DENSE):
    """Cards round a tail's axis (head-local knots and radii), each lying on the
    tail's surface, ends at different lengths."""
    K = head.w(np.asarray(knots))
    t = np.linspace(0, 1, 60)
    u = np.linspace(0, 1, len(K))
    C = np.stack([np.interp(t, u, K[:, j]) for j in range(3)], 1)
    # Smooth the polyline into a curve.
    for _ in range(8):
        C[1:-1] = 0.5 * C[1:-1] + 0.25 * (C[:-2] + C[2:])
    rad = np.interp(t, u, np.asarray(radii)) * head.k
    T = unit(np.gradient(C, axis=0))
    e1 = unit(np.cross(T, np.array([1.0, 0, 0])))
    e1 = unit(e1 - T * np.sum(e1 * T, 1)[:, None])
    e2 = np.cross(T, e1)
    for rf, n_c in rings:
        for j in range(n_c):
            th0 = 2 * math.pi * (j + rng.uniform(-0.2, 0.2)) / n_c + (0.3 if rf < 1 else 0.0)
            end = int(len(t) * rng.uniform(0.8, 1.0))
            th = th0 + np.linspace(0, rng.normal(0, 0.4), len(t))
            dirs = e1 * np.cos(th)[:, None] + e2 * np.sin(th)[:, None]
            P = C + dirs * (rad * rf)[:, None]
            Nn = dirs
            P, Nn = P[:end], Nn[:end]
            w = width * 2 * math.pi * rf * float(np.max(rad)) / head.k / n_c
            cards.add(Strand(P, Nn, max(w, 0.012), variant if j % 3 else TAPERED, 8, twist=0.0,
                             u_frac=rng.uniform(0.8, 1.0), taper=0.55))


def groom_ponytail(head, rng, cards):
    _gathered(head, rng, cards, GATHER_PONY)
    knots = [GATHER_PONY + np.array([0, -0.004, -0.008]), [0, 0.0, -0.14], [0, -0.07, -0.16], [0, -0.16, -0.155],
             [0, -0.25, -0.145], [0, -0.31, -0.14]]
    _tail(head, rng, cards, knots, [0.018, 0.03, 0.033, 0.028, 0.018, 0.006], rings=((1.0, 14), (0.65, 10), (0.3, 6)),
          width=2.2)


def groom_bun(head, rng, cards):
    _gathered(head, rng, cards, GATHER_BUN)
    # Coils round the bun (outfits.py's bun volume: centre and radii head-local).
    c, r = BUN_CENTRE, BUN_RADII
    for j in range(14):
        ph0 = 2 * math.pi * j / 14 + rng.uniform(-0.15, 0.15)
        lat0, lat1 = rng.uniform(-0.9, -0.2), rng.uniform(0.3, 1.1)
        t = np.linspace(0, 1, 24)
        ph = ph0 + t * rng.uniform(2.2, 3.2)
        lat = lat0 + (lat1 - lat0) * t
        s = rng.uniform(1.06, 1.16)
        D = np.stack([np.cos(lat) * np.cos(ph), np.sin(lat), np.cos(lat) * np.sin(ph)], 1)
        Pq = c + D * r * s
        Nn = unit(D / r)
        cards.add(Strand(head.w(Pq), Nn, rng.uniform(0.018, 0.024), TAPERED if j % 3 else DENSE, 7,
                         u_frac=rng.uniform(0.8, 1.0), taper=0.5))


BUN_CENTRE = np.array([0.0, 0.082, -0.1])
BUN_RADII = np.array([0.04, 0.036, 0.036])


# Buzz and bald heads are their scalp cap with stubble in the atlas: cards that
# short only read as specks (groom_buzz and groom_bald are kept for trying).
GROOMS = {"short": groom_short, "messy": groom_messy, "high_tight": groom_high_tight, "spiky": groom_spiky, "long": groom_long, "bob": groom_bob, "styled": groom_styled,
          "ponytail": groom_ponytail, "bun": groom_bun}


def dread_guides(ctx, seed=3, n_max=36):
    """Centrelines (base pose, world) and root radii of dreadlocks: rooted over
    the scalp in a loose grid, lying back over the skull, falling to the
    shoulder blades behind and the collarbones beside the face."""
    head = Head(ctx)
    rng = np.random.default_rng(seed)
    roots, nr = head.sample(rng, lambda Q: margin(Q, front=0.05) > 0.008, 0.026)
    order = rng.permutation(len(roots))[:n_max]
    flow = _long_flow(0.0, back=0.8, heavy=(-1.0, -0.2, -1.0), light=(1.0, -0.2, -1.0))

    def hug(Xp, Qp, s):
        face = smooth(0.045, 0.07, Qp[2]) * smooth(0.06, 0.03, Qp[1])
        return smooth(-0.015, 0.02, Qp[1]) * (1 - face)

    out = []
    for i in order:
        X, n = roots[i], nr[i]
        Q0 = head.q(X)
        ye = -0.2 - 0.1 * smooth(0.04, -0.06, Q0[2]) + rng.normal(0, 0.025)
        P, _N = trace(head, X, n, 0.5, lambda Xp, Qp, g: flow(Qp, g), lambda s: 0.009, steps=22, grav=0.6, stiff=0.3,
                      hug=hug, stop=lambda Xp, Qp, s, ye=ye: Qp[1] < ye or (Qp[1] < -0.17 and abs(Qp[0]) > 0.13),
                      clear=0.016, post=face_guard)
        # A lock that came to rest on a shoulder ends there, not along it.
        while len(P) > 4:
            seg = P[-1] - P[-2]
            if head.q(P[-1])[1] < -0.12 and seg[1] > -0.5 * np.linalg.norm(seg):
                P, _N = P[:-1], _N[:-1]
            else:
                break
        if len(P) < 4:
            continue
        C, _n = resample(P, _N, 8, 0.5)
        out.append((C, rng.uniform(0.0065, 0.0085) * head.k, rng.uniform(0, 6.3)))
    return out

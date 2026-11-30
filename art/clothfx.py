"""The fine detail of clothes, painted into the detail atlas (see bake.py).

A garment's geometry carries its silhouette and big folds (garments.py);
everything finer is baked here on the base person, so it rides the mesh's
uvs through every face and body target:

* relief (R): seams as a groove with the seam allowance's ridge beside it,
  topstitching, rib and fabric texture (knit, pique, mesh, denim, canvas,
  rubber tread) and the small folds (armpit drape, elbow, waist bunching,
  jeans whiskers and the folds behind the knee and stacked at the ankle);
* occlusion (G, multiplied into the baked distance-field AO): fold valleys,
  under collars, hems, flaps and inside pockets;
* ink (A): seam and stitch lines, pocket and panel outlines.

Colours stay per vertex (palette), so nothing here tints the cloth, and the
redness channel is left at zero (it is for skin).

Features are placed from the finished garment's base-pose vertices (by the
body topology they were built from: torso columns, arm and leg rings, the
garment's own edge rings), then measured per texel in 3D: a texel's distance
to a seam polyline, to a fold's axis, and so on. Sizes stay at or above the
atlas's texel (a few millimetres on clothes).
"""
import math

import numpy as np

CHUNK = 16384


def unit(v, axis=-1):
    return v / np.maximum(np.linalg.norm(v, axis=axis, keepdims=True), 1e-12)


def ss(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def gauss(x, w):
    return np.exp(-(np.asarray(x) / w) ** 2)


def noise(P, scale, seed=0):
    """Smooth 3D value noise in -1..1 (as bake._noise)."""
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


# --- Geometry on the garment's surface ------------------------------------------------

def polyline_dist(P, L, closed=False):
    """Distance from points P (n, 3) to polyline L (m, 3), with the arc length
    at the nearest point and the polyline's length."""
    L = np.asarray(L, float)
    if closed:
        L = np.vstack([L, L[:1]])
    A, B = L[:-1], L[1:]
    E = B - A
    seg = np.linalg.norm(E, axis=1)
    cum = np.concatenate([[0.0], np.cumsum(seg)])
    ee = np.maximum((E * E).sum(1), 1e-18)
    d_out = np.empty(len(P))
    s_out = np.empty(len(P))
    for c0 in range(0, len(P), CHUNK):
        Q = P[c0:c0 + CHUNK]
        AQ = Q[:, None, :] - A[None]
        t = np.clip((AQ * E[None]).sum(2) / ee[None], 0, 1)
        D = np.linalg.norm(AQ - t[..., None] * E[None], axis=2)
        k = np.argmin(D, axis=1)
        r = np.arange(len(Q))
        d_out[c0:c0 + CHUNK] = D[r, k]
        s_out[c0:c0 + CHUNK] = cum[k] + t[r, k] * seg[k]
    return d_out, s_out, cum[-1]


class Surface:
    """The garment's base-pose vertices and normals, for placing features on it."""

    def __init__(self, G, faces):
        import personbase as PB
        self.G = np.asarray(G, float)
        self.N = PB.mesh_normals(self.G, faces)

    def onto(self, Q):
        """Points moved onto the surface (the tangent plane of the nearest vertex)."""
        Q = np.atleast_2d(np.asarray(Q, float))
        out = []
        for q in Q:
            d = np.linalg.norm(self.G - q, axis=1)
            k = np.argsort(d)[:4]
            w = 1 / np.maximum(d[k], 1e-4)
            n = unit((self.N[k] * w[:, None]).sum(0))
            g = (self.G[k] * w[:, None]).sum(0) / w.sum()
            out.append(q + n * ((g - q) @ n))
        return np.array(out)

    def path(self, ctrl, step=0.008):
        """A polyline through control points, densified and laid on the surface."""
        ctrl = np.asarray(ctrl, float)
        pts = [ctrl[0]]
        for a, b in zip(ctrl[:-1], ctrl[1:]):
            n = max(int(np.linalg.norm(b - a) / step), 1)
            for t in np.linspace(0, 1, n + 1)[1:]:
                pts.append(a + (b - a) * t)
        P = np.array(pts)
        for _ in range(2):
            P = self.onto(P)
        return P

    def normal_at(self, q):
        k = np.argmin(np.linalg.norm(self.G - q, axis=1))
        return self.N[k]


# --- The detail of one garment ------------------------------------------------------

class Fx:
    """A garment's painted detail: a list of operations, each giving relief,
    ink and an occlusion multiplier at texel points. Called by the bake as
    detail(P, N) -> (relief, redness, ink, occlusion)."""

    def __init__(self):
        self.ops = []

    def add(self, fn):
        self.ops.append(fn)
        return fn

    def __call__(self, P, N):
        h = np.zeros(len(P))
        ink = np.zeros(len(P))
        ao = np.ones(len(P))
        for fn in self.ops:
            r = fn(P, N)
            if "h" in r:
                h = h + r["h"]
            if "ink" in r:
                ink = np.maximum(ink, r["ink"])
            if "ao" in r:
                ao = ao * r["ao"]
        return h, np.zeros(len(P)), np.clip(ink, 0, 1), np.clip(ao, 0, 1)

    # Seams and stitching.
    def seam(self, L, closed=False, ink=0.5, ridge=0.0003, side=None, stitch=(), stitch_ink=0.3, dash=None,
             within=None):
        """A sewn seam along L: a dark groove line, the seam allowance's ridge
        beside it and optional lines of topstitching at the given offsets."""
        L = np.asarray(L, float)

        def fn(P, N):
            d, s, _len = polyline_dist(P, L, closed)
            near = d < 0.03
            h = -0.00035 * gauss(d, 0.0016) + ridge * gauss(d - 0.0045, 0.0028)
            k = ink * ss(0.0022, 0.0009, d)
            for off in stitch:
                line = ss(0.0018, 0.0007, np.abs(d - off))
                if dash:
                    line = line * (0.35 + 0.65 * (np.sin(s * 2 * np.pi / dash) > -0.3))
                k = np.maximum(k, stitch_ink * line)
                h = h - 0.00018 * line
            ao = 1 - 0.12 * gauss(d, 0.003)
            if within is not None:
                m = within(P)
                h, k, ao = h * m, k * m, 1 - (1 - ao) * m
            return {"h": h * near, "ink": k * near, "ao": np.where(near, ao, 1.0)}
        return self.add(fn)

    def lines_from(self, L, offsets, closed=True, ink=0.32, relief=-0.00018, sides=None):
        """Stitch lines parallel to an edge polyline L at the given distances
        (a hem's twin needles, a waistband's topstitching). `sides(P)` masks
        which side of the edge counts."""
        L = np.asarray(L, float)

        def fn(P, N):
            d, _s, _l = polyline_dist(P, L, closed)
            k = np.zeros(len(P))
            h = np.zeros(len(P))
            for off in offsets:
                line = ss(0.0019, 0.0007, np.abs(d - off))
                k = np.maximum(k, ink * line)
                h += relief * line
            if sides is not None:
                m = sides(P)
                k, h = k * m, h * m
            return {"h": h, "ink": k}
        return self.add(fn)

    # Folds.
    def fold(self, a, b, width, height, ao=0.22, bend=None):
        """A soft fold: a ridge from a to b, fullest a third of the way along
        and tapering to both ends, with shadowed valleys either side."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        L = np.array([a, (a + b) / 2 + (bend if bend is not None else 0), b])

        def fn(P, N):
            lo = np.minimum(a, b) - width * 3
            hi = np.maximum(a, b) + width * 3
            box = np.all((P > lo - 0.03) & (P < hi + 0.03), axis=1)
            h = np.zeros(len(P))
            o = np.ones(len(P))
            if box.any():
                d, s, ln = polyline_dist(P[box], L)
                t = s / max(ln, 1e-9)
                env = np.sin(np.pi * np.clip(t, 0, 1)) ** 0.8 * (1 - 0.35 * t) * ss(0.0, 0.3, t) * ss(1.0, 0.85, t)
                h[box] = height * env * (gauss(d, width) - 0.45 * gauss(d - 1.6 * width, 0.7 * width))
                o[box] = 1 - ao * env * gauss(d - 1.5 * width, 0.8 * width)
            return {"h": h, "ao": o}
        return self.add(fn)

    def fan(self, surf, apex, dirs, length, width, height, ao=0.2, spread=0.0):
        """Folds radiating from apex along each direction (laid on the surface)."""
        for i, d in enumerate(dirs):
            d = unit(np.asarray(d, float))
            ln = length * (1 - spread * (i % 2))
            start = surf.onto(apex + d * 0.015)[0]
            end = surf.onto(apex + d * ln)[0]
            mid = surf.onto(apex + d * ln * 0.5)[0]
            self.fold(start, end, width, height, ao, bend=(mid - (start + end) / 2))

    def mask_ao(self, fn_mask, amount):
        """Occlusion where fn_mask(P, N) is high."""
        def fn(P, N):
            return {"ao": 1 - amount * np.clip(fn_mask(P, N), 0, 1)}
        return self.add(fn)

    def relief(self, fn_h):
        def fn(P, N):
            return {"h": fn_h(P, N)}
        return self.add(fn)

    def inks(self, fn_k):
        def fn(P, N):
            return {"ink": fn_k(P, N)}
        return self.add(fn)


# --- Fabrics -------------------------------------------------------------------------

def knit(P, N):
    """Jersey knit: a fine slub and the soft unevenness of a washed tee."""
    return 0.00028 * noise(P, 0.045, 1) + 0.00009 * noise(P, 0.009, 2) + 0.00005 * noise(P * [1, 0.3, 1], 0.004, 3)


def pique(P, N):
    """Polo pique: a fine cellular texture over the knit's slub."""
    cells = np.sin(P[:, 0] * 2 * np.pi / 0.005) * np.sin(P[:, 1] * 2 * np.pi / 0.005) * np.sin(P[:, 2] * 2 * np.pi / 0.005)
    return 0.00022 * noise(P, 0.05, 4) + 0.00008 * cells


def mesh_holes(P, N, pitch=0.0095):
    """Sports mesh: rows of small holes, offset row to row."""
    y = P[:, 1] / pitch
    row = np.floor(y)
    x = (P[:, 0] + P[:, 2]) / pitch + 0.5 * (row % 2)
    fx, fy = x - np.floor(x) - 0.5, y - row - 0.5
    hole = ss(0.3, 0.16, np.hypot(fx, fy))
    return -0.0004 * hole, hole


def denim(P, N):
    """Denim: warp streaks (slubby yarn) and a diagonal twill."""
    streak = noise(P * np.array([1.0, 0.08, 1.0]), 0.006, 5)
    tw = np.sin((P[:, 1] + 0.55 * (P[:, 0] + P[:, 2])) * 2 * np.pi / 0.0075)
    return 0.00012 * streak + 0.00006 * tw + 0.00018 * noise(P, 0.05, 6)


def canvas(P, N):
    """Cotton canvas / twill for cargo pants: a firmer, even weave."""
    w = np.sin(P[:, 1] * 2 * np.pi / 0.006) * np.sin((P[:, 0] + P[:, 2]) * 2 * np.pi / 0.006)
    return 0.00006 * w + 0.00022 * noise(P, 0.05, 7) + 0.00006 * noise(P, 0.01, 8)


def rib(P, axis_c, pitch_angle):
    """Rib knit lines running along a band: ridges every `pitch_angle` radians round axis_c."""
    a = np.arctan2(P[:, 0] - axis_c[0], P[:, 2] - axis_c[2])
    return np.sin(a / pitch_angle * 2 * np.pi)


# --- Tops ----------------------------------------------------------------------------

def _shell_g(shell, ctx, sv):
    li = shell.loc.get(int(sv))
    return None if li is None else int(shell.ids[li])


def top_detail(ctx, p, shell, style):
    """Seams, hems, rib, collar and fold detail of a top (garments.top)."""
    import bodymesh as BM
    G = p.eval(ctx.base)
    surf = Surface(G, p.faces)
    fx = Fx()
    b = ctx.b
    edges = getattr(p, "edges", {})
    fabric = {"polo": pique, "uniform": None, "blouse": None, "floral": None, "linen": None}.get(style, knit)
    if style == "jersey":
        def jersey_fabric(P, N):
            h, hole = mesh_holes(P, N)
            return {"h": 0.5 * h + 0.00015 * noise(P, 0.05, 9), "ao": 1 - 0.1 * hole}
        fx.add(jersey_fabric)
    elif style == "sando":
        # Ribbed knit: fine vertical ribs round the body.
        def sando_rib(P, N):
            a = np.arctan2(P[:, 0], P[:, 2] - BM.axis_z(b, P[:, 1]))
            r = np.hypot(P[:, 0], P[:, 2])
            return {"h": 0.00016 * np.sin(a * r / 0.007 * 2 * np.pi) + knit(P, N) * 0.6}
        fx.add(sando_rib)
    elif fabric is not None:
        fx.relief(fabric)
    else:
        # Woven shirting: smoother, with a crisp hand.
        fx.relief(lambda P, N: 0.0002 * noise(P, 0.05, 11) + 0.00004 * noise(P, 0.006, 12))
    sleeveless = style in ("sando", "jersey")
    rows, cols = None, None
    for s in (1, -1):
        ring0 = [_shell_g(shell, ctx, v) for v in ctx.arm_rings[s][0]]
        ring0 = [g for g in ring0 if g is not None]
        if len(ring0) < 8:
            continue
        R0 = G[ring0]
        shoulder = R0[np.argmax(R0[:, 1])]
        armpit = R0[np.argmin(R0[:, 1])]
        # Side seam: torso column 8 (left) or 24 (right), armpit to hem.
        col = 8 if s > 0 else BM.NT - 8
        side = [(r, _shell_g(shell, ctx, ctx.torso.get((r, col)))) for r in range(0, 11)]
        side = [G[g] for r, g in sorted(side, reverse=True) if g is not None]
        if side:
            low = np.array(side[-1])
            hem_pts = edges.get("hem")
            if hem_pts is not None:
                H = G[hem_pts]
                low2 = H[np.argmin(np.linalg.norm(H[:, [0, 2]] - low[[0, 2]], axis=1))]
                side.append(low2 + (low2 - low) * 0.0)
            fx.seam(surf.path([armpit] + side), stitch=(0.006,) if style in ("polo", "uniform", "blouse") else ())
        if not sleeveless:
            # The armscye: the sleeve set into the body, topstitched on the body side.
            fx.seam(R0, closed=True, stitch=(0.0055,), stitch_ink=0.22)
            # Under the sleeve: arm column 14/15, down the inside of the arm.
            j = 14
            und = [_shell_g(shell, ctx, ctx.arm_rings[s][i][j]) for i in range(0, 13)]
            und = [G[g] for g in und if g is not None]
            if len(und) > 1:
                fx.seam(surf.path(und))
        # Shoulder seam: from the neckline's side to the top of the armscye.
        hi = edges.get("neck_base")
        if hi is not None:
            Nk = G[hi]
            cand = Nk[(Nk[:, 0] * s) > 0.015]
            if len(cand):
                nk = cand[np.argmin(np.abs(cand[:, 2] - shoulder[2]) - 0.2 * np.abs(cand[:, 0]))]
                fx.seam(surf.path([nk, shoulder]), stitch=(0.005,) if style in ("polo", "uniform") else ())
        # Drape folds from the armpit: toward the chest and the shoulder
        # blade, and (with sleeves) down the sleeve's underside.
        if not sleeveless:
            ap = surf.onto(armpit + np.array([-s * 0.01, -0.005, 0.0]))[0]
            dirs = [(-s * 0.8, -0.5, 0.55), (-s * 0.75, -0.25, 0.75), (-s * 0.8, -0.55, -0.5),
                    (-s * 0.75, -0.2, -0.75), (-s * 0.6, -0.9, 0.1)]
            fx.fan(surf, ap, dirs, 0.085, 0.006, 0.0011, ao=0.25, spread=0.35)
            # Sleeve-cap pull lines: from the top of the shoulder diagonally down the sleeve.
            for dz in (0.5, -0.5):
                a_ = surf.onto(shoulder + np.array([s * 0.02, -0.01, dz * 0.03]))[0]
                e_ = surf.onto(shoulder + np.array([s * 0.045, -0.07, dz * 0.045]))[0]
                fx.fold(a_, e_, 0.005, 0.0007, ao=0.12)
    # Hems: twin-needle stitching above a turned-up hem, and the hem's shadow.
    for key, off in (("hem", (0.016, 0.022)), ("sleeve", (0.012, 0.018))):
        loops = edges.get(key)
        if loops is None:
            continue
        loops = [loops] if isinstance(loops[0], (int, np.integer)) else loops
        for L in loops:
            fx.lines_from(G[L], off, ink=0.3)
            Lp = G[L]
            fx.add(lambda P, N, Lp=Lp: {"ao": 1 - 0.18 * gauss(polyline_dist(P, Lp, True)[0] - 0.002, 0.004)})
    # Neck rib.
    if "neck" in edges:
        top_l = G[edges["neck"]]
        base_l = G[edges["neck_base"]]
        c = base_l.mean(0)
        fx.seam(base_l, closed=True, stitch=(0.006,) if style != "sando" else (), stitch_ink=0.25)

        def neck_rib(P, N, top_l=top_l, base_l=base_l, c=c):
            d_top, _s, _l = polyline_dist(P, top_l, True)
            d_base, _s2, _l2 = polyline_dist(P, base_l, True)
            band = (d_base + d_top < np.linalg.norm(top_l.mean(0) - base_l.mean(0)) + 0.02) & (d_base < 0.03)
            r = rib(P, c, 2 * np.pi / 70)
            return {"h": 0.0002 * r * band, "ao": 1 - 0.1 * band * gauss(d_base, 0.004)}
        fx.add(neck_rib)
    # Waist: where an untucked top meets the waistband it bunches into soft
    # horizontal folds at the sides and back.
    if style not in ("uniform", "rolled", "shirtup"):
        yb = b.hip_y + 0.05

        def bunch(P, N):
            az = BM.axis_z(b, P[:, 1])
            ang = np.arctan2(P[:, 0], P[:, 2] - az)
            sides = ss(0.6, 1.3, np.abs(ang))
            m = ss(yb + 0.1, yb + 0.02, P[:, 1]) * sides
            wav = np.sin((P[:, 1] + 0.01 * noise(P, 0.04, 13)) * 2 * np.pi / 0.028 + ang * 1.3)
            amp = 0.5 + 0.5 * noise(P, 0.06, 15)
            return {"h": 0.0007 * m * wav * amp, "ao": 1 - 0.14 * m * amp * ss(0.2, 0.9, -wav)}
        fx.add(bunch)
    else:
        # Tucked: gathers fanning up from the waistband.
        yb = b.hip_y + 0.09

        def gathers(P, N):
            az = BM.axis_z(b, P[:, 1])
            ang = np.arctan2(P[:, 0], P[:, 2] - az)
            m = ss(yb + 0.09, yb, P[:, 1]) * ss(yb - 0.03, yb, P[:, 1])
            wav = np.sin(ang * 20 + 0.6 * noise(P, 0.05, 14))
            return {"h": 0.0009 * m * wav, "ao": 1 - 0.2 * m * ss(0.3, 1.0, -wav)}
        fx.add(gathers)
    # Construction by style.
    front_c = surf.onto(np.array([0.0, b.neck_y - 0.06, 0.2]))[0]
    if style == "polo":
        # The placket: two lines down from the neck, closed with a box at the bottom.
        y0, y1, w = b.neck_y - 0.045, b.neck_y - 0.175, 0.015
        _placket(fx, surf, y0, y1, w)
    elif style == "uniform":
        y0, y1, w = b.neck_y - 0.04, b.hip_y - 0.02, 0.016
        _placket(fx, surf, y0, y1, w, box=False)
        # A breast pocket on the left chest.
        cx, cy = 0.075, b.neck_y - 0.16
        _patch_pocket(fx, surf, cx, cy, 0.1, 0.11, front=True, flap=False)
        # The back yoke seam across the shoulder blades.
        yy = b.neck_y - 0.09
        pts = [np.array([x, yy - 0.01 * (abs(x) / 0.2) ** 2, -0.3]) for x in np.linspace(-0.19, 0.19, 15)]
        fx.seam(surf.path(_onto_back(surf, pts)), stitch=(0.006,))
    elif style == "blouse":
        # Bust darts: from the side seam toward the bust point, and up from the waist.
        for s in (1, -1):
            sk = np.array([v for (r, k), v in ctx.torso.items() if 7 <= r <= 11])
            Q = ctx.P0[sk]
            m = (Q[:, 0] * s > 0.03) & (Q[:, 2] > 0)
            apex = Q[m][np.argmax(Q[m][:, 2])]
            ap = surf.onto(apex + np.array([0, 0, 0.02]))[0]
            st = surf.onto(np.array([s * 0.16, apex[1] - 0.04, 0.0]))[0]
            st = _front(surf, s * (abs(st[0]) - 0.01), apex[1] - 0.04) if st[2] < 0 else st
            fx.seam(surf.path([st, st + (ap - st) * 0.7]), ink=0.3)
            wa = _front(surf, apex[0] * 0.95, b.hip_y + 0.1)
            fx.seam(surf.path([wa, _front(surf, apex[0] * 0.97, apex[1] - 0.035)]), ink=0.3)
        _placket(fx, surf, b.neck_y - 0.05, b.hip_y + 0.0, 0.013, box=False)
    elif style == "jersey":
        # Side panels down from the armholes, set in with a seam.
        for s in (1, -1):
            for dz in (0.045, -0.045):
                q0 = surf.onto(np.array([s * 0.16, b.neck_y - 0.2, dz]))[0]
                q1 = surf.onto(np.array([s * 0.16, b.hip_y + 0.0, dz]))[0]
                fx.seam(surf.path([q0, q1]))
    if "collar" in edges:
        # Under a collar's fall: occlusion on the shirt, and the collar's edge stitching.
        Lc = G[edges["collar"]]
        fx.lines_from(Lc, (0.005,), closed=False, ink=0.25)
        Lb = G[edges["neck_base"]]
        fx.add(lambda P, N, Lb=Lb: {"ao": 1 - 0.3 * gauss(polyline_dist(P, Lb, True)[0], 0.018)})
    p.detail = fx
    del front_c
    return fx


def _onto_back(surf, pts):
    """Points given by (x, y) laid on the back of the garment."""
    out = []
    cand = surf.G[surf.G[:, 2] < 0]
    for q in pts:
        k = np.argmin(np.linalg.norm(cand[:, :2] - q[:2], axis=1))
        g = cand[k].copy()
        g[0], g[1] = q[0], q[1]
        out.append(surf.onto(surf.onto(g)[0])[0])
    return np.array(out)


def _front(surf, x, y):
    cand = surf.G[surf.G[:, 2] > 0]
    k = np.argmin(np.linalg.norm(cand[:, :2] - np.array([x, y]), axis=1))
    q = cand[k].copy()
    q[0], q[1] = x, y
    return surf.onto(q)[0]


def _placket(fx, surf, y0, y1, w, box=True):
    """A front button placket: twin lines down the centre front."""
    for x in (-w, w):
        fx.seam(surf.path([_front(surf, x, y0), _front(surf, x, y1)]), ink=0.4, stitch=())
    if box:
        fx.seam(surf.path([_front(surf, -w, y1), _front(surf, w, y1)]), ink=0.4)
    # The placket stands a little proud of the shirt.
    a, b_ = _front(surf, 0, y0), _front(surf, 0, y1)
    L = np.array([a, b_])

    def fn(P, N):
        d, s, ln = polyline_dist(P, L)
        inside = ss(w + 0.002, w - 0.002, d) * (P[:, 2] > 0)
        return {"h": 0.0004 * inside}
    fx.add(fn)


def _patch_pocket(fx, surf, cx, cy, w, h, front=True, flap=False, rivets=False, ink=0.45, bottom_point=0.0,
                  stitch=(0.005,)):
    """A patch pocket: outline seam with topstitching, raised slightly, shadow at its mouth."""
    pick = _front if front else (lambda s_, x, y: _onto_back(s_, [np.array([x, y, -0.3])])[0])
    corners = [(cx - w / 2, cy), (cx - w / 2, cy - h), (cx, cy - h - bottom_point), (cx + w / 2, cy - h), (cx + w / 2, cy)]
    pts = [pick(surf, x, y) for x, y in corners]
    L = surf.path(pts)
    fx.seam(L, ink=ink, stitch=stitch)
    mouth = surf.path([pts[0], pts[-1]])
    poly2 = np.array(corners)

    def fn(P, N):
        x, y = P[:, 0], P[:, 1]
        side = (P[:, 2] > 0) if front else (P[:, 2] < 0)
        inside = (x > cx - w / 2) & (x < cx + w / 2) & (y < cy) & (y > cy - h - bottom_point * (1 - np.abs(x - cx) / (w / 2)))
        d, _s, _l = polyline_dist(P, mouth)
        return {"h": 0.00045 * (inside & side), "ao": 1 - 0.25 * gauss(d, 0.003) * (y < cy + 0.001) * side,
                "ink": 0.3 * ss(0.002, 0.0008, d) * side}
    fx.add(fn)
    del poly2
    return L


# --- Bottoms -------------------------------------------------------------------------

def _leg_col(shell, ctx, s, j, upto):
    out = []
    for i in range(0, upto + 1):
        g = _shell_g(shell, ctx, ctx.leg_rings[s][i][j])
        if g is not None:
            out.append(g)
    return out


def bottom_detail(ctx, p, shell, style):
    """Waistband, fly, pockets, yoke, seams and folds of trousers and shorts."""
    import bodymesh as BM
    G = p.eval(ctx.base)
    surf = Surface(G, p.faces)
    fx = Fx()
    b = ctx.b
    edges = getattr(p, "edges", {})
    jeans = style == "jeans"
    fabric = {"jeans": denim, "cargo": canvas}.get(style)
    if fabric is not None:
        fx.relief(fabric)
    else:
        fx.relief(lambda P, N: 0.0002 * noise(P, 0.05, 21) + 0.00006 * noise(P, 0.008, 22))
    wb = G[edges["waist_base"]]
    wt = G[edges["waist_top"]]
    y_wb = wb[:, 1].mean()
    hem_ring = {"jeans": 17, "shorts": 6, "cargo": 8, "elephant": 17}.get(style, 6)
    # Waistband: the seam joining it to the body, topstitching along both edges.
    fx.seam(wb, closed=True, ink=0.45, stitch=(0.005,), stitch_ink=0.3 if jeans else 0.2)
    fx.lines_from(wt, (0.006,), ink=0.3 if jeans else 0.2)
    fx.add(lambda P, N, wb=wb: {"ao": 1 - 0.22 * gauss(polyline_dist(P, wb, True)[0] + 0.0, 0.004) * (P[:, 1] < wb[:, 1].mean() + 0.002)})
    # Out- and inseams down each leg.
    for s in (1, -1):
        out_ = _leg_col(shell, ctx, s, 8, hem_ring)
        ins = _leg_col(shell, ctx, s, 18, hem_ring)
        if out_:
            L = G[out_]
            top = surf.onto(L[0] + np.array([0, y_wb - L[0][1] - 0.002, 0]))[0]
            fx.seam(surf.path(np.vstack([[top], L])), stitch=(0.006,) if jeans else ())
        if len(ins) > 1:
            fx.seam(surf.path(G[ins]), stitch=(0.005, 0.011) if jeans else (0.005,), stitch_ink=0.3)
        # Hem stitching.
    for L in edges.get("hems", []):
        Lp = G[L]
        fx.lines_from(Lp, (0.012,) if jeans else (0.018,), ink=0.32)
        fx.add(lambda P, N, Lp=Lp: {"ao": 1 - 0.15 * gauss(polyline_dist(P, Lp, True)[0], 0.004)})
    front = lambda x, y: _front(surf, x, y)
    yc = b.hip_y - 0.07                       # roughly the crotch
    if style in ("jeans", "shorts", "cargo"):
        # Fly: a J-stitch on the left front panel and the centre seam below it.
        fl = [front(0.034, y_wb - 0.004), front(0.034, yc + 0.07), front(0.028, yc + 0.045), front(0.014, yc + 0.03),
              front(0.0, yc + 0.026)]
        fx.seam(surf.path(fl), ink=0.4, ridge=0.0004, stitch=(0.006,) if jeans else ())
        fx.seam(surf.path([front(0.0, y_wb - 0.004), front(0.0, yc + 0.03), front(0.0, yc - 0.03)]), ink=0.4)
        # Front pockets: a scooped opening from the waistband to the side seam.
        for s in (1, -1):
            if jeans:
                pts = [front(s * 0.092, y_wb - 0.004), front(s * 0.105, y_wb - 0.035), front(s * 0.125, y_wb - 0.07),
                       front(s * 0.15, y_wb - 0.085)]
            else:
                # Slant pockets.
                pts = [front(s * 0.1, y_wb - 0.004), front(s * 0.14, y_wb - 0.12)]
            Lp = surf.path(pts)
            fx.seam(Lp, ink=0.5, ridge=0.0005, stitch=(0.006,) if jeans else (0.005,))
            fx.add(lambda P, N, Lp=Lp, s=s: {"ao": 1 - 0.3 * gauss(polyline_dist(P, Lp)[0], 0.004) *
                                              ((P[:, 0] * s) > np.interp(P[:, 1], Lp[::-1, 1], np.abs(Lp[::-1, 0])) - 0.002)})
            if jeans:
                # Rivets at the pocket's corners.
                for q in (pts[0] + np.array([s * 0.004, -0.008, 0]), Lp[-1] + np.array([0, 0.004, 0])):
                    qq = surf.onto(q)[0]
                    fx.add(lambda P, N, qq=qq: {"h": 0.0008 * gauss(np.linalg.norm(P - qq, axis=1), 0.0028),
                                                "ink": 0.25 * ss(0.0035, 0.002, np.linalg.norm(P - qq, axis=1))})
        if jeans:
            # The coin pocket inside the right front pocket.
            _patch_pocket(fx, surf, -0.118, y_wb - 0.012, 0.045, 0.05, ink=0.4, stitch=(0.004,))
        # The back: a yoke dipping to the centre back seam, and patch pockets.
        back = lambda x, y: _onto_back(surf, [np.array([x, y, -0.3])])[0]
        if jeans:
            yk = [back(x, y_wb - 0.05 - 0.035 * (1 - abs(x) / 0.17)) for x in np.linspace(-0.17, 0.17, 13)]
            fx.seam(surf.path(yk), stitch=(0.006,), stitch_ink=0.3)
            y_pk = y_wb - 0.095
        else:
            y_pk = y_wb - 0.06
        fx.seam(surf.path([back(0.0, y_wb - 0.004), back(0.0, yc)]), stitch=(0.006,) if jeans else ())
        for s in (1, -1):
            if jeans:
                _patch_pocket(fx, surf, s * 0.078, y_pk, 0.125, 0.12, front=False, bottom_point=0.022,
                              stitch=(0.005, 0.009))
            elif style == "cargo":
                _patch_pocket(fx, surf, s * 0.078, y_pk, 0.12, 0.12, front=False, stitch=(0.005,))
                # Its flap.
                _patch_pocket(fx, surf, s * 0.078, y_pk + 0.012, 0.13, 0.04, front=False, stitch=(0.004,))
            else:
                # A welt pocket: a slit with lips.
                Lw = surf.path([back(s * 0.03, y_pk), back(s * 0.12, y_pk)])
                fx.seam(Lw, ink=0.6, ridge=0.0005)
    # Folds.
    for s in (1, -1):
        if style in ("jeans", "shorts", "cargo", "elephant"):
            # Whiskers: soft creases fanning from the crotch over the top of the thigh.
            for k, (dy, dx) in enumerate(((0.0, 0.1), (0.02, 0.11), (0.04, 0.1), (-0.02, 0.09))):
                a = front(s * 0.035, yc + 0.035 + dy * 0.4)
                e = front(s * (0.035 + dx), yc + 0.06 + dy)
                fx.fold(a, e, 0.004, 0.0007 * (1 - 0.15 * k), ao=-0.12 if jeans else 0.1)
        # Behind the knee: horizontal folds (honeycombs on jeans).
        if hem_ring >= 9:
            R7 = [G[g] for g in _leg_col(shell, ctx, s, 13, 9)]
            if len(R7) >= 9:
                kb = R7[7]
                for k, dy in enumerate((-0.02, 0.0, 0.022)):
                    c = surf.onto(kb + np.array([0, dy, 0]))[0]
                    w = np.array([0.035 - 0.006 * abs(k - 1), 0, 0])
                    fx.fold(surf.onto(c - w)[0], surf.onto(c + w)[0], 0.0045, 0.001, ao=0.25)
            # Fronts of the knees: a little lighter (worn).
            if jeans:
                R8 = [G[g] for g in _leg_col(shell, ctx, s, 3, 8)]
                if len(R8) >= 8:
                    kn = R8[7]
                    fx.add(lambda P, N, kn=kn: {"ao": 1 + 0.08 * gauss(np.linalg.norm(P - kn, axis=1), 0.05)})
        if jeans:
            # Stacked folds over the ankle: short horizontal creases round the bottom of the leg.
            yb_ = b.ankle_y + 0.01

            def stack(P, N, s=s, yb_=yb_):
                side = (P[:, 0] * s) > 0.02
                m = ss(yb_ + 0.13, yb_ + 0.03, P[:, 1]) * side
                ang = np.arctan2(P[:, 0] - s * 0.087, P[:, 2])
                wav = np.sin(P[:, 1] * 2 * np.pi / 0.03 + 1.7 * np.sin(ang * 2 + s) + 0.8 * noise(P, 0.03, 23))
                return {"h": 0.0009 * m * wav, "ao": 1 - 0.15 * m * ss(0.3, 1.0, -wav)}
            fx.add(stack)
    if jeans:
        # Denim fades where it wears: the fronts of the thighs; seams and folds stay dark.
        def fade(P, N):
            front_ = ss(-0.2, 0.6, N[:, 2])
            thigh = ss(b.hip_y - 0.02, b.hip_y - 0.12, P[:, 1]) * ss(b.knee_y - 0.05, b.knee_y + 0.08, P[:, 1])
            return {"ao": 0.9 + 0.1 * front_ * thigh}
        fx.add(fade)
    p.detail = fx
    return fx


def skirt_detail(ctx, p, style):
    """A school skirt: waistband stitching, pressed pleat creases, a deep hem."""
    G = p.eval(ctx.base)
    fx = Fx()
    edges = p.edges
    fx.relief(lambda P, N: 0.00022 * noise(P, 0.05, 31) + 0.00005 * noise(P, 0.008, 32))
    wb, wt = G[edges["waist_base"]], G[edges["waist_top"]]
    fx.seam(wb, closed=True, ink=0.4, stitch=(0.005,))
    fx.lines_from(wt, (0.006,), ink=0.25)
    for L in edges["pleats"]:
        Lp = G[L]
        fx.seam(Lp, ink=0.28, ridge=0.0004)
        fx.add(lambda P, N, Lp=Lp: {"ao": 1 - 0.2 * gauss(polyline_dist(P, Lp)[0] - 0.008, 0.006)})
    for L in edges["hems"]:
        fx.lines_from(G[L], (0.03,), ink=0.25)
    p.detail = fx
    return fx


# --- Footwear ------------------------------------------------------------------------

def _per_foot(ctx, kw, fn):
    """Run fn(L, N_local, last, s) on each foot's texels in its local frame."""
    import garments as G
    lasts = {s: G.Last(ctx.base, s, **kw) for s in (1, -1)}

    def call(P, N):
        out = {"h": np.zeros(len(P)), "ink": np.zeros(len(P)), "ao": np.ones(len(P))}
        for s, last in lasts.items():
            m = (P[:, 0] * s) > 0
            if not m.any():
                continue
            fl = last.fl
            L = fl.local(P[m])
            NL = np.stack([N[m] @ fl.out, N[m][:, 1], N[m] @ fl.fwd], 1)
            r = fn(L, NL, last, s)
            for k in r:
                if k == "ink":
                    out[k][m] = np.maximum(out[k][m], r[k])
                elif k == "ao":
                    out[k][m] = out[k][m] * r[k]
                else:
                    out[k][m] = out[k][m] + r[k]
        return out
    return call


def _line(d, w=0.0011, ink=0.45):
    return ink * ss(w * 1.8, w * 0.6, np.abs(d))


def shoe_detail(ctx, p, shell, style, kw):
    """Sneaker and boot uppers: toe cap, eyestays and eyelets, heel counter,
    foxing and the collar's stitching; the midsole's groove and the tread."""
    fx = Fx()
    boots = style == "boots"
    eyelets = p.eyelets
    G = p.eval(ctx.base)
    collars = [G[c] for _l, c in p.edges.get("collar", [])]

    def upper(L, N, last, s):
        x, y, z = L[:, 0], L[:, 1], L[:, 2]
        W = last.width(z)
        Sy = last.sole_top(z)
        Ht = last.height(z)
        on = y > Sy + 0.0005
        h = np.zeros(len(L))
        ink = np.zeros(len(L))
        ao = np.ones(len(L))
        ax = np.clip(np.abs(x) / W, 0, 1)
        # Fabric: a breathable mesh on a sneaker's quarters, leather and suede elsewhere.
        if not boots:
            hole = ss(0.32, 0.18, np.hypot((z / 0.0045) % 1 - 0.5, (y / 0.0045 + 0.5 * np.floor(z / 0.0045)) % 1 - 0.5))
            quarter = ss(0.12, 0.25, ax) * ss(last.z1 - 0.06, last.z1 - 0.09, z) * ss(-0.02, 0.01, z) * on
            h += -0.0003 * hole * quarter
            ao *= 1 - 0.12 * hole * quarter
        else:
            h += 0.00005 * noise(L, 0.003, 41) + 0.00008 * noise(L, 0.02, 42)
        # Toe cap: across the vamp, its edge sweeping back toward the sole.
        zc = last.front() - 0.05 + 0.012 * ax ** 2
        d = z - zc
        h += 0.0004 * ss(-0.001, 0.002, d) * on
        ink = np.maximum(ink, _line(d) * on)
        ink = np.maximum(ink, _line(d - 0.004, 0.0008, 0.3) * on)
        # Flex creases across the vamp behind the toe cap.
        flex = gauss(z - (zc - 0.014), 0.012) * ss(0.4, 0.1, ax) * on
        h += 0.0007 * flex * np.sin((z - zc) * 2 * np.pi / 0.009 + 1.5 * ax)
        ao *= 1 - 0.12 * flex * ss(0.2, 1.0, -np.sin((z - zc) * 2 * np.pi / 0.009 + 1.5 * ax))
        # Foxing / mudguard: a panel line round the shoe above the sole.
        fox = y - (Sy + (0.012 if not boots else 0.018))
        ink = np.maximum(ink, _line(fox, 0.001, 0.35) * on * (z < zc))
        h += 0.0003 * ss(0.001, -0.001, fox) * on
        # Heel counter: from the sole forward of the heel up to the collar.
        dh = z - (-0.002 * last.fl.f - 0.6 * (y - Sy))
        ink = np.maximum(ink, _line(dh) * on * (y < Ht))
        ink = np.maximum(ink, _line(dh + 0.004, 0.0008, 0.3) * on * (y < Ht))
        h += 0.0005 * ss(0.002, -0.002, dh) * on
        # Upper meets sole: a dark crease.
        ao *= 1 - 0.35 * gauss(y - Sy, 0.004) * (y > Sy - 0.002)
        # The sole: midsole groove, the outsole's edge, tread underneath.
        below = y <= Sy + 0.0005
        if not boots:
            g = y - Sy * 0.5
            h -= 0.0006 * gauss(g, 0.0012) * below
            ink = np.maximum(ink, 0.15 * gauss(g, 0.0008) * below)
            ink = np.maximum(ink, 0.35 * gauss(y - 0.0057, 0.0007) * below)
        else:
            # Welt stitching and a lugged edge.
            ink = np.maximum(ink, 0.4 * gauss(y - (Sy - 0.003), 0.0008) * below)
            lug = np.sin(z * 2 * np.pi / 0.014) * (y < 0.018)
            h += 0.0008 * lug * below * (N[:, 1] > -0.5)
        bottom = N[:, 1] < -0.6
        tread = np.sin((z + 0.6 * np.abs(x)) * 2 * np.pi / (0.011 if not boots else 0.018))
        h += (0.0009 if not boots else 0.0018) * ss(-0.2, 0.3, tread) * bottom
        ao *= 1 - 0.3 * ss(0.3, -0.3, tread) * bottom
        return {"h": h, "ink": ink, "ao": ao}
    fx.add(_per_foot(ctx, kw, upper))
    # Eyelets and eyestays.
    for s, (A_, B_) in eyelets.items():
        for row in (A_, B_):
            R = np.array(row)
            for q in R:
                fx.add(lambda P, N, q=q: {"ink": 0.55 * ss(0.0016, 0.0008, np.abs(np.linalg.norm(P - q, axis=1) - 0.0028)),
                                          "h": 0.0004 * gauss(np.linalg.norm(P - q, axis=1) - 0.0028, 0.0012)})
            # The eyestay's edge, outside the row.
            c = (np.array(A_) + np.array(B_)) / 2
            off = R + (R - c) / np.maximum(np.linalg.norm(R - c, axis=1, keepdims=True), 1e-9) * 0.009
            fx.seam(off, ink=0.4, stitch=(0.004,), stitch_ink=0.25)
    for C in collars:
        fx.lines_from(C, (0.006,), ink=0.3)
        fx.add(lambda P, N, C=C: {"ao": 1 - 0.2 * gauss(polyline_dist(P, C, True)[0] - 0.012, 0.006)})
    p.detail = fx
    return fx


def slipper_detail(ctx, p, kw):
    """Tsinelas: a pebbled footbed, the two layers of the sole's edge, a
    rice-grain tread underneath."""
    fx = Fx()

    def fn(L, N, last, s):
        x, y, z = L[:, 0], L[:, 1], L[:, 2]
        Sy = last.sole_top(z)
        top = (N[:, 1] > 0.6) & (y > Sy - 0.002)
        bottom = N[:, 1] < -0.6
        h = 0.00025 * noise(L, 0.003, 51) * top
        grain = np.sin(z * 2 * np.pi / 0.008) * np.sin((x + 0.4 * z) * 2 * np.pi / 0.006)
        h += 0.0007 * ss(0.2, 0.6, grain) * bottom
        side = ~top & ~bottom
        ink = 0.4 * gauss(y - 0.0045, 0.0008) * side
        # The footbed darkens where the foot rests (heel and ball).
        rest = (gauss(z - last.z0 - 0.03, 0.025) + gauss(z - 0.12 * last.fl.f, 0.03)) * gauss(x, 0.03) * top
        ao = (1 - 0.12 * rest) * (1 - 0.25 * ss(0.3, -0.3, grain) * bottom)
        return {"h": h, "ink": ink, "ao": ao}
    fx.add(_per_foot(ctx, kw, fn))
    p.detail = fx
    return fx


def socks_detail(ctx, p):
    """White socks: knit, a ribbed cuff, the toe seam."""
    fx = Fx()
    b = ctx.b
    fx.relief(lambda P, N: 0.00015 * noise(P, 0.004, 61) + 0.0002 * noise(P, 0.03, 62))

    def cuff(P, N):
        out = np.zeros(len(P))
        for s in (1, -1):
            an = np.asarray(b.ankle[s], float)
            m = (P[:, 0] * s > 0) & (P[:, 1] > 0.13)
            a = np.arctan2(P[:, 0] - an[0], P[:, 2] - an[2])
            out += 0.0002 * np.sin(a * 36) * m
        return out
    fx.relief(cuff)
    p.detail = fx
    return fx


# --- Hats ----------------------------------------------------------------------------

def hat_detail(ctx, p, style):
    """Caps: six crown panels with their seams, eyelets and the brim's rows
    of stitching. A salakot's woven buri; a towel's terry."""
    fx = Fx()
    G = p.eval(ctx.base)
    c = np.asarray(ctx.hc, float)
    k = ctx.hk
    if style in ("cap", "unit_cap"):
        surf = Surface(G, p.faces)
        fx.relief(lambda P, N: 0.00005 * noise(P, 0.004, 71) + 0.0001 * noise(P, 0.03, 72))
        top = G[np.argmax(G[:, 1])]
        rel = G - c
        crown = rel[:, 1] > 0.03 * k
        r_crown = np.linalg.norm(rel[crown], axis=1).max() * 1.3
        for az in np.radians([30, 90, 150, 210, 270, 330]):
            pts = [top]
            for el in np.radians(np.linspace(80, 18, 9)):
                d = np.array([np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el)])
                pts.append(c + d * r_crown)
            path = surf.path(np.array(pts))
            fx.seam(path, ink=0.4, ridge=0.0004, stitch=(0.004,), stitch_ink=0.25)
            # An eyelet in each panel.
            d = np.array([np.sin(az + 0.52) * np.cos(0.9), np.sin(0.9), np.cos(az + 0.52) * np.cos(0.9)])
            e = surf.onto(surf.onto(c + d * r_crown)[0])[0]
            fx.add(lambda P, N, e=e: {"ink": 0.6 * ss(0.0035, 0.0018, np.linalg.norm(P - e, axis=1)),
                                      "h": -0.0004 * gauss(np.linalg.norm(P - e, axis=1), 0.002)})
        cap = getattr(p, "cap", None)
        if cap is not None:
            # The back: the arched opening over the strap, and the strap's snaps.
            O = np.asarray(cap["O"], float)
            B = np.asarray(cap["back"], float)
            bc = B[len(B) // 2]
            ref = unit(bc - O)

            def opening(P, N, O=O, ref=ref, bc=bc):
                d = unit(P - O)
                ang = np.arccos(np.clip(d @ ref, -1, 1))
                low = (P[:, 1] - (bc[1] - 0.012 * k)) / (0.04 * k)
                arch = (ang / 0.42) ** 2 + np.clip(low, 0, None) ** 2
                inside = ss(1.0, 0.85, arch) * (low > -0.6)
                rim = gauss(arch - 1.0, 0.08)
                return {"ink": 0.8 * inside, "h": -0.0006 * inside + 0.0003 * rim, "ao": 1 - 0.3 * rim}
            fx.add(opening)
            for q in B[1:-1]:
                fx.add(lambda P, N, q=q: {"ink": 0.5 * ss(0.0028, 0.0016, np.linalg.norm(P - q, axis=1)),
                                          "h": 0.0004 * gauss(np.linalg.norm(P - q, axis=1), 0.0018)})
        # The brim: rows of stitching parallel to its edge.
        fwd = rel[:, 2]
        brim = (rel[:, 1] < 0.03 * k) & (fwd > 0.06 * k)
        if brim.any():
            B = G[brim] - c
            ang = np.arctan2(B[:, 0], B[:, 2])
            rr = np.hypot(B[:, 0], B[:, 2])
            bins = np.linspace(ang.min(), ang.max(), 24)
            edge = np.array([rr[np.abs(ang - a) < 0.12].max() if (np.abs(ang - a) < 0.12).any() else rr.max()
                             for a in bins])

            def brim_fn(P, N, bins=bins, edge=edge):
                Q = P - c
                a = np.arctan2(Q[:, 0], Q[:, 2])
                d = np.interp(a, bins, edge) - np.hypot(Q[:, 0], Q[:, 2])
                on = (Q[:, 1] < 0.035 * k) & (Q[:, 2] > 0.06 * k) & (a > bins[0]) & (a < bins[-1])
                lines = sum(ss(0.0016, 0.0007, np.abs(d - o)) for o in (0.006, 0.012, 0.018, 0.024))
                return {"ink": 0.3 * lines * on, "h": -0.0002 * lines * on}
            fx.add(brim_fn)
    elif style == "salakot":
        def weave(P, N):
            Q = P - c
            a = np.arctan2(Q[:, 0], Q[:, 2])
            r = np.hypot(Q[:, 0], Q[:, 2])
            w = np.sin(a * 48) * np.sin(r * 2 * np.pi / 0.008)
            rings = np.sin(r * 2 * np.pi / 0.03)
            return {"h": 0.0003 * w + 0.0003 * ss(0.85, 1.0, rings), "ink": 0.25 * ss(0.9, 1.0, rings)}
        fx.add(weave)
    else:
        fx.relief(lambda P, N: 0.0004 * noise(P, 0.003, 73) + 0.0005 * noise(P, 0.02, 74))
    p.detail = fx
    return fx

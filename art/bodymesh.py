"""The body base mesh: one hand-laid quad topology shared by every body.

Like the head (headmesh.py), every body is the same quad mesh with its
vertices moved, so bodies differ only by morph targets and share skinning
and UVs. The template is laid out the way a modeller would:

* the torso is a stack of rings round the body axis, 32 columns round, from
  the leg line at the crotch up to the neck. Its top ring has the head
  mesh's 44 columns at the head's own angles (headmesh.THETA), so the two
  can be welded; six kite quads under the throat take 44 down to 32;
* an arm hole on each side, 3 cells across and 5 rows high, cut from the
  armpit to the top of the shoulder. Its 16 boundary vertices are the
  armscye, the arm's first ring; the next three arm rings tilt from the
  armscye's plane to square with the arm, so loops flow round the deltoid
  and through the armpit;
* the bottom ring splits into two leg tubes of 20 sides along a strip of
  three crotch vertices: each leg's first ring is half the torso's bottom
  ring (the leg line, running up the groin, over the hip and along the
  gluteal fold) plus the crotch strip;
* arms of 16 sides to an open wrist ring and legs of 20 sides to an open
  ankle ring, with three loops at each elbow and knee and denser loops
  round the shoulder and hip. Hands and feet are separate meshes.

`body_mesh(b)` places the template on the body sculpt (anatomy.body_prims)
for any Build: limb rings are cast from the bone axes (shoulder, elbow,
wrist; hip, knee, ankle), torso rings from the body's axis (cylindrical
below the armpits, spherical from the chest's centre over the shoulders,
so rings fan out from the neck over the trapezius), then shrinkwrapped,
relaxed along the surface and snapped back. Every build gives the same
vertex count and order.
"""
import math

import numpy as np

import anatomy as A
from sdf import smin, smax

try:
    import bmesh
except ImportError:  # outside Blender: topology checks only
    bmesh = None

# The head mesh's column angles: its lowest neck rings have one vertex per
# angle (theta from the front, + toward the character's left).
_COLS = [0.0, 0.035, 0.07, 0.105, 0.14, 0.175, 0.21, 0.28, 0.36, 0.45, 0.54, 0.63, 0.72, 0.82, 0.95, 1.1, 1.3, 1.55,
         1.8, 2.1, 2.5, 2.85]
THETA = [-c for c in reversed(_COLS[1:])] + _COLS + [math.pi]
try:
    import headmesh as _HM
    assert list(_HM.THETA) == THETA, "headmesh.THETA changed: update bodymesh"
except ImportError:
    pass
# Which head neck ring the body's top ring welds to: PHI index 2 (-1.3), the
# ring at neck_y + 0.02 (see headmesh._rays). The head's two rings below it
# lie inside the trapezius at the sides and are dropped when welding.
WELD_PHI = -1.3

NT = 32               # torso columns below the neck
NTOP = len(THETA)     # 44
ROW_ARMPIT = 10       # torso row of the arm hole's bottom edge
HOLE_ROWS = 5         # cells high
NROWS = 17            # torso rows 0..16 of 32 columns; then the neck ring and the weld ring, of 44
HOLE = {1: (7, 10), -1: (NT - 7, NT - 10)}   # front and back edge columns
ARM_SIDES = 16
LEG_SIDES = 20
CROTCH = 3            # vertices along the crotch, front to back
# Reductions under the throat: top-ring signed indices starting each 4-to-2.
REDUCE = (-12, -8, -4, 0, 4, 8)

# Arm rings after the armscye: (segment, fraction along it, tilt toward square).
# The third value is how much of the first ring's tilt a ring keeps. The
# first three arm rings ("between") are laid between the armscye and the
# fourth ring, so round the armpit they stack down the inside of the arm
# while over the deltoid they spread out.
ARM_RINGS = [("between", 0.25, 0.0), ("between", 0.5, 0.0), ("between", 0.75, 0.0), ("upper", 0.5, 0.2),
             ("upper", 0.66, 0.05), ("upper", 0.8, 0.0),
             ("upper", 0.92, 0.0), ("upper", 1.0, 0.0), ("fore", 0.08, 0.0),        # elbow loops
             ("fore", 0.21, 0.0), ("fore", 0.37, 0.0), ("fore", 0.53, 0.0), ("fore", 0.69, 0.0), ("fore", 0.85, 0.0),
             ("fore", 1.0, 0.0)]                                                   # wrist
LEG_RINGS = [("thigh", 0.15, 0.6), ("thigh", 0.28, 0.3), ("thigh", 0.42, 0.1), ("thigh", 0.56, 0.0),
             ("thigh", 0.7, 0.0), ("thigh", 0.82, 0.0),
             ("thigh", 0.92, 0.0), ("thigh", 1.0, 0.0), ("shin", 0.08, 0.0),        # knee loops
             ("shin", 0.18, 0.0), ("shin", 0.3, 0.0), ("shin", 0.43, 0.0), ("shin", 0.56, 0.0), ("shin", 0.69, 0.0),
             ("shin", 0.8, 0.0), ("shin", 0.89, 0.0), ("shin", 0.96, 0.0)]         # ankle (just above the joint)
# Arm hole vertices round the armscye: angle (degrees) in its plane, 0 forward, 90 up.
ARMSCYE_PSI = [-56.25 + 22.5 * j for j in range(16)]
# Leg ring angles round the thigh, 0 outward, 90 forward: front-midline vertex
# first, round the outside to the back, then the crotch back to front.
LEG_PSI = [144.0 - 18.0 * j for j in range(LEG_SIDES)]

_TEMPLATE = None


def _top_to_col(i):
    """Torso column under top-ring signed index i (only for non-reduced or even i)."""
    if i == 22:
        return NT // 2
    if abs(i) <= 12:
        assert i % 2 == 0
        return (i // 2) % NT
    return (i - 6) % NT if i > 0 else (i + 6) % NT


class Template:
    """Topology of the body base mesh plus what each vertex is for."""

    def __init__(self):
        self.kind = []      # per vertex: "torso", "top", "crotch", "arm", "leg"
        self.side = []      # +1 left, -1 right, 0 centre
        self.row = []       # torso row, or limb ring number
        self.col = []       # torso column (signed index for the top ring), or limb ring position
        self.faces = []
        self.index = {}

    def vert(self, key, kind, side, row, col):
        if key not in self.index:
            self.index[key] = len(self.kind)
            self.kind.append(kind)
            self.side.append(side)
            self.row.append(row)
            self.col.append(col)
        return self.index[key]

    def __len__(self):
        return len(self.kind)


def template():
    global _TEMPLATE
    if _TEMPLATE is None:
        _TEMPLATE = _build_template()
    return _TEMPLATE


def _in_hole(r, k):
    """Whether torso vertex (row r, column k) is inside an arm hole (absent)."""
    if not ROW_ARMPIT < r < ROW_ARMPIT + HOLE_ROWS:
        return False
    return k in (8, 9, NT - 8, NT - 9)


def _hole_cell(r, k):
    """Whether the torso cell from (r, k) to (r + 1, k + 1) is an arm hole."""
    if not ROW_ARMPIT <= r < ROW_ARMPIT + HOLE_ROWS:
        return False
    return k in (7, 8, 9, NT - 10, NT - 9, NT - 8)


def hole_loop(t, s):
    """The 16 vertices round arm hole `s` in armscye order (ARMSCYE_PSI)."""
    f, bk = HOLE[s]
    step = 1 if s > 0 else -1
    a, z = ROW_ARMPIT, ROW_ARMPIT + HOLE_ROWS
    keys = [(a, f)] + [(r, f) for r in range(a + 1, z + 1)] + [(z, f + step), (z, f + 2 * step), (z, bk)]
    keys += [(r, bk) for r in range(z - 1, a - 1, -1)] + [(a, bk - step), (a, f + step)]
    return [t.index[("t", r, k)] for r, k in keys]


def _build_template():
    t = Template()
    # Torso grid.
    for r in range(NROWS):
        for k in range(NT):
            if not _in_hole(r, k):
                signed = k if k <= NT // 2 else k - NT
                t.vert(("t", r, k), "torso", int(np.sign(signed)) if signed not in (0, NT // 2) else 0, r, k)
    for r in range(NROWS - 1):
        for k in range(NT):
            if _hole_cell(r, k):
                continue
            k2 = (k + 1) % NT
            t.faces.append([t.index[("t", r, k)], t.index[("t", r, k2)], t.index[("t", r + 1, k2)],
                            t.index[("t", r + 1, k)]])
    # Top (weld) ring, one vertex per head column.
    top = {}
    for n in range(NTOP):
        i = n - 21 if n < NTOP - 1 else 22
        top[i] = t.vert(("top", i), "top", int(np.sign(i)) if i not in (0, 22) else 0, NROWS + 1, i)
    # The neck ring below it has the same 44 columns.
    neck = {}
    for n in range(NTOP):
        i = n - 21 if n < NTOP - 1 else 22
        neck[i] = t.vert(("n", i), "torso", int(np.sign(i)) if i not in (0, 22) else 0, NROWS, i)
    low = lambda k: t.index[("t", NROWS - 1, k % NT)]
    order = list(range(-21, 23))   # signed top indices round the ring, ending at pi (22)
    # Under the throat, each group of four top edges narrows to two: two
    # plain quads and a kite whose apex is a top vertex with no edge down.
    # Kites sit away from the midline on each side, so their bottom vertices
    # are never shared (each is a 5-pole; each apex becomes a 3-pole once welded).
    reduced = set()
    for p in REDUCE:
        reduced |= set(range(p, p + 4))
        T = [neck[p + j] for j in range(5)]
        c0 = _top_to_col(p)
        B = [low(c0), low(c0 + 1), low(c0 + 2)]
        if p >= 0:
            t.faces += [[B[0], B[1], T[1], T[0]], [B[1], B[2], T[2], T[1]], [B[2], T[4], T[3], T[2]]]
        else:
            t.faces += [[B[0], T[2], T[1], T[0]], [B[0], B[1], T[3], T[2]], [B[1], B[2], T[4], T[3]]]
    for a, b_ in zip(order, order[1:] + order[:1]):
        if a in reduced:
            continue
        ka, kb = _top_to_col(a), _top_to_col(b_)
        assert (kb - ka) % NT == 1, (a, b_, ka, kb)
        t.faces.append([low(ka), low(kb), neck[b_], neck[a]])
    for a, b_ in zip(order, order[1:] + order[:1]):
        t.faces.append([neck[a], neck[b_], top[b_], top[a]])
    # Crotch vertex and legs.
    crotch = [t.vert(("crotch", i), "crotch", 0, 0, i) for i in range(CROTCH)]
    t.crotch = crotch
    t.legs = {}
    for s in (1, -1):
        cols = list(range(0, NT // 2 + 1)) if s > 0 else [0] + list(range(NT - 1, NT // 2 - 1, -1))
        ring0 = [t.index[("t", 0, k)] for k in cols] + crotch[::-1]
        assert len(ring0) == LEG_SIDES
        rings = [ring0]
        for i in range(1, len(LEG_RINGS) + 1):
            rings.append([t.vert(("leg", s, i, j), "leg", s, i, j) for j in range(LEG_SIDES)])
        for i in range(len(rings) - 1):
            for j in range(LEG_SIDES):
                j2 = (j + 1) % LEG_SIDES
                f = [rings[i][j], rings[i][j2], rings[i + 1][j2], rings[i + 1][j]]
                # Ring angles run the same way round on both sides, so the
                # left limb's quads come out wound inward.
                t.faces.append(f[::-1] if s > 0 else f)
        t.legs[s] = rings
    # Arms.
    t.arms = {}
    for s in (1, -1):
        rings = [hole_loop(t, s)]
        for i in range(1, len(ARM_RINGS) + 1):
            rings.append([t.vert(("arm", s, i, j), "arm", s, i, j) for j in range(ARM_SIDES)])
        for i in range(len(rings) - 1):
            for j in range(ARM_SIDES):
                j2 = (j + 1) % ARM_SIDES
                f = [rings[i][j], rings[i][j2], rings[i + 1][j2], rings[i + 1][j]]
                # Ring angles run the same way round on both sides, so the
                # left limb's quads come out wound inward.
                t.faces.append(f[::-1] if s > 0 else f)
        t.arms[s] = rings
    t.kind = np.array(t.kind)
    t.side = np.array(t.side)
    t.row = np.array(t.row)
    t.col = np.array(t.col)
    t.top = [top[i] for i in order]          # weld ring in headmesh.THETA order
    t.neck = [neck[i] for i in order]
    _check(t)
    return t


def _check(t):
    """Every edge in one or two faces; the open loops are the weld ring, wrists and ankles."""
    count = {}
    for f in t.faces:
        for a, b_ in zip(f, f[1:] + f[:1]):
            key = (min(a, b_), max(a, b_))
            count[key] = count.get(key, 0) + 1
    assert max(count.values()) == 2, "non-manifold edge"
    open_edges = sum(1 for v in count.values() if v == 1)
    assert open_edges == NTOP + 2 * ARM_SIDES + 2 * LEG_SIDES, open_edges
    used = {v for f in t.faces for v in f}
    assert used == set(range(len(t))), "loose vertex"
    t.edge_count = count


def neighbours(t):
    if not hasattr(t, "_nb"):
        nb = [set() for _ in range(len(t))]
        for f in t.faces:
            for a, b_ in zip(f, f[1:] + f[:1]):
                nb[a].add(b_)
                nb[b_].add(a)
        t._nb = [sorted(s) for s in nb]
    return t._nb


def valence_report(t):
    nb = neighbours(t)
    val = np.array([len(n) for n in nb])
    boundary = {v for (a, b_), n in t.edge_count.items() if n == 1 for v in (a, b_)}
    inner = np.array([i not in boundary for i in range(len(t))])
    return {int(k): int(((val == k) & inner).sum()) for k in np.unique(val[inner])}


# --- Fields ---------------------------------------------------------------------

def analytic(ops):
    """Distance function of an ordered list of (prim, k[, op]) at points P (N, 3)
    (bake.analytic, without its Blender import)."""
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


class Fields:
    """The sculpt's fields: whole body, torso (no arms), each leg's side."""

    def __init__(self, b):
        self.prims = A.body_prims(b)
        arms = {"arm_l", "arm_r", "forearm_l", "forearm_r"}
        legs = {1: {"thigh_l", "shin_l"}, -1: {"thigh_r", "shin_r"}}
        own = {("arm", 1): {"arm_l", "forearm_l"}, ("arm", -1): {"arm_r", "forearm_r"}, ("leg", 1): legs[1],
               ("leg", -1): legs[-1]}
        self.full = analytic(self.prims)
        self.torso = analytic([p for p in self.prims if p[0].group not in arms])
        # Each limb, and the rest of the body it meets (so creases where they
        # meet, the armpit and between the thighs, can be found).
        self.own = {k: analytic([p for p in self.prims if p[0].group in g]) for k, g in own.items()}
        self.other = {k: analytic([p for p in self.prims if p[0].group not in g | (arms if k[0] == "leg" else set())])
                      for k, g in own.items()}
        # The final surface is the whole body everywhere.
        self.by_region = [self.full, self.full, self.full, self.full]

    def eval(self, P, region):
        d = np.empty(len(P))
        for r in np.unique(region):
            m = region == r
            d[m] = self.by_region[r](P[m])
        return d

    def grad(self, P, region, e=3e-4):
        g = np.zeros_like(P)
        for i in range(3):
            o = np.zeros(3)
            o[i] = e
            g[:, i] = (self.eval(P + o, region) - self.eval(P - o, region)) / (2 * e)
        return g


def cast(field, O, D, t_max=0.3, step=0.003, refine=12):
    """First point along each ray O + t D (t > 0) where the field goes from
    inside to outside (or, for an origin outside, first enters)."""
    n = len(O)
    ts = np.arange(0.0, t_max + step, step)
    prev = field(O)
    inside0 = prev < 0
    hit = np.full(n, np.nan)
    lo = np.zeros(n)
    for t in ts[1:]:
        d = field(O + D * t)
        cross = np.isnan(hit) & np.where(inside0, d >= 0, d < 0)
        hit[cross] = t
        lo[cross] = t - step
        if not np.isnan(hit).any():
            break
    miss = np.isnan(hit)
    hit[miss] = t_max
    lo[miss] = t_max
    a, b_ = lo.copy(), hit.copy()
    for _ in range(refine):
        m = 0.5 * (a + b_)
        d = field(O + D * m[:, None])
        past = np.where(inside0, d >= 0, d < 0)
        b_ = np.where(past, m, b_)
        a = np.where(past, a, m)
    return O + D * (0.5 * (a + b_))[:, None], miss


def cast_limb(F, key, O, D, t_max=0.2, step=0.004, refine=10):
    """Rays from inside a limb: the first exit from the body, or, where the
    ray would pass from the limb into the body it meets before leaving (the
    armpit, between the thighs), the bottom of the crease between them,
    found from the point where the two are equally near by moving straight
    out of the crease."""
    own, other, full = F.own[key], F.other[key], F.full
    n = len(O)
    O = np.asarray(O, float)
    D = np.asarray(D, float)
    state = np.zeros(n, int)        # 0 marching, 1 exit, 2 crease
    lo = np.zeros(n)
    hi = np.full(n, t_max)
    for t in np.arange(step, t_max + step, step):
        todo = np.nonzero(state == 0)[0]
        if not len(todo):
            break
        P = O[todo] + D[todo] * t
        out = full(P) >= 0
        rest = ~out
        crease = np.zeros(len(todo), bool)
        if rest.any():
            crease[rest] = own(P[rest]) >= other(P[rest])
        for flag, code in ((out, 1), (crease, 2)):
            ids = todo[flag]
            state[ids] = code
            lo[ids] = t - step
            hi[ids] = t
    # Refine each crossing by bisection on its own condition.
    for _ in range(refine):
        m = 0.5 * (lo + hi)
        P = O + D * m[:, None]
        past = np.zeros(n, bool)
        e = state == 1
        if e.any():
            past[e] = full(P[e]) >= 0
        c = state == 2
        if c.any():
            past[c] = own(P[c]) >= other(P[c])
        hi = np.where(past, m, hi)
        lo = np.where(past, lo, m)
    hit = O + D * hi[:, None]
    c = np.nonzero(state == 2)[0]
    if len(c):
        P0 = hit[c]
        e_ = 3e-4
        g = np.zeros_like(P0)
        for i in range(3):
            o = np.zeros(3)
            o[i] = e_
            g[:, i] = (own(P0 + o) - own(P0 - o) + other(P0 + o) - other(P0 - o)) / (2 * e_)
        g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        hit[c], _m = cast(full, P0, g, 0.08, step=0.002)
    return hit, state == 0


def snap(P, fields, region, steps=4, limit=0.006):
    """Newton steps onto the zero level set of each vertex's field."""
    for _ in range(steps):
        d = fields.eval(P, region)
        g = fields.grad(P, region)
        n2 = np.maximum((g * g).sum(1), 1e-6)
        step = np.clip(d / n2, -limit, limit)
        P = P - g * step[:, None]
    return P


# --- Placement --------------------------------------------------------------------

def _dir(theta, phi=0.0):
    theta = np.asarray(theta, float)
    phi = np.asarray(phi, float) + 0 * theta
    return np.stack([np.cos(phi) * np.sin(theta), np.sin(phi), np.cos(phi) * np.cos(theta)], -1)


def axis_z(b, y):
    """The body axis's depth at height y: forward over the belly, back up the
    spine to the neck, with the shoulders rolling forward as posture slouches."""
    lm = A.body_landmarks(b)
    hy, L = b.hip_y, lm["L"]
    zs = np.interp(y, [hy - 0.2, hy + 0.3 * L, hy + 0.7 * L, lm["acromion"], b.neck_y + 0.05],
                   [0.0, 0.006, -0.002, -0.012, -0.02])
    return zs + 0.012 * b.slouch * np.clip((y - (hy + 0.65 * L)) / (0.35 * L), 0, 1)


def _leg_line(b, theta):
    """Height of the torso's bottom ring (the legs' first ring) at angle theta:
    up the groin from the pubis, over the hip, down along the gluteal fold."""
    lm = A.body_landmarks(b)
    a = np.abs(np.angle(np.exp(1j * np.asarray(theta)))) / math.pi
    cr, hy, fold = lm["crotch"], b.hip_y, lm["fold"]
    return np.interp(a, [0.0, 0.12, 0.3, 0.5, 0.68, 0.8, 0.92, 1.0],
                     [cr + 0.045, cr + 0.06, hy + 0.0, hy + 0.02, hy - 0.01, fold + 0.01, fold + 0.008, cr + 0.03])


# Lower torso rows: (height as a fraction u of hip..neck, weight of the leg line).
LOWER = [(None, 1.0), (-0.03, 0.5), (0.05, 0.2), (0.13, 0.05), (0.21, 0.0), (0.29, 0.0), (0.37, 0.0), (0.45, 0.0),
         (0.53, 0.0), (0.61, 0.0), (0.71, 0.0)]
# Elevations (degrees from the chest centre) of the rows over the shoulders at
# the front and back midlines.
UPPER_PHI = {11: 9.0, 12: 18.0, 13: 27.0, 14: 36.0, 15: 45.0, 16: 55.0}


def _theta_of(P, b):
    return np.arctan2(P[..., 0], P[..., 2] - axis_z(b, P[..., 1]))


def body_mesh(b, relax=10):
    """Base-mesh body placed on the sculpt for build `b`.
    Returns (V world (n, 3), faces, template, region per vertex, fields)."""
    t = template()
    F = Fields(b)
    lm = A.body_landmarks(b)
    n = len(t)
    V = np.zeros((n, 3))
    region = np.zeros(n, np.int64)
    idx = t.index
    hy, L = b.hip_y, lm["L"]
    Y = lambda u: hy + u * L
    region[t.kind == "torso"] = 1
    region[t.kind == "crotch"] = 1
    for s, r_ in ((1, 2), (-1, 3)):
        region[(t.kind == "leg") & (t.side == s)] = r_

    # 1. Armscye: rays from inside the shoulder joint in a plane leaning out at the top.
    frames = {}
    for s in (1, -1):
        sh = np.asarray(b.shoulder[s], float)
        Cs = sh + np.array([-s * 0.03, -0.035, 0.0])
        up = _unit(np.array([s * 0.3, 1.0, 0.0]))
        fwd = np.array([0.0, 0.0, 1.0])
        normal = _unit(np.cross(up, fwd) * s * -1)   # outward
        if normal[0] * s < 0:
            normal = -normal
        psi = np.radians(ARMSCYE_PSI)
        D = np.cos(psi)[:, None] * fwd + np.sin(psi)[:, None] * up
        P, _m = cast_limb(F, ("arm", s), np.tile(Cs, (16, 1)), D, 0.2)
        ring = t.arms[s][0]
        V[ring] = P
        frames[s] = (Cs, normal)

    # 2. Weld ring: the head's own neck rays onto the head's neck.
    c, u = A.head_frame(b)
    k = u / 0.1
    y_top = c[1] + (-0.17 + (WELD_PHI + 1.3) * 0.3) * k
    O = np.array([c[0], y_top, c[2] - 0.02 * k])
    neck = analytic([A.head_prims(b)[-1][:2]])
    P, _m = cast(neck, np.tile(O, (NTOP, 1)), _dir(np.array(THETA)), 0.2)
    V[t.top] = P

    # 3. Torso rows.
    C = np.array([0.0, Y(LOWER[ROW_ARMPIT][0]), 0.0])
    C[2] = axis_z(b, C[1])

    def col_theta(kk):
        sgn = np.where(kk <= NT // 2, kk, kk - NT)
        return sgn * (2 * math.pi / NT)

    def spherical(theta, phi):
        P, _m = cast(F.torso, np.tile(C, (len(theta), 1)), _dir(theta, phi), 0.35)
        return P

    def cylindrical(theta, y):
        O = np.stack([np.zeros_like(y), y, axis_z(b, y)], 1)
        P, _m = cast(F.torso, O, _dir(theta), 0.35)
        return P

    def from_C(P):
        d = P - C
        return np.arctan2(d[:, 0], d[:, 2]), np.arctan2(d[:, 1], np.hypot(d[:, 0], d[:, 2]))

    for r in range(ROW_ARMPIT + 1):
        ks = np.array([kk for kk in range(NT) if ("t", r, kk) in idx and not _hole_vertex(r, kk)])
        th = col_theta(ks)
        u_r, w = LOWER[r]
        flat = Y(u_r) if u_r is not None else 0.0
        y = (1 - w) * flat + w * _leg_line(b, th)
        V[[idx[("t", r, kk)] for kk in ks]] = cylindrical(th, y)
    # Over the shoulders: strips in front of and behind each arm hole fan
    # between the midline and the hole's edge.
    edge = {}
    for s in (1, -1):
        f_col, b_col = HOLE[s]
        for r in range(ROW_ARMPIT, ROW_ARMPIT + HOLE_ROWS + 1):
            edge[s, r] = (from_C(V[[idx[("t", r, f_col)]]]), from_C(V[[idx[("t", r, b_col)]]]))
    for r in range(ROW_ARMPIT + 1, NROWS):
        ks, th, ph = [], [], []
        for kk in range(NT):
            if ("t", r, kk) not in idx or _hole_vertex(r, kk):
                continue
            signed = kk if kk <= NT // 2 else kk - NT
            s = 1 if signed > 0 else -1
            a = abs(signed)
            nominal = math.radians(UPPER_PHI[r])
            if r <= ROW_ARMPIT + HOLE_ROWS:
                (tf, pf), (tb, pb) = edge[s, r]
                tf, pf, tb, pb = abs(tf[0]), pf[0], abs(tb[0]), pb[0]
                if a <= 7:
                    w = (a / 7.0) ** 2
                    th_ = a / 7.0 * tf
                    ph_ = (1 - w) * nominal + w * pf
                else:
                    w = ((16 - a) / 6.0) ** 2
                    th_ = tb + (a - 10) / 6.0 * (math.pi - tb)
                    ph_ = (1 - w) * nominal + w * pb
                if a == 0 or a == 16:
                    s = 1
                th_ *= s
            else:
                th_ = None
                ph_ = nominal
            ks.append(kk)
            th.append(th_)
            ph.append(ph_)
        if r > ROW_ARMPIT + HOLE_ROWS:
            # Columns turn from their spread over the chest to the head's angles at the neck.
            z = ROW_ARMPIT + HOLE_ROWS
            below = np.array([_theta_of(V[idx[("t", z, kk)]], b) for kk in ks])
            neck_th = np.array([THETA[_col_to_top(kk) + 21] if _col_to_top(kk) != 22 else math.pi for kk in ks])
            a = (r - z) / (NROWS + 1 - z)
            diff = np.angle(np.exp(1j * (neck_th - below)))
            th = below + a * diff
            ph_below = np.array([from_C(V[[idx[("t", z, kk)]]])[1][0] for kk in ks])
            ph_top = np.array([from_C(V[[t.top[_col_to_top(kk) + 21]]])[1][0] for kk in ks])
            ph = ph_below + (ph_top - ph_below) * a * 0.9
        V[[idx[("t", r, kk)] for kk in ks]] = spherical(np.array(th, float), np.array(ph, float))

    # The neck ring: the head's columns, between the shoulders' last row and the weld ring.
    r16 = [idx[("t", NROWS - 1, kk)] for kk in range(NT)]
    th16 = _theta_of(V[r16], b)
    ph16 = from_C(V[r16])[1]
    o = np.argsort(th16)
    th_s = np.concatenate([th16[o] - 2 * math.pi, th16[o], th16[o] + 2 * math.pi])
    ph_s = np.tile(ph16[o], 3)
    th_n = np.array(THETA)
    ph_low = np.interp(th_n, th_s, ph_s)
    ph_top = from_C(V[t.top])[1]
    V[t.neck] = spherical(th_n, ph_low + 0.55 * (ph_top - ph_low))

    # 4. Crotch: straight down between the thighs.
    zf, zb = V[idx[("t", 0, 0)], 2], V[idx[("t", 0, NT // 2)], 2]
    zs = zf + (zb - zf) * (np.arange(CROTCH) + 1) / (CROTCH + 1)
    O = np.stack([np.zeros(CROTCH), np.full(CROTCH, lm["crotch"] + 0.04), zs], 1)
    V[t.crotch], _m = cast(F.full, O, np.tile([0.0, -1.0, 0.0], (CROTCH, 1)), 0.2)

    # 5. Legs: rings square to the thigh and shin, the top ones tilted toward the leg line.
    for s in (1, -1):
        rings = t.legs[s]
        hp, kn, an = (np.asarray(p, float) for p in (b.hip[s], b.knee[s], b.ankle[s]))
        n0 = _plane_normal(V[rings[0]], kn - hp)
        Os, Ds = [], []
        for i, (seg, f, keep) in enumerate(LEG_RINGS, start=1):
            a_, z_ = (hp, kn) if seg == "thigh" else (kn, an)
            ax = _unit(z_ - a_)
            nrm = _unit(keep * n0 + (1 - keep) * ax)
            Ds.append(_ring_dirs(nrm, s, np.radians(LEG_PSI), lateral_first=True))
            Os.append(np.tile(a_ + (z_ - a_) * f, (LEG_SIDES, 1)))
        P, _m = cast_limb(F, ("leg", s), np.vstack(Os), np.vstack(Ds), 0.2)
        V[np.concatenate(rings[1:])] = P

    # 6. Arms: rings square to the arm (the upper ones tilted toward the
    # armscye), then the rings between the armscye and the first of them.
    for s in (1, -1):
        rings = t.arms[s]
        Cs, n0 = frames[s]
        sh, el, wr = (np.asarray(p, float) for p in (b.shoulder[s], b.elbow[s], b.wrist[s]))
        first = None
        Os, Ds, ids = [], [], []
        for i, (seg, f, keep) in enumerate(ARM_RINGS, start=1):
            if seg == "between":
                continue
            first = first or i
            a_, z_ = (sh, el) if seg == "upper" else (el, wr)
            ax = _unit(z_ - a_)
            nrm = _unit(keep * n0 + (1 - keep) * ax)
            Ds.append(_ring_dirs(nrm, s, np.radians(ARMSCYE_PSI), lateral_first=False))
            Os.append(np.tile(a_ + (z_ - a_) * f, (ARM_SIDES, 1)))
            ids += rings[i]
        P, _m = cast_limb(F, ("arm", s), np.vstack(Os), np.vstack(Ds), 0.2)
        V[ids] = P
        P0, P1 = V[rings[0]], V[rings[first]]
        c1 = sh + (el - sh) * ARM_RINGS[first - 1][1]
        Os, Ds, ids = [], [], []
        for i, (seg, f, _keep) in enumerate(ARM_RINGS, start=1):
            if seg != "between":
                continue
            target = (1 - f) * P0 + f * P1
            O = (1 - f) * Cs + f * c1
            D = target - O
            Ds.append(D / np.linalg.norm(D, axis=1, keepdims=True))
            Os.append(np.tile(O, (ARM_SIDES, 1)))
            ids += rings[i]
        P, _m = cast_limb(F, ("arm", s), np.vstack(Os), np.vstack(Ds), 0.2)
        V[ids] = P

    # Settle: snap, then relax along the surface.
    fixed = np.zeros(n, bool)
    fixed[t.top] = True
    V = np.where(fixed[:, None], V, snap(V, F, region))
    V = _relax(t, V, F, region, fixed, relax)
    V = untangle(t, V, fixed)
    return V, t.faces, t, region, F


def _hole_vertex(r, k):
    """Whether torso vertex (r, k) is on an arm hole's boundary (placed by the armscye)."""
    if not ROW_ARMPIT <= r <= ROW_ARMPIT + HOLE_ROWS:
        return False
    for s in (1, -1):
        f, bk = HOLE[s]
        if k in (f, bk):
            return True
        if r in (ROW_ARMPIT, ROW_ARMPIT + HOLE_ROWS) and k in ((f + s) % NT, (f + 2 * s) % NT):
            return True
    return False


def _col_to_top(k):
    """Top-ring signed index above torso column k (the nearer for reduced columns)."""
    signed = k if k <= NT // 2 else k - NT
    if signed == NT // 2:
        return 22
    if abs(signed) <= 6:
        return 2 * signed
    return signed + 6 if signed > 0 else signed - 6


def _unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def _plane_normal(P, toward):
    """Normal of the best-fit plane through points P, on the side of `toward`."""
    q = P - P.mean(0)
    _u, _s, vt = np.linalg.svd(q)
    nrm = vt[-1]
    return nrm if nrm @ toward > 0 else -nrm


def _ring_dirs(nrm, s, psi, lateral_first):
    """Unit directions in the plane square to `nrm`. For legs angle 0 is
    outward and 90 forward; for arms 0 is forward and 90 'up' (outward once
    the plane squares with the arm)."""
    fwd = np.array([0.0, 0.0, 1.0])
    fwd = _unit(fwd - nrm * (fwd @ nrm))
    out = _unit(s * np.cross(fwd, nrm))
    if lateral_first:
        if out[0] * s < 0:
            out = -out
        return np.cos(psi)[:, None] * out + np.sin(psi)[:, None] * fwd
    # Arms: 'up' for a plane facing outward, outward for one facing down the arm.
    upv = s * np.cross(fwd, nrm)
    return np.cos(psi)[:, None] * fwd + np.sin(psi)[:, None] * _unit(upv)


def _relax(t, V, F, region, fixed, iters):
    """Even out spacing along the surface. Torso vertices move toward all
    their neighbours; limb vertices only round their own ring, so elbow and
    knee loops stay where they were put; the armscye and leg line slide
    along themselves."""
    nb = neighbours(t)
    groups = []
    for s in (1, -1):
        for rings in (t.arms[s][1:], t.legs[s][1:], [t.arms[s][0]]):
            for ring in rings:
                m = len(ring)
                for j, v in enumerate(ring):
                    groups.append((v, [ring[j - 1], ring[(j + 1) % m]]))
    ring_nb = dict(groups)
    leg_line = [t.index[("t", 0, k)] for k in range(NT)]
    for j, v in enumerate(leg_line):
        ring_nb[v] = [leg_line[j - 1], leg_line[(j + 1) % NT]]
    chain = [t.index[("t", 0, 0)]] + list(t.crotch) + [t.index[("t", 0, NT // 2)]]
    for j in range(1, len(chain) - 1):
        ring_nb[chain[j]] = [chain[j - 1], chain[j + 1]]
    # In the deepest creases (the armpit's floor, the middle of the crotch)
    # vertices settle among all their neighbours, so the quads either side of
    # the crease open up rather than fold into it.
    for s in (1, -1):
        for v in t.arms[s][0][-3:] + t.arms[s][0][:1]:
            ring_nb.pop(v, None)
    ring_nb.pop(t.crotch[CROTCH // 2], None)
    use = [ring_nb.get(i, nb[i]) for i in range(len(V))]
    move = ~fixed
    lim = len(V)
    for _ in range(iters):
        avg = np.array([V[u].mean(0) for u in use])
        g = F.grad(V, region)
        g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        step = 0.5 * (avg - V)
        step -= g * np.einsum("ij,ij->i", step, g)[:, None]
        V = np.where(move[:, None], V + step, V)
        V = np.where(move[:, None], snap(V, F, region, steps=2, limit=0.004), V)
    return V


def mesh_normals(V, faces):
    """Area-weighted vertex normals of the quad mesh."""
    Fa = np.asarray(faces)
    P = V[Fa]
    n = np.cross(P[:, 2] - P[:, 0], P[:, 3] - P[:, 1])
    N = np.zeros_like(V)
    for i in range(4):
        np.add.at(N, Fa[:, i], n)
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


def corner_dots(V, faces):
    """Per quad corner: the corner's own normal against the vertex normal
    (negative where the quad folds over)."""
    Fa = np.asarray(faces)
    P = V[Fa]
    N = mesh_normals(V, faces)
    out = np.zeros(Fa.shape)
    for i in range(4):
        a, b_, c = P[:, i - 1], P[:, i], P[:, (i + 1) % 4]
        n = np.cross(c - b_, a - b_)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        out[:, i] = np.einsum("ij,ij->i", n, N[Fa[:, i]])
    return out


def untangle(t, V, fixed, iters=40, ok=0.45):
    """Open folded quads in the deep creases (the armpit's floor, between the
    thighs), where the sculpt's surface turns too sharply for the grid. The
    vertices round a fold move toward their neighbours' average and are left
    bridging the crease a little off the surface, as skin does there, rather
    than being snapped back into it."""
    nb = neighbours(t)
    Fa = np.asarray(t.faces)
    V = V.copy()
    for _ in range(iters):
        d = corner_dots(V, t.faces)
        bad = np.unique(Fa[d < ok])
        if not len(bad):
            break
        region = set(bad.tolist())
        for v in bad:
            region.update(nb[v])
        ids = np.array(sorted(i for i in region if not fixed[i]))
        avg = np.array([V[nb[i]].mean(0) for i in ids])
        V[ids] += 0.35 * (avg - V[ids])
    return V


def outward_fraction(t, V, F, region):
    """Share of faces wound outward against the sculpt's gradient (a check:
    the template is wound by construction)."""
    g = F.grad(V, region)
    ok = 0
    for f in t.faces:
        P = V[f]
        nrm = np.cross(P[2] - P[0], P[3] - P[1])
        ok += nrm @ g[f].mean(0) > 0
    return ok / len(t.faces)


def triangulate(V, faces):
    """Split quads along their shorter diagonal."""
    T = []
    for f in faces:
        a, b_, c, d = f
        if np.linalg.norm(V[a] - V[c]) <= np.linalg.norm(V[b_] - V[d]):
            T += [[a, b_, c], [a, c, d]]
        else:
            T += [[a, b_, d], [b_, c, d]]
    return np.array(T, np.int64)


def normals(V, F, region):
    g = F.grad(V, region)
    return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)


def weights(V, F):
    """Skin weights from the tagged sculpt, at most four bones per vertex."""
    return A.limit4(A.paint_weights(V, F.prims))

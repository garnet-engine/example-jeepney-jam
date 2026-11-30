"""The head base mesh: one hand-laid quad topology shared by every face.

Character creators build every head from the same base mesh, so faces differ
only by vertex positions (morph targets) and share UVs, textures and rigging.
This module lays that topology out the way a modeller would, then
retopologises it onto any sculpt from `anatomy.py`:

* a quad grid wrapped round the head in a (theta, phi) chart, denser over
  the face, closed at the crown with a grid cap;
* inset loops: one round the muzzle (the nasolabial loop), one round the
  nose, three concentric rings round each eye and round the mouth, whose
  innermost rings become the lid and lip edges, turned inward for thickness;
* poles only at the corners of those insets, away from the eye and mouth
  corners.

`head_mesh(b)` places the template on the sculpt for build `b`: the chart is
warped so the eye, nose and mouth rings sit on that face's landmarks, rays
from inside the skull find the surface, and a few relax-and-reproject passes
even out the spacing. Every build gives the same vertex count and order.
"""
import math

import bmesh
import numpy as np

import anatomy as A
from bake import analytic

# Chart columns (theta, radians from the front, + toward the character's left).
_COLS = [0.0, 0.035, 0.07, 0.105, 0.14, 0.175, 0.21, 0.28, 0.36, 0.45, 0.54, 0.63, 0.72, 0.82, 0.95, 1.1, 1.3, 1.55,
         1.8, 2.1, 2.5, 2.85]
THETA = [-c for c in reversed(_COLS[1:])] + _COLS + [math.pi]
# Chart rows (phi, elevation from the skull centre). Below -1.2 the rows are
# neck rings, placed by height rather than by angle.
PHI = [-1.5, -1.4, -1.3, -1.2, -1.02, -0.88, -0.78, -0.70, -0.63, -0.57, -0.50, -0.43, -0.395, -0.36, -0.325, -0.29,
       -0.255, -0.22, -0.185, -0.15, -0.115, -0.08, -0.045, -0.01, 0.06, 0.13, 0.20, 0.27, 0.35, 0.45, 0.57, 0.72, 0.9]
NC = len(THETA)
NR = len(PHI)
CAP = NC // 4
# Ray origin for the chart, head-local.
ORIGIN = np.array([0.0, -0.01, -0.005])


def _col(theta):
    return min(range(NC), key=lambda i: abs(THETA[i] - theta))


def _row(phi):
    return min(range(NR), key=lambda i: abs(PHI[i] - phi))


def _cells(t0, t1, p0, p1):
    return {(c, r) for c in range(_col(t0), _col(t1)) for r in range(_row(p0), _row(p1))}


# Feature blocks (theta range, phi range).
MUZZLE = _cells(-0.45, 0.45, -0.88, -0.08)
# An even number of rows, so each side of the mouth ring has a middle vertex
# for the corner.
MOUTH = _cells(-0.36, 0.36, -0.78, -0.325)
NOSE = _cells(-0.14, 0.14, -0.29, -0.08)
EYES = {1: _cells(0.14, 0.82, -0.01, 0.27), -1: _cells(-0.82, -0.14, -0.01, 0.27)}
# Where each ear's root is bridged into the side of the head: a tall, narrow
# 1 x 12-cell hole whose 26 boundary vertices match the ear's 26 sectors.
EAR_HOLES = {1: _cells(1.55, 1.8, -0.325, 0.20), -1: _cells(-1.8, -1.55, -0.325, 0.20)}

_TEMPLATE = None


class Template:
    """Topology and canonical chart positions of the head base mesh."""

    def __init__(self, chart, faces, tag, ring, seam):
        self.chart = chart      # (n, 2) theta, phi
        self.faces = faces      # list of vertex index lists (quads, a few tris/ngons at the cap)
        self.tag = tag          # per vertex: 0 grid, 1 eye left, -1 eye right, 2 mouth, 3 nose, 4 muzzle, 5 cap
        self.ring = ring        # per vertex: inset ring number (0 = on the block boundary or not in a block)
        self.seam = seam        # per face: crosses the back seam
        self.inner = {}         # extra inner rings: name -> (outer vertex ids, inner vertex ids)


def template():
    global _TEMPLATE
    if _TEMPLATE is None:
        _TEMPLATE = _build_template()
    return _TEMPLATE


def _build_template():
    bm = bmesh.new()
    cell = bm.faces.layers.int.new("cell")
    tag = bm.verts.layers.int.new("tag")
    ring = bm.verts.layers.int.new("ring")
    grid = {}
    for r in range(NR):
        for c in range(NC):
            v = bm.verts.new((THETA[c], PHI[r], 0.0))
            grid[c, r] = v
    for r in range(NR - 1):
        for c in range(NC):
            c2 = (c + 1) % NC
            f = bm.faces.new((grid[c, r], grid[c2, r], grid[c2, r + 1], grid[c, r + 1]))
            f[cell] = c * 1000 + r
    bm.faces.ensure_lookup_table()

    def faces_of(cells):
        keys = {c * 1000 + r for c, r in cells}
        return [f for f in bm.faces if f[cell] in keys]

    def inset(cells, times, name, thickness):
        for i in range(times):
            region = faces_of(cells)
            before = set(bm.verts)
            res = bmesh.ops.inset_region(bm, faces=region, thickness=thickness, depth=0.0, use_even_offset=True)
            for f in res["faces"]:
                f[cell] = -1
            for v in set(bm.verts) - before:
                v[tag] = name
                v[ring] = i + 1

    inset(MUZZLE, 1, 4, 0.03)
    inset(MOUTH, 4, 2, 0.013)
    inset(NOSE, 1, 3, 0.02)
    for s, cells in EYES.items():
        inset(cells, 3, s, 0.014)
    # Open the eyes and mouth: the innermost faces go.
    inner = faces_of(MOUTH) + faces_of(EYES[1]) + faces_of(EYES[-1]) + faces_of(EAR_HOLES[1]) + faces_of(EAR_HOLES[-1])
    bmesh.ops.delete(bm, geom=inner, context="FACES_ONLY")
    # Remove now-floating interior vertices of those blocks.
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    # Ring numbers by distance from each opening: 3 on the lid or lip edge,
    # then 2 and 1 outward, 0 on the block's own boundary. (Insetting moves the
    # block's original vertices inward, so creation order doesn't say which
    # ring a vertex is on.)
    for name, cells, top in ((1, EYES[1], 3), (-1, EYES[-1], 3), (2, MOUTH, 4)):
        cs = [c for c, _ in cells]
        rs = [r for _, r in cells]
        t0, t1 = THETA[min(cs)] - 1e-6, THETA[max(cs) + 1] + 1e-6
        p0, p1 = PHI[min(rs)] - 1e-6, PHI[max(rs) + 1] + 1e-6

        def inside(v):
            return t0 <= v.co.x <= t1 and p0 <= v.co.y <= p1

        layer = {v for e in bm.edges if e.is_boundary for v in e.verts if inside(v)}
        seen = set()
        for number in range(top, -1, -1):
            for v in layer:
                v[tag] = name
                v[ring] = number
            seen |= layer
            layer = {w for v in layer for e in v.link_edges for w in e.verts if w not in seen and inside(w)}
    bm.verts.index_update()
    bm.faces.index_update()
    verts = list(bm.verts)
    index = {v: i for i, v in enumerate(verts)}
    chart = np.array([(v.co.x, v.co.y) for v in verts])
    tags = np.array([v[tag] for v in verts])
    rings = np.array([v[ring] for v in verts])
    faces = [[index[v] for v in f.verts] for f in bm.faces]
    seam = [any(index[v] in () for v in f.verts) for f in bm.faces]
    top = [index[grid[c, NR - 1]] for c in range(NC)]
    bm.free()
    # Crown cap: a CAP x CAP grid whose boundary is the top ring.
    n = CAP
    chart = list(map(tuple, chart))
    tags = list(tags)
    rings = list(rings)
    border = []
    for i in range(n):
        border.append((i, 0))
    for j in range(n):
        border.append((n, j))
    for i in range(n, 0, -1):
        border.append((i, n))
    for j in range(n, 0, -1):
        border.append((0, j))
    # Start the square's corner at the back-right of the ring.
    # Corners at mirror-image columns (i and NC - 2 - i pair up), so the cap is symmetric.
    start = (NC - 2 - n) // 2
    cap = {}
    for k, ij in enumerate(border):
        cap[ij] = top[(start + k) % NC]
    for i in range(1, n):
        for j in range(1, n):
            cap[i, j] = len(chart)
            chart.append((0.0, 1.2))
            tags.append(5)
            rings.append(0)
    # Wind the cap like the grid: the border runs the same way round as the
    # top ring, whose faces lie below it.
    for i in range(n):
        for j in range(n):
            faces.append([cap[i, j], cap[i + 1, j], cap[i + 1, j + 1], cap[i, j + 1]])
            seam.append(False)
    t = Template(np.array(chart), faces, np.array(tags), np.array(rings), seam)
    t.cap = cap
    t.cap_n = n
    # Seam faces: any face with vertices at both theta = pi and theta < -2.
    ch = t.chart
    t.seam = [bool(np.any(ch[f, 0] > 3.0) and np.any(ch[f, 0] < -2.0)) for f in faces]
    # Extra inner rings: lid edges turn in toward the eyeball, lip edges into the mouth.
    t.opening = {1: 3, -1: 3, 2: 4}
    for name, code in (("eye_l", 1), ("eye_r", -1), ("mouth", 2)):
        outer = [i for i in range(len(tags)) if tags[i] == code and rings[i] == t.opening[code] and _on_hole(t, i)]
        t.inner[name] = outer
    _add_inner_rings(t)
    _add_ears(t)
    return t


def _add_ears(t):
    """Append each ear's quad mesh (see ear_mesh) and bridge its root ring into
    the hole left for it in the side of the head."""
    count = {}
    for f in t.faces:
        for a, b in zip(f, f[1:] + f[:1]):
            key = (min(a, b), max(a, b))
            count[key] = count.get(key, 0) + 1
    chart = list(map(tuple, t.chart))
    tags = list(t.tag)
    rings = list(t.ring)
    n = EAR_SECTORS
    nr = len(EAR_FRONT) + len(EAR_BACK)
    t.ears = {}
    for s, cells in EAR_HOLES.items():
        cs = [c for c, _ in cells]
        rs = [r for _, r in cells]
        t0, t1 = THETA[min(cs)] - 1e-6, THETA[max(cs) + 1] + 1e-6
        p0, p1 = PHI[min(rs)] - 1e-6, PHI[max(rs) + 1] + 1e-6
        inside = lambda v: t0 <= chart[v][0] <= t1 and p0 <= chart[v][1] <= p1
        edges = [(a, b) for (a, b), m in count.items() if m == 1 and inside(a) and inside(b)]
        nbr = {}
        for a, b in edges:
            nbr.setdefault(a, []).append(b)
            nbr.setdefault(b, []).append(a)
        # Start at the middle of the top edge and walk toward the face.
        top_phi = max(chart[v][1] for v in nbr)
        tops = sorted((v for v in nbr if abs(chart[v][1] - top_phi) < 1e-6), key=lambda v: chart[v][0])
        start = tops[len(tops) // 2]
        first = min(nbr[start], key=lambda v: abs(chart[v][0]))
        hole = [start, first]
        while len(hole) < len(nbr):
            hole.append(next(w for w in nbr[hole[-1]] if w != hole[-2]))
        assert len(hole) == n, (len(hole), n)
        base = len(chart)
        for i in range(nr):
            for j in range(n):
                chart.append((0.0, 0.0))
                tags.append(6 * s)
                rings.append(i)
        centre = len(chart)
        chart.append((0.0, 0.0))
        tags.append(6 * s)
        rings.append(-1)
        ear_faces = []
        for i in range(nr - 1):
            for j in range(n):
                ear_faces.append([base + i * n + j, base + i * n + (j + 1) % n, base + (i + 1) * n + (j + 1) % n,
                                  base + (i + 1) * n + j])
        for j in range(n):
            ear_faces.append([centre, base + (j + 1) % n, base + j])
        root = [base + (nr - 1) * n + j for j in range(n)]
        bridge = [[hole[j], hole[(j + 1) % n], root[(j + 1) % n], root[j]] for j in range(n)]
        start_face = len(t.faces)
        t.faces += ear_faces + bridge
        t.seam += [False] * (len(ear_faces) + len(bridge))
        t.ears[s] = dict(base=base, centre=centre, faces=range(start_face, start_face + len(ear_faces)),
                         bridge=range(start_face + len(ear_faces), len(t.faces)))
    t.chart = np.array(chart)
    t.tag = np.array(tags)
    t.ring = np.array(rings)
    t.oriented = False


def _on_hole(t, i):
    """Whether vertex i lies on an open boundary (the eye or mouth opening)."""
    if not hasattr(t, "_edge_count"):
        count = {}
        for f in t.faces:
            for a, b in zip(f, f[1:] + f[:1]):
                key = (min(a, b), max(a, b))
                count[key] = count.get(key, 0) + 1
        t._edge_count = count
        t._boundary = {v for (a, b), n in count.items() if n == 1 for v in (a, b)}
    return i in t._boundary


def _add_inner_rings(t):
    """Duplicate each opening's boundary loop and bridge it, giving lids and lips thickness."""
    count = t._edge_count
    chart = list(map(tuple, t.chart))
    tags = list(t.tag)
    rings = list(t.ring)
    rims = {}
    for name, outer in t.inner.items():
        outer_set = set(outer)
        dup = {}
        for i in outer:
            dup[i] = len(chart)
            chart.append(chart[i])
            tags.append(tags[i])
            rings.append(rings[i] + 1)
        # Boundary edges of this opening, in the faces' winding.
        for f in list(t.faces):
            for a, b in zip(f, f[1:] + f[:1]):
                if a in outer_set and b in outer_set and count.get((min(a, b), max(a, b))) == 1:
                    t.faces.append([b, a, dup[a], dup[b]])
                    t.seam.append(False)
        rims[name] = (outer, [dup[i] for i in outer])
    t.chart = np.array(chart)
    t.tag = np.array(tags)
    t.ring = np.array(rings)
    t.inner = rims


# --- Placement ------------------------------------------------------------------

def _chart_of(q):
    """Chart (theta, phi) of head-local points q (n, 3)."""
    d = q - ORIGIN
    return np.stack([np.arctan2(d[:, 0], d[:, 2]), np.arctan2(d[:, 1], np.hypot(d[:, 0], d[:, 2]))], 1)


def landmarks(b):
    """Head-local positions of the features the template is warped to."""
    lm = A.head_landmarks(b)
    L = A.face_length(b)
    lower = A.lower_face_scale(b)

    def ly(y):  # profile y (below LOWER_FACE stretched) back to head-local y
        y = np.asarray(y, float)
        return np.where(y < A.LOWER_FACE, A.LOWER_FACE + (y - A.LOWER_FACE) * lower, y) * L

    fl = b.face_long
    pts = {
        "eye_l": (lm["eye"], 0.0 * fl, 0.07), "eye_r": (-lm["eye"], 0.0, 0.07),
        "nose": (0.0, float(ly(lm["nose_tip_y"])), 0.12),
        "mouth": (0.0, float(ly(lm["mouth_y"])), 0.1),
        "mouth_l": (lm["mouth_w"], float(ly(lm["mouth_y"])), 0.085), "mouth_r": (-lm["mouth_w"], float(ly(lm["mouth_y"])), 0.085),
        "chin": (0.0, float(ly(-0.097)), 0.09),
        "brow": (0.0, lm["brow_y"] * L, 0.095),
    }
    return {k: np.array(v, float) for k, v in pts.items()}


_AVG = None


def _avg_landmarks():
    global _AVG
    if _AVG is None:
        _AVG = {k: _chart_of(v[None])[0] for k, v in landmarks(A.Build("avg")).items()}
    return _AVG


def warp_chart(chart, b):
    """Move the canonical chart so features follow this face's landmarks."""
    avg = _avg_landmarks()
    out = chart.copy()
    cur = {k: _chart_of(v[None])[0] for k, v in landmarks(b).items()}
    face = chart[:, 1] > -1.25
    for k in avg:
        delta = cur[k] - avg[k]
        w = np.exp(-np.sum((chart - avg[k]) ** 2, 1) / (2 * 0.12 ** 2)) * face
        out += w[:, None] * delta
    return out


def _dirs(chart):
    th, ph = chart[:, 0], chart[:, 1]
    return np.stack([np.cos(ph) * np.sin(th), np.sin(ph), np.cos(ph) * np.cos(th)], 1)


def proxy(q):
    """A smooth head-and-neck stand-in (head-local SDF): an egg for the skull
    and face, a column for the neck. The template is laid on it first, where
    rays never graze, then shrunk onto the sculpt."""
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    r = np.array([0.078, 0.122, 0.1])
    e = (np.sqrt((x / r[0]) ** 2 + ((y - 0.0) / r[1]) ** 2 + ((z - 0.004) / r[2]) ** 2) - 1) * 0.078
    yc = np.clip(y, -0.32, -0.04)
    neck = np.sqrt(x ** 2 + (z + 0.022) ** 2 + (y - yc) ** 2) - 0.056
    k = 0.045
    h = np.maximum(k - np.abs(e - neck), 0) / k
    return np.minimum(e, neck) - h * h * k * 0.25


def shrinkwrap(q, field, k, c, steps=10, limit=0.006):
    """Move head-local points onto the sculpt along its distance gradient."""
    for _ in range(steps):
        P = c + q * k
        e = 0.0004
        d = field(P)
        g = np.stack([(field(P + np.eye(3)[i] * e) - field(P - np.eye(3)[i] * e)) / (2 * e) for i in range(3)], 1)
        g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        q = q - g * np.clip(d / k, -limit, limit)[:, None]
    return q


def project(chart, field, k, c, cap=None, direct=None, neck_shift=0.0):
    """Head-local surface points for chart positions: rays from the skull
    centre (from the neck axis for neck rows) onto the proxy, then shrunk onto
    the sculpt."""
    q = _rays(chart, lambda P: proxy((P - c) / k) * k, k, c, cap, neck_shift)
    q = shrinkwrap(q, field, k, c)
    if direct is not None:
        # Lid and lip rings are placed on the sculpt directly by their rays:
        # following the gradient would drag them into the sockets and mouth.
        q[direct] = _rays(chart[direct], field, k, c)
    return q


def _rays(chart, field, k, c, cap=None, neck_shift=0.0):
    n = len(chart)
    neck = chart[:, 1] < -1.25
    origin = np.tile(ORIGIN, (n, 1))
    d = _dirs(chart)
    if cap is not None:
        origin[cap[0]] = ORIGIN
        d[cap[0]] = cap[1]
    # Neck rows keep the weld ring where the body expects it however high the head sits.
    y = -0.17 + neck_shift + (chart[neck, 1] + 1.3) * 0.3
    origin[neck] = np.stack([np.zeros(neck.sum()), y, np.full(neck.sum(), -0.02)], 1)
    d[neck] = np.stack([np.sin(chart[neck, 0]), np.zeros(neck.sum()), np.cos(chart[neck, 0])], 1)
    ts = np.linspace(0.24, 0.0, 241)
    hit = np.full(n, np.nan)
    prev = None
    for t in ts:
        q = origin + d * t
        v = field(c + q * k) / k
        if prev is not None:
            cross = np.isnan(hit) & (prev > 0) & (v <= 0)
            # Linear interpolation between the two samples.
            hit[cross] = t + (t_prev - t) * (v[cross] / (v[cross] - prev[cross]))
        prev, t_prev = v, t
    hit = np.where(np.isnan(hit), 0.08, hit)
    return origin + d * hit[:, None]


def _neighbours(t, n):
    nb = [set() for _ in range(n)]
    for f in t.faces:
        for a, b in zip(f, f[1:] + f[:1]):
            nb[a].add(b)
            nb[b].add(a)
    return [sorted(s) for s in nb]


def _snap(q, field, k, c, steps=3):
    return shrinkwrap(q, field, k, c, steps=steps, limit=0.003)


def _almond(b, s, scale, c_eye):
    """Chart points of the lid opening around eye `s`, scaled about its centre."""
    lm = A.head_landmarks(b)
    half = 0.0152 * (0.97 + 0.03 * b.eye)
    r = lm["eye_r"]
    e = np.array([s * lm["eye"], lm["eye_y"] * b.face_long, lm["eye_z"]])
    ts = np.linspace(-1, 1, 41)
    up = [(e[0] + s * t * half, e[1] + (lm["upper_lid"] * math.sqrt(max(1 - t * t, 0)) + lm["tilt"] * t) * b.face_long)
          for t in ts]
    lo = [(e[0] + s * t * half, e[1] + (-lm["lower_lid"] * math.sqrt(max(1 - t * t, 0)) + lm["tilt"] * t) * b.face_long)
          for t in ts[::-1]]
    def lift(pts):
        out = []
        for x, y in pts:
            # Outer rings widen less across than up and down, so they stay
            # inside the eye's block and clear of the nose bridge.
            sx = 1 + (scale - 1) * 0.2
            x = e[0] + (x - e[0]) * sx
            y = e[1] + (y - e[1]) * scale
            z = e[2] + math.sqrt(max((r + 0.0012) ** 2 - (x - e[0]) ** 2 - (y - e[1]) ** 2, 0)) + 0.004 * (scale - 1)
            out.append((x, y, z))
        ch = _chart_of(np.array(out))
        return ch[np.argsort(ch[:, 0])]
    return lift(up), lift(lo)


def _resample(poly, n):
    """n points evenly spaced by arc length along an open polyline, ends included."""
    seg = np.linalg.norm(np.diff(poly, axis=0), axis=1)
    s = np.concatenate([[0], np.cumsum(seg)])
    want = np.linspace(0, s[-1], n)
    return np.stack([np.interp(want, s, poly[:, i]) for i in range(poly.shape[1])], 1)


def ring_orders(t, tag):
    """Cyclic vertex order of each ring of a feature, with corners aligned
    along the spokes between rings: ring 1's corners are found by angle, and
    each inner ring's corner is the neighbour of the corner outside it.
    Returns {ring: (top, bottom)} with both lists running corner to corner."""
    key = ("orders", tag)
    cache = t.__dict__.setdefault("_orders", {})
    if key in cache:
        return cache[key]
    canon = t.chart
    nb = t.__dict__.get("_nb") or _neighbours(t, len(canon))
    t._nb = nb
    rings = sorted(set(t.ring[t.tag == tag]) - {0})
    out = {}
    prev = None
    for r in rings:
        ids = np.nonzero((t.tag == tag) & (t.ring == r))[0]
        members = set(ids.tolist())
        if prev is None:
            # The middle vertex of each vertical side of the inset rectangle.
            th = canon[ids, 0]

            def middle(side):
                vs = [v for v, x in zip(ids, th) if abs(x - side) < 1e-4]
                vs.sort(key=lambda v: canon[v, 1])
                return vs[len(vs) // 2]
            right, left = middle(th.max()), middle(th.min())
        else:
            right = next(v for v in nb[prev[0]] if v in members)
            left = next(v for v in nb[prev[1]] if v in members)
        # Walk the ring by its edges (sorting by angle mis-orders the tight
        # corners of inner rings), starting upward from the +theta corner.
        ring_nb = {v: [w for w in nb[v] if w in members] for v in members}
        first = max(ring_nb[right], key=lambda w: canon[w, 1])
        order = [right, first]
        while len(order) < len(members):
            nxt = [w for w in ring_nb[order[-1]] if w != order[-2]]
            order.append(nxt[0])
        li = order.index(left)
        top = order[:li + 1]
        bottom = order[li:] + [right]
        out[r] = (top, bottom)
        prev = (right, left)
        if r == rings[0]:
            first_corners = (right, left)
    # Ring 0 (the block's own boundary), from ring 1's corners outward.
    ids0 = np.nonzero((t.tag == tag) & (t.ring == 0))[0]
    if len(ids0):
        members = set(ids0.tolist())
        right = next(v for v in nb[first_corners[0]] if v in members)
        left = next(v for v in nb[first_corners[1]] if v in members)
        ring_nb = {v: [w for w in nb[v] if w in members] for v in members}
        if all(len(ring_nb[v]) == 2 for v in members):
            first = max(ring_nb[right], key=lambda w: canon[w, 1])
            order = [right, first]
            while len(order) < len(members):
                order.append(next(w for w in ring_nb[order[-1]] if w != order[-2]))
            li = order.index(left)
            out[0] = (order[:li + 1], order[li:] + [right])
    cache[key] = out
    return out


def _place_ring(chart, canon, ids, curve, lists=None):
    """Move a closed ring of vertices onto a closed curve given as (upper, lower)
    polylines that both run from the -theta corner to the +theta corner.
    Ring order and the corner vertices come from the canonical chart, so every
    face places the same vertex at the same feature."""
    top, bottom = lists
    upper, lower = curve
    chart[top] = _resample(upper[::-1], len(top))
    chart[bottom] = _resample(lower, len(bottom))
    # Where along the feature each vertex sits: -1 at the -theta corner, +1 at the other.
    across = {}
    for i, v in enumerate(top):
        across[v] = (True, 1 - 2 * i / (len(top) - 1))
    for i, v in enumerate(bottom):
        across[v] = (False, -1 + 2 * i / (len(bottom) - 1))
    return across


def _mouth_curves(b):
    lm = A.head_landmarks(b)
    L = A.face_length(b)
    lower = A.lower_face_scale(b)
    mw, my = lm["mouth_w"], lm["mouth_y"]
    full = 1 + 0.35 * b.lips

    def ly(y):
        return (A.LOWER_FACE + (y - A.LOWER_FACE) * lower) * L

    xs = np.linspace(-1, 1, 41)
    out = {}
    for name, up, low, widen in (("slit", 0.0004, 0.0004, 1.0), ("lip", None, None, 1.06), ("outer", None, None, 1.25)):
        top, bot = [], []
        for t in xs:
            x = t * mw * widen
            across = max(1 - t * t, 0)
            if name == "slit":
                hu, hl = up * across, low * across
            else:
                g = 1.0 if name == "lip" else 1.9
                hu = (0.0058 * b.lip_up * full * across ** 0.55 - 0.0011 * math.exp(-(x / 0.0032) ** 2)) * g + 0.0015 * (g - 1)
                hl = 0.0074 * b.lip_low * full * across ** 0.6 * g + 0.0015 * (g - 1)
            top.append((x, ly(my + hu)))
            bot.append((x, ly(my - hl)))
        out[name] = tuple(_chart_of(np.array([(x, y, 0.1 - 2.0 * x * x) for x, y in side])) for side in (top, bot))
    return out


def _model_lips(b, q, lip_at, field):
    """Shape the lips with the mouth loops, as a modeller would: the outer
    skin ring, the vermilion border (with its slight rolled ridge), the
    fullest line of each lip, the meeting edge, and an inner ring tucked into
    the mouth. Depths are measured off the face without lips (the sculpt has
    no lip forms of its own)."""
    lm = A.head_landmarks(b)
    L = A.face_length(b)
    lower = A.lower_face_scale(b)
    mw, my = lm["mouth_w"], lm["mouth_y"]
    full = 1 + 0.35 * b.lips
    c, u = A.head_frame(b)
    k = u / 0.1

    def ly(y):
        return (A.LOWER_FACE + (y - A.LOWER_FACE) * lower) * L

    def face_z(x, y):
        """Depth of the face plane at head-local (x, y), from a ray straight back."""
        zs = np.arange(0.16, 0.0, -0.0003)
        P = c + np.stack([np.full_like(zs, x), np.full_like(zs, y), zs], 1) * k
        d = field(P)
        i = int(np.argmax(d < 0))
        return zs[i] if d[i] < 0 else 0.09

    up_thick = 0.0040 * b.lip_up * full
    low_thick = 0.0048 * b.lip_low * full
    for v, (ring, upper, tx) in lip_at.items():
        a = abs(tx)
        body = 0.06 + 0.94 * max(1 - a * a, 0.0)
        widen = {0: 1.34, 1: 1.14, 2: 1.04, 3: 0.99, 4: 0.95, 5: 0.95}[ring]
        x = tx * mw * widen
        hu = 0.0078 * b.lip_up * full * body ** 0.5 - 0.0012 * math.exp(-(x / 0.0034) ** 2) \
            + 0.0006 * math.exp(-((abs(x) - 0.0062) / 0.0024) ** 2)
        hl = 0.0095 * b.lip_low * full * body ** 0.6
        thick = up_thick if upper else low_thick
        # Profile: the upper lip is fullest at its border (labrale superius) and
        # rolls back to the meeting line; the lower lip is fullest at its middle
        # and falls back into the mentolabial groove.
        if ring == 0:
            # The loop round the whole mouth, on the skin of the face.
            y = my + (hu + 0.0075) if upper else my - (hl + 0.0095)
            off = 0.0
        elif ring == 1:
            y = my + (hu + 0.0032) if upper else my - (hl + 0.0045)
            off = 0.0
        elif ring == 2:
            y = my + hu if upper else my - hl
            off = (thick * 0.95 + 0.0006 if upper else thick * 0.55) * body ** 0.5
        elif ring == 3:
            y = my + 0.5 * hu if upper else my - 0.45 * hl
            off = (0.85 if upper else 1.0) * thick * body ** 0.6
            if upper:
                off += 0.0008 * math.exp(-(x / 0.006) ** 2)   # the tubercle
        elif ring == 4:
            y = my + 0.0005 * body if upper else my - 0.0005 * body
            off = (0.35 if upper else 0.45) * thick * body ** 0.6
        else:
            x = tx * mw * 0.94
            y = my + (0.0003 if upper else -0.0003) * body
            off = (0.35 if upper else 0.45) * thick * body ** 0.6 - 0.004
        yy = ly(y)
        base = face_z(x, yy)
        # The corners tuck in a little (the modiolus).
        off -= (0.0008 + 0.0006 * ring) * math.exp(-((1 - a) / 0.14) ** 2) * (ring > 0)
        q[v] = (x, yy, base + off)


def head_mesh(b, relax=8):
    """Base-mesh head placed on the sculpt for build `b`.
    Returns (V world (n,3), faces, template) with faces as vertex index lists."""
    t = template()
    c, u = A.head_frame(b)
    k = u / 0.1
    field = analytic(A.head_prims(b, ears=False))
    chart = warp_chart(t.chart, b)
    # Eye rings: the opening on the lid edge, then wider almonds.
    canon = t.chart
    for s in (1, -1):
        orders = ring_orders(t, s)
        for ring, scale in ((3, 1.0), (2, 1.6), (1, 2.5), (4, 1.0)):
            _place_ring(chart, canon, None, _almond(b, s, scale, None), orders[ring])
    curves = _mouth_curves(b)
    lip_at = {}
    orders = ring_orders(t, 2)
    for ring, name in ((4, "slit"), (3, "lip"), (2, "lip"), (1, "outer"), (5, "slit")):
        if ring not in orders:
            continue
        for v, (up, tx) in _place_ring(chart, canon, None, curves[name], orders[ring]).items():
            lip_at[v] = (ring, up, tx)
    # Cap: directions relaxed harmonically inside its border ring.
    n = t.cap_n
    dirs = _dirs(chart)
    grid = np.zeros((n + 1, n + 1, 3))
    inside = np.zeros((n + 1, n + 1), bool)
    for (i, j), v in t.cap.items():
        if 0 < i < n and 0 < j < n:
            grid[i, j] = (0, 1, 0)
            inside[i, j] = True
        else:
            grid[i, j] = dirs[v]
    for _ in range(300):
        avg = (np.roll(grid, 1, 0) + np.roll(grid, -1, 0) + np.roll(grid, 1, 1) + np.roll(grid, -1, 1)) / 4
        avg /= np.linalg.norm(avg, axis=2, keepdims=True)
        grid[inside] = avg[inside]
    cap_ids = [v for (i, j), v in t.cap.items() if inside[i, j]]
    cap_dirs = [grid[i, j] for (i, j), v in t.cap.items() if inside[i, j]]
    feature = np.isin(t.tag, [1, -1, 2]) & (t.ring >= 1)
    shift = (0.19 - A.HEAD_RISE) * b.face_long
    q = project(chart, field, k, c, cap=(np.array(cap_ids), np.array(cap_dirs)), direct=np.nonzero(feature)[0],
                neck_shift=shift)
    ear = np.isin(t.tag, [6, -6])
    fixed = feature | ear
    for s in (1, -1):
        Ve, _f, _uv = ear_mesh(b, s)
        e = t.ears[s]
        q[e["base"]:e["centre"] + 1] = (Ve - c) / k
    # Lips first, so the skin around them relaxes against their final shape.
    _model_lips(b, q, lip_at, field)
    nb = _neighbours(t, len(q))
    for _ in range(relax):
        # Tangential relaxation: even out spacing without shrinking the nose
        # tip, lips or brow, then settle back onto the surface.
        avg = np.array([q[ns].mean(0) if ns else q[i] for i, ns in enumerate(nb)])
        P = c + q * k
        e = 0.0004
        g = np.stack([(field(P + np.eye(3)[i] * e) - field(P - np.eye(3)[i] * e)) / (2 * e) for i in range(3)], 1)
        g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        step = 0.5 * (avg - q)
        step -= g * np.einsum("ij,ij->i", step, g)[:, None]
        q = np.where(fixed[:, None], q, q + step)
        q = np.where(fixed[:, None], q, _snap(q, field, k, c))
    # Lid and lip thickness: inner rings turn in.
    lm = A.head_landmarks(b)
    for s, name in ((1, "eye_l"), (-1, "eye_r")):
        outer, inner = t.inner[name]
        eye = np.array([s * lm["eye"], lm["eye_y"] * b.face_long, lm["eye_z"]])
        dvec = eye - q[outer]
        q[inner] = q[outer] + dvec / np.linalg.norm(dvec, axis=1, keepdims=True) * 0.0028
    if not t.oriented:
        # Wind ears and their bridges outward, once for the template.
        for s in (1, -1):
            for rng_ in (t.ears[s]["faces"], t.ears[s]["bridge"]):
                f = t.faces[rng_[len(rng_) // 2]]
                nrm = np.cross(q[f[1]] - q[f[0]], q[f[2]] - q[f[0]])
                if nrm[0] * s < 0:
                    for fi in rng_:
                        t.faces[fi] = t.faces[fi][::-1]
        t.oriented = True
    V = c + q * k
    return V, t.faces, t


def triangulate(V, faces):
    """Split quads along their shorter diagonal; fan anything larger."""
    T = []
    for f in faces:
        if len(f) == 3:
            T.append(f)
        elif len(f) == 4:
            a, b, c, d = f
            if np.linalg.norm(V[a] - V[c]) <= np.linalg.norm(V[b] - V[d]):
                T += [[a, b, c], [a, c, d]]
            else:
                T += [[a, b, d], [b, c, d]]
        else:
            T += [[f[0], f[i], f[i + 1]] for i in range(1, len(f) - 1)]
    return np.array(T, np.int64)


# --- Ears -------------------------------------------------------------------------

EAR_SECTORS = 26
EAR_FRONT = [0.12, 0.3, 0.46, 0.6, 0.72, 0.82, 0.9, 0.96, 1.0]   # front-face rings, centre to rim
EAR_BACK = [0.93, 0.8, 0.62]                                      # back-face rings, rim to root


def ear_mesh(b, s):
    """One ear as a quad mesh: helix rim, scapha, antihelix, concha bowl,
    tragus and lobe on the front, a back face curling from the rim into the
    head. Placed so its top lines up with the brow and its lobe with the base
    of the nose, tilted back about 15 degrees and standing off the head about
    25 degrees at the back. Returns (V world, faces, uv planar)."""
    c, u = A.head_frame(b)
    k = u / 0.1
    Lr = A.face_length(b)
    length = 0.060 * b.ears * (0.96 if b.female else 1.0)
    width = 0.54 * length
    top = 0.016 * Lr
    centre_y = top - length / 2
    tilt = math.radians(15)
    up = np.array([0.0, math.cos(tilt), -math.sin(tilt)])
    fwd = np.array([0.0, math.sin(tilt), math.cos(tilt)])
    out = np.array([float(s), 0.0, 0.0])
    # Attach to the side of the skull (head-local), a little behind the jaw joint.
    field = analytic(A.head_prims(b, ears=False))
    root = np.array([0.0, centre_y, -0.008])
    xs = np.arange(0.12, 0.0, -0.0004)
    P = c + np.stack([s * xs, np.full_like(xs, root[1]), np.full_like(xs, root[2])], 1) * k
    d = field(P)
    root[0] = s * xs[int(np.argmax(d < 0))]
    # Real ears lie close: the helix stands 15-20 mm off the mastoid at most.
    stand = math.tan(math.radians(8)) * b.ear_out

    def surface_x(y, z):
        """Head-local x of the skull's side surface at (y, z)."""
        P = c + np.stack([s * xs, np.full_like(xs, y), np.full_like(xs, z)], 1) * k
        dd = field(P)
        return s * xs[int(np.argmax(dd < 0))]

    def outline(a):
        """Ear outline in (up, fwd) for angle a (0 = up, pi/2 = forward)."""
        uu = math.cos(a) * length / 2
        w = width / 2 * (0.78 if math.cos(a) < 0 else 1.0)  # narrower lobe
        vv = math.sin(a) * w
        if vv > 0:
            vv *= 0.8 + 0.2 * abs(math.cos(a))  # straighter front edge
        return uu, vv

    def g(x, cx, sx):
        return math.exp(-((x - cx) / sx) ** 2)

    def front_height(r, a, uu, vv):
        # The front edge is attached: it blends flush into the side of the
        # face, and only the back of the ear stands off the head.
        flush = min(max((vv - 0.05 * width) / (0.38 * width), 0.0), 1.0)
        flush = flush * flush * (3 - 2 * flush)
        return (1 - flush) * shape_height(r, a, uu, vv) + tragus(uu, vv)

    def tragus(uu, vv):
        tu, tv = -0.04 * length, 0.40 * width
        return 0.0042 * math.exp(-(((uu - tu) / 0.008) ** 2 + ((vv - tv) / 0.006) ** 2))

    def shape_height(r, a, uu, vv):
        lobe = g(a, math.pi, 0.55)
        front = max(math.sin(a), 0.0)
        ridges = (1 - lobe) * (1 - 0.85 * front)
        cu, cv = -0.08 * length, 0.10 * width
        conch = math.hypot((uu - cu) / (0.26 * length), (vv - cv) / (0.34 * width))
        # The concha floor lies on the skull; everything else stands off it.
        h = 0.0032 - 0.003 * math.exp(-conch ** 2 * 1.6) * (1 - lobe)
        h += 0.0034 * g(r, 0.62, 0.09) * ridges          # antihelix
        h -= 0.0018 * g(r, 0.80, 0.06) * ridges          # scapha
        h += 0.0036 * g(r, 0.93, 0.06) * (1 - 0.6 * front)  # helix rim
        h += 0.0026 * lobe * (1 - r * r)                  # fleshy lobe
        return h

    V, uv = [], []
    rings = EAR_FRONT + EAR_BACK
    for i, r in enumerate(rings):
        back = i >= len(EAR_FRONT)
        for j in range(EAR_SECTORS):
            a = 2 * math.pi * j / EAR_SECTORS
            ou, ov = outline(a)
            uu, vv = ou * r, ov * r
            # Behind the front attachment line the ear stands off the head.
            off = max(0.0, -(vv - 0.30 * width)) * stand
            if back:
                # The back of the ear: just behind the rim (cartilage a few mm
                # thick), then sloping down to the root ring on the skull.
                rim = max(off + front_height(min(r + 0.07, 1.0), a, uu, vv), 0.0008)
                h = max(rim - (0.0035 if r > 0.9 else 0.008), off * (r - 0.62) / 0.38) + 0.0005 * (r < 0.7)
            else:
                h = max(off + front_height(r, a, uu, vv), 0.0008)
            p = root + up * uu + fwd * vv
            p[0] = surface_x(p[1], p[2]) + s * h
            V.append(p)
            uv.append((0.5 + vv / width * (1 if not back else -1) * 0.5, 0.5 + uu / length))
    centre = len(V)
    cp = root + up * (-0.08 * length) + fwd * (0.1 * width)
    cp[0] = surface_x(cp[1], cp[2]) - s * 0.004
    V.append(cp)
    uv.append((0.5, 0.42))
    faces = []
    n = EAR_SECTORS
    for i in range(len(rings) - 1):
        for j in range(n):
            a, b_, cc, dd = i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j
            faces.append([a, b_, cc, dd])
    for j in range(n):
        faces.append([centre, (j + 1) % n, j])
    V = np.array(V)
    # Wind the front to face away from the head.
    f0 = faces[n * 3]
    nrm = np.cross(V[f0[1]] - V[f0[0]], V[f0[2]] - V[f0[0]])
    if nrm @ out < 0:
        faces = [f[::-1] for f in faces]
    return c + V * k, faces, np.array(uv)

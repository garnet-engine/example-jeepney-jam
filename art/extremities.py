"""Quad hands and feet that attach to the body base mesh's open rings.

Both are box-modelled cages smoothed once by Catmull-Clark, the way a
modeller blocks out a hand: a palm box whose knuckle edge splits into four
finger boxes, a thumb box out of the side of the palm's heel; a foot tube
bending from the ankle into the sole. The cage's open ring has half the
vertices of the body ring it meets (8 for the 16-sided wrist, 10 for the
20-sided ankle), so after one subdivision the boundary matches the body ring
vertex for vertex and is set onto it exactly.

Subdivision is linear in the cage, so it is a fixed matrix (`Cage.M`) and a
hand or foot for any body is `M @ cage_positions(...)`: the same topology for
every morph target, with the boundary welded to that body's ring.
"""
import math

import numpy as np

import anatomy as A
from sdf import rot_y, rot_z


# --- Catmull-Clark ---------------------------------------------------------------

def catmull_clark(nv, faces):
    """One Catmull-Clark step for a quad mesh with boundaries, as a linear map.
    Returns (M (n_out, nv) dense, new quad faces, boundary loop of the output
    as [(out vertex, ('v', cage vertex) | ('e', (a, b)))]."""
    faces = [list(f) for f in faces]
    edges = {}
    efaces = {}
    for fi, f in enumerate(faces):
        for a, b in zip(f, f[1:] + f[:1]):
            k = (min(a, b), max(a, b))
            if k not in edges:
                edges[k] = len(edges)
            efaces.setdefault(k, []).append(fi)
    ne, nf = len(edges), len(faces)
    n_out = nv + ne + nf
    M = np.zeros((n_out, nv))
    fp = nv + ne
    for fi, f in enumerate(faces):
        M[fp + fi, f] += 1.0 / len(f)
    boundary = {k for k, fs in efaces.items() if len(fs) == 1}
    for k, ei in edges.items():
        a, b = k
        if k in boundary:
            M[nv + ei, a] += 0.5
            M[nv + ei, b] += 0.5
        else:
            M[nv + ei, a] += 0.25
            M[nv + ei, b] += 0.25
            for fi in efaces[k]:
                M[nv + ei] += 0.25 * M[fp + fi]
    vf = [[] for _ in range(nv)]
    ve = [[] for _ in range(nv)]
    for fi, f in enumerate(faces):
        for v in f:
            vf[v].append(fi)
    for k in edges:
        ve[k[0]].append(k)
        ve[k[1]].append(k)
    for v in range(nv):
        bnb = [k for k in ve[v] if k in boundary]
        if bnb:
            M[v, v] += 0.75
            for k in bnb:
                o = k[0] if k[1] == v else k[1]
                M[v, o] += 0.125
        else:
            n = len(ve[v])
            Fm = np.mean([M[fp + fi] for fi in vf[v]], 0)
            Rm = np.zeros(nv)
            for k in ve[v]:
                Rm[k[0]] += 0.5 / n
                Rm[k[1]] += 0.5 / n
            M[v] = (Fm + 2 * Rm) / n
            M[v, v] += (n - 3) / n
    out = []
    for fi, f in enumerate(faces):
        m = len(f)
        for i in range(m):
            a, b, z = f[i], f[(i + 1) % m], f[i - 1]
            e1 = nv + edges[(min(a, b), max(a, b))]
            e0 = nv + edges[(min(z, a), max(z, a))]
            out.append([a, e1, fp + fi, e0])
    # Boundary loop of the output (cage boundary vertices and edge midpoints).
    bverts = {}
    for k in boundary:
        a, b = k
        bverts.setdefault(a, []).append(k)
        bverts.setdefault(b, []).append(k)
    loop = []
    if boundary:
        start = next(iter(sorted(boundary)))[0]
        v, prev = start, None
        while True:
            loop.append((v, ("v", v)))
            k = next(k for k in bverts[v] if k != prev)
            loop.append((nv + edges[k], ("e", k)))
            v = k[0] if k[1] == v else k[1]
            prev = k
            if v == start:
                break
    return M, out, loop


def orient(faces):
    """Make the winding consistent across a manifold quad mesh (BFS)."""
    faces = [list(f) for f in faces]
    emap = {}
    for fi, f in enumerate(faces):
        for a, b in zip(f, f[1:] + f[:1]):
            emap.setdefault((min(a, b), max(a, b)), []).append(fi)
    seen = [False] * len(faces)
    for s in range(len(faces)):
        if seen[s]:
            continue
        seen[s] = True
        stack = [s]
        while stack:
            fi = stack.pop()
            f = faces[fi]
            for a, b in zip(f, f[1:] + f[:1]):
                for g in emap[(min(a, b), max(a, b))]:
                    if g == fi or seen[g]:
                        continue
                    h = faces[g]
                    # Consistent if the neighbour runs the shared edge b -> a.
                    same = any(x == a and y == b for x, y in zip(h, h[1:] + h[:1]))
                    if same:
                        faces[g] = h[::-1]
                    seen[g] = True
                    stack.append(g)
    return faces


def outward(faces, P):
    """Flip all faces if the mesh's signed volume (about its centroid) is negative."""
    c = P.mean(0)
    vol = 0.0
    for f in faces:
        for i in range(1, len(f) - 1):
            a, b, d = P[f[0]] - c, P[f[i]] - c, P[f[i + 1]] - c
            vol += a @ np.cross(b, d)
    return faces if vol > 0 else [f[::-1] for f in faces]


class Cage:
    """A cage topology, its one-step subdivision and the boundary correspondence."""

    def __init__(self, nv, faces, ring):
        self.nv = nv
        self.faces = faces
        self.ring = ring              # cage vertex ids of the open ring, in order
        self.M, self.sub_faces, loop = catmull_clark(nv, faces)
        # The output boundary in the cage ring's order: ring[k] then the edge after it.
        pos = {v: i for i, v in enumerate(ring)}
        by_key = {}
        for out_v, (kind, key) in loop:
            by_key[(kind, key)] = out_v
        n = len(ring)
        self.boundary = []
        for k in range(n):
            a, b = ring[k], ring[(k + 1) % n]
            self.boundary.append(by_key[("v", a)])
            self.boundary.append(by_key[("e", (min(a, b), max(a, b)))])
        assert len(set(self.boundary)) == 2 * n and len(pos) == n

    def subdivide(self, C):
        return self.M @ C


# --- Hands --------------------------------------------------------------------------

def _hand_cage():
    """Hand cage topology. Vertex names -> ids; faces; wrist ring (8, in cage order)."""
    ids = {}

    def v(name):
        if name not in ids:
            ids[name] = len(ids)
        return ids[name]

    faces = []
    # Palm rows: wrist (dorsal 0, 2, 4; palmar 0..4), mid and knuckle (dorsal and palmar 0..4).
    D = {(i, j): v(("D", i, j)) for i in range(3) for j in range(5) if i > 0 or j in (0, 2, 4)}
    P = {(i, j): v(("P", i, j)) for i in range(3) for j in range(5)}
    # Dorsal: wrist -> mid with a 2-to-4 kite, mid -> knuckle plain.
    B0, B1, B2 = D[0, 0], D[0, 2], D[0, 4]
    T = [D[1, j] for j in range(5)]
    faces += [[B0, B1, T[1], T[0]], [B1, B2, T[2], T[1]], [B2, T[4], T[3], T[2]]]
    for j in range(4):
        faces.append([D[1, j], D[1, j + 1], D[2, j + 1], D[2, j]])
    # Palmar.
    for i in range(2):
        for j in range(4):
            faces.append([P[i, j], P[i + 1, j], P[i + 1, j + 1], P[i, j + 1]])
    # Ulnar side (pinky edge), both rows.
    for i in range(2):
        faces.append([D[i, 4], D[i + 1, 4], P[i + 1, 4], P[i, 4]])
    # Radial side: wrist..mid is the thumb's root; mid..knuckle is the index edge.
    faces.append([D[1, 0], D[2, 0], P[2, 0], P[1, 0]])
    thumb_loop = [D[0, 0], D[1, 0], P[1, 0], P[0, 0]]
    # Thumb: four rings and a cap.
    rings = [thumb_loop]
    for r in range(4):
        rings.append([v(("T", r, c)) for c in range(4)])
    for a, b in zip(rings, rings[1:]):
        for c in range(4):
            faces.append([a[c], a[(c + 1) % 4], b[(c + 1) % 4], b[c]])
    faces.append(rings[-1][::-1])
    # Fingers: loops at the knuckle edge, four rings and a cap each.
    for f in range(4):
        loop = [D[2, f], D[2, f + 1], P[2, f + 1], P[2, f]]
        rings = [loop] + [[v(("F", f, r, c)) for c in range(4)] for r in range(5)]
        for a, b in zip(rings, rings[1:]):
            for c in range(4):
                faces.append([a[c], a[(c + 1) % 4], b[(c + 1) % 4], b[c]])
        faces.append(rings[-1][::-1])
    ring = [D[0, 0], D[0, 2], D[0, 4], P[0, 4], P[0, 3], P[0, 2], P[0, 1], P[0, 0]]
    return ids, orient(faces), ring


_HAND = None


def hand_cage():
    global _HAND
    if _HAND is None:
        ids, faces, ring = _hand_cage()
        cage = Cage(len(ids), faces, ring)
        cage.ids = ids
        _HAND = cage
    return _HAND


FINGERS = [(0.026, 0.07), (0.008, 0.078), (-0.01, 0.072), (-0.027, 0.058)]


def _hand_local(b, grip):
    """Cage positions in the hand's local frame (anatomy.hand_prims: origin
    at the wrist, -Y along the hand, -X toward the palm, +Z toward the thumb),
    for a hand of scale 0.1."""
    c = hand_cage()
    out = np.zeros((c.nv, 3))
    ids = c.ids
    # Palm: rounded box, wider at the knuckles, thicker over the heel.
    zs = np.array([0.042, 0.02, 0.0, -0.02, -0.04])
    rows = [(-0.004, 0.0185, 0.017, 0.032), (-0.045, 0.019, 0.019, 1.0), (-0.088, 0.0125, 0.0125, 1.0)]
    for i, (y, xd, xp, sc) in enumerate(rows):
        for j in range(5):
            z = zs[j] * (0.82 if i == 0 else (1.06 if i == 1 else 1.08))
            arch = 0.004 * (1 - (zs[j] / 0.042) ** 2)        # the back of the hand arches
            if ("D", i, j) in ids:
                out[ids["D", i, j]] = (xd + arch, y - 0.004 * (i == 2) * (j in (1, 2, 3)), z)
            out[ids["P", i, j]] = (-xp - 0.003 * (i == 1) * (j in (0, 4)), y, z)
    # The heel of the palm under the thumb (thenar) and the pinky's side (hypothenar).
    out[ids["P", 1, 0]] += (-0.004, 0.006, 0.003)
    out[ids["P", 1, 4]] += (-0.002, 0.0, -0.002)
    # Fingers: segments with the knuckle curl of hand_prims.
    for f, (z, length) in enumerate(FINGERS):
        base = np.array([0.0, -0.092, z])
        curl = [0.18 + 0.05 * f, 0.32 + 0.05 * f, 0.3] if not grip else [1.1, 1.25, 0.8]
        seg = [0.44, 0.32, 0.24]
        r = (0.0098 if f < 3 else 0.0088) / 0.8
        pts, ang, p = [base], 0.0, base.copy()
        dirs = []
        for j in range(3):
            ang += curl[j]
            d = np.array([-math.sin(ang), -math.cos(ang), z * 0.08])
            d /= np.linalg.norm(d)
            q = p + d * length * seg[j]
            pts.append(q)
            dirs.append(d)
            p = q
        # Ring centres: just past the web, at the two inner joints, near the tip and the tip.
        cen = [pts[0] + dirs[0] * length * 0.12, pts[1], pts[2], pts[3] - dirs[2] * r * 0.55, pts[3] + dirs[2] * r * 0.1]
        cdir = [dirs[0], (dirs[0] + dirs[1]) / 2, (dirs[1] + dirs[2]) / 2, dirs[2], dirs[2]]
        rad = [r, r * 0.95, r * 0.9, r * 0.85, r * 0.45]
        for k in range(5):
            u = cdir[k] / np.linalg.norm(cdir[k])
            back = np.array([1.0, 0.0, 0.0])
            back = back - u * (back @ u)
            back /= np.linalg.norm(back)
            side = np.cross(u, back)
            if side[2] < 0:
                side = -side
            hw = rad[k] * (0.92 if k < 4 else 1.0)
            if grip and k in (1, 2):
                # A tightly bent knuckle keeps its volume: the joint ring sits
                # toward the back of the finger, so the palm side doesn't fold
                # flat (it went paper-thin).
                cen[k] = cen[k] + back * rad[k] * 0.35
            corners = [back * rad[k] + side * hw, back * rad[k] - side * hw, -back * rad[k] * 1.02 - side * hw,
                       -back * rad[k] * 1.02 + side * hw]
            for cc in range(4):
                out[ids["F", f, k, cc]] = cen[k] + corners[cc]
    # Thumb: from the heel of the palm, forward and across the palm.
    t0 = np.array([-0.006, -0.03, 0.04])
    if not grip:
        t1 = t0 + np.array([-0.012, -0.035, 0.02])
        t2 = t1 + np.array([-0.012, -0.03, 0.006])
    else:
        t1 = t0 + np.array([-0.03, -0.03, 0.006])
        t2 = t1 + np.array([-0.022, -0.012, -0.018])
    tip_dir = (t2 - t1) / np.linalg.norm(t2 - t1)
    cen = [t0 + (t1 - t0) * 0.25, t0 + (t1 - t0) * 0.85, t1 + (t2 - t1) * 0.55, t2 - tip_dir * 0.004, t2 + tip_dir * 0.004]
    rad = [0.0165, 0.0135, 0.0118, 0.0105, 0.0055]
    for k in range(4):
        u = (t1 - t0) if k < 2 else (t2 - t1)
        u = u / np.linalg.norm(u)
        dors = np.array([0.6, 0.0, 0.8])          # the thumbnail faces out and forward
        dors = dors - u * (dors @ u)
        dors /= np.linalg.norm(dors)
        dist = np.cross(dors, u)
        if dist[1] > 0:
            dist = -dist
        r = rad[k]
        # Same corner order as the thumb loop: dorsal-proximal, dorsal-distal, palmar-distal, palmar-proximal.
        corners = [dors * r - dist * r, dors * r + dist * r, -dors * r + dist * r, -dors * r - dist * r]
        for cc in range(4):
            out[ids["T", k, cc]] = cen[k] + corners[cc] * 1.12
    return out


def hand_frame(b, s):
    """Hand-local to game frame (as anatomy.hand_prims), for a 0.1-scale hand."""
    k = 0.1 * b.hands * (1.0 if not b.female else 0.9)
    frame = rot_z(s * A.ARM_OUT)
    S = np.diag([s * k / 0.1, k / 0.1, k / 0.1])
    return np.asarray(b.wrist[s], float), frame @ S


def hand(b, s, grip, ring):
    """Subdivided hand vertices (game frame) for build b, welded to `ring`
    (the body's 16 wrist vertices in template order). Returns (V, faces,
    boundary ids into V aligned with `ring`)."""
    c = hand_cage()
    o, R = hand_frame(b, s)
    C = o + _hand_local(b, grip) @ R.T
    cr = _match_ring(C[c.ring], ring, o, R)
    C[c.ring] = ring[cr[::2]]
    V = c.subdivide(C)
    V[c.boundary] = ring[cr]
    # Let the first loop inside the boundary follow the weld.
    return V, c.sub_faces, c.boundary, cr


def _match_ring(cage_ring, ring, o, R):
    """Indices into `ring` (16 or 20) for the subdivided boundary, aligned so
    cage vertex k lands on ring index cr[2k]: the cyclic offset and direction
    that best match angles round the limb's axis."""
    n = len(ring)
    m = len(cage_ring)
    axis = R[:, 1] / np.linalg.norm(R[:, 1])
    c = ring.mean(0)
    e1 = ring[0] - c
    e1 -= axis * (e1 @ axis)
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(axis, e1)

    def ang(P):
        q = P - c
        return np.arctan2(q @ e2, q @ e1)

    a_ring = ang(ring)
    a_cage = ang(cage_ring)
    best, best_err = None, 1e9
    for direction in (1, -1):
        for off in range(n):
            idx = [(off + direction * 2 * k) % n for k in range(m)]
            err = np.sum(np.abs(np.angle(np.exp(1j * (a_ring[idx] - a_cage)))))
            if err < best_err:
                best_err = err
                best = (off, direction)
    off, direction = best
    return np.array([(off + direction * k) % n for k in range(n)])


# --- Feet --------------------------------------------------------------------------

def _foot_cage():
    """Foot cage: the ankle ring (10) and six rings bending forward into the
    sole, closed at the toes by a ladder cap."""
    n = 10
    rings = [[r * n + j for j in range(n)] for r in range(7)]
    faces = []
    for a, b in zip(rings, rings[1:]):
        for j in range(n):
            faces.append([a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]])
    p = rings[-1]
    faces += [[p[0], p[1], p[8], p[9]], [p[1], p[2], p[7], p[8]], [p[2], p[3], p[6], p[7]], [p[3], p[4], p[5], p[6]]]
    return 7 * n, orient(faces), rings[0]


_FOOT = None


def foot_cage():
    global _FOOT
    if _FOOT is None:
        nv, faces, ring = _foot_cage()
        _FOOT = Cage(nv, faces, ring)
    return _FOOT


# Leg ring angles of the cage (every other body leg vertex): 0 outward, 90 forward.
FOOT_PSI = np.radians([144.0 - 36.0 * j for j in range(10)])


def foot(b, s, ring):
    """Subdivided foot for build b welded to `ring` (the body's 20 ankle vertices)."""
    c = foot_cage()
    f = b.feet
    an = np.asarray(b.ankle[s], float)
    ground = 0.004
    yaw = rot_y(s * 0.1)
    out_dir = yaw @ np.array([float(s), 0.0, 0.0])
    fwd = yaw @ np.array([0.0, 0.0, 1.0])
    up = np.array([0.0, 1.0, 0.0])
    C = np.zeros((c.nv, 3))
    # Rings: (centre forward, centre height above ground, tilt from horizontal
    # (0 = the ankle's horizontal ring, 90 = facing forward), half-width, half-height, heel push).
    h_an = an[1] - ground
    rings = [
        (0.0, None, 0, 0, 0, 0),
        (-0.008, h_an * 0.62, 25, 0.04, 0.045, 0.03),
        (0.03, h_an * 0.52, 58, 0.045, 0.047, 0.034),
        (0.075, h_an * 0.44, 82, 0.05, 0.041, 0.0),
        (0.12, h_an * 0.34, 90, 0.056, 0.03, 0.0),
        (0.152, h_an * 0.26, 90, 0.056, 0.022, 0.0),
        (0.176, h_an * 0.2, 90, 0.05, 0.016, 0.0),
    ]
    for r, (zf, yc, tilt, hw, hh, heel) in enumerate(rings):
        if r == 0:
            continue
        t = math.radians(tilt)
        nrm = -up * math.cos(t) + fwd * math.sin(t)          # ring normal: down, turning forward
        # In-plane axes: 'out' sideways, 'top' toward the dorsum (forward for the
        # ankle's ring, up for the forward-facing rings).
        top = fwd * math.cos(t) + up * math.sin(t)
        centre = an + fwd * zf * f
        centre[1] = ground + yc * (0.85 + 0.15 * f)
        for j, psi in enumerate(FOOT_PSI):
            co, si = math.cos(psi), math.sin(psi)
            # Flat underneath, rounder on top.
            v = si if si > 0 else si * 1.0
            p = centre + out_dir * co * hw * f + top * v * hh * f
            # The heel: the back of the tilted rings bulges backward and down.
            if si < 0 and heel:
                p += -fwd * heel * f * (-si) ** 1.5 - up * heel * 0.4 * f * (-si)
            # The arch: the inner sole lifts a little.
            if si < -0.2 and co < -0.3 and 2 <= r <= 4:
                p += up * 0.006 * f
            C[r * 10 + j] = p
    # Cage boundary = every other body ankle vertex (cage psi = LEG_PSI of even j).
    C[c.ring] = ring[0::2]
    V = c.subdivide(C)
    V[c.boundary] = ring
    # Flat sole: nothing below the ground plane, a little give at the edge.
    low = V[:, 1] < ground + 0.004
    V[low, 1] = ground + 0.004 * np.clip((V[low, 1] - ground) / 0.004, 0, 1) ** 2
    V[:, 1] = np.maximum(V[:, 1], ground)
    return V, c.sub_faces, c.boundary

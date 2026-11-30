"""Signed-distance sculpting for the Jeepney Jam cast.

Shapes are built in the game frame (metres, +Y up, +Z forward, +X the
character's left) from smooth-blended primitives on a voxel grid, then turned
into quad meshes with surface nets and relaxed back onto the surface.
Only numpy is needed, so this runs inside Blender's Python.
"""
import numpy as np

F = np.float32


def vec(*a):
    return np.array(a, dtype=np.float64)


def normalize(v):
    v = np.asarray(v, dtype=np.float64)
    return v / np.linalg.norm(v)


def rot_x(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rot_y(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_z(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def smax(a, b, k):
    return -smin(-a, -b, k)


# --- Primitives ---------------------------------------------------------------
# Each primitive knows its axis-aligned bounds and evaluates a (near) signed
# distance at broadcastable coordinate arrays.

class Prim:
    group = None
    lo = None
    hi = None

    def local(self, X, Y, Z):
        dx, dy, dz = X - self.c[0], Y - self.c[1], Z - self.c[2]
        if self.R is None:
            return dx, dy, dz
        R = self.R  # world -> local is R^T
        return (R[0, 0] * dx + R[1, 0] * dy + R[2, 0] * dz,
                R[0, 1] * dx + R[1, 1] * dy + R[2, 1] * dz,
                R[0, 2] * dx + R[1, 2] * dy + R[2, 2] * dz)

    def tag(self, group):
        self.group = group
        return self


def _rot_bounds(c, half, R):
    if R is None:
        ext = np.asarray(half, float)
    else:
        ext = np.abs(R) @ np.asarray(half, float)
    return np.asarray(c) - ext, np.asarray(c) + ext


class Sphere(Prim):
    def __init__(self, c, r):
        self.c, self.r, self.R = np.asarray(c, float), float(r), None
        self.lo, self.hi = self.c - r, self.c + r

    def dist(self, X, Y, Z):
        dx, dy, dz = self.local(X, Y, Z)
        return np.sqrt(dx * dx + dy * dy + dz * dz) - self.r


class Ellipsoid(Prim):
    """Inigo Quilez's bound for an ellipsoid; good near the surface."""

    def __init__(self, c, radii, R=None):
        self.c, self.rad, self.R = np.asarray(c, float), np.asarray(radii, float), R
        self.lo, self.hi = _rot_bounds(self.c, self.rad, R)

    def dist(self, X, Y, Z):
        x, y, z = self.local(X, Y, Z)
        a, b, c = self.rad
        k0 = np.sqrt((x / a) ** 2 + (y / b) ** 2 + (z / c) ** 2)
        k1 = np.sqrt((x / (a * a)) ** 2 + (y / (b * b)) ** 2 + (z / (c * c)) ** 2)
        return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


class Cone(Prim):
    """Round cone (a capsule whose radius changes from ra at a to rb at b)."""

    def __init__(self, a, b, ra, rb=None):
        self.a, self.b = np.asarray(a, float), np.asarray(b, float)
        self.ra, self.rb = float(ra), float(ra if rb is None else rb)
        self.c, self.R = self.a, None
        r = max(self.ra, self.rb)
        self.lo = np.minimum(self.a, self.b) - r
        self.hi = np.maximum(self.a, self.b) + r

    def dist(self, X, Y, Z):
        ba = self.b - self.a
        l2 = float(ba @ ba)
        rr = self.ra - self.rb
        a2 = l2 - rr * rr
        il2 = 1.0 / l2
        px, py, pz = X - self.a[0], Y - self.a[1], Z - self.a[2]
        y = px * ba[0] + py * ba[1] + pz * ba[2]
        z = y - l2
        qx, qy, qz = px * l2 - ba[0] * y, py * l2 - ba[1] * y, pz * l2 - ba[2] * y
        x2 = qx * qx + qy * qy + qz * qz
        y2 = y * y * l2
        z2 = z * z * l2
        k = np.sign(rr) * rr * rr * x2
        d_tip = np.sqrt(x2 + z2) * il2 - self.rb
        d_base = np.sqrt(x2 + y2) * il2 - self.ra
        d_side = (np.sqrt(np.maximum(x2 * a2 * il2, 0)) + y * rr) * il2 - self.ra
        return np.where(np.sign(z) * a2 * z2 > k, d_tip, np.where(np.sign(y) * a2 * y2 < k, d_base, d_side))


def Capsule(a, b, r):
    return Cone(a, b, r, r)


class Box(Prim):
    """Rounded box: half extents include the rounding radius."""

    def __init__(self, c, half, r=0.0, R=None):
        self.c, self.half, self.r, self.R = np.asarray(c, float), np.asarray(half, float), float(r), R
        self.lo, self.hi = _rot_bounds(self.c, self.half, R)

    def dist(self, X, Y, Z):
        x, y, z = self.local(X, Y, Z)
        b = self.half - self.r
        qx, qy, qz = np.abs(x) - b[0], np.abs(y) - b[1], np.abs(z) - b[2]
        outside = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2 + np.maximum(qz, 0) ** 2)
        inside = np.minimum(np.maximum(qx, np.maximum(qy, qz)), 0)
        return outside + inside - self.r


class Torus(Prim):
    """Ring in the local XZ plane (axis along local Y)."""

    def __init__(self, c, major, minor, R=None):
        self.c, self.major, self.minor, self.R = np.asarray(c, float), float(major), float(minor), R
        e = major + minor
        self.lo, self.hi = _rot_bounds(self.c, (e, minor, e), R)

    def dist(self, X, Y, Z):
        x, y, z = self.local(X, Y, Z)
        q = np.sqrt(x * x + z * z) - self.major
        return np.sqrt(q * q + y * y) - self.minor


class Fn(Prim):
    """Arbitrary field function with explicit bounds (None = whole grid)."""

    def __init__(self, fn, lo=None, hi=None):
        self.fn, self.R = fn, None
        self.lo = None if lo is None else np.asarray(lo, float)
        self.hi = None if hi is None else np.asarray(hi, float)

    def dist(self, X, Y, Z):
        return self.fn(X, Y, Z)


class Union(Prim):
    """Several primitives treated as one (hard or smooth union)."""

    def __init__(self, prims, k=0.0):
        self.prims, self.k, self.R = list(prims), k, None
        self.lo = np.min([p.lo for p in self.prims], axis=0) - k
        self.hi = np.max([p.hi for p in self.prims], axis=0) + k

    def dist(self, X, Y, Z):
        d = None
        for p in self.prims:
            e = p.dist(X, Y, Z)
            d = e if d is None else smin(d, e, self.k)
        return d


# --- Field --------------------------------------------------------------------

class Field:
    def __init__(self, lo, hi, h, fill=1.0):
        self.lo = np.asarray(lo, float)
        self.h = float(h)
        self.n = (np.ceil((np.asarray(hi, float) - self.lo) / h).astype(int) + 1)
        self.f = np.full(tuple(self.n), fill, dtype=F)

    def axes(self, sl=None):
        if sl is None:
            sl = tuple(slice(0, n) for n in self.n)
        xs = [(self.lo[i] + self.h * np.arange(sl[i].start, sl[i].stop)).astype(F) for i in range(3)]
        return xs[0][:, None, None], xs[1][None, :, None], xs[2][None, None, :]

    def window(self, lo, hi, pad):
        if lo is None:
            return tuple(slice(0, n) for n in self.n)
        a = np.floor((np.asarray(lo) - pad - self.lo) / self.h).astype(int)
        b = np.ceil((np.asarray(hi) + pad - self.lo) / self.h).astype(int) + 1
        a = np.clip(a, 0, self.n)
        b = np.clip(b, 0, self.n)
        return tuple(slice(int(a[i]), int(b[i])) for i in range(3))

    def eval(self, prim, sl=None):
        X, Y, Z = self.axes(sl)
        d = prim.dist(X, Y, Z)
        return np.broadcast_to(d, (X.shape[0], Y.shape[1], Z.shape[2])).astype(F)

    def union(self, prim, k=0.0):
        sl = self.window(prim.lo, prim.hi, 1.5 * k + 3 * self.h + 0.01)
        if any(s.stop <= s.start for s in sl):
            return self
        self.f[sl] = smin(self.f[sl], self.eval(prim, sl), k)
        return self

    def subtract(self, prim, k=0.0):
        sl = self.window(prim.lo, prim.hi, 1.5 * k + 3 * self.h + 0.01)
        if any(s.stop <= s.start for s in sl):
            return self
        self.f[sl] = smax(self.f[sl], -self.eval(prim, sl), k)
        return self

    def intersect(self, prim, k=0.0):
        self.f = smax(self.f, self.eval(prim), k).astype(F)
        return self

    def copy(self):
        g = Field.__new__(Field)
        g.lo, g.h, g.n, g.f = self.lo.copy(), self.h, self.n.copy(), self.f.copy()
        return g

    def sample(self, P):
        """Trilinear sample of the field at points P (N,3)."""
        u = (np.asarray(P) - self.lo) / self.h
        i = np.clip(np.floor(u).astype(int), 0, self.n - 2)
        t = np.clip(u - i, 0, 1)
        f = self.f
        x, y, z = i[:, 0], i[:, 1], i[:, 2]
        tx, ty, tz = t[:, 0], t[:, 1], t[:, 2]
        c00 = f[x, y, z] * (1 - tx) + f[x + 1, y, z] * tx
        c10 = f[x, y + 1, z] * (1 - tx) + f[x + 1, y + 1, z] * tx
        c01 = f[x, y, z + 1] * (1 - tx) + f[x + 1, y, z + 1] * tx
        c11 = f[x, y + 1, z + 1] * (1 - tx) + f[x + 1, y + 1, z + 1] * tx
        return (c00 * (1 - ty) + c10 * ty) * (1 - tz) + (c01 * (1 - ty) + c11 * ty) * tz

    def gradient(self, P):
        e = self.h * 0.5
        g = np.zeros_like(P)
        for a in range(3):
            d = np.zeros(3)
            d[a] = e
            g[:, a] = (self.sample(P + d) - self.sample(P - d)) / (2 * e)
        return g


# --- Surface nets -------------------------------------------------------------

_CORNERS = [(0, 0, 0), (1, 0, 0), (0, 1, 0), (1, 1, 0), (0, 0, 1), (1, 0, 1), (0, 1, 1), (1, 1, 1)]


def surface_nets(field):
    """Quad mesh of the zero level set; quads wind counter-clockwise seen from outside."""
    f = field.f
    nx, ny, nz = f.shape
    inside = f < 0
    code = np.zeros((nx - 1, ny - 1, nz - 1), dtype=np.uint8)
    for bit, (a, b, c) in enumerate(_CORNERS):
        code |= (inside[a:nx - 1 + a, b:ny - 1 + b, c:nz - 1 + c].astype(np.uint8) << bit)
    active = (code != 0) & (code != 255)
    cells = np.argwhere(active)
    index = -np.ones(code.shape, dtype=np.int64)
    index[tuple(cells.T)] = np.arange(len(cells))
    acc = np.zeros((len(cells), 3))
    cnt = np.zeros(len(cells))
    quads = []
    for axis in range(3):
        b, c = (axis + 1) % 3, (axis + 2) % 3
        s0 = [slice(None)] * 3
        s1 = [slice(None)] * 3
        s0[axis] = slice(0, f.shape[axis] - 1)
        s1[axis] = slice(1, f.shape[axis])
        f0, f1 = f[tuple(s0)], f[tuple(s1)]
        cross = (f0 < 0) != (f1 < 0)
        pts = np.argwhere(cross)
        if len(pts) == 0:
            continue
        a0 = f0[tuple(pts.T)].astype(np.float64)
        a1 = f1[tuple(pts.T)].astype(np.float64)
        t = a0 / (a0 - a1)
        pos = pts.astype(np.float64)
        pos[:, axis] += t
        pos = field.lo + pos * field.h
        around = []
        for db, dc in ((1, 1), (0, 1), (0, 0), (1, 0)):
            cell = pts.copy()
            cell[:, b] -= db
            cell[:, c] -= dc
            ok = (cell[:, b] >= 0) & (cell[:, c] >= 0) & (cell[:, b] < code.shape[b]) & (cell[:, c] < code.shape[c]) & \
                 (cell[:, axis] < code.shape[axis])
            ids = np.full(len(pts), -1, dtype=np.int64)
            ids[ok] = index[tuple(cell[ok].T)]
            around.append(ids)
            good = ids >= 0
            np.add.at(acc, ids[good], pos[good])
            np.add.at(cnt, ids[good], 1)
        around = np.stack(around, axis=1)
        full = np.all(around >= 0, axis=1)
        q = around[full]
        flip = a0[full] > 0  # outside at the lower end: outward normal points to -axis
        q[flip] = q[flip][:, ::-1]
        quads.append(q)
    verts = acc / np.maximum(cnt, 1)[:, None]
    quads = np.concatenate(quads) if quads else np.zeros((0, 4), dtype=np.int64)
    return verts, quads


def neighbours(nverts, faces):
    """Vertex adjacency as (i, j) edge pairs from polygon faces."""
    faces = np.asarray(faces)
    k = faces.shape[1]
    e = np.concatenate([np.stack([faces[:, i], faces[:, (i + 1) % k]], 1) for i in range(k)])
    e = np.concatenate([e, e[:, ::-1]])
    e = np.unique(e, axis=0)
    return e


def taubin(verts, faces, iterations=4, lam=0.5, mu=-0.53):
    e = neighbours(len(verts), faces)
    deg = np.bincount(e[:, 0], minlength=len(verts)).astype(np.float64)
    v = verts.copy()
    for _ in range(iterations):
        for w in (lam, mu):
            s = np.zeros_like(v)
            np.add.at(s, e[:, 0], v[e[:, 1]])
            avg = s / np.maximum(deg, 1)[:, None]
            v = v + w * (avg - v)
    return v


def project(verts, field, iterations=2):
    """Pull vertices onto the zero level set along the field gradient."""
    v = verts.copy()
    for _ in range(iterations):
        d = field.sample(v)
        g = field.gradient(v)
        n2 = np.maximum((g * g).sum(1), 1e-8)
        step = (d / n2)[:, None] * g
        lim = field.h * 0.75
        step = np.clip(step, -lim, lim)
        v -= step
    return v


def polygonize(field, smooth=3):
    verts, quads = surface_nets(field)
    if len(quads) == 0:
        return verts, quads
    verts = taubin(verts, quads, smooth)
    verts = project(verts, field, 2)
    verts = taubin(verts, quads, 1, 0.3, -0.31)
    quads = drop_specks(len(verts), quads)
    # Drop unreferenced vertices.
    used = np.unique(quads)
    remap = -np.ones(len(verts), dtype=np.int64)
    remap[used] = np.arange(len(used))
    return verts[used], remap[quads]


def islands(nverts, faces):
    """Connected-component label per vertex."""
    parent = np.arange(nverts)
    faces = np.asarray(faces)
    e = np.concatenate([faces[:, [0, i]] for i in range(1, faces.shape[1])])
    # Iterative pointer jumping union.
    while True:
        a, b = parent[e[:, 0]], parent[e[:, 1]]
        m = np.minimum(a, b)
        changed = (a != m) | (b != m)
        if not changed.any():
            break
        np.minimum.at(parent, e[:, 0], m)
        np.minimum.at(parent, e[:, 1], m)
        np.minimum.at(parent, a, m)
        np.minimum.at(parent, b, m)
        parent = parent[parent]
    return parent


def drop_specks(nverts, faces, keep=0.02):
    """Remove tiny disconnected bits (surface-net noise) that upset decimation."""
    if len(faces) == 0:
        return faces
    label = islands(nverts, faces)
    flab = label[faces[:, 0]]
    ids, counts = np.unique(flab, return_counts=True)
    big = ids[counts >= max(40, counts.max() * keep)]
    return faces[np.isin(flab, big)]

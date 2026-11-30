"""Small parametric meshes for facial features, straps and props (game frame, triangles)."""
import math
import numpy as np


def _grid_tris(rows, cols, wrap=True):
    """Triangles for a rows x cols vertex grid; columns wrap around when `wrap`."""
    T = []
    cmax = cols if wrap else cols - 1
    for r in range(rows - 1):
        for c in range(cmax):
            a = r * cols + c
            b = r * cols + (c + 1) % cols
            d = (r + 1) * cols + c
            e = (r + 1) * cols + (c + 1) % cols
            T.append((a, d, b))
            T.append((b, d, e))
    return np.array(T, dtype=np.int64)


def ellipsoid(center, radii, R=None, rings=8, sides=12):
    V = []
    for i in range(rings + 1):
        phi = math.pi * i / rings
        for j in range(sides):
            th = 2 * math.pi * j / sides
            V.append((math.sin(phi) * math.cos(th), math.cos(phi), math.sin(phi) * math.sin(th)))
    V = np.array(V) * np.asarray(radii, float)
    if R is not None:
        V = V @ np.asarray(R).T
    V = V + np.asarray(center, float)
    T = _grid_tris(rings + 1, sides)
    # Flip so faces point outward (rows go top to bottom).
    return V, T[:, ::-1].copy()


def frames_along(points):
    """Parallel-transported frames along a polyline."""
    P = np.asarray(points, float)
    n = len(P)
    tang = np.zeros_like(P)
    tang[1:-1] = P[2:] - P[:-2]
    tang[0] = P[1] - P[0]
    tang[-1] = P[-1] - P[-2]
    tang /= np.linalg.norm(tang, axis=1, keepdims=True)
    ref = np.array([0, 0, 1.0]) if abs(tang[0][2]) < 0.9 else np.array([1.0, 0, 0])
    nrm = np.cross(tang[0], ref)
    nrm /= np.linalg.norm(nrm)
    N = [nrm]
    for i in range(1, n):
        v = N[-1] - tang[i] * (N[-1] @ tang[i])
        if np.linalg.norm(v) < 1e-9:
            v = N[-1]
        N.append(v / np.linalg.norm(v))
    N = np.array(N)
    B = np.cross(tang, N)
    return tang, N, B


def tube(points, radii, sides=8, caps=True, flat=1.0):
    """A tube swept along `points` with per-point radii; `flat` squashes the binormal axis."""
    P = np.asarray(points, float)
    r = np.broadcast_to(np.asarray(radii, float), (len(P),))
    _t, N, B = frames_along(P)
    V = []
    for i in range(len(P)):
        for j in range(sides):
            a = 2 * math.pi * j / sides
            V.append(P[i] + (N[i] * math.cos(a) + B[i] * math.sin(a) * flat) * r[i])
    V = np.array(V)
    T = list(_grid_tris(len(P), sides))
    if caps:
        base = len(V)
        V = np.vstack([V, P[0], P[-1]])
        for j in range(sides):
            T.append((base, (j + 1) % sides, j))
            o = (len(P) - 1) * sides
            T.append((base + 1, o + j, o + (j + 1) % sides))
    return V, np.array(T, dtype=np.int64)


def lathe(profile, sides=24, center=(0, 0, 0), R=None, wobble=None):
    """Revolve a (radius, height) profile about +Y. `wobble(theta)` scales radius per angle."""
    prof = np.asarray(profile, float)
    V = []
    for (rad, h) in prof:
        for j in range(sides):
            a = 2 * math.pi * j / sides
            s = wobble(a) if wobble else 1.0
            V.append((math.cos(a) * rad * s, h, math.sin(a) * rad * s))
    V = np.array(V)
    if R is not None:
        V = V @ np.asarray(R).T
    V = V + np.asarray(center, float)
    T = _grid_tris(len(prof), sides)
    return V, T


def box(center, half, R=None):
    c = np.asarray(center, float)
    h = np.asarray(half, float)
    V = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float) * h
    if R is not None:
        V = V @ np.asarray(R).T
    V += c
    # Index = x*4 + y*2 + z
    F = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    T = []
    for a, b, cc, d in F:
        T += [(a, b, cc), (a, cc, d)]
    return V, np.array(T, dtype=np.int64)


def merge(parts):
    """Concatenate (V, T) parts."""
    Vs, Ts, off = [], [], 0
    for V, T in parts:
        Vs.append(V)
        Ts.append(np.asarray(T) + off)
        off += len(V)
    return np.vstack(Vs), np.vstack(Ts)


def transform(V, R=None, t=(0, 0, 0)):
    V = np.asarray(V, float)
    if R is not None:
        V = V @ np.asarray(R).T
    return V + np.asarray(t, float)

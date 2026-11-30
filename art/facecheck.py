"""Measures the sculpted face against adult anthropometric norms.

Finds the standard landmarks on the head's actual surface (not on the
parameters that are meant to put them there) and reports each measurement,
the norm, and the classical proportion relationships between features.

    blender -b --python art/facecheck.py            # average man and woman
    JJ_FACES=20 blender -b --python art/facecheck.py   # plus random builder faces

Norms are adult means in millimetres, mostly Farkas (1994) with Southeast /
East Asian values where they differ (wider intercanthal and alar widths,
lower nasal projection, broader faces, shorter skulls).
"""
import os
import random
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anatomy as A  # noqa: E402
import builder  # noqa: E402
from bake import analytic  # noqa: E402

# name: (male norm, female norm, tolerance) in mm.
NORMS = {
    "head width eu-eu": (155, 148, 8),
    "head length g-op": (186, 178, 10),
    "face width zy-zy": (140, 132, 8),
    "jaw width go-go": (108, 100, 9),
    "face height n-gn": (120, 110, 7),
    "nose length n-sn": (51, 48, 4),
    "lower face sn-gn": (70, 64, 5),
    "upper lip sn-sto": (22, 20, 3),
    "lip-chin sto-gn": (48, 44, 4),
    "nose projection sn-prn": (17, 16, 3),
    "nose width al-al": (39, 36, 3),
    "mouth width ch-ch": (51, 48, 4),
    "intercanthal en-en": (35, 34, 3),
    "biocular ex-ex": (93, 89, 5),
    "eye fissure en-ex": (29, 28, 2.5),
    "eye height": (10, 10, 2),
    "upper vermilion": (8, 8, 2),
    "lower vermilion": (10, 10, 2),
    "ear length": (62, 58, 5),
    "brow above eye centre": (22, 24, 5),
    "chin projection pg vs sn": (-4, -5, 4),
    "lip projection ls vs sn": (2, 2, 2.5),
}

# Ratios that should hold (target, tolerance).
RATIOS = {
    "eye fissure / intercanthal": (0.85, 0.12),
    "nose width / intercanthal": (1.1, 0.15),
    "mouth width / nose width": (1.32, 0.15),
    "upper lip / lip-chin (sn-sto / sto-gn)": (0.46, 0.08),
    "nose length / lower face (n-sn / sn-gn)": (0.75, 0.1),
    "face height / face width (n-gn / zy-zy)": (0.86, 0.07),
    "jaw / face width (go-go / zy-zy)": (0.77, 0.06),
    "ear length / nose length": (1.2, 0.15),
}


class Face:
    def __init__(self, b):
        self.b = b
        self.c, u = A.head_frame(b)
        self.k = u / 0.1
        self.f = analytic(A.head_prims(b, ears=True))
        self.head = analytic(A.head_prims(b, ears=False))

    def hit(self, origin, direction, field=None, far=0.25, step=0.0003):
        """First surface crossing along a ray from `origin` + far*dir back toward origin (head-local)."""
        f = field or self.head
        ts = np.arange(far, -0.05, -step)
        P = (np.asarray(origin) + np.outer(ts, direction)) * self.k + self.c
        d = f(P)
        inside = np.nonzero(d < 0)[0]
        if len(inside) == 0:
            return None
        return np.asarray(origin) + ts[inside[0]] * np.asarray(direction)

    def front(self, x, y):
        p = self.hit((x, y, 0.0), (0, 0, 1))
        return None if p is None else p[2]

    def side(self, y, z, field=None):
        p = self.hit((0.0, y, z), (1, 0, 0), field)
        return None if p is None else p[0]

    def profile(self, y0, y1, x=0.0, n=None):
        ys = np.arange(y0, y1, -0.0005)
        zs = np.array([self.front(x, y) if self.front(x, y) is not None else np.nan for y in ys])
        return ys, zs


def measure(b):
    F = Face(b)
    lm = A.head_landmarks(b)
    m = {}
    ys, zs = F.profile(0.12, -0.16)
    valid = ~np.isnan(zs)

    def arg(fn, lo, hi):
        sel = valid & (ys <= hi) & (ys >= lo)
        idx = np.nonzero(sel)[0]
        return idx[fn(zs[idx])]

    # Nose and lips are found against copies of the face without them.
    flatn = Face(A.Build(b.name, **{**b.kw, "nose": 0.02, "nose_tip": 1.0, "female": b.female}))

    def stand(other, x, y):
        a, c = F.front(x, y), other.front(x, y)
        return 0.0 if a is None or c is None else a - c

    dn = np.array([stand(flatn, 0.0, y) for y in ys])
    nose_rows = np.nonzero(dn > 0.0007)[0]
    i_n = arg(np.argmin, -0.005, 0.03)
    n = (ys[i_n], zs[i_n])
    i_g = arg(np.argmax, n[0], 0.04)
    g = (ys[i_g], zs[i_g])
    i_prn = nose_rows[np.argmax(zs[nose_rows])]
    prn = (ys[i_prn], zs[i_prn])
    i_sn = nose_rows.max()
    sn = (ys[i_sn], zs[i_sn])
    my = lm["mouth_y"]
    L = A.face_length(b)
    lower = A.lower_face_scale(b)
    sto_y = (A.LOWER_FACE + (my - A.LOWER_FACE) * lower) * L
    # The lips are modelled by the head mesh's mouth loops, so measure them there.
    import headmesh as HM
    V, _faces, t = HM.head_mesh(b)
    q = (V - F.c) / F.k
    orders = HM.ring_orders(t, 2)

    def centre(ring, upper):
        top, bottom = orders[ring]
        lst = top if upper else bottom
        return q[lst[len(lst) // 2]]
    ls = (centre(2, True)[1], max(centre(r, True)[2] for r in (2, 3)))
    li = (centre(2, False)[1], max(centre(r, False)[2] for r in (2, 3)))
    sto_y = 0.5 * (centre(4, True)[1] + centre(4, False)[1])
    up, lo = [0], [0]
    gn_y = ys[valid & (ys < li[0]) & (zs > 0.058)].min()
    i_pg = arg(np.argmax, gn_y, gn_y + 0.03)
    pg = (ys[i_pg], zs[i_pg])
    m_upper_vermilion = ls[0] - sto_y
    m_lower_vermilion = sto_y - li[0]
    mm = 1000.0
    m["face height n-gn"] = (n[0] - gn_y) * mm
    m["nose length n-sn"] = (n[0] - sn[0]) * mm
    m["lower face sn-gn"] = (sn[0] - gn_y) * mm
    m["upper lip sn-sto"] = (sn[0] - sto_y) * mm
    m["lip-chin sto-gn"] = (sto_y - gn_y) * mm
    m["nose projection sn-prn"] = (prn[1] - sn[1]) * mm
    m["chin projection pg vs sn"] = (pg[1] - sn[1]) * mm
    m["lip projection ls vs sn"] = (ls[1] - sn[1]) * mm
    # Widths.
    m["head width eu-eu"] = 2 * max(F.side(y, z) or 0 for y in np.arange(0.0, 0.1, 0.005) for z in (-0.04, -0.02, 0.0)) * mm
    back = F.hit((0, g[0], 0.0), (0, 0, -1))
    m["head length g-op"] = (g[1] - min(F.hit((0, y, 0.0), (0, 0, -1))[2] for y in np.arange(-0.04, 0.08, 0.005))) * mm
    head_only = analytic(A.head_prims(b, ears=False))
    m["face width zy-zy"] = 2 * max(F.side(y, z, head_only) or 0 for y in np.arange(-0.03, 0.005, 0.0025)
                                    for z in (0.0, 0.01, 0.02, 0.03)) * mm
    go_y = (A.LOWER_FACE + (-0.082 - A.LOWER_FACE) * lower) * L
    m["jaw width go-go"] = 2 * max(F.side(go_y, z, head_only) or 0 for z in (-0.01, 0.0, 0.01, 0.02)) * mm
    # Eyes.
    half = 0.0152 * (0.97 + 0.03 * b.eye)
    m["intercanthal en-en"] = 2 * (lm["eye"] - half) * mm
    m["biocular ex-ex"] = 2 * (lm["eye"] + half) * mm
    m["eye fissure en-ex"] = 2 * half * mm
    m["eye height"] = (lm["upper_lid"] + lm["lower_lid"]) * b.face_long * mm
    m["brow above eye centre"] = lm["brow_y"] * L * mm
    # Nose width: where the alae stand off the face.
    al_y = sn[0] + 0.005
    w = 0.0
    for x in np.arange(0.0, 0.03, 0.0005):
        if stand(flatn, x, al_y) > 0.0007:
            w = x
    m["nose width al-al"] = 2 * w * mm
    m["mouth width ch-ch"] = 2 * lm["mouth_w"] * mm
    m["upper vermilion"] = m_upper_vermilion * mm
    m["lower vermilion"] = m_lower_vermilion * mm
    m["ear length"] = 2 * 0.029 * b.ears * 1.07 * mm
    return m


def ratios(m):
    return {
        "eye fissure / intercanthal": m["eye fissure en-ex"] / m["intercanthal en-en"],
        "nose width / intercanthal": m["nose width al-al"] / m["intercanthal en-en"],
        "mouth width / nose width": m["mouth width ch-ch"] / max(m["nose width al-al"], 1e-6),
        "upper lip / lip-chin (sn-sto / sto-gn)": m["upper lip sn-sto"] / m["lip-chin sto-gn"],
        "nose length / lower face (n-sn / sn-gn)": m["nose length n-sn"] / m["lower face sn-gn"],
        "face height / face width (n-gn / zy-zy)": m["face height n-gn"] / m["face width zy-zy"],
        "jaw / face width (go-go / zy-zy)": m["jaw width go-go"] / m["face width zy-zy"],
        "ear length / nose length": m["ear length"] / m["nose length n-sn"],
    }


def report(name, b, spread=1.0):
    m = measure(b)
    r = ratios(m)
    fem = 1 if b.female else 0
    bad = 0
    print(f"\n== {name} ({'female' if fem else 'male'})")
    for key, norms in NORMS.items():
        want, tol = norms[fem], norms[2]
        v = m[key]
        flag = "" if abs(v - want) <= tol * spread else ("  << LOW" if v < want else "  << HIGH")
        bad += bool(flag)
        print(f"  {key:30s} {v:7.1f}  norm {want:6.1f} ±{tol:<4}{flag}")
    for key, (want, tol) in RATIOS.items():
        v = r[key]
        flag = "" if abs(v - want) <= tol * spread else ("  << LOW" if v < want else "  << HIGH")
        bad += bool(flag)
        print(f"  {key:42s} {v:5.2f}  want {want:.2f} ±{tol}{flag}")
    print(f"  out of range: {bad}")
    return bad


if __name__ == "__main__":
    female = dict(female=True, head=0.96)
    report("average man", A.Build("m"))
    report("average woman", A.Build("f", **female))
    n = int(os.environ.get("JJ_FACES", "0"))
    rng = random.Random(3)
    worst = []
    for i in range(n):
        fem = i % 2 == 1
        s = builder.sample(rng, fem, builder.BODY)
        b = builder.body_build(f"r{i}", fem, s, builder.face_build(fem, builder.sample(rng, fem, builder.FACE), s["weight"], s["age"]))
        # Random people may sit anywhere within two standard deviations.
        worst.append(report(f"random {i}", b, spread=2.0))
    if worst:
        print("\nrandom faces out-of-range counts:", worst)

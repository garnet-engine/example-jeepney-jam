"""Measures the morphing bodies against adult anthropometric norms.

Evaluates the welded skin (personbase.py) for the base person and for every
body-slider morph target exactly as people.py builds them, then blends people
from those targets the way the game does (each target's weight is
(value - from) / (to - from), clamped to 0..1, `+` above the mean and `-`
below) and measures them on the mesh itself: horizontal or limb-square
sections of the triangles, their extents (depths, breadths) and convex-hull
perimeters (a tape measure's girth).

People measured per sex: the base (every slider at its mean), each target at
its 1st or 99th percentile alone, `RANDOM` people drawn like the game draws
them (every slider normal, clamped to its 1st..99th percentile), and extreme
combinations (named corners and random corners with each slider at an end).
Random people must stay inside the population's 1st..99th percentile (plus a
little slack); corners, rarer than any one slider's extreme, inside the
extreme band (the population's 0.05th..99.95th percentile).

Norms are the AIST Japanese body dimension database 1991-92 (young adults and
elderly, item codes below), mixed as a population that is a third middle-aged
and older, and scaled to this population's stature: breadths by the stature
ratio, depths and girths by its square root.

    blender -b --python art/rangecheck.py
    JJ_RANGE_OUT=dir      write ranges.json and renders there
    JJ_RANGE_RANDOM=40    random people per sex (plus the corners)
    JJ_RANGE_RENDER=0     skip the renders
    JJ_RANGE_JOBS=8       worker processes
"""
import json
import math
import multiprocessing
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402

import anatomy as A  # noqa: E402
import builder  # noqa: E402
import people as P  # noqa: E402
import personbase as PB  # noqa: E402

OUT = os.environ.get("JJ_RANGE_OUT", "/tmp/jj_ranges")
RANDOM = int(os.environ.get("JJ_RANGE_RANDOM", "40"))
RENDER = os.environ.get("JJ_RANGE_RENDER", "1") != "0"
JOBS = int(os.environ.get("JJ_RANGE_JOBS", min(os.cpu_count() or 1, 8)))

# AIST 1991-92 (mm): item code, scaling ("b" breadth, "g" depth or girth),
# then per sex (young mean, sd, elderly mean, sd).
AIST = {
    "chest depth": ("E2 / E2-2", "g", (211.8, 16.23, 224.9, 19.20), (211.7, 17.54, 234.6, 26.14)),
    "chest breadth": ("D4 / D4-2", "b", (288.7, 16.29, 277.0, 18.63), (264.4, 13.45, 265.4, 21.55)),
    "waist depth": ("E3", "g", (193.0, 17.62, 220.4, 30.35), (166.2, 16.25, 203.7, 32.42)),
    "waist breadth": ("D8", "b", (261.1, 16.91, 274.3, 19.33), (233.5, 15.66, 251.5, 23.76)),
    "waist circumference": ("F10", "g", (733.5, 57.75, 864.7, 56.67), (657.9, 50.60, 774.3, 96.72)),
    "abdominal depth": ("E4", "g", (188.2, 17.73, 217.8, 30.16), (169.8, 15.68, 213.2, 31.17)),
    "hip breadth": ("D6", "b", (327.8, 16.46, 320.1, 14.26), (330.7, 16.25, 317.3, 16.61)),
    "buttock depth": ("E6", "g", (230.7, 17.32, 226.6, 18.06), (207.2, 16.10, 204.0, 23.76)),
    "biacromial breadth": ("D7", "b", (397.5, 17.45, 369.6, 12.87), (358.8, 14.19, 339.3, 15.16)),
    "thigh circumference": ("F17", "g", (528.9, 39.61, 479.5, 35.53), (527.9, 36.26, 489.3, 39.66)),
    "calf circumference": ("F20", "g", (362.3, 23.24, 335.2, 24.79), (338.1, 21.40, 317.7, 24.50)),
    "upper arm circumference": ("F25", "g", (280.8, 25.04, 272.6, 25.37), (253.6, 20.76, 276.0, 27.76)),
    "neck circumference": ("F1", "g", (356.3, 17.84, 358.0, 18.23), (306.5, 14.32, 313.1, 18.77)),
}
# AIST stature B1 (young, elderly) and the share of the population taken as
# middle-aged or older (the game's ages: 18..75, mean about 38).
AIST_STATURE = {False: (1714.0, 1589.0), True: (1591.3, 1467.8)}
P_OLDER = 0.35
# Abdominal depth over chest depth: AIST means run 0.80 (young women) to 0.97
# (elderly men); obese adults reach about 1.2, and a lean woman's bust takes
# her chest well past her flat stomach (about 0.7).
ABDOMEN_CHEST = (0.66, 1.25)


def _quantile(parts, q):
    """Quantile q of a mixture of normals [(weight, mean, sd)]."""
    def cdf(x):
        return sum(w * 0.5 * (1 + math.erf((x - m) / (sd * math.sqrt(2)))) for w, m, sd in parts)
    lo = min(m - 8 * sd for _w, m, sd in parts)
    hi = max(m + 8 * sd for _w, m, sd in parts)
    for _ in range(80):
        mid = 0.5 * (lo + hi)
        lo, hi = (mid, hi) if cdf(mid) < q else (lo, mid)
    return 0.5 * (lo + hi)


def norms(female, stature_mm):
    """name -> (mean, sd, p1, p99, extreme low, extreme high) for this population (mm).

    The population is a mixture of the young and elderly samples (so its
    tails are skewed as theirs are); the extremes are its 0.05th and 99.95th
    percentiles."""
    sy, se = AIST_STATURE[female]
    r = stature_mm / ((1 - P_OLDER) * sy + P_OLDER * se)
    out = {}
    for name, (_code, kind, male, fem) in AIST.items():
        my, sdy, me, sde = fem if female else male
        k = r if kind == "b" else math.sqrt(r)
        parts = [(1 - P_OLDER, my * k, sdy * k), (P_OLDER, me * k, sde * k)]
        mean = sum(w * m for w, m, _sd in parts)
        sd = math.sqrt(sum(w * (sd_ ** 2 + (m - mean) ** 2) for w, m, sd_ in parts))
        out[name] = (mean, sd, _quantile(parts, 0.01), _quantile(parts, 0.99), _quantile(parts, 0.0005),
                     _quantile(parts, 0.9995))
    return out


# --- Sections -----------------------------------------------------------------

def section(S, T, origin, normal, e1, e2):
    """2D points (along e1, e2) where triangles T cross the plane."""
    d = (S - origin) @ normal
    pts = []
    for a, b_ in ((0, 1), (1, 2), (2, 0)):
        da, db = d[T[:, a]], d[T[:, b_]]
        m = (da * db) < 0
        if not m.any():
            continue
        pa, pb = S[T[m, a]], S[T[m, b_]]
        f = (da[m] / (da[m] - db[m]))[:, None]
        p = pa + (pb - pa) * f - origin
        pts.append(np.stack([p @ e1, p @ e2], 1))
    return np.concatenate(pts) if pts else np.zeros((0, 2))


def _cross(a, b_):
    return a[0] * b_[1] - a[1] * b_[0]


def hull_perimeter(pts):
    if len(pts) < 3:
        return 0.0
    pts = np.unique(np.round(pts, 6), axis=0)
    pts = pts[np.lexsort((pts[:, 1], pts[:, 0]))]

    def half(ps):
        h = []
        for p in ps:
            while len(h) >= 2 and _cross(h[-1] - h[-2], p - h[-2]) <= 0:
                h.pop()
            h.append(p)
        return h
    lo, hi = half(pts), half(pts[::-1])
    hull = np.array(lo[:-1] + hi[:-1])
    return float(np.linalg.norm(hull - np.roll(hull, 1, 0), axis=1).sum())


X, Y, Z = np.eye(3)


def horizontal(S, T, y):
    return section(S, T, np.array([0.0, y, 0.0]), Y, X, Z)


def square(S, T, a, b_, t, reach, side=0):
    """Section square to the segment a->b_ at fraction t, within `reach` of the
    axis (and with `side`, only where world x has that sign)."""
    a, b_ = np.asarray(a, float), np.asarray(b_, float)
    u = (b_ - a) / np.linalg.norm(b_ - a)
    e1 = np.cross(u, Z)
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(e1, u)
    o = a + (b_ - a) * t
    pts = section(S, T, o, u, e1, e2)
    keep = np.linalg.norm(pts, axis=1) < reach
    if side:
        keep &= (o[0] + pts[:, 0] * e1[0] + pts[:, 1] * e2[0]) * side > 0.002
    return pts[keep]


class Topology:
    """Triangle groups of the welded skin by what they cover."""

    def __init__(self, skin):
        self.skin = skin
        t = skin.bt
        kind = np.full(skin.n, "head", dtype=object)
        kind[:skin.nb] = t.kind
        side = np.zeros(skin.n, int)
        side[:skin.nb] = t.side
        for s, fd in skin.feet.items():
            kind[fd["ids"]] = "foot"
        self.kind, self.side = kind, side

    def groups(self, S):
        T = self.skin.triangles(S)
        k = self.kind[T]
        sd = self.side[T]
        arm = (k == "arm").any(1)
        leg = (k == "leg").any(1)
        head = (k == "head").any(1)
        foot = (k == "foot").any(1)
        torso = ~(arm | leg | head | foot)
        return dict(
            torso=T[torso], trunk=T[~(arm | head | foot)], neck=T[~(arm | leg | foot)],
            arm_l=T[((k == "arm") & (sd == 1)).any(1)], leg_l=T[((k == "leg") & (sd == 1)).any(1)],
        )


def measure(topo, S, b, piv):
    """Anthropometrics (mm) of one skin S for Build b with pivots piv."""
    G = topo.groups(S)
    lm = A.body_landmarks(b)
    t = topo.skin.bt
    out = {}
    # Chest: men at the nipple, women at the bust point (the bust's most
    # forward point), horizontally.
    if b.female:
        # The bust point between rows: the height of the most forward section.
        ys = np.linspace(lm["nipple"] - 0.08, lm["nipple"] + 0.04, 25)
        hy = max(ys, key=lambda y: horizontal(S, G["torso"], y)[:, 1].max())
    else:
        hy = lm["nipple"]
    c = horizontal(S, G["torso"], hy)
    out["chest depth"] = np.ptp(c[:, 1])
    out["chest breadth"] = np.ptp(c[:, 0])
    # Waist: depth and breadth at the narrowest level between the iliac crest
    # and the ribs; circumference midway between them.
    ys = np.linspace(lm["iliac"] + 0.02, lm["ribs"], 21)
    secs = [horizontal(S, G["torso"], y) for y in ys]
    w = min(secs, key=lambda p: np.ptp(p[:, 0]))
    out["waist depth"] = np.ptp(w[:, 1])
    out["waist breadth"] = np.ptp(w[:, 0])
    out["waist circumference"] = hull_perimeter(horizontal(S, G["torso"], 0.5 * (lm["iliac"] + lm["ribs"])))
    out["abdominal depth"] = np.ptp(horizontal(S, G["torso"], lm["navel"])[:, 1])
    # Hips: the widest level from the crotch to the iliac crest; buttocks:
    # front-to-back at the level where they stand out furthest behind.
    crotch = S[t.crotch, 1].max()
    ys = np.linspace(crotch - 0.03, lm["iliac"], 25)
    secs = [horizontal(S, G["trunk"], y) for y in ys]
    out["hip breadth"] = max(np.ptp(p[:, 0]) for p in secs)
    bt = min(secs, key=lambda p: p[:, 1].min())
    out["buttock depth"] = np.ptp(bt[:, 1])
    out["biacromial breadth"] = 2 * lm["acromion_x"]
    # Limbs, square to their bones (left side).
    hip, knee = piv["thigh_l"], piv["shin_l"]
    # The fullest section of the upper thigh just under the gluteal furrow
    # (sections higher up cut the buttock or the leg line, which moves with it).
    out["thigh circumference"] = max(hull_perimeter(square(S, G["leg_l"], hip, knee, f, 0.14))
                                     for f in np.linspace(0.32, 0.5, 7))
    ankle = np.asarray(b.ankle[1], float)
    out["calf circumference"] = max(hull_perimeter(square(S, G["leg_l"], knee, ankle, f, 0.1))
                                    for f in np.linspace(0.12, 0.55, 12))
    sh, el = piv["arm_l"], piv["forearm_l"]
    out["upper arm circumference"] = hull_perimeter(square(S, G["arm_l"], sh, el, 0.5, 0.08))
    # Neck just under the larynx, square to the neck (front a little lower).
    ny = b.neck_y
    tilt = math.radians(15)
    n_ = np.array([0.0, math.cos(tilt), math.sin(tilt)])
    o = np.array([0.0, ny + 0.04, -0.01])
    e2 = np.cross(X, n_)
    pts = section(S, G["neck"], o, n_, X, e2)
    out["neck circumference"] = hull_perimeter(pts[np.linalg.norm(pts, axis=1) < 0.1])
    return {k: float(v) * 1000 for k, v in out.items()}


# --- People -------------------------------------------------------------------

def evaluate(female, pool):
    """Base frame and per-target frames of the welded skin, plus the specs."""
    dist, fields, base_s, base_f, specs = P.target_specs(female)
    body = [s for s in specs if s[1] == "body"]
    jobs = [(female, base_s, base_f, True)] + [(female, sl, fl, True) for (_n, _k, _key, _f, _t, sl, fl) in body]
    res = pool.map(PB.geometry, jobs) if pool else [PB.geometry(j) for j in jobs]
    skin = PB.Skin()
    base = PB.assemble(skin, res[0], None, "base")
    frames = [PB.assemble(skin, r, res[0], "body") for r in res[1:]]
    return dict(dist=dist, base_s=base_s, base=base, skin=skin,
                targets=[(n, key, frm, to, fr) for (n, _k, key, frm, to, _s, _f), fr in zip(body, frames)])


def weights(ev, s):
    out = []
    for name, key, frm, to, _fr in ev["targets"]:
        span = to - frm
        out.append(min(max((s[key] - frm) / span, 0.0), 1.0) if abs(span) > 1e-9 else 0.0)
    return out


def blend(ev, s):
    """Skin and pivots for slider values s, blended as the game does."""
    base = ev["base"]
    S = base.S.copy()
    piv = {k: np.asarray(v, float).copy() for k, v in base.piv.items()}
    for w, (_n, _k, _f, _t, fr) in zip(weights(ev, s), ev["targets"]):
        if w:
            S += w * (fr.S - base.S)
            for k in piv:
                piv[k] += w * (np.asarray(fr.piv[k]) - np.asarray(base.piv[k]))
    return S, piv


def people(ev, female, n):
    """(tag, sliders) for the base, each target alone, random and extreme people."""
    dist, base = ev["dist"], ev["base_s"]
    out = [("base", dict(base))]
    for name, key, frm, to, _fr in ev["targets"]:
        out.append((name, {**base, key: to}))
    rng = random.Random(41 + female)
    for i in range(n):
        s = dict(base)
        for k, d in dist.items():
            if d["sd"] > 0:
                s[k] = min(max(rng.gauss(d["mean"], d["sd"]), d["lo"]), d["hi"])
        out.append((f"random{i}", s))
    hi = {k: d["hi"] for k, d in dist.items()}
    lo = {k: d["lo"] for k, d in dist.items()}
    named = {
        "heaviest": dict(weight=hi["weight"], belly=hi["belly"], age=hi["age"], posture=hi["posture"],
                         muscle=hi["muscle"], neck=hi["neck"], glutes=hi["glutes"], hips=hi["hips"],
                         shoulders=hi["shoulders"], bust=hi["bust"], stature=hi["stature"]),
        "heavy soft": dict(weight=hi["weight"], belly=hi["belly"], age=hi["age"], posture=hi["posture"],
                           muscle=lo["muscle"], stature=lo["stature"]),
        "heavy short": dict(weight=hi["weight"], belly=hi["belly"], stature=lo["stature"], legs=lo["legs"],
                            bust=hi["bust"], glutes=hi["glutes"]),
        "thinnest": dict(weight=lo["weight"], belly=lo["belly"], muscle=lo["muscle"], neck=lo["neck"],
                         glutes=lo["glutes"], hips=lo["hips"], shoulders=lo["shoulders"], bust=lo["bust"],
                         stature=hi["stature"]),
        "thin potbelly": dict(weight=lo["weight"], belly=hi["belly"], age=hi["age"], posture=hi["posture"],
                              muscle=lo["muscle"]),
        "lean muscular": dict(weight=lo["weight"], muscle=hi["muscle"], shoulders=hi["shoulders"], neck=hi["neck"],
                              belly=lo["belly"]),
        "heavy muscular": dict(weight=hi["weight"], muscle=hi["muscle"], shoulders=hi["shoulders"], neck=hi["neck"],
                               belly=lo["belly"], age=lo["age"]),
    }
    for tag, v in named.items():
        out.append((tag, {**base, **v}))
    for i in range(max(n // 4, 6)):
        s = dict(base)
        for k, d in dist.items():
            u = rng.random()
            s[k] = d["hi"] if u < 0.35 else d["lo"] if u < 0.7 else s[k]
        out.append((f"corner{i}", s))
    return out


def run(female, pool):
    ev = evaluate(female, pool)
    topo = Topology(ev["skin"])
    mean_st = ev["dist"]["stature"]["mean"] * 1000
    nm = norms(female, mean_st)
    rows = []
    for tag, s in people(ev, female, RANDOM):
        S, piv = blend(ev, s)
        b = builder.body_build(tag, female, s)
        rows.append((tag, s, measure(topo, S, b, piv)))
    return ev, nm, rows


def summarise(female, nm, rows):
    sex = "female" if female else "male"
    base = rows[0][2]
    rand = [r for r in rows if r[0].startswith("random")]
    extra = [r for r in rows if not r[0].startswith("random")]
    table, problems = {}, []
    for k, (mean, sd, p1, p99, xlo, xhi) in nm.items():
        vals = np.array([r[2][k] for r in rand])
        lo, hi = float(np.percentile(vals, 1)), float(np.percentile(vals, 99))
        allv = [(r[2][k], r[0]) for r in rows]
        mn, mx = min(allv), max(allv)
        table[k] = dict(norm_mean=mean, norm_sd=sd, norm_p1=p1, norm_p99=p99, norm_extreme=(xlo, xhi), base=base[k], sample_p1=lo,
                        sample_p99=hi, all_min=mn, all_max=mx)
        slack = 0.25 * sd
        if abs(base[k] - mean) > 0.5 * sd:
            problems.append(f"{sex} base {k}: {base[k]:.0f} vs mean {mean:.0f} (sd {sd:.0f})")
        for v, tag in [(r[2][k], r[0]) for r in rand]:
            if v < p1 - slack or v > p99 + slack:
                problems.append(f"{sex} {tag} {k}: {v:.0f} outside {p1:.0f}..{p99:.0f}")
        for v, tag in [(r[2][k], r[0]) for r in extra]:
            if v < xlo or v > xhi:
                problems.append(f"{sex} {tag} {k}: {v:.0f} outside extreme {xlo:.0f}..{xhi:.0f}")
    # Belly and chest grow together: the abdomen's depth against the chest's
    # stays within what lean young adults (about 0.85) and heavy older ones
    # (about 1.0, obese 1.2) show.
    for tag, _s, m in rows:
        r = m["abdominal depth"] / m["chest depth"]
        if not ABDOMEN_CHEST[0] <= r <= ABDOMEN_CHEST[1]:
            problems.append(f"{sex} {tag} abdomen / chest depth {r:.2f} outside {ABDOMEN_CHEST}")
    print(f"\n== {sex}: {len(rows)} people ({len(rand)} random)")
    print(f"   {'measurement':26s} {'mean':>6s} {'p1':>6s} {'p99':>6s} | {'base':>6s} {'s.p1':>6s} {'s.p99':>6s}"
          f" | min (who)               max (who)")
    for k, r in table.items():
        print(f"   {k:26s} {r['norm_mean']:6.0f} {r['norm_p1']:6.0f} {r['norm_p99']:6.0f} | {r['base']:6.0f} "
              f"{r['sample_p1']:6.0f} {r['sample_p99']:6.0f} | {r['all_min'][0]:4.0f} ({r['all_min'][1]:14s}) "
              f"{r['all_max'][0]:4.0f} ({r['all_max'][1]})")
    print("   targets:")
    for tag, s, m in rows[1:]:
        if tag.startswith(("random", "corner")):
            continue
        print(f"     {tag:16s}", " ".join(f"{k.split()[0][:5]}{'_' + k.split()[1][:1] if ' ' in k else ''}="
                                         f"{m[k]:.0f}" for k in nm))
    return table, problems


def render(female, ev, rows, tags):
    import bpy
    import bl
    import bodycheck
    os.makedirs(OUT, exist_ok=True)
    sex = "female" if female else "male"
    skin = ev["skin"]
    paths = []
    by = {r[0]: r for r in rows}
    for tag in tags:
        if tag not in by:
            continue
        S, _piv = blend(ev, by[tag][1])
        ob = bl.mesh_object(f"{sex}_{tag}", S, skin.faces)
        names = bodycheck.show(ob, wire=False)
        h = float(S[:, 1].max())
        p = os.path.join(OUT, f"_{sex}_{tag}.png")
        bl.preview(p, names, views=((0, 0), (90, 0)), size=(300, 700), center=(0, 0.88, 0), ortho=1.95)
        paths.append(p)
        for n_ in names:
            bpy.data.objects[n_].hide_render = True
        del h
    out = os.path.join(OUT, f"{sex}_lineup.png")
    bl.combine(paths, out)
    with open(out.replace(".png", ".txt"), "w") as f:
        f.write(" | ".join(tags) + "\n")
    print("wrote", out, "(", " | ".join(tags), ")")


def main():
    os.makedirs(OUT, exist_ok=True)
    import bodymesh as BM
    import headmesh as HM
    BM.template()
    HM.template()
    # Fork the workers before touching the scene.
    pool = multiprocessing.get_context("fork").Pool(JOBS) if JOBS > 1 else None
    if RENDER:
        import bl
        bl.reset()
    report, problems = {}, []
    try:
        for female in (False, True):
            ev, nm, rows = run(female, pool)
            table, pr = summarise(female, nm, rows)
            problems += pr
            report["female" if female else "male"] = dict(
                table=table, people=[dict(tag=t, sliders=s, measures=m) for t, s, m in rows])
            if RENDER:
                render(female, ev, rows, ["base", "weight+", "weight-", "belly+", "heaviest", "heavy soft",
                                          "thin potbelly", "thinnest", "corner0", "corner1"])
    finally:
        if pool:
            pool.close()
    print(f"\n{len(problems)} out of range")
    for p in problems:
        print("  ", p)
    report["problems"] = problems
    with open(os.path.join(OUT, "ranges.json"), "w") as f:
        json.dump(report, f, indent=1, default=float)


if __name__ == "__main__":
    main()

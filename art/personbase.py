"""The welded person: head and body base meshes as one skin, plus hands, feet
and eyes, evaluated for the base person and for every morph target.

A `Frame` is one evaluation: the skin's vertices and normals, the eyes, the
hands, the build and its pivots. Garments, hair and accessories (garments.py)
are functions of a frame, so evaluating them on every target's frame gives
their morph deltas.

Topology (`Skin`):

* body template vertices first (bodymesh order), then the head template's
  vertices above its third neck ring (headmesh PHI -1.3, which is welded onto
  the body's top ring; the two rings below it sit inside the trapezius and are
  dropped), then each foot's subdivided vertices less its ankle ring (the
  body's own ankle vertices);
* hands are separate pieces whose wrist ring repeats the body's wrist
  vertices exactly, so a gripping hand can be swapped in.

How targets move the skin:

* a face target re-sculpts the head; the movement fades out down the neck
  (weld weight w: 1 on the weld ring, 0 from the jaw up), so the weld ring and
  the body never move;
* a body target re-places the body; the head rides rigidly with the head
  pivot, except down the neck where it blends into the re-sculpted head of
  that body (so a thicker neck is thicker all the way up), and the weld ring is
  that re-sculpted ring.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402

import anatomy as A  # noqa: E402
import bodymesh as BM  # noqa: E402
import builder  # noqa: E402
import extremities as X  # noqa: E402
import headmesh as HM  # noqa: E402

# Weld weight by head chart elevation: the weld ring, then three neck rows.
W_PHI = [-1.3, -1.2, -1.02, -0.88, -0.78]
W_VAL = [1.0, 0.72, 0.4, 0.14, 0.0]


def build_for(female, sliders, fields):
    """A Build from body slider values with the face fields overridden."""
    b = builder.body_build("p", female, sliders)
    return A.Build("p", **{**b.kw, **fields})


def geometry(job):
    """Worker: placed head (and body) for one build. Picklable output."""
    female, sliders, fields, need_body = job
    import heads as HD
    b = build_for(female, sliders, fields)
    hg = HD.head_geometry(b)
    pivot = np.asarray(b.headp, float)
    out = dict(piv={k: np.asarray(v, float) for k, v in b.pivots().items()}, kw=b.kw,
               head=(hg["skin"][0] + pivot, hg["skin"][2]),
               eyes={m: (hg[m][0] + pivot, hg[m][1], hg[m][2]) for m in ("eyes_white", "iris", "eyes_dark")})
    if need_body:
        V, _f, _t, region, F = BM.body_mesh(b)
        out["body"] = (V, BM.normals(V, F, region))
    return out


def mesh_normals(V, faces):
    """Area-weighted vertex normals for a list of polygons (any sizes)."""
    N = np.zeros_like(V)
    by_len = {}
    for f in faces:
        by_len.setdefault(len(f), []).append(f)
    for n, fs in by_len.items():
        Fa = np.asarray(fs)
        P = V[Fa]
        if n == 4:
            fn = np.cross(P[:, 2] - P[:, 0], P[:, 3] - P[:, 1])
        else:
            fn = np.zeros((len(Fa), 3))
            for i in range(1, n - 1):
                fn += np.cross(P[:, i] - P[:, 0], P[:, i + 1] - P[:, 0])
        for i in range(n):
            np.add.at(N, Fa[:, i], fn)
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


class Skin:
    """Topology of the welded skin."""

    def __init__(self):
        bt = BM.template()
        ht = HM.template()
        if not ht.oriented:
            # The ears' winding is settled on the first placement.
            HM.head_mesh(A.Build("avg"), relax=0)
        self.bt, self.ht = bt, ht
        nb = len(bt)
        phi = ht.chart[:, 1]
        grid = ht.tag == 0
        # Head rows: weld ring and the two below it.
        rows = {}
        for r, p in enumerate(HM.PHI[:3]):
            ids = [r * HM.NC + c for c in range(HM.NC)]
            assert np.allclose(phi[ids], p) and grid[ids].all()
            rows[r] = ids
        self.weld_head = rows[2]
        drop = set(rows[0]) | set(rows[1]) | set(rows[2])
        keep = [i for i in range(len(ht.chart)) if i not in drop]
        self.head_keep = np.array(keep)
        hmap = -np.ones(len(ht.chart), np.int64)
        hmap[keep] = nb + np.arange(len(keep))
        hmap[rows[2]] = bt.top            # weld: head ring column c -> body top ring vertex c
        self.hmap = hmap
        self.head_ids = hmap[keep]          # skin ids of kept head vertices
        faces = [list(f) for f in bt.faces]
        self.body_faces = len(faces)
        hfaces = []
        for f in ht.faces:
            if any(v in rows[0] or v in rows[1] for v in f):
                continue
            hfaces.append([int(hmap[v]) for v in f])
        self.head_face_range = (len(faces), len(faces) + len(hfaces))
        faces += hfaces
        n = nb + len(keep)
        # Weld weight per skin vertex (head chart elevation).
        self.w = np.zeros(n)
        self.w[bt.top] = 1.0
        self.w[self.head_ids] = np.interp(phi[keep], W_PHI, W_VAL) * (ht.tag[keep] == 0)
        # Feet: subdivided cage less its boundary.
        fc = X.foot_cage()
        self.feet = {}
        nsub = fc.M.shape[0]
        for s in (1, -1):
            ring = bt.legs[s][-1]
            local = -np.ones(nsub, np.int64)
            inner = [i for i in range(nsub) if i not in set(fc.boundary)]
            local[inner] = n + np.arange(len(inner))
            local[fc.boundary] = ring
            ff = [[int(local[v]) for v in f] for f in fc.sub_faces]
            # Wind like the leg: a leg face on the ankle ring runs its ring edge
            # the other way round from the foot face sharing it.
            leg_edges = {}
            for f in bt.faces:
                for a, b_ in zip(f, f[1:] + f[:1]):
                    leg_edges[(a, b_)] = True
            flip = any((a, b_) in leg_edges for f in ff for a, b_ in zip(f, f[1:] + f[:1]))
            if flip:
                ff = [f[::-1] for f in ff]
            self.feet[s] = dict(ids=n + np.arange(len(inner)), inner=np.array(inner), ring=ring,
                                face_range=(len(faces), len(faces) + len(ff)))
            faces += ff
            n += len(inner)
        self.faces = faces
        self.n = n
        self.nb = nb
        # Body vertices whose position a weld correction shifts.
        self._weld_spread()
        self.check()

    def _weld_spread(self):
        bt = self.bt
        self.neck_ring = bt.neck
        row16 = [bt.index[("t", BM.NROWS - 1, k)] for k in range(BM.NT)]
        self.row16 = row16
        self.row16_top = [BM._col_to_top(k) + 21 if BM._col_to_top(k) != 22 else 43 for k in range(BM.NT)]

    def check(self):
        count = {}
        for f in self.faces:
            for a, b_ in zip(f, f[1:] + f[:1]):
                count[(a, b_)] = count.get((a, b_), 0) + 1
        dup = [e for e, c in count.items() if c > 1]
        if dup:
            kinds = {}
            for a, b_ in dup:
                for v in (a, b_):
                    k = "body" if v < self.nb else ("head" if v < self.nb + len(self.head_keep) else "foot")
                    kinds[k] = kinds.get(k, 0) + 1
            raise AssertionError(f"inconsistent winding on {len(dup)} directed edges: {kinds}")
        und = {}
        for (a, b_) in count:
            k = (min(a, b_), max(a, b_))
            und[k] = und.get(k, 0) + 1
        open_edges = sum(1 for c in und.values() if c == 1)
        # Open: the wrists (2 x 16), the eye and mouth openings.
        self.open_edges = open_edges

    def triangles(self, V):
        T = []
        for f in self.faces:
            if len(f) == 4:
                a, b_, c, d = f
                if np.linalg.norm(V[a] - V[c]) <= np.linalg.norm(V[b_] - V[d]):
                    T += [[a, b_, c], [a, c, d]]
                else:
                    T += [[a, b_, d], [b_, c, d]]
            else:
                T += [[f[0], f[i], f[i + 1]] for i in range(1, len(f) - 1)]
        return np.array(T, np.int64)


class Frame:
    """One evaluation of the person (base or a morph target)."""

    def __init__(self, skin, S, N, eyes, hands, b, piv):
        self.skin, self.S, self.N, self.eyes, self.hands, self.b, self.piv = skin, S, N, eyes, hands, b, piv
        self.body = S[:skin.nb]
        self.head = S          # head vertices are addressed through skin.hmap

    def hv(self, head_ids):
        """Skin positions of head template vertices."""
        return self.S[self.skin.hmap[head_ids]]


def assemble(skin, res, base, kind):
    """Frame for a geometry result. `base` is the base result (for face and
    body targets), kind 'base' | 'face' | 'body'."""
    ref = base if base is not None else res
    b = A.Build("p", **res["kw"])
    Hb, NHb = ref["head"]
    Ht, NHt = res["head"]
    wv = np.interp(skin.ht.chart[:, 1], W_PHI, W_VAL) * (skin.ht.tag == 0)
    w = wv[:, None]
    if kind == "base":
        H, NH = Ht, NHt
    elif kind == "face":
        H = Hb + (1 - w) * (Ht - Hb)
        NH = NHb + (1 - w) * (NHt - NHb)
    else:
        dp = res["piv"]["head"] - ref["piv"]["head"]
        H = Hb + (1 - w) * dp + w * (Ht - Hb)
        NH = NHb + w * (NHt - NHb)
    NH = NH / np.maximum(np.linalg.norm(NH, axis=1, keepdims=True), 1e-12)
    Vb, Nb = (res if kind == "body" or kind == "base" else ref)["body"]
    Vb, Nb = Vb.copy(), Nb.copy()
    ring = H[skin.weld_head]
    D = ring - Vb[skin.bt.top]
    Vb[skin.bt.top] = ring
    Vb[skin.neck_ring] += 0.55 * D
    Vb[skin.row16] += 0.2 * D[skin.row16_top]
    S = np.zeros((skin.n, 3))
    N = np.zeros((skin.n, 3))
    S[:skin.nb] = Vb
    N[:skin.nb] = Nb
    S[skin.head_ids] = H[skin.head_keep]
    N[skin.head_ids] = NH[skin.head_keep]
    ring_n = Nb[skin.bt.top] + NH[skin.weld_head]
    N[skin.bt.top] = ring_n / np.linalg.norm(ring_n, axis=1, keepdims=True)
    bb = b if kind != "face" else A.Build("p", **ref["kw"])
    for s, fd in skin.feet.items():
        Vf, _faces, _bd = X.foot(bb, s, S[fd["ring"]])
        S[fd["ids"]] = Vf[fd["inner"]]
    Nm = mesh_normals(S, skin.faces)
    # Around the weld the weld correction moves vertices off the sculpt, so the
    # sculpt's normals no longer match: use the mesh's own (smoothed) normals
    # there, or the converging neck columns shade as streaks.
    weld = np.unique(np.concatenate([np.asarray(skin.bt.top), np.asarray(skin.neck_ring), np.asarray(skin.row16)]))
    nb_sum = np.zeros_like(Nm)
    nb_cnt = np.zeros(len(Nm))
    for f in skin.faces:
        for i in f:
            nb_sum[i] += Nm[list(f)].sum(0)
            nb_cnt[i] += len(f)
    sm = nb_sum[weld] / np.maximum(nb_cnt[weld], 1)[:, None]
    N[weld] = sm / np.maximum(np.linalg.norm(sm, axis=1, keepdims=True), 1e-12)
    for s, fd in skin.feet.items():
        N[fd["ids"]] = Nm[fd["ids"]]
        # Ankle: blend the sculpt's normal with the foot's.
        r = fd["ring"]
        m = N[r] + Nm[r]
        N[r] = m / np.linalg.norm(m, axis=1, keepdims=True)
    eyes = ref["eyes"] if kind == "body" else res["eyes"]
    if kind == "body":
        dp = res["piv"]["head"] - ref["piv"]["head"]
        eyes = {m: (V + dp, T, Ne) for m, (V, T, Ne) in eyes.items()}
    hands = {}
    for name, s, grip in (("hand_l", 1, False), ("hand_r", -1, False), ("hand_r_grip", -1, True)):
        ring = skin.bt.arms[s][-1]
        Vh, faces, bd, cr = X.hand(bb, s, grip, S[ring])
        hands[name] = dict(V=Vh, faces=faces, boundary=np.array(bd), ring=np.array(ring)[cr], ringN=N[np.array(ring)[cr]])
    piv = res["piv"] if kind != "face" else ref["piv"]
    return Frame(skin, S, N, eyes, hands, bb, piv)

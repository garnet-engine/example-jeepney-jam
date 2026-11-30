"""Clothes built from the body's own topology (see meshkit.py).

Each garment takes the skin faces of its region, offsets them outward along
the normals by a thickness that varies over the garment (snug at the
shoulders, looser at a sleeve's opening or a trouser leg's hem), and adds the
geometry that makes it read as a garment: rolled hems turned in toward the
body, hanging hems, collars, cuffs, waistbands, pockets and buttons. Every
vertex is computed from the skin of the frame it is evaluated on, so each
face and body target carries over.

Pieces are named as the runtime expects (`top_tee`, `bottom_jeans`, ...);
small details are `#noink` companions. Each records the skin faces it hides.
"""
import math

import numpy as np

import anatomy as A
import bodymesh as BM
import meshkit as MK
from meshkit import Part, Shell, extend, hem, smooth, unit

TOPS = ["tee", "polo", "jersey", "uniform", "sando", "rolled", "floral", "blouse", "linen", "layers", "shirtup"]
# Tops built for one sex only.
MALE_ONLY = {"top_shirtup"}
BOTTOMS = ["jeans", "shorts", "skirt", "cargo", "elephant", "long_skirt"]
FEET = ["slippers", "sneakers", "boots", "socks_sandals"]
HATS = ["cap", "salakot", "towel", "face_cap", "unit_cap"]
ACCESSORIES = ["glasses", "earrings", "aviators", "cigar", "lanyard", "necktie", "towel", "belt", "bracelets",
               "crossbody"]
HAIR = ["short", "buzz", "spiky", "messy", "high_tight", "bald", "long", "bun", "bob", "ponytail", "styled", "dreads"]
GROUPS = {"tops": ["top_" + s for s in TOPS], "bottoms": ["bottom_" + s for s in BOTTOMS],
          "feet": ["feet_" + s for s in FEET], "hats": ["hat_" + s for s in HATS],
          "accessories": ["acc_" + s for s in ACCESSORIES], "hair": ["hair_" + s for s in HAIR],
          "hands": ["hand_l", "hand_r", "hand_r_grip"]}

ONLY = None   # set by a caller to build a subset (names)


def all_pieces(ctx):
    import outfits
    out = []
    for fn, styles, prefix in ((top, TOPS, "top_"), (bottom, BOTTOMS, "bottom_"), (feet, FEET, "feet_")):
        for s in styles:
            if ONLY and prefix + s not in ONLY:
                continue
            if ctx.b.female and prefix + s in MALE_ONLY:
                continue
            out += fn(ctx, s)
    out += outfits.pieces(ctx, ONLY)
    for p in out:
        p.kind = getattr(p, "kind", "cloth") if not p.name.endswith("#noink") else None
    return out


# --- Region predicates ---------------------------------------------------------------

def is_torso(ctx, ids, rmin=0, rmax=16):
    return (np.isin(ctx.kind[ids], ["torso"]) & (ctx.row[ids] >= rmin) & (ctx.row[ids] <= rmax))


def arm_upto(ctx, ids, ring):
    return (ctx.kind[ids] == "arm") & (ctx.row[ids] <= ring)


def leg_upto(ctx, ids, ring, rmin=0):
    return (ctx.kind[ids] == "leg") & (ctx.row[ids] <= ring) & (ctx.row[ids] >= rmin)


def torso_shell_ids(shell, ctx, row):
    """Shell vertex ids of torso row `row`, columns 0..31 (absent ones skipped)."""
    out = []
    for k in range(BM.NT):
        v = ctx.torso.get((row, k))
        if v is not None and v in shell.loc:
            out.append(int(shell.ids[shell.loc[v]]))
    return out


# --- Shared garment operations ---------------------------------------------------------

def drape(part, shell, ctx, rows_max=8, taper=0.992):
    """Loose cloth below the chest hangs rather than following the waist in:
    down each torso column the cloth's distance from the body's axis may only
    shrink a little from row to row."""
    grid = {}
    for k in range(BM.NT):
        col = []
        for r in range(rows_max, -1, -1):
            v = ctx.torso.get((r, k))
            if v is not None and v in shell.loc:
                col.append(int(shell.ids[shell.loc[v]]))
        if len(col) > 1:
            grid[k] = col
    cols = list(grid.values())
    depth = max(len(c) for c in cols)
    ids = sorted({v for c in cols for v in c})
    pos = {v: i for i, v in enumerate(ids)}

    def stage(frame, P, Nn, cols=cols, ids=ids):
        b = frame.b
        out = P[ids].copy()
        for col in cols:
            r_prev = None
            for v in col:
                p = P[v]
                axz = BM.axis_z(b, p[1])
                d = np.array([p[0], p[2] - axz])
                r = np.linalg.norm(d)
                if r_prev is not None and r < r_prev * taper:
                    r_new = r_prev * taper
                    d = d / max(r, 1e-9) * r_new
                    r = r_new
                    out[pos[v]] = (d[0], p[1], d[1] + axz)
                r_prev = r
        return out, Nn[ids]
    part.block(len(ids), stage, [(part.bind_idx[v], part.bind_w[v]) for v in ids])
    # The block re-placed existing vertices: point the new ids back at them.
    _alias(part, ids)


def torso_grid(shell, ctx, top_row=13):
    """Shell ids of the torso by row ({row: ids round the body}) and by column
    ({column: ids from top_row down})."""
    rows, cols = {}, {}
    for (r, k), sv in ctx.torso.items():
        if r > top_row or sv not in shell.loc:
            continue
        g = int(shell.ids[shell.loc[sv]])
        rows.setdefault(r, []).append((k, g))
        cols.setdefault(k, []).append((r, g))
    rows = {r: np.array([g for _k, g in sorted(v)]) for r, v in rows.items()}
    out = {}
    for k, v in cols.items():
        # Only the unbroken run of rows down to the column's lowest (a
        # sleeveless top's strap is not what the side below it hangs from).
        v = sorted(v)
        run = [v[0]]
        for r_g in v[1:]:
            if r_g[0] != run[-1][0] + 1:
                break
            run.append(r_g)
        if len(run) > 1:
            out[k] = np.array([g for _r, g in run[::-1]])
    return rows, out


def chest_front(frame, ctx, rows, half=0.11):
    """Where a shirt's front lies down the centre line, per torso row: the
    body's furthest-forward point across the chest (a shirt spans between
    the breasts or pecs), then straight down from there (an upper hull of
    depth against height), so a tie or a lanyard's card hangs on the shirt."""
    out = []
    for r in rows:
        ids = [v for (rr, k), v in ctx.torso.items() if rr == r]
        P = frame.S[ids]
        m = (np.abs(P[:, 0]) < half) & (P[:, 2] > 0)
        q = P[m] if m.any() else P
        out.append((q[:, 1].mean(), q[:, 2].max()))
    out = np.array(out)
    o = np.argsort(-out[:, 0])
    z = out[:, 1].copy()
    z[o] = MK.upper_hull_1d(-out[o, 0], out[o, 1])
    return out[:, 0], z


def keep_clear(shell, ids, X, frame, frac=0.8):
    """Shell vertices `ids` at X kept at least `frac` of their thickness off
    the skin they were built on, along its normal (a span across a hollow
    can otherwise cut the skin at the hollow's edge)."""
    li = np.asarray(ids) - int(shell.ids[0])
    I, Wt = shell.I[li], shell.Wt[li]
    S = (frame.S[I] * Wt[..., None]).sum(1)
    N = unit((frame.N[I] * Wt[..., None]).sum(1))
    gap = np.einsum("ij,ij->i", X - S, N)
    need = shell.t[li] * frac
    X = X + N * np.maximum(need - gap, 0)[:, None]
    # Edge vertices are bound to a blend along the edge: clear their own skin vertex too.
    So, No = frame.S[shell.sv[li]], frame.N[shell.sv[li]]
    gap = np.einsum("ij,ij->i", X - So, No)
    return X + No * np.maximum(0.001 - gap, 0)[:, None]


def torso_drape(part, shell, ctx, top_row=13, span=1.0, fall=0.985, ease=0.0, fall_rows=None, ease_rows=None,
                min_row=0):
    """Cloth hanging from the shoulders, chest, belly and hips instead of
    hugging the body. Per torso row the cloth spans the hollows round the
    body (the spine, between the breasts or pecs: a convex hull round the
    body's axis); down each column it runs straight between the points it
    rests on (an upper hull of radius against height: under the bust, the
    small of the back) and below them it falls, narrowing by at most `fall`
    a row. `span` blends from fitted (0) to fully spanning (1); `ease` adds
    room all round (metres, or a {row: metres} map). Every step works on the
    frame's own positions, so the drape follows every body target."""
    rows, cols = torso_grid(shell, ctx, top_row)
    # The armscye belongs to the sleeve as much as the body: it stays put, or
    # the body's drape would push it into the arm.
    scye = {int(shell.ids[shell.loc[v]]) for s in (1, -1) for v in ctx.arm_rings[s][0] if v in shell.loc}
    if scye:
        rows = {r: np.array([v for v in g if int(v) not in scye]) for r, g in rows.items()}
        rows = {r: g for r, g in rows.items() if len(g)}
        cols = {k: np.array([v for v in c if int(v) not in scye]) for k, c in cols.items()}
        cols = {k: c for k, c in cols.items() if len(c) > 1}
    if min_row:
        rows = {r: g for r, g in rows.items() if r >= min_row}
        keep_ids = set(int(v) for g in rows.values() for v in g)
        cols = {k: np.array([v for v in c if int(v) in keep_ids]) for k, c in cols.items()}
        cols = {k: c for k, c in cols.items() if len(c) > 1}
    ids = np.unique(np.concatenate(list(rows.values())))
    rowof = {}
    for r, g in rows.items():
        for v in g:
            rowof[int(v)] = r
    ease_v = np.array([ease if not callable(ease) else ease(rowof[int(v)]) for v in ids])
    # Less room at the sides beside the hanging arms (the sleeves need it).
    sv_of = {int(shell.ids[i]): int(v) for i, v in enumerate(shell.sv)}
    beside = np.array([5.5 <= abs(ctx.scol[sv_of[int(v)]]) <= 10.5 and rowof[int(v)] >= 5 for v in ids])
    ease_v = np.where(beside, ease_v * 0.3, ease_v)
    pos = {int(v): i for i, v in enumerate(ids)}
    col_list = [(c, np.array([pos[int(v)] for v in c])) for c in cols.values()]
    # Beside the hanging arms the sides may come in under the armpit (room for the sleeves).
    side_col = [5.5 <= abs(k if k <= BM.NT // 2 else k - BM.NT) <= 10.5 for k in cols]
    col_fall = [min(fall, 0.95) if sc_ else fall for sc_ in side_col]
    col_span = [span * 0.35 if sc_ else span for sc_ in side_col]
    row_list = [np.array([pos[int(v)] for v in g]) for r, g in sorted(rows.items())]
    fall_ok = {int(v): (fall_rows is None or rowof[int(v)] <= fall_rows) for v in ids}
    fall_m = [np.array([fall_ok[int(v)] for v in c]) for c, _ in col_list]

    def stage(frame, P, Nn):
        b = frame.b
        X = P[ids].copy()
        for _it in range(2):
            for li in row_list:
                Q = X[li][:, [0, 2]]
                c = np.array([0.0, BM.axis_z(b, X[li, 1].mean())])
                rh = MK.hull_radii(Q, c)
                d = Q - c
                r0 = np.linalg.norm(d, axis=1)
                new = r0 + span * (rh - r0)
                Q = c + d / np.maximum(r0, 1e-9)[:, None] * new[:, None]
                X[li, 0], X[li, 2] = Q[:, 0], Q[:, 1]
            for (c_, li), fm, fl_, sp_ in zip(col_list, fall_m, col_fall, col_span):
                y = X[li, 1]
                az = BM.axis_z(b, y)
                d = np.stack([X[li, 0], X[li, 2] - az], 1)
                r = np.linalg.norm(d, axis=1)
                o = np.argsort(-y)
                uh = r.copy()
                uh[o] = MK.upper_hull_1d(-y[o], r[o])
                new = r + sp_ * (uh - r)
                for i in range(1, len(o)):
                    j, jp = o[i], o[i - 1]
                    if fm[j]:
                        new[j] = max(new[j], new[jp] * fl_)
                u = d / np.maximum(r, 1e-9)[:, None]
                X[li, 0] = u[:, 0] * new
                X[li, 2] = az + u[:, 1] * new
        # Room all round, outward from the axis.
        az = BM.axis_z(b, X[:, 1])
        d = np.stack([X[:, 0], np.zeros(len(X)), X[:, 2] - az], 1)
        X += unit(d) * ease_v[:, None]
        return keep_clear(shell, ids, X, frame), Nn[ids]
    MK.inplace(part, ids, stage)
    return ids


def sleeve_drape(part, shell, ctx, last, ease=0.012, droop=0.6, bell=0.25):
    """A sleeve with room: each arm ring of the shell is rounded out (a hull
    round the arm's axis) and widened toward the opening by `ease`, the
    slack hanging below the arm (`droop` of it) while the top of the sleeve
    rests on the shoulder; the opening flares by `bell`."""
    for s in (1, -1):
        rings = []
        for i in range(1, last + 1):
            R = ctx.arm_rings[s][i]
            if not all(v in shell.loc for v in R):
                break
            rings.append((i, np.array([int(shell.ids[shell.loc[v]]) for v in R])))
        if not rings:
            continue
        n = len(rings)
        ids = np.concatenate([g for _i, g in rings])
        skin_rings = [ctx.arm_rings[s][max(i - 1, 0)] for i, _g in rings] + [ctx.arm_rings[s][min(rings[-1][0] + 1, 15)]]
        skin_mid = [ctx.arm_rings[s][i] for i, _g in rings]

        def stage(frame, P, Nn, rings=rings, skin_rings=skin_rings, skin_mid=skin_mid, n=n, s=s):
            out = []
            down = np.array([0.0, -1.0, 0.0])
            for k, (i, g) in enumerate(rings):
                C = frame.S[skin_mid[k]].mean(0)
                a = unit(frame.S[skin_rings[k + 1]].mean(0) - frame.S[skin_rings[k]].mean(0))
                X = P[g]
                d = X - C
                along = d @ a
                d = d - np.outer(along, a)
                e1 = unit(np.cross(a, [0.0, 0.0, 1.0]))
                e2 = np.cross(a, e1)
                Q = np.stack([d @ e1, d @ e2], 1)
                # Round the armpit (the first rings) the sleeve hugs; it opens out below.
                f = smooth(1.5, float(rings[-1][0]), float(i)) if n > 1 else 1.0
                rh = MK.hull_radii(Q, np.zeros(2))
                rh = np.linalg.norm(Q, axis=1) + f * (rh - np.linalg.norm(Q, axis=1))
                e = ease * f * (1 + bell * (k == n - 1))
                r0 = np.linalg.norm(Q, axis=1)
                u = Q / np.maximum(r0, 1e-9)[:, None]
                # Less room on the side toward the body.
                toward = np.clip(-(u[:, :1] * e1[0] + u[:, 1:] * e2[0]).ravel() * s, 0, 1)
                Q = u * (rh + e * (1 - 0.7 * toward))[:, None]
                g_ = down - a * (down @ a)
                Y = C + np.outer(along, a) + Q[:, :1] * e1 + Q[:, 1:] * e2 + g_ * e * droop
                out.append(Y)
            allg = np.concatenate([g for _i, g in rings])
            return keep_clear(shell, allg, np.vstack(out), frame), Nn[allg]
        MK.inplace(part, ids, stage)


def radial_folds(part, ids, amount):
    """Fold relief in the geometry: each vertex in `ids` moves out from the
    body's axis by `amount` (per vertex, metres, fixed at build time: the
    folds belong to the garment's topology and ride every target)."""
    ids = np.asarray(ids)
    amount = np.asarray(amount, float)

    def stage(frame, P, Nn):
        X = P[ids]
        az = BM.axis_z(frame.b, X[:, 1])
        d = np.stack([X[:, 0], np.zeros(len(X)), X[:, 2] - az], 1)
        return X + unit(d) * amount[:, None], Nn[ids]
    MK.inplace(part, ids, stage)


def sleeveless_keep(ctx, style):
    """Which skin vertices a sleeveless top covers: by torso column (|signed
    column| 0 front .. 8 side .. 16 back) the highest row kept, cutting a deep
    armhole round the arm (rows 9 up at the side) and the neckline (a scoop
    for a sando, a V for a jersey; high at the back), plus a strap over each
    shoulder (rows 15-16)."""
    top, strap = {"sando": ([12, 12, 13, 13, 14, 14, 14, 8, 8, 8, 8, 14, 14, 14, 15, 15, 15], (5, 12)),
                  "jersey": ([10, 11, 12, 13, 14, 14, 14, 8, 8, 8, 8, 14, 14, 15, 15, 15, 15], (4, 12))}[style]
    a = np.clip(np.round(np.abs(ctx.scol)).astype(int), 0, 16)
    r = ctx.row
    return (r <= np.array(top)[a]) | ((r >= 15) & (r <= 16) & (a >= strap[0]) & (a <= strap[1]))


def taubin_loop(part, loop, iters=4, lam=0.5, mu=-0.53):
    """Smooth a closed edge loop of the garment per frame without shrinking it."""
    loop = np.asarray(loop)

    def stage(frame, P, Nn):
        X = P[loop].copy()
        for _ in range(iters):
            for k in (lam, mu):
                X = X + k * ((np.roll(X, 1, 0) + np.roll(X, -1, 0)) / 2 - X)
        return X, Nn[loop]
    MK.inplace(part, loop, stage)


def garment_folds(p, shell, ctx, style):
    """The big folds of a top, in the geometry (on its torso grid, so they
    ride every target): an untucked top's lower half breaks into soft
    vertical folds that grow toward the hem; a tucked shirt blouses over the
    waistband in gathers."""
    rows, cols = torso_grid(shell, ctx, 13)
    ids, amt = [], []
    rng = np.random.default_rng(len(style) * 7 + 3)
    ph = rng.uniform(0, 2 * np.pi, 3)
    tucked = style == "uniform"
    a_max = {"tee": 0.0045, "polo": 0.004, "jersey": 0.006, "sando": 0.0015, "floral": 0.007, "linen": 0.008,
             "blouse": 0.003, "rolled": 0.0, "shirtup": 0.0, "uniform": 0.005}.get(style, 0.004)
    for (r, k), sv in ctx.torso.items():
        g = shell.loc.get(sv)
        if g is None or r > 13:
            continue
        sc = ctx.scol[sv]
        u = sc / 16.0 * np.pi
        if tucked:
            env = smooth(7.5, 5.5, r) * smooth(4.4, 5.2, r)
            w = 0.5 + 0.5 * np.cos(u * 10 + ph[0] + 0.6 * np.sin(u * 3))
        else:
            env = smooth(7.0, 2.0, r)
            w = (0.5 + 0.5 * np.cos(u * 4 + ph[0])) ** 1.5 * 0.65 + (0.5 + 0.5 * np.cos(u * 7 + ph[1])) ** 2 * 0.35
        if env * a_max > 1e-5:
            ids.append(int(shell.ids[g]))
            amt.append(a_max * env * w)
    if ids:
        radial_folds(p, ids, amt)


def _alias(part, ids):
    """Turn the last block into an in-place update of `ids` (no new vertices)."""
    new_ids, fn = part.stages.pop()
    part.n -= len(new_ids)
    del part.bind_idx[-len(new_ids):]
    del part.bind_w[-len(new_ids):]
    part.stages.append((np.asarray(ids), fn))


def hang(part, loop, parent, drop, out=0.0, mat=None):
    """A ring hanging straight down from a loop by `drop`, standing `out` off it."""
    def fn(frame, P, Nn, loop_, away):
        q = P[loop_].copy()
        nrm = Nn[loop_].copy()
        nrm[:, 1] = 0
        nrm = unit(nrm)
        q[:, 1] -= drop
        q += nrm * out
        return q, Nn[loop_]
    return extend(part, loop, parent, fn, mat=mat)


def flare_out(part, loop, parent, dist, out, mat=None, tangent=False):
    """A ring continuing the cloth past its edge by `dist`, flaring `out` off the body."""
    def fn(frame, P, Nn, loop_, away):
        return P[loop_] + away * dist + Nn[loop_] * out, Nn[loop_]
    return extend(part, loop, parent, fn, mat=mat, tangent=tangent)


def band(part, loop, parent, height, out=0.0015, mat=None, tangent=False):
    """A ribbed band (collar rib, waistband): the edge continues `height`
    further, standing a little proud."""
    r = flare_out(part, loop, parent, height, out, mat, tangent=tangent)
    return r


def collar(part, loop, ctx, stand=0.024, fall=0.036, gap=0.012, mat=None):
    """A shirt collar along a neckline loop: it stands up the neck, folds over
    and lies back down onto the shoulders. Open at the front by `gap`."""
    P0 = None
    # Order the loop from the front centre round the back to the front again, cut at the front.
    xs = np.array([part_pos0(part, v) for v in loop])
    ang = np.arctan2(xs[:, 0], xs[:, 2] - xs[:, 2].mean())
    order = np.argsort(np.where(ang < 0, ang + 2 * np.pi, ang))
    ordered = [loop[i] for i in order]
    ang_o = np.sort(np.where(ang < 0, ang + 2 * np.pi, ang))
    keep = [v for v, a in zip(ordered, ang_o) if gap / 0.06 < a < 2 * np.pi - gap / 0.06]
    base_ids = keep
    n = len(base_ids)

    def ring(level):
        def fn(frame, P, Nn, base_ids=base_ids, level=level):
            q = P[base_ids]
            c = q.mean(0)
            radial = q - c
            radial[:, 1] = 0
            radial = unit(radial)
            up = np.array([0.0, 1.0, 0.0])
            if level == 0:
                p = q + radial * 0.002
            elif level == 1:
                p = q + up * stand * 0.55 + radial * 0.0015
            elif level == 2:
                p = q + up * stand + radial * 0.004
            elif level == 3:
                p = q + up * stand * 0.95 + radial * 0.009
            elif level == 4:
                p = q + up * (stand - fall * 0.45) + radial * 0.013
            else:
                p = q + up * (stand - fall) + radial * 0.019
            # The collar's points spread at the front.
            front = np.clip((p[:, 2] - c[2]) / 0.06, 0, 1) ** 2
            p[:, 0] += np.sign(p[:, 0]) * front * 0.006 * (level >= 4)
            return p, np.tile(up, (len(p), 1))
        return fn
    rings = []
    for lv in range(6):
        bind = [(part.bind_idx[v], part.bind_w[v]) for v in base_ids]
        ids = part.block(n, ring(lv), bind)
        rings.append(list(ids))
    faces = []
    for a, b_ in zip(rings, rings[1:]):
        for i in range(n - 1):
            faces.append([a[i], a[i + 1], b_[i + 1], b_[i]])
    part.add_faces(faces, mat)
    return rings


def part_pos0(part, v):
    return part._P0[v]


def fix_winding(part, frame, face_range, centre_fn):
    """Flip the faces in range if they face toward centre_fn(points)."""
    P = part.eval(frame)
    a, b_ = face_range
    if a == b_:
        return
    dots = []
    for f in part.faces[a:b_]:
        q = P[f]
        n = np.cross(q[2] - q[0], q[-1] - q[1]) if len(f) == 4 else np.cross(q[1] - q[0], q[2] - q[0])
        c = q.mean(0)
        dots.append(n @ (c - centre_fn(c)))
    if np.mean(np.array(dots) > 0) < 0.5:
        for i in range(a, b_):
            part.faces[i] = part.faces[i][::-1]


class Garment(Part):
    """A part that knows its base positions while being built (for ordering helpers)."""

    def refresh(self, ctx):
        self._P0 = self.eval(ctx.base)


def buttons(ctx, part, garment_ids, ys, mat="fixed_f4f1e8_plastic", size=0.0052, xoff=0.0):
    """Small flattened buttons on a garment's front centre line at heights ys
    (base pose); each sits on the garment vertex nearest its spot."""
    ni = Part(part.name + "#noink", mat)
    P0 = part.eval(ctx.base)
    Vs, Fs = MK.ellipsoid_mesh(4, 8)
    for y in ys:
        cand = np.array(garment_ids)
        q = P0[cand]
        d = (q[:, 0] - xoff) ** 2 + (q[:, 1] - y) ** 2 + 10 * (q[:, 2] < 0)
        g = int(cand[np.argmin(d)])
        # Anchor to the garment vertex and its two nearest neighbours.
        dd = np.linalg.norm(P0[cand] - P0[g], axis=1)
        tri = [int(x) for x in cand[np.argsort(dd)[:3]]]

        def place(frame, P, Nn, tri=tri, part=part):
            G = part._cache_eval(frame)
            c = G[tri].mean(0)
            n = unit(np.cross(G[tri[1]] - G[tri[0]], G[tri[2]] - G[tri[0]]))
            if n[2] < 0:
                n = -n
            up = unit(np.array([0.0, 1.0, 0.0]) - n * n[1])
            sd = np.cross(up, n)
            V = c + n * 0.0016 + Vs[:, 0:1] * sd * size + Vs[:, 2:3] * up * size + Vs[:, 1:2] * n * size * 0.35
            return V, np.tile(n, (len(V), 1))
        bind = [(part.bind_idx[tri[0]], part.bind_w[tri[0]])] * len(Vs)
        ids = ni.block(len(Vs), place, bind)
        ni.add_faces(MK.shift(Fs, ids[0]))
    return ni


def cached(part):
    """Give a part per-frame caches of its positions and normals (companions read them)."""
    import personbase as PB
    cache, ncache = {}, {}

    def ev(frame):
        k = id(frame)
        if k not in cache:
            cache[k] = part.eval(frame)
        return cache[k]

    def nv(frame):
        k = id(frame)
        if k not in ncache:
            ncache[k] = PB.mesh_normals(ev(frame), part.faces)
        return ncache[k]
    part._cache_eval = ev
    part._normals_cache = nv
    return part


# --- Tops ------------------------------------------------------------------------------

SLEEVE_RING = 4          # upper arm 0.5: a tee's sleeve


# How each top hangs: (span, fall a row, ease, sleeve ease, sleeve droop).
FIT = {"tee": (1.0, 0.985, 0.004, 0.012, 0.6), "rolled": (1.0, 0.98, 0.003, 0.012, 0.6),
       "shirtup": (1.0, 0.98, 0.004, 0.012, 0.6),
       "polo": (1.0, 0.985, 0.004, 0.011, 0.55), "jersey": (1.0, 0.99, 0.009, 0.0, 0.0),
       "uniform": (0.9, 0.975, 0.003, 0.01, 0.5), "sando": (0.65, 0.95, 0.0, 0.0, 0.0),
       "floral": (1.0, 0.995, 0.011, 0.018, 0.6), "blouse": (1.0, 0.975, 0.003, 0.014, 0.5),
       "linen": (1.0, 0.995, 0.012, 0.016, 0.5), "layers": (1.0, 0.99, 0.006, 0.0, 0.0)}


def top(ctx, style):
    b = ctx.b
    female = bool(b.female)
    p = Garment("top_" + style, "shirt")
    loose = style in ("floral", "linen", "layers")
    tucked = style == "uniform"
    sleeveless = style in ("sando", "jersey")
    sleeve = {"floral": 5, "blouse": 3, "linen": 12, "layers": 10}.get(style, SLEEVE_RING)
    # "Pinoy aircon": the shirt rolled right up under the chest, belly bare.
    hem_row = {"uniform": 3, "rolled": 7, "shirtup": 6}.get(style, 2)
    if style == "layers":
        return layers(ctx)
    span, fall, ease, s_ease, s_droop = FIT[style]
    if female and style not in ("floral", "linen", "jersey"):
        # Cut for a woman: shaped to the bust and in at the waist rather than boxy.
        span, fall = min(span, 0.8), min(fall, 0.965)

    # Neckline: a crew neck sits round the base of the neck (torso row 16);
    # scooped, V and open-collared necks dip at the front: (depth in rows,
    # half-width in columns).
    depth, width = {"tee": (0, 1), "rolled": (0, 1), "shirtup": (0, 1), "polo": (1.5, 2.5), "uniform": (1.5, 2.5), "sando": (0, 1),
                    "jersey": (2.6, 3.6), "floral": (4.0, 3.2), "blouse": (2.6, 3.4), "linen": (5.0, 3.2)}[style]

    keep_sl = sleeveless_keep(ctx, style) if sleeveless else None

    def ok(ids):
        r, sc = ctx.row[ids], np.abs(ctx.scol[ids])
        torso = is_torso(ctx, ids, hem_row, 17)
        if style == "shirtup":
            # The roll rests on the upper slope of the paunch at the front and
            # rises round the flanks: cut from the belly rows, so it follows the
            # belly targets.
            line = 5.6 + 2.4 * smooth(2.0, 9.0, sc) + 0.6 * smooth(10.0, 15.0, sc)
            torso = is_torso(ctx, ids, 0, 17) & (r >= line - 1e-6)
        if sleeveless:
            return torso & keep_sl[ids] & (r <= 16)
        neck = (r > 17 - depth * np.clip(1 - sc / width, 0, 1) ** 0.8 + 1e-6) & (ctx.P0[ids][:, 2] > 0)
        return (torso & ~neck) | arm_upto(ctx, ids, sleeve)
    fids = ctx.faces_where(ok)

    def thick(sv):
        r = ctx.row[sv]
        t = np.full(len(sv), 0.0042 if not loose else 0.006)
        tor = ctx.kind[sv] == "torso"
        if not tucked and style != "shirtup":
            # Clear of a waistband it hangs over.
            t[tor] = np.maximum(t[tor], 0.0175 * np.clip((6.5 - r[tor]) / 2.0, 0, 1))
        else:
            t[tor] = np.where(r[tor] <= 4, 0.0032, t[tor])
        return t

    def smoothing(Lp, loops, P0):
        # The neckline and armholes are cut from the grid: smooth them into curves.
        top_y = max(P0[L][:, 1].mean() for L in loops)
        if Lp[:, 1].mean() >= top_y - 1e-9:
            return 10
        if sleeveless and Lp[:, 1].mean() > ctx.b.hip_y + 0.2:
            return 6
        return 2
    shell = Shell(p, ctx, fids, thick, smooth_boundary=smoothing)
    p.covers = set(shell.inner_faces)
    p.shells = [shell]
    # Hang: from the shoulders and chest, spanning hollows; sleeves with room.
    ease_fn = (lambda r: ease + (0.005 if tucked and 5 <= r <= 6 else 0.0))
    # A tucked shirt is held in by the waistband: it drapes only above it.
    if style != "shirtup":
        torso_drape(p, shell, ctx, span=span, fall=fall, ease=ease_fn, fall_rows=11, min_row=5 if tucked else 0)
    # (Shoved up over a paunch the cloth lies on the skin: nothing hangs to bridge.)
    if not sleeveless:
        sleeve_drape(p, shell, ctx, sleeve, ease=s_ease, droop=s_droop, bell=0.3 if style != "blouse" else 0.8)
    garment_folds(p, shell, ctx, style)
    p.refresh(ctx)
    loops = shell.loops
    lowest = min(loops, key=lambda L: p._P0[L][:, 1].mean())
    highest = max(loops, key=lambda L: p._P0[L][:, 1].mean())
    side_loops = [L for L in loops if L is not lowest and L is not highest]
    par = shell.parent
    edges = {}
    # Bottom hem.
    if style == "rolled":
        rolled_band(p, lowest, par)
    elif style == "shirtup":
        # A thick, bunched roll of cloth sitting under the pecs.
        rolled_band(p, lowest, par, r=0.0085, bunch=0.22, flat=0.55)
    elif tucked:
        hem(p, lowest, par, depth=0.004)
    else:
        drop = 0.04 if not loose else 0.055
        r1 = hang(p, lowest, par, drop * 0.5, 0.0015)
        r2 = hang(p, r1, par, drop * 0.5, 0.0008)
        edges["hem"] = r2
        hem(p, r2, par, depth=0.008, lip=0.0018, tuck=0.003)
    # Sleeve or armhole edges.
    for L in side_loops:
        if style == "linen":
            # Rolled three-quarter sleeves: a fat cuff.
            c = flare_out(p, L, par, 0.004, 0.004)
            c = flare_out(p, c, par, 0.012, 0.0035)
            c = flare_out(p, c, par, 0.012, -0.002)
            hem(p, c, par, depth=0.006)
        elif style == "blouse":
            c = flare_out(p, L, par, 0.01, 0.004)
            hem(p, c, par, depth=0.008, lip=0.0015)
        elif sleeveless:
            # Bound armholes: a narrow binding rolled over the edge.
            taubin_loop(p, L, iters=4)
            c = band(p, L, par, 0.006, 0.0016, mat="shirt2" if style == "jersey" else None, tangent=True)
            hem(p, c, par, depth=0.006, lip=0.0016, mat="shirt2" if style == "jersey" else None)
        else:
            c = flare_out(p, L, par, 0.008, 0.0015)
            edges.setdefault("sleeve", []).append(c)
            hem(p, c, par, depth=0.007, lip=0.0018, tuck=0.003)
    # Neckline.
    taubin_loop(p, highest, iters=6)
    p.refresh(ctx)
    edges["neck_base"] = list(highest)
    if style in ("polo", "uniform", "blouse", "floral", "linen"):
        gap = {"polo": 0.012, "uniform": 0.01, "blouse": 0.014, "floral": 0.04, "linen": 0.05}[style]
        rings = collar(p, highest, ctx, stand=0.024 if style != "floral" else 0.016, fall=0.036, gap=gap,
                       mat="shirt2" if style == "blouse" else None)
        edges["collar"] = rings[-1]
        # The neckline itself is hemmed under the collar.
        hem(p, highest, par, depth=0.004)
    else:
        # A ribbed band: it rises off the neckline and stands a little proud.
        trim = "shirt2" if style == "jersey" else None
        rib = band(p, highest, par, 0.006, 0.0022, mat=trim, tangent=sleeveless)
        rib = band(p, rib, par, 0.010 if style != "sando" else 0.006, 0.0008, mat=trim)
        edges["neck"] = rib
        hem(p, rib, par, depth=0.006, lip=0.0016, mat=trim)
    p.refresh(ctx)
    cached(p)
    p.edges = edges
    out = [p]
    front = list(shell.ids)
    if style in ("polo", "uniform"):
        ys = b.neck_y - 0.075 - np.arange(3 if style == "polo" else 6) * (0.045 if style == "polo" else 0.065)
        out.append(buttons(ctx, p, front, ys))
    if style == "jersey":
        out.append(jersey_number(ctx, p, shell))
    if style == "floral":
        out.append(flowers(ctx, p, shell))
    import clothfx
    clothfx.top_detail(ctx, p, shell, style)
    return out


def rolled_band(p, loop, par, r=0.0085, bunch=0.0, flat=1.0):
    """A shirt rolled up over the belly: the edge rolls outward and up into a
    fat tube of cloth round the chest. `bunch` swells and pinches the tube
    round the body (cloth gathered unevenly as it was shoved up); `flat` < 1
    presses the tube flat onto the body (a band lying on it, not standing off)."""
    orig = [par.get(v, [v]) for v in loop]

    def ring(theta):
        def fn(frame, P, Nn, loop_, _away, src=list(loop), theta=theta):
            q = P[src]
            n = Nn[src]
            away = unit(q - np.array([P[o].mean(0) for o in orig]))
            away = unit(away - n * np.einsum("ij,ij->i", away, n)[:, None])
            rr = np.full(len(q), r)
            if bunch:
                ang = np.arctan2(q[:, 0], q[:, 2])
                rr = r * (1 + bunch * (0.6 * np.sin(5 * ang + 0.7) + 0.4 * np.sin(11 * ang + 2.1)))
            rr = rr[:, None]
            rn, ra = rr * flat, rr * (2.0 - flat)
            c = q + n * rn
            pt = c - np.cos(theta) * n * rn + np.sin(theta) * away * ra
            nn = unit(-np.cos(theta) * n / rn + np.sin(theta) * away / ra)
            return pt, nn
        return fn
    cur = loop
    held = list(loop)
    for th in np.radians([60, 120, 180, 240, 300]):
        cur = extend(p, cur, par, ring(th))
        held += cur
    MK.hold(p, held)
    hem(p, cur, par, depth=0.004, tuck=0.002)


def layers(ctx):
    """A fitted tank under an open long-sleeved overshirt (shirt2)."""
    tank = top(ctx, "sando")[0]
    tank.name = "top_layers"
    over = Garment("top_layers#over", "shirt2")

    def ok(ids):
        r, sc = ctx.row[ids], np.abs(ctx.scol[ids])
        t = is_torso(ctx, ids, 2, 17) & ~(sc <= 1.6) & ~((r >= 13) & (sc <= 3.6))
        return t | arm_upto(ctx, ids, 11)
    fids = ctx.faces_where(ok)

    def thick(sv):
        # Always outside the tank, which stands off over the waistband.
        r = ctx.row[sv]
        t = np.full(len(sv), 0.0135) + 0.02 * np.clip((6 - r) / 3, 0, 1) * (ctx.kind[sv] == "torso")
        arm = ctx.kind[sv] == "arm"
        t[arm] = 0.011 + 0.004 * ctx.row[sv][arm] / 11
        return t
    sh = Shell(over, ctx, fids, thick, smooth_boundary=2)
    drape(over, sh, ctx, rows_max=9)
    over.refresh(ctx)
    par = sh.parent
    lowest = min(sh.loops, key=lambda L: over._P0[L][:, 1].mean())
    for L in sh.loops:
        if L is lowest:
            c = hang(over, L, par, 0.025, 0.003)
            c = hang(over, c, par, 0.025, 0.001)
        else:
            c = flare_out(over, L, par, 0.006, 0.002)
        hem(over, c, par, depth=0.006)
    # The overshirt is its own piece drawn with the tank (both named top_layers*).
    over.name = "top_layers"
    merged = merge_parts("top_layers", [tank, over])
    merged.covers = tank.covers | over.covers
    return [merged]


def merge_parts(name, parts):
    """One part from several (their stages re-indexed)."""
    m = Garment(name, parts[0].default_mat)
    for p in parts:
        off = m.n

        def stage(frame, P, Nn, p=p):
            V = p.eval(frame)
            return V, np.zeros_like(V)
        m.block(p.n, stage, list(zip(p.bind_idx, p.bind_w)))
        for f, mat in zip(p.faces, p.mats):
            m.faces.append([v + off for v in f])
            m.mats.append(mat)
        MK.hold(m, [v + off for v in getattr(p, "held", ())])
    return m


def jersey_number(ctx, p, shell):
    """'23' front and back as raised patches in shirt2, laid on the jersey."""
    ni = Part(p.name + "#noink", "shirt2")
    b = ctx.b
    SEG = {"2": [((0, 2), (1, 2)), ((1, 2), (1, 1)), ((1, 1), (0, 1)), ((0, 1), (0, 0)), ((0, 0), (1, 0))],
           "3": [((0, 2), (1, 2)), ((1, 2), (1, 0)), ((0.15, 1), (1, 1)), ((0, 0), (1, 0))]}
    w, h, stroke = 0.042, 0.058, 0.013
    P0 = p.eval(ctx.base)
    ids = np.array(shell.ids)
    for side, cy in ((1, b.neck_y - 0.26), (-1, b.neck_y - 0.21)):
        for i, ch in enumerate("23"):
            ox = (i - 0.5) * (w + 0.02) * side
            for (a, c) in SEG[ch]:
                pts = []
                for t in np.linspace(0, 1, 6):
                    x = ox + ((a[0] + (c[0] - a[0]) * t) - 0.5) * w * side
                    y = cy + ((a[1] + (c[1] - a[1]) * t) - 1) * h / 2
                    pts.append((x, y))
                strip_on(ni, p, P0, ids, pts, stroke, side, ctx=ctx)
    return ni


def strip_on(ni, p, P0, ids, pts, width, side, lift=0.0022, ctx=None):
    """A flat strip of quads following 2D points (x, y) on the front (side 1)
    or back (-1) of a garment. Each point is fixed on the skin (barycentric on
    a skin triangle) and stands off it by the garment's thickness there."""
    anchors = []
    q = P0[ids]
    for x, y in pts:
        # The skin point under (x, y), and the garment's distance above it.
        P = ctx.P0
        ok = np.isin(ctx.kind, ["torso", "top"]) & (P[:, 2] * side > 0)
        d = (P[:, 0] - x) ** 2 + (P[:, 1] - y) ** 2
        d[~ok] = 1e9
        v = int(np.argmin(d))
        guess = np.array([x, y, P[v, 2]])
        a = MK.Anchor(ctx, guess, 0.0, kinds=["torso", "top"])
        base, n = a.at(ctx.base)
        dg = np.linalg.norm(q - base, axis=1)
        g = q[np.argmin(dg)]
        a.off = max((g - base) @ n, 0.004) + lift
        anchors.append(a)
    n = len(anchors)

    def place(frame, P, Nn, anchors=anchors):
        out, dirs = [], []
        for a in anchors:
            pt, nn = a.at(frame)
            out.append(pt)
            dirs.append(nn)
        out = np.array(out)
        dirs = np.array(dirs)
        tang = np.gradient(out, axis=0)
        perp = unit(np.cross(tang, dirs))
        V = np.vstack([out + perp * width / 2, out - perp * width / 2])
        return V, np.vstack([dirs, dirs])
    bind = [(list(a.idx), list(a.w)) for a in anchors] * 2
    base = ni.block(2 * n, place, bind)
    F = []
    for i in range(n - 1):
        F.append([base[i], base[i + 1], base[n + i + 1], base[n + i]])
    a0 = len(ni.faces)
    ni.add_faces(F)
    # Face away from the body.
    Pq = ni.eval(ctx.base)
    f = ni.faces[a0]
    qq = Pq[f]
    if np.cross(qq[2] - qq[0], qq[3] - qq[1]) @ anchors[0].at(ctx.base)[1] < 0:
        for i in range(a0, len(ni.faces)):
            ni.faces[i] = ni.faces[i][::-1]


def flowers(ctx, p, shell):
    """Hibiscus prints on a floral shirt: small five-petal patches (accent)."""
    ni = Part(p.name + "#noink", "accent")
    P0 = p.eval(ctx.base)
    ids = np.array(shell.ids)
    rng = np.random.default_rng(4)
    picks = []
    for _ in range(400):
        v = int(rng.choice(ids))
        if all(np.linalg.norm(P0[v] - P0[w]) > 0.075 for w in picks):
            picks.append(v)
        if len(picks) >= 26:
            break
    for v in picks:
        petal_patch(ni, p, v, 0.022, rng.uniform(0, 6.28))
    return ni


def petal_patch(ni, p, v, size, rot, petals=5):
    """A flat flower lying on the garment at vertex v."""
    m = 2 * petals * 2
    ang = np.linspace(0, 2 * np.pi, m, endpoint=False) + rot
    rad = size * (0.55 + 0.45 * np.abs(np.cos(ang * petals / 2)))
    nbr = None

    def place(frame, P, Nn, v=v, p=p):
        G = p._cache_eval(frame)
        GN = p._normals_cache(frame)
        c, n = G[v], GN[v]
        up = unit(np.array([0.0, 1.0, 0.0]) - n * n[1])
        sd = np.cross(up, n)
        ring = c + n * 0.0014 + (np.cos(ang)[:, None] * sd + np.sin(ang)[:, None] * up) * rad[:, None]
        return np.vstack([c + n * 0.0016, ring]), np.tile(n, (m + 1, 1))
    ids = ni.block(m + 1, place, [(p.bind_idx[v], p.bind_w[v])] * (m + 1))
    F = [[ids[0], ids[1 + i], ids[1 + (i + 1) % m]] for i in range(m)]
    ni.add_faces(F)


# --- Bottoms -----------------------------------------------------------------------------

def leg_drape(part, shell, ctx, last, ease, span=1.0, taper=0.04, taper_from=8, inner=0.4):
    """Trouser legs hanging from the hips and seat instead of following the
    leg: down each of the leg's 20 columns the cloth runs straight between
    the points it rests on (an upper hull of radius against the distance
    down the leg: from the seat to the back of the knee, from the knee to
    the ankle), below `taper_from` narrowing at most `taper` metres per metre
    (a straight leg), each ring rounded out (a hull round the leg's axis),
    plus `ease(ring)` of room, less on the inside of the leg (`inner`) where
    the two legs meet. On the frame's own positions, so it follows every
    body target."""
    jj = np.arange(BM.LEG_SIDES)
    psi = np.radians(144.0 - 18.0 * jj)
    out_w = inner + (1 - inner) * (0.5 + 0.5 * np.cos(psi))
    # Where the thighs meet the cloth is pressed between them: no spanning there.
    span_j = span * smooth(0.25, 0.65, 0.5 + 0.5 * np.cos(psi))
    for s in (1, -1):
        rings = []
        for i in range(1, last + 1):
            R = ctx.leg_rings[s][i]
            if not all(v in shell.loc for v in R):
                break
            rings.append((i, np.array([int(shell.ids[shell.loc[v]]) for v in R])))
        if len(rings) < 2:
            continue
        idx = [i for i, _g in rings]
        ids = np.concatenate([g for _i, g in rings])
        e_ring = np.array([ease(i) for i in idx])
        skin = [ctx.leg_rings[s][i] for i in range(0, min(idx[-1] + 2, len(ctx.leg_rings[s])))]

        def stage(frame, P, Nn, rings=rings, idx=idx, skin=skin, e_ring=e_ring, ids=ids, span_j=span_j, s=s):
            C = np.array([frame.S[r].mean(0) for r in skin])
            n = len(rings)
            X = P[ids].reshape(n, -1, 3)
            m = X.shape[1]
            cs, axs, E1, E2 = [], [], [], []
            Rr = np.zeros((n, m))
            U = np.zeros((n, m, 2))
            AL = np.zeros((n, m))
            for k, i in enumerate(idx):
                c = C[i]
                a = unit(C[min(i + 1, len(C) - 1)] - C[i - 1])
                e1 = unit(np.cross(a, [0.0, 0.0, 1.0]))
                e2 = np.cross(a, e1)
                d = X[k] - c
                AL[k] = d @ a
                Q = np.stack([d @ e1, d @ e2], 1)
                rh = MK.hull_radii(Q, np.zeros(2))
                r0 = np.linalg.norm(Q, axis=1)
                U[k] = Q / np.maximum(r0, 1e-9)[:, None]
                Rr[k] = r0 + span_j[:m] * (rh - r0)
                cs.append(c)
                axs.append(a)
                E1.append(e1)
                E2.append(e2)
            T = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(np.array(cs), axis=0), axis=1))])
            for j in range(m):
                uh = MK.upper_hull_1d(T, Rr[:, j])
                Rr[:, j] = Rr[:, j] + span_j[j] * (uh - Rr[:, j])
                for k in range(1, n):
                    if idx[k] > taper_from:
                        Rr[k, j] = max(Rr[k, j], Rr[k - 1, j] - taper * (T[k] - T[k - 1]))
            Rr = Rr + e_ring[:, None] * out_w[None, :m]
            out = []
            for k in range(n):
                Y = cs[k] + np.outer(AL[k], axs[k]) + (U[k, :, :1] * E1[k] + U[k, :, 1:] * E2[k]) * Rr[k][:, None]
                out.append(Y)
            Y = np.vstack(out)
            # The two legs never cross the middle.
            Y[:, 0] = s * np.maximum(s * Y[:, 0], 0.003)
            return keep_clear(shell, ids, Y, frame), Nn[ids]
        MK.inplace(part, ids, stage)


def break_hem(part, loop, par, ctx, rings=3, drop=(0.008, 0.032), stack=0.003):
    """Trousers breaking over the shoe: the leg continues below the ankle in
    a few rings, short at the front where the cloth rests on the instep and
    longer at the back, each ring alternately bellied out and drawn in, so
    the cloth stacks in soft horizontal folds."""
    cur = list(loop)
    for m in range(rings):
        out = stack if m % 2 == 0 else -0.4 * stack

        def fn(frame, P, Nn, loop_, away, out=out, m=m):
            q = P[loop_]
            c = q.mean(0)
            rad = q - c
            rad[:, 1] = 0
            fwd = unit(rad)[:, 2]
            dy = drop[0] + (drop[1] - drop[0]) * (0.5 - 0.5 * fwd)
            q2 = q.copy()
            q2[:, 1] -= dy / rings
            q2 += unit(rad) * (out + 0.0015)
            return q2, Nn[loop_]
        cur = extend(part, cur, par, fn)
    return cur


def bottom(ctx, style):
    b = ctx.b
    p = Garment("bottom_" + style, "pants")
    if style in ("skirt", "long_skirt"):
        return skirt(ctx, style)
    hem_ring = {"jeans": 17, "shorts": 6, "cargo": 8, "elephant": 17}[style]
    top_row = 3

    def ok(ids):
        t = is_torso(ctx, ids, 0, top_row) | (ctx.kind[ids] == "crotch")
        return t | leg_upto(ctx, ids, hem_ring)
    fids = ctx.faces_where(ok)

    def thick(sv):
        r = ctx.row[sv]
        k = ctx.kind[sv]
        t = np.full(len(sv), 0.0045)
        tor = k == "torso"
        t[tor & (r >= 2)] = 0.0065
        if style == "elephant":
            leg = k == "leg"
            f = np.clip(r / max(hem_ring, 1), 0, 1)
            outward = np.clip(0.5 + 0.5 * ctx.N0[sv][:, 0] * ctx.side[sv], 0, 1)
            t[leg] = 0.012 + 0.04 * smooth(0.0, 0.5, f[leg]) * (1 - 0.75 * smooth(0.82, 1.0, f[leg]))
            t[leg] = 0.007 + (t[leg] - 0.007) * (0.35 + 0.65 * outward[leg])
        return t
    shell = Shell(p, ctx, fids, thick, smooth_boundary=1)
    p.covers = set(shell.inner_faces)
    p.shells = [shell]
    # How each leg hangs: room by leg ring (thigh 1-6, knee 7-9, shin 10-17).
    if style == "jeans" and b.female:
        ease = lambda i: 0.003 + 0.003 * smooth(1, 7, i) + 0.002 * smooth(10, 17, i)
        leg_drape(p, shell, ctx, hem_ring, ease, taper=0.085, taper_from=8)
    elif style == "jeans":
        ease = lambda i: 0.004 + 0.004 * smooth(1, 7, i) + 0.003 * smooth(10, 17, i)
        leg_drape(p, shell, ctx, hem_ring, ease, taper=0.065, taper_from=8)
    elif style == "shorts":
        ease = lambda i: 0.005 + 0.016 * smooth(1, hem_ring, i) ** 1.3
        leg_drape(p, shell, ctx, hem_ring, ease, taper=0.0, taper_from=1, inner=0.15)
    elif style == "cargo":
        ease = lambda i: 0.008 + 0.02 * smooth(1, hem_ring, i) ** 1.2
        leg_drape(p, shell, ctx, hem_ring, ease, taper=0.0, taper_from=1, inner=0.15)
    elif style == "elephant":
        leg_drape(p, shell, ctx, hem_ring, lambda i: 0.004, taper=0.0, taper_from=99, span=0.7)
    p.refresh(ctx)
    par = shell.parent
    loops = shell.loops
    waist = max(loops, key=lambda L: p._P0[L][:, 1].mean())
    edges = {"waist_base": list(waist)}
    # Waistband: stands proud of the body, 3.5 cm of doubled cloth, turned in at the top.
    w1 = flare_out(p, waist, par, 0.002, 0.003)
    w2 = flare_out(p, w1, par, 0.032 if style != "elephant" else 0.02, 0.0012)
    edges["waist_top"] = w2
    edges["waist_band"] = w1
    hem(p, w2, par, depth=0.008, tuck=0.006, lip=0.0015)
    edges["hems"] = []
    for L in loops:
        if L is waist:
            continue
        if style == "jeans":
            c = break_hem(p, L, par, ctx)
            edges["hems"].append(c)
            hem(p, c, par, depth=0.007, lip=0.0015, tuck=0.004)
        elif style == "elephant":
            c = flare_out(p, L, par, 0.012, -0.002)
            hem(p, c, par, depth=0.008)
        else:
            # A turned-up hem standing off the thigh.
            c = flare_out(p, L, par, 0.008, 0.0015)
            edges["hems"].append(c)
            hem(p, c, par, depth=0.008, lip=0.0022, tuck=0.004)
    p.refresh(ctx)
    cached(p)
    p.edges = edges
    out = [p]
    if style in ("jeans", "shorts", "cargo"):
        out.append(belt_loops(ctx, p, edges))
    if style == "cargo":
        out.append(cargo_pockets(ctx, p, shell))
    if style == "elephant":
        out.append(elephant_print(ctx, p, shell))
    import clothfx
    clothfx.bottom_detail(ctx, p, shell, style)
    return out


def belt_loops(ctx, p, edges):
    """Belt loops round the waistband and the fly button (unlined companions)."""
    ni = Part(p.name + "#noink", "pants")
    band_lo = list(edges["waist_band"])
    band_hi = list(edges["waist_top"])
    P0 = p._P0
    lo = P0[band_lo]
    # Loops at these angles round the waist (0 front, + to the left).
    for ang in (0.42, 1.3, 2.55, np.pi, -2.55, -1.3, -0.42):
        az = np.arctan2(lo[:, 0], lo[:, 2] - lo[:, 2].mean() * 0 - BM.axis_z(ctx.b, lo[:, 1]))
        k = int(np.argmin(np.abs(np.angle(np.exp(1j * (az - ang))))))
        g_lo, g_hi = band_lo[k], band_hi[k]
        nb = band_lo[(k + 1) % len(band_lo)]

        def place(frame, P, Nn, g_lo=g_lo, g_hi=g_hi, nb=nb, p=p):
            G = p._cache_eval(frame)
            GN = p._normals_cache(frame)
            a, c = G[g_lo], G[g_hi]
            n = GN[g_lo]
            up = unit(c - a)
            sd = unit(np.cross(up, n))
            w = 0.0055
            a2 = a - up * 0.006
            c2 = c + up * 0.002
            V = [a2 - sd * w + n * 0.0012, a2 + sd * w + n * 0.0012, c2 + sd * w + n * 0.0012, c2 - sd * w + n * 0.0012,
                 a2 - sd * w + n * 0.0035, a2 + sd * w + n * 0.0035, c2 + sd * w + n * 0.0035, c2 - sd * w + n * 0.0035]
            return np.array(V), np.tile(n, (8, 1))
        ids = ni.block(8, place, [(p.bind_idx[g_lo], p.bind_w[g_lo])] * 8)
        o = ids[0]
        F = [[4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
        ni.add_faces([[o + v for v in f] for f in F])
        _wind_like(ni, p, ctx, len(ni.faces) - 5, len(ni.faces))
    # The waistband button at the front.
    Vs, Fs = MK.ellipsoid_mesh(4, 8)
    az = np.arctan2(lo[:, 0], lo[:, 2] - BM.axis_z(ctx.b, lo[:, 1]))
    k = int(np.argmin(np.abs(az)))
    g_lo, g_hi = band_lo[k], band_hi[k]

    def place_b(frame, P, Nn, g_lo=g_lo, g_hi=g_hi, p=p):
        G = p._cache_eval(frame)
        GN = p._normals_cache(frame)
        c = (G[g_lo] + G[g_hi]) / 2
        n = GN[g_lo]
        up = unit(G[g_hi] - G[g_lo])
        sd = np.cross(up, n)
        V = c + n * 0.0025 + Vs[:, 0:1] * sd * 0.0075 + Vs[:, 2:3] * up * 0.0075 + Vs[:, 1:2] * n * 0.0025
        return V, np.tile(n, (len(V), 1))
    ids = ni.block(len(Vs), place_b, [(p.bind_idx[g_lo], p.bind_w[g_lo])] * len(Vs))
    ni.add_faces(MK.shift(Fs, ids[0]), "fixed_b8a26a_metal")
    return ni


def cargo_pockets(ctx, p, shell):
    """Bellows pockets on the outside of each thigh, over the side seam, with
    a buttoned flap overhanging the mouth (pants material, unlined). Placed
    by leg ring and column on the garment, so they ride every target."""
    ni = Part(p.name + "#noink", "pants")
    for s in (1, -1):
        rings = ctx.leg_rings[s]

        def gid(i, j):
            return int(shell.ids[shell.loc[int(rings[i][j % BM.LEG_SIDES])]])

        def sample(rf, cf):
            """Garment vertices and weights at a fractional (ring, column)."""
            i0, j0 = int(np.floor(rf)), int(np.floor(cf))
            fi, fj = rf - i0, cf - j0
            vs = [gid(i0, j0), gid(i0, j0 + 1), gid(i0 + 1, j0), gid(i0 + 1, j0 + 1)]
            ws = [(1 - fi) * (1 - fj), (1 - fi) * fj, fi * (1 - fj), fi * fj]
            return vs, ws

        def patch(r0, r1, c0, c1, nr, nc, off_fn):
            pts = [[sample(r, c) for c in np.linspace(c0, c1, nc)] for r in np.linspace(r0, r1, nr)]
            flat = [x for row in pts for x in row]
            offs = np.array([off_fn(a, b_, nr, nc) for a in range(nr) for b_ in range(nc)])
            V = np.array([x[0] for x in flat])
            W = np.array([x[1] for x in flat])

            def place(frame, P, Nn, V=V, W=W, offs=offs):
                G = p._cache_eval(frame)
                GN = p._normals_cache(frame)
                X = (G[V] * W[..., None]).sum(1)
                N = unit((GN[V] * W[..., None]).sum(1))
                return X + N * offs[:, None], N
            bind = [(p.bind_idx[v[int(np.argmax(w))]], p.bind_w[v[int(np.argmax(w))]]) for v, w in zip(V, W)]
            return ni.block(len(flat), place, bind)

        def grid_faces(ids, nr, nc):
            F = []
            for a in range(nr - 1):
                for b_ in range(nc - 1):
                    o = a * nc + b_
                    F.append([ids[o], ids[o + 1], ids[o + nc + 1], ids[o + nc]])
            return F

        def rim(ids_out, ids_in, nr, nc):
            per = [(0, b_) for b_ in range(nc)] + [(a, nc - 1) for a in range(1, nr)] + \
                  [(nr - 1, b_) for b_ in range(nc - 2, -1, -1)] + [(a, 0) for a in range(nr - 2, 0, -1)]
            idx = [a * nc + b_ for a, b_ in per]
            F = []
            for k in range(len(idx)):
                i0, i1 = idx[k], idx[(k + 1) % len(idx)]
                F.append([ids_out[i1], ids_out[i0], ids_in[i0], ids_in[i1]])
            return F
        nr, nc = 5, 5
        # The pocket: a box standing off the thigh, fuller in the middle (bellows).
        body = patch(3.2, 6.3, 5.6, 9.4, nr, nc,
                     lambda a, b_, nr, nc: 0.0055 + 0.003 * (0 < a < nr - 1 and 0 < b_ < nc - 1))
        base = patch(3.2, 6.3, 5.6, 9.4, nr, nc, lambda a, b_, nr, nc: 0.0006)
        a0 = len(ni.faces)
        ni.add_faces(grid_faces(body, nr, nc))
        ni.add_faces(rim(body, base, nr, nc))
        # The flap: over the pocket's mouth, wider than it, its free edge thickened.
        fr, fc = 3, 5
        top = patch(2.85, 3.75, 5.3, 9.7, fr, fc, lambda a, b_, nr, nc: 0.0105 + 0.001 * (a == 1))
        under = patch(2.85, 3.75, 5.3, 9.7, fr, fc, lambda a, b_, nr, nc: 0.0075 if a == nr - 1 else 0.0008)
        ni.add_faces(grid_faces(top, fr, fc))
        ni.add_faces(rim(top, under, fr, fc))
        _wind_like(ni, p, ctx, a0, len(ni.faces))
    return ni


def _wind_like(ni, p, ctx, a, b_):
    """Flip faces a..b of a companion if they face into the body."""
    P = None
    try:
        P = ni.eval(ctx.base)
    except Exception:
        return
    G = p._P0
    dots = []
    for f in ni.faces[a:b_]:
        q = P[f]
        n = np.cross(q[2] - q[0], q[-1] - q[1]) if len(f) == 4 else np.cross(q[1] - q[0], q[2] - q[0])
        c = q.mean(0)
        # Outward: away from the nearest body point.
        k = np.argmin(np.linalg.norm(ctx.P0 - c, axis=1))
        dots.append(n @ ctx.N0[k])
    if np.mean(np.array(dots) > 0) < 0.5:
        for i in range(a, b_):
            ni.faces[i] = ni.faces[i][::-1]


def elephant_print(ctx, p, shell):
    ni = Part(p.name + "#noink", "accent")
    P0 = p._P0
    ids = np.array(shell.ids)
    rng = np.random.default_rng(11)
    picks = []
    legs = [int(v) for v, sv in zip(shell.ids, shell.sv) if ctx.kind[sv] == "leg"]
    for _ in range(600):
        v = int(rng.choice(legs))
        if all(np.linalg.norm(P0[v] - P0[w]) > 0.07 for w in picks):
            picks.append(v)
        if len(picks) >= 30:
            break
    for v in picks:
        petal_patch(ni, p, v, 0.02, rng.uniform(0, 6.28), petals=3)
    return ni


def skirt(ctx, style):
    """A waistband and fitted hip yoke from the body's faces, then the skirt
    hanging from the hip: rings flaring down to the hem, kept clear of the
    thighs (and belly and seat) of whatever body it is on."""
    b = ctx.b
    p = Garment("bottom_" + style, "pants")
    long_ = style == "long_skirt"

    def ok(ids):
        return is_torso(ctx, ids, 0, 3) | (ctx.kind[ids] == "crotch") | leg_upto(ctx, ids, 1)
    fids = ctx.faces_where(ok)

    def thick(sv):
        r = ctx.row[sv]
        t = np.full(len(sv), 0.0045)
        t[(ctx.kind[sv] == "torso") & (r >= 2)] = 0.0075
        return t
    shell = Shell(p, ctx, fids, thick, smooth_boundary=0)
    p.covers = set(shell.inner_faces)
    p.shells = [shell]
    p.refresh(ctx)
    par = shell.parent
    loops = shell.loops
    waist = max(loops, key=lambda L: p._P0[L][:, 1].mean())
    edges = {"waist_base": list(waist)}
    w1 = flare_out(p, waist, par, 0.002, 0.003)
    w2 = flare_out(p, w1, par, 0.03, 0.0015)
    edges["waist_top"] = w2
    hem(p, w2, par, depth=0.006, tuck=0.006)
    for L in loops:
        if L is waist:
            continue
        c = flare_out(p, L, par, 0.004, 0.001)
        hem(p, c, par, depth=0.006)
    # The hanging part, from torso row 1 (below an untucked shirt's hem).
    top_ids = torso_shell_ids(shell, ctx, 1)
    n = len(top_ids)
    length = (b.hip_y - b.knee_y + 0.0) if not long_ else (b.hip_y - b.ankle_y - 0.07)
    levels = np.linspace(0, 1, 9 if long_ else 7)
    flare = 0.11 if not long_ else 0.075
    pleat = 0.009 if not long_ else 0.004
    body_ids = np.nonzero(np.isin(ctx.kind, ["leg", "torso", "crotch"]))[0]
    rings = []
    for li, lv in enumerate(levels):
        def fn(frame, P, Nn, lv=lv, top_ids=top_ids):
            T = P[top_ids]
            y0 = T[:, 1].mean()
            y = y0 - lv * length
            az = BM.axis_z(frame.b, y0) - 0.01
            ax = np.array([0.0, az])
            d = T[:, [0, 2]] - ax
            r0 = np.linalg.norm(d, axis=1)
            dirs = d / r0[:, None]
            r = r0 * (1 + 0.04 * smooth(0, 0.3, lv)) + flare * lv * length
            # Clearance: every body vertex near this height stays inside.
            S = frame.S[body_ids]
            band = np.abs(S[:, 1] - y) < 0.05
            if band.any():
                q = S[band][:, [0, 2]] - ax
                along = q @ dirs.T                     # (m, n)
                perp = np.abs(q @ np.stack([-dirs[:, 1], dirs[:, 0]], 1).T)
                need = np.where(perp < 0.035, along, 0).max(0) + 0.012
                # Smooth the requirement round the ring.
                need = np.maximum(need, (np.roll(need, 1) + np.roll(need, -1)) / 2 * 0.96)
                r = np.maximum(r, need)
            # Pleats: every other column stands out, the fold growing from the
            # stitched-down top into a full pleat by the hip.
            r = r + pleat * smooth(0.0, 0.35, lv) * (np.arange(n) % 2)
            V = np.stack([ax[0] + dirs[:, 0] * r, np.full(n, y), ax[1] + dirs[:, 1] * r], 1)
            # A gentle wave in the hem.
            V[:, 1] += 0.004 * lv * np.sin(np.arange(n) * 2 * np.pi * 5 / n)
            nn = np.stack([dirs[:, 0], np.zeros(n), dirs[:, 1]], 1)
            return V, nn
        bind = [(p.bind_idx[v], p.bind_w[v]) for v in top_ids]
        rings.append(list(p.block(n, fn, bind)))
    a0 = len(p.faces)
    for A_, B_ in zip(rings, rings[1:]):
        for i in range(n):
            p.add_faces([[A_[i], A_[(i + 1) % n], B_[(i + 1) % n], B_[i]]])
    p.refresh(ctx)
    fix_winding(p, ctx.base, (a0, len(p.faces)), lambda c: np.array([0.0, c[1], BM.axis_z(b, c[1])]))
    # Hem: the last ring rolls in.
    last = rings[-1]
    par2 = {v: [w] for v, w in zip(last, rings[-2])}
    # Orient the loop like a boundary of the faces above it.
    fl = p.faces[len(p.faces) - 1]
    loop = last if (fl[2], fl[3]) in zip(last, last[1:] + last[:1]) else last[::-1]
    hem(p, loop, par2, depth=0.016, tuck=0.004, lip=0.002)
    edges["hems"] = [loop]
    edges["pleats"] = [[r_[i] for r_ in rings] for i in range(1, n, 2)]
    p.refresh(ctx)
    cached(p)
    p.edges = edges
    import clothfx
    clothfx.skirt_detail(ctx, p, style)
    return [p]


# --- Footwear ----------------------------------------------------------------------------
#
# Shoes are built in each foot's own frame (the ankle, the foot's yaw, its
# size): x out to the side, y up from the ground, z forward from the ankle.
# A shoe's last (the shape the upper is made over: boxier than a foot, with
# room at the toe and a cupped heel) is derived per frame from that frame's
# foot (its width and height along its length), so every body and face
# target carries the shoe with it. Soles are lofted outlines of the last.

SOLE_RUBBER = "fixed_3a3632_plastic"
MIDSOLE = "fixed_efece6_plastic"


class FootLocal:
    """The local frame of foot s for a build b."""

    def __init__(self, b, s):
        self.s = s
        self.an = np.asarray(b.ankle[s], float)
        yaw = s * 0.1
        self.fwd = np.array([math.sin(yaw), 0.0, math.cos(yaw)])
        self.out = np.array([math.cos(yaw) * s, 0.0, -math.sin(yaw) * s])
        self.f = float(b.feet)
        self.h = 0.85 + 0.15 * self.f

    def local(self, P):
        d = np.atleast_2d(P) - self.an
        return np.stack([d @ self.out, np.atleast_2d(P)[:, 1], d @ self.fwd], 1)

    def world(self, L):
        L = np.atleast_2d(L)
        base = np.array([self.an[0], 0.0, self.an[2]])
        return base + np.outer(L[:, 0], self.out) + np.outer(L[:, 2], self.fwd) + np.outer(L[:, 1], [0.0, 1.0, 0.0])

    def dirs(self, D):
        """Directions from local to world."""
        D = np.atleast_2d(D)
        return np.outer(D[:, 0], self.out) + np.outer(D[:, 2], self.fwd) + np.outer(D[:, 1], [0.0, 1.0, 0.0])


class Last:
    """A shoe last for foot s on a frame: the foot's half-width and top along
    its length, plus room. `toe` and `heel` lengthen the shoe past the foot;
    `room` and `lift` are the clearance round the sides and over the top;
    `box` the toe box's least height."""

    def __init__(self, frame, s, room=0.006, lift=0.009, toe=0.02, heel=0.008, box=0.045, sole=(0.025, 0.019),
                 spring=0.0, bumper=0.0):
        fl = FootLocal(frame.b, s)
        F = fl.local(frame.S[frame.skin.feet[s]["ids"]])
        z0, z1 = F[:, 2].min(), F[:, 2].max()
        self.z0, self.z1, self.toe, self.heel = z0, z1, toe, heel
        # The foot's outline and height along the shoe's (stretched) length:
        # the toe and heel ends as blunt as the foot's.
        Z = self.stretch(F[:, 2])
        zs = np.linspace(Z.min(), Z.max(), 16)
        half = max(0.011, (zs[-1] - zs[0]) / 15 * 0.75)
        hw, top = [], []
        for z in zs:
            m = np.abs(Z - z) < half
            hw.append(np.abs(F[m, 0]).max() if m.any() else 0.02)
            top.append(F[m, 1].max() if m.any() else 0.03)
        hw, top = np.array(hw), np.array(top)
        hw[1:-1] = np.maximum(hw[1:-1], (hw[:-2] + hw[2:]) / 2)
        self.fl, self.zs, self.hw, self.top = fl, zs, hw, top
        self.room, self.lift, self.toe, self.heel, self.box = room, lift, toe, heel, box * fl.h
        self.sole = (sole[0] * fl.h, sole[1] * fl.h)
        self.spring_h = spring
        self.bumper = bumper

    def stretch(self, z):
        """Foot length to shoe length: the toe and heel ends pushed out."""
        return z + self.toe * smooth(self.z1 - 0.07, self.z1, z) - self.heel * smooth(self.z0 + 0.035, self.z0, z)

    def back(self):
        return self.z0 - self.heel

    def front(self):
        return self.z1 + self.toe

    def width(self, z, extra=0.0):
        """Half-width of the last at (shoe) z: the foot's plus room, rounded
        off past its ends."""
        w = np.interp(z, self.zs, self.hw) + self.room + extra
        r = self.room + extra + 0.012
        t_front = np.clip((z - (self.zs[-1] - 0.012)) / r, 0, 1)
        t_back = np.clip(((self.zs[0] + 0.012) - z) / r, 0, 1)
        return w * np.sqrt(np.clip(1 - t_front ** 2.0, 0, 1)) * np.sqrt(np.clip(1 - t_back ** 2.0, 0, 1)) + 1e-4

    def ends(self, extra=0.0):
        """The outline's back and front at a pad of `extra`."""
        r = self.room + extra + 0.012
        return self.zs[0] + 0.012 - r, self.zs[-1] - 0.012 + r

    def height(self, z):
        h = np.interp(z, self.zs, self.top) + self.lift
        toe_box = self.box * (1 - 0.35 * smooth(self.z1 - 0.02, self.front(), z))
        return np.maximum(h, np.where(z > self.z1 - 0.09, toe_box, 0.0))

    def spring(self, z):
        """Toe spring: the forefoot of the sole curving up off the ground."""
        return self.spring_h * smooth(self.zs[-1] - 0.004, self.front() + 0.01, z) ** 1.5

    def rim(self, z):
        """Where the upper meets the sole: its top edge, wrapping up round the
        toe (a cupsole's bumper) and the heel."""
        return self.sole_top(z) + self.bumper * (smooth(self.front() - 0.05, self.front(), z) +
                                                 0.6 * smooth(self.back() + 0.04, self.back(), z))

    def sole_top(self, z):
        return np.interp(z, [self.back(), 0.0, 0.09, self.front()], [self.sole[0], self.sole[0] * 0.95, self.sole[1],
                                                                         self.sole[1] * 1.05]) + self.spring(z)

    def shape(self, L, p=2.3):
        """Points (local) pushed out onto the last where they lie inside it."""
        L = L.copy()
        z = self.stretch(L[:, 2])
        L[:, 2] = z
        W = self.width(z)
        Sy = self.rim(z) - 0.004
        Ht = self.height(z)
        rx = L[:, 0] / W
        ry = (L[:, 1] - Sy) / np.maximum(Ht - Sy, 0.01)
        rho = (np.abs(rx) ** p + np.clip(ry, 0, None) ** p) ** (1 / p)
        k = np.where(rho < 1, 1 / np.maximum(rho, 0.3), 1.0)
        L[:, 0] *= k
        L[:, 1] = np.where(ry > 0, Sy + (L[:, 1] - Sy) * k, L[:, 1])
        # Below the rim the upper is inside the sole.
        L[:, 0] *= 1 - 0.1 * smooth(0.0, -0.3, ry)
        # The toe spring lifts the whole forefoot, less toward the top of the toe box.
        L[:, 1] += self.spring(z) * (1 - 0.5 * np.clip(ry, 0, 1))
        return L

    def outline(self, n, extra=0.0, sq=0.8):
        """The last's outline at its base: n local (x, z) points round, from the toe."""
        a = np.linspace(0, 2 * np.pi, n, endpoint=False)
        zb, zf = self.ends(extra)
        zm, lz = (zb + zf) / 2, (zf - zb) / 2
        c = np.cos(a)
        z = zm + lz * np.sign(c) * np.abs(c) ** sq
        sn = np.sin(a)
        x = self.width(np.clip(z, zb + 1e-4, zf - 1e-4), extra) * np.sign(sn) * np.abs(sn) ** 0.15
        # Never pinch: the outline's width at its very ends comes from the ring.
        return np.stack([x, z], 1)


# Vertices round a sole's outline: its stacked rings are kept whole when the
# shoe is decimated (people.py), so they are laid this sparsely to begin with.
SOLE_SIDES = 12


def sole_unit(part, ctx, s, levels, n=32, mats=None, bottom_mat=SOLE_RUBBER, top_cap=False, spring=0.01,
              last_kw=None):
    """A sole under foot s lofted from the last's outline: `levels` are
    (height (m, or 'top' for the last's sole height plus an offset), outward
    pad, material) from the ground up. Toe spring lifts the forefoot's
    underside. Returns the ring ids."""
    last_kw = last_kw or {}
    fd = ctx.skin.feet[s]
    bind = [([int(fd["ids"][0])], [1.0])]
    rings = []
    for li, (lev, pad, _mat) in enumerate(levels):
        def fn(frame, P, Nn, lev=lev, pad=pad, li=li):
            last = Last(frame, s, **last_kw)
            O = last.outline(n, pad)
            x, z = O[:, 0], O[:, 1]
            if isinstance(lev, tuple):
                # A cupsole wraps up round the toe (the bumper) and the heel.
                y = last.rim(z) + lev[1]
            else:
                y = np.full(n, lev * last.fl.h)
            if not isinstance(lev, tuple):
                y = y + last.spring(z) * (0.8 + 0.2 * (li == 0))
            # The outsole's edge is bevelled in, not lifted (the foot's sole is on the ground).
            if li == 0:
                x = x * 0.97
            L = np.stack([x, y, z], 1)
            V = last.fl.world(L)
            return V, np.zeros_like(V)
        rings.append(part.block(n, fn, bind * n))
    MK.hold(part, [int(v) for r in rings for v in r])
    F = []
    for li in range(len(rings) - 1):
        mat = levels[li][2]
        for i in range(n):
            j = (i + 1) % n
            a, b_ = rings[li], rings[li + 1]
            F.append(([a[i], a[j], b_[j], b_[i]], mat))
    # The tread: a fan under the bottom ring.
    def centre(frame, P, Nn):
        last = Last(frame, s, **last_kw)
        zc = (last.back() + last.front()) / 2
        return last.fl.world(np.array([[0.0, 0.002, zc]])), np.array([[0.0, -1.0, 0.0]])
    c = part.block(1, centre, bind)
    for i in range(n):
        j = (i + 1) % n
        F.append(([c[0], rings[0][j], rings[0][i]], bottom_mat))
    if top_cap:
        def centre_t(frame, P, Nn, lev=levels[-1][0]):
            last = Last(frame, s, **last_kw)
            zc = (last.back() + last.front()) / 2
            y = last.sole_top(zc) + lev[1] if isinstance(lev, tuple) else lev * last.fl.h
            return last.fl.world(np.array([[0.0, y - 0.001, zc]])), np.array([[0.0, 1.0, 0.0]])
        ct = part.block(1, centre_t, bind)
        for i in range(n):
            j = (i + 1) % n
            F.append(([ct[0], rings[-1][i], rings[-1][j]], levels[-1][2]))
    a0 = len(part.faces)
    for f, mat in F:
        part.add_faces([f], mat)
    # Wind outward (the fan's centre is below, the side rings round the outline's middle).
    P = part.eval(ctx.base)
    out_ok = 0
    for f in part.faces[a0:a0 + n]:
        q = P[f]
        nrm = np.cross(q[2] - q[0], q[3] - q[1])
        cen = q.mean(0)
        mid = P[c[0]]
        d = cen - mid
        d[1] = 0
        out_ok += np.sign(nrm @ d)
    if out_ok < 0:
        for i in range(a0, len(part.faces)):
            part.faces[i] = part.faces[i][::-1]
    return rings


def last_stage(part, shell, ctx, ids_by_side, last_kw=None, frac=0.6):
    """Re-place a shoe upper's shell vertices on the last (per frame)."""
    last_kw = last_kw or {}
    for s, ids in ids_by_side.items():
        ids = np.asarray(ids)

        def stage(frame, P, Nn, s=s, ids=ids):
            last = Last(frame, s, **last_kw)
            L = last.fl.local(P[ids])
            L = last.shape(L)
            X = last.fl.world(L)
            return keep_clear(shell, ids, X, frame, frac), Nn[ids]
        MK.inplace(part, ids, stage)


def collar_height(z, h):
    """A low-top's collar line (local): under the ankle bones at the sides,
    up at the heel and at the throat."""
    return (0.06 + 0.012 * smooth(-0.01, -0.05, z) + 0.03 * smooth(0.0, 0.035, z)) * h


def collar_line(part, loop, ctx, shell=None):
    """Even out a shoe opening's edge onto its designed collar line (per frame)."""
    loop = np.asarray(loop)
    sides = np.array([1 if ctx_side_of(part, v, ctx) > 0 else -1 for v in loop])

    def stage(frame, P, Nn):
        X = P[loop].copy()
        for s in (1, -1):
            m = sides == s
            fl = FootLocal(frame.b, s)
            L = fl.local(X[m])
            target = collar_height(L[:, 2], fl.h) + 0.004
            L[:, 1] = L[:, 1] + 0.8 * (target - L[:, 1])
            X[m] = fl.world(L)
        if shell is not None:
            X = keep_clear(shell, loop, X, frame, 1.0)
        return X, Nn[loop]
    MK.inplace(part, loop, stage)


def collar_roll(part, loop, par, ctx, pad=0.004, roll=0.0075, back_rise=0.008, mat=None):
    """A padded collar round a shoe's opening: the edge swells, rolls over and
    turns down inside; higher at the back (the Achilles pad)."""
    src = list(loop)
    orig = [par.get(v, [v]) for v in loop]
    side = {}
    for v in src:
        side[v] = 1 if ctx_side_of(part, v, ctx) > 0 else -1
    sides = np.array([side[v] for v in src])

    def ring(k):
        def fn(frame, P, Nn, loop_, _away, k=k):
            q = P[src]
            n = Nn[src]
            away = unit(q - np.array([P[o].mean(0) for o in orig]))
            away = unit(away - n * np.einsum("ij,ij->i", away, n)[:, None])
            rise = np.zeros(len(src))
            for s in (1, -1):
                m = sides == s
                if m.any():
                    fl = FootLocal(frame.b, s)
                    z = fl.local(q[m])[:, 2]
                    rise[m] = back_rise * smooth(-0.01, -0.045, z)
            up = np.array([0.0, 1.0, 0.0])
            prof = [(0.003, pad * 0.8), (0.008, pad), (0.011, pad * 0.4), (0.011, -0.004), (0.005, -0.008)][k]
            pt = q + away * prof[0] + n * prof[1] + np.outer(rise * (0.5 + 0.5 * (k > 0)), up)
            return pt, n if k < 3 else -n
        return fn
    cur = loop
    rings = []
    for k in range(5):
        cur = extend(part, cur, par, ring(k), mat=mat)
        rings.append(cur)
    return rings


def ctx_side_of(part, v, ctx):
    idx = part.bind_idx[v]
    return ctx.side[int(idx[0])] if len(idx) else 0


class SurfacePin:
    """Points pinned to a part's surface: each the inverse-distance blend of
    its nearest base vertices among `cand`, lifted along their normal."""

    def __init__(self, part, P0, cand, pts, lift):
        cand = np.asarray(cand)
        self.part = part
        self.V, self.W = [], []
        for q in np.atleast_2d(pts):
            d = np.linalg.norm(P0[cand] - q, axis=1)
            k = np.argsort(d)[:3]
            w = 1 / np.maximum(d[k], 1e-4) ** 2
            self.V.append(cand[k])
            self.W.append(w / w.sum())
        self.V, self.W = np.array(self.V), np.array(self.W)
        self.lift = np.broadcast_to(np.asarray(lift, float), (len(self.V),)).copy()

    def at(self, frame):
        G = self.part._cache_eval(frame)
        GN = self.part._normals_cache(frame)
        X = (G[self.V] * self.W[..., None]).sum(1)
        N = unit((GN[self.V] * self.W[..., None]).sum(1))
        return X + N * self.lift[:, None], N

    def bind(self, part):
        return [(part.bind_idx[int(v[0])], part.bind_w[int(v[0])]) for v in self.V]


def lace_up(ctx, shoe, cand_by_side, eyelets, name, mat="fixed_f4f4f0_cloth", width=0.0055, bow=True):
    """Laces criss-crossing between two rows of eyelets: flat strips lying
    over the tongue, and a bow at the top. eyelets[s] = (left row, right row)
    of base-pose points on the shoe, bottom to top."""
    p = Part(name, mat)
    P0 = shoe.eval(ctx.base)
    for s in (1, -1):
        A_, B_ = eyelets[s]
        n = len(A_)
        segs = []
        for k in range(n - 1):
            segs.append((A_[k], B_[k + 1]))
            segs.append((B_[k], A_[k + 1]))
        segs.append((A_[0], B_[0]))
        for a, c in segs:
            m = 5
            pts = np.array([a + (c - a) * t for t in np.linspace(0, 1, m)])
            pin = SurfacePin(shoe, P0, cand_by_side[s], pts, [0.0022, 0.0034, 0.004, 0.0034, 0.0022])

            def place(frame, P, Nn, pin=pin):
                X, N = pin.at(frame)
                V = MK.tube_points(X, width / 2, 4, up=N.mean(0), flat=0.35)
                return V, np.zeros_like(V)
            ids = p.block(m * 4 + 2, place, [pin.bind(shoe)[0]] * (m * 4 + 2))
            Ft, _x = MK.tube_mesh(m, 4)
            p.add_faces(MK.shift(Ft, ids[0]))
        if bow:
            top = (A_[-1] + B_[-1]) / 2
            for sgn in (1, -1):
                lat = (B_[-1] - A_[-1])
                lat = lat / max(np.linalg.norm(lat), 1e-9)
                loop_pts = [top, top + lat * sgn * 0.012 + np.array([0, 0.004, 0.006]),
                            top + lat * sgn * 0.022 + np.array([0, 0.003, 0.0]),
                            top + lat * sgn * 0.012 + np.array([0, 0.002, -0.008]), top]
                tail = [top, top + lat * sgn * 0.008 + np.array([0, -0.006, 0.008]),
                        top + lat * sgn * 0.012 + np.array([0, -0.016, 0.014])]
                for path, lifts in ((loop_pts, [0.004, 0.006, 0.006, 0.006, 0.004]), (tail, [0.004, 0.005, 0.005])):
                    path = np.array(path)
                    pin = SurfacePin(shoe, P0, cand_by_side[s], path, lifts)

                    def place(frame, P, Nn, pin=pin, path=path):
                        X, N = pin.at(frame)
                        V = MK.tube_points(X, width / 2, 4, up=N.mean(0), flat=0.4)
                        return V, np.zeros_like(V)
                    m = len(path)
                    ids = p.block(m * 4 + 2, place, [pin.bind(shoe)[0]] * (m * 4 + 2))
                    Ft, _x = MK.tube_mesh(m, 4)
                    p.add_faces(MK.shift(Ft, ids[0]))
    import outfits
    outfits.orient_components(p, ctx)
    return p


def feet(ctx, style):
    if style == "slippers":
        return slippers(ctx)
    if style == "socks_sandals":
        return socks_sandals(ctx)
    return shoe(ctx, style)


def shoe(ctx, style):
    """A low-top sneaker or a lace-up work boot. The upper is a shell over the
    foot (and, for boots, the lower leg) re-placed on the last: vertical
    walls down to the sole, a rounded toe box, a cupped heel. A padded
    collar rolls round the opening, a tongue rises out of the throat, laces
    criss-cross over it, and the sole is lofted from the last's outline:
    for sneakers a white midsole on a darker outsole with a toe spring, for
    boots a thick rubber lug sole with a heel block. Toe cap, heel counter,
    eyestays and stitching are in the atlas (clothfx)."""
    b = ctx.b
    boots = style == "boots"
    p = Garment("feet_" + style, "shoes")
    p._ctx = ctx
    skin = ctx.skin
    foot_faces = [i for s in (1, -1) for i in range(*skin.feet[s]["face_range"])]
    top_ring = 14 if boots else None
    # Which foot vertices the upper covers: up to a collar line that dips
    # below the ankle bones at the sides and rises at the heel and the throat.
    keep = np.zeros(len(ctx.P0), bool)
    last_kw = dict(room=0.0045 if not boots else 0.008, lift=0.009 if not boots else 0.014,
                   toe=0.015 if not boots else 0.014, heel=0.007 if not boots else 0.009,
                   box=0.044 if not boots else 0.05, sole=(0.028, 0.02) if not boots else (0.034, 0.027),
                   spring=0.012 if not boots else 0.007, bumper=0.007 if not boots else 0.0)
    for s in (1, -1):
        fl = FootLocal(b, s)
        last = Last(ctx.base, s, **last_kw)
        ids = skin.feet[s]["ids"]
        L = fl.local(ctx.P0[ids])
        z = last.stretch(L[:, 2])
        # The upper starts at the sole's top edge (what is below is hidden in the sole).
        floor = last.rim(z) - 0.002
        if boots:
            keep[ids] = L[:, 1] > floor
        else:
            keep[ids] = (L[:, 1] > 0.008) & (L[:, 1] < collar_height(L[:, 2], fl.h))

    def ok(ids):
        foot = keep[ids]
        if boots:
            return foot | ((ctx.kind[ids] == "leg") & (ctx.row[ids] >= top_ring))
        return foot
    fids = ctx.faces_where(ok)

    def thick(sv):
        return np.full(len(sv), 0.004 if not boots else 0.0055)
    shell = Shell(p, ctx, fids, thick, smooth_boundary=2)
    p.shells = [shell]
    # Hidden: what the upper covers, and the sole of the foot (inside the shoe's sole).
    low = np.zeros(len(ctx.P0), bool)
    for s in (1, -1):
        ids = skin.feet[s]["ids"]
        low[ids] = FootLocal(b, s).local(ctx.P0[ids])[:, 1] < 0.014
    p.covers = set(shell.inner_faces) | {fi for fi in foot_faces if (low[skin.faces[fi]] | keep[skin.faces[fi]]).all()
                                         and low[skin.faces[fi]].any()}
    by_side = {}
    for s in (1, -1):
        by_side[s] = [int(shell.ids[i]) for i, v in enumerate(shell.sv) if ctx.kind[v] == "foot" and ctx.side[v] == s]
    last_stage(p, shell, ctx, by_side, last_kw)
    if boots:
        # The shaft: a little room round the shin, more at the top.
        sleeve_like = []
        for s in (1, -1):
            for i in range(top_ring, 18):
                R = ctx.leg_rings[s][i]
                if all(v in shell.loc for v in R):
                    sleeve_like.append((s, i, np.array([int(shell.ids[shell.loc[v]]) for v in R])))
        ids = np.concatenate([g for _s, _i, g in sleeve_like])

        def shaft(frame, P, Nn, rings=sleeve_like, ids=ids):
            out = []
            for s, i, g in rings:
                X = P[g]
                c = frame.S[ctx.leg_rings[s][i]].mean(0)
                d = X - c
                d[:, 1] = 0
                r = np.linalg.norm(d, axis=1)
                e = 0.004 + 0.004 * smooth(15, top_ring, i)
                out.append(X + unit(d) * e)
            return keep_clear(shell, ids, np.vstack(out), frame), Nn[ids]
        MK.inplace(p, ids, shaft)
    p.refresh(ctx)
    par = shell.parent
    loops = shell.loops
    edges = {"collar": [], "throat": {}, "eyelets": {}}
    lows = set()
    for s in (1, -1):
        mine = [L for L in loops if ctx_side_of(p, L[0], ctx) == s]
        if mine:
            lows.add(id(min(mine, key=lambda L: p._P0[L][:, 1].mean())))
    for L in loops:
        Lp = p._P0[L]
        if id(L) in lows:
            # The upper's lower edge: onto the sole's top edge, then down inside it.
            def down(k):
                def fn(frame, P, Nn, loop_, away, k=k):
                    q = P[loop_].copy()
                    out = q.copy()
                    for s in (1, -1):
                        m = np.array([ctx_side_of(p, v, ctx) == s for v in loop_])
                        if not m.any():
                            continue
                        last = Last(frame, s, **last_kw)
                        Lq = last.fl.local(q[m])
                        z = Lq[:, 2]
                        top = last.rim(z)
                        if k == 0:
                            Lq[:, 1] = np.minimum(Lq[:, 1], top - 0.001)
                        else:
                            Lq[:, 1] = np.minimum(Lq[:, 1], top) - 0.008
                            Lq[:, 0] *= 0.9
                        out[m] = last.fl.world(Lq)
                    return out, Nn[loop_]
                return fn
            r_ = extend(p, L, par, down(0))
            extend(p, r_, par, down(1))
        else:
            taubin_loop(p, L, iters=8)
            if not boots:
                collar_line(p, L, ctx, shell)
            rings = collar_roll(p, L, par, ctx, back_rise=0.006 if not boots else 0.003)
            edges["collar"].append((list(L), rings[1]))
    p.refresh(ctx)
    # Soles.
    for s in (1, -1):
        if boots:
            lev = [(0.0, 0.002, SOLE_RUBBER), (("top", -0.006), 0.008, SOLE_RUBBER),
                   (("top", -0.002), 0.0095, "fixed_4a3a2c_plastic"), (("top", 0.002), 0.004, "fixed_4a3a2c_plastic")]
            sole_unit(p, ctx, s, lev, n=SOLE_SIDES, last_kw=last_kw, spring=0.006)
        else:
            lev = [(0.0, 0.002, SOLE_RUBBER), (0.004, 0.0068, MIDSOLE), (("top", -0.004), 0.0072, MIDSOLE),
                   (("top", 0.0015), 0.0042, MIDSOLE)]
            sole_unit(p, ctx, s, lev, n=SOLE_SIDES, last_kw=last_kw)
    p.refresh(ctx)
    cached(p)
    # Eyelets, tongue and laces.
    out = [p]
    tongue = Part(p.name + "#tongue", "shoes")
    eyelets, cand = {}, {}
    P0 = p._P0
    for s in (1, -1):
        fl = FootLocal(b, s)
        last = Last(ctx.base, s, **last_kw)
        ids = np.array(by_side[s])
        cand[s] = ids[fl.local(P0[ids])[:, 1] > 0.03]
        # Two rows either side of the throat, from the vamp up to the collar.
        pts = []
        for k in range(5 if not boots else 4):
            z = ((0.105 - 0.016 * k) if not boots else (0.095 - 0.02 * k)) * fl.f
            y = last.height(np.array([z]))[0] + 0.004
            hw = 0.015 + 0.0012 * k
            pts.append(([-hw, y, z], [hw, y, z]))
        A_ = [fl.world(np.array([a_]))[0] for a_, _c in pts]
        B_ = [fl.world(np.array([c_]))[0] for _a, c_ in pts]
        if boots:
            shaft_ids = np.array([int(shell.ids[i]) for i, v in enumerate(shell.sv)
                                  if ctx.kind[v] == "leg" and ctx.side[v] == s])
            cand[s] = np.concatenate([cand[s], shaft_ids])
            for i in (16, 15):
                Rr = P0[[int(shell.ids[shell.loc[v]]) for v in ctx.leg_rings[s][i]]]
                Lr = fl.local(Rr)
                y, fz = Lr[:, 1].mean(), Lr[:, 2].max()
                A_.append(fl.world(np.array([[-0.017, y, fz]]))[0])
                B_.append(fl.world(np.array([[0.017, y, fz]]))[0])
        A_ = [SurfacePin(p, P0, cand[s], a_, 0.0).at(ctx.base)[0][0] for a_ in A_]
        B_ = [SurfacePin(p, P0, cand[s], c_, 0.0).at(ctx.base)[0][0] for c_ in B_]
        eyelets[s] = (A_, B_)
        # The tongue: lies under the laces and rises out of the throat past the collar.
        k0, k1 = 1, len(A_) - 1
        nc = 5
        rows = []
        for k in (k0, (k0 + k1) // 2, k1):
            m = (A_[k] + B_[k]) / 2
            lat = B_[k] - A_[k]
            rows.append([m + lat * (t * 1.05) for t in np.linspace(-1, 1, nc)])
        base_pts = np.array([q for r in rows for q in r])
        pin = SurfacePin(p, P0, cand[s], base_pts, 0.0015)
        nr = len(rows) + 2
        rise = [0.0] * len(rows) + [0.016, 0.027] if not boots else [0.0] * len(rows) + [0.012, 0.018]

        def place(frame, P, Nn, pin=pin, s=s, nr=nr, rise=rise):
            X, N = pin.at(frame)
            flf = FootLocal(frame.b, s)
            X = X.reshape(-1, nc, 3)
            N = N.reshape(-1, nc, 3)
            top, tn = X[-1], N[-1]
            up = np.array([0.0, 1.0, 0.0])
            extra = [top + up * r + flf.fwd * (0.004 * r / 0.022) + tn * 0.002 for r in rise[len(X):]]
            Xa = np.vstack([X.reshape(-1, 3)] + extra)
            Na = np.vstack([N.reshape(-1, 3)] + [tn] * len(extra))
            # Rounded top: the corners of the last row drop a little.
            Xa[-nc:] -= np.outer(np.array([0.003, 0.0008, 0.0, 0.0008, 0.003]), up)
            Xi = Xa - Na * 0.005
            return np.vstack([Xa, Xi]), np.vstack([Na, -Na])
        bind = (pin.bind(p) + pin.bind(p)[-nc:] * (nr - len(rows))) * 2
        ids = tongue.block(2 * nr * nc, place, bind)
        o2 = nr * nc
        F = []
        for r in range(nr - 1):
            for c in range(nc - 1):
                o = r * nc + c
                F.append([ids[o], ids[o + 1], ids[o + nc + 1], ids[o + nc]])
                F.append([ids[o2 + o + nc], ids[o2 + o + nc + 1], ids[o2 + o + 1], ids[o2 + o]])
        for c in range(nc - 1):
            o = (nr - 1) * nc + c
            F.append([ids[o + 1], ids[o], ids[o2 + o], ids[o2 + o + 1]])
        for r in range(nr - 1):
            o, o_ = r * nc, (r + 1) * nc
            F.append([ids[o_], ids[o], ids[o2 + o], ids[o2 + o_]])
            o, o_ = r * nc + nc - 1, (r + 1) * nc + nc - 1
            F.append([ids[o], ids[o_], ids[o2 + o_], ids[o2 + o]])
        a0 = len(tongue.faces)
        tongue.add_faces(F)
        Pt = tongue.eval(ctx.base)
        f = tongue.faces[a0]
        q = Pt[f]
        nrm = np.cross(q[2] - q[0], q[3] - q[1])
        if nrm[1] < 0:
            for i in range(a0, len(tongue.faces)):
                tongue.faces[i] = tongue.faces[i][::-1]
    tongue.covers = set()
    out.append(tongue)
    out.append(lace_up(ctx, p, cand, eyelets, p.name + "#laces#noink",
                       mat="fixed_f4f4f0_cloth" if not boots else "fixed_5a3e26_cloth", bow=True))
    p.edges = edges
    p.eyelets = eyelets
    import clothfx
    clothfx.shoe_detail(ctx, p, shell, style, last_kw)
    return out


class SkinPin:
    """Points pinned to the skin: each the inverse-distance blend of its
    nearest base skin vertices among `cand`, lifted along their normal."""

    def __init__(self, ctx, cand, pts, lift):
        cand = np.asarray(cand)
        self.V, self.W = [], []
        for q in np.atleast_2d(pts):
            d = np.linalg.norm(ctx.P0[cand] - q, axis=1)
            k = np.argsort(d)[:3]
            w = 1 / np.maximum(d[k], 1e-4) ** 2
            self.V.append(cand[k])
            self.W.append(w / w.sum())
        self.V, self.W = np.array(self.V), np.array(self.W)
        self.lift = np.broadcast_to(np.asarray(lift, float), (len(self.V),)).copy()

    def at(self, frame):
        X = (frame.S[self.V] * self.W[..., None]).sum(1)
        N = unit((frame.N[self.V] * self.W[..., None]).sum(1))
        return X + N * self.lift[:, None], N

    def bind(self):
        return [(list(v), list(w)) for v, w in zip(self.V, self.W)]


def slippers(ctx):
    """Tsinelas: a thick rubber-foam sole with a bevelled edge under each foot
    and a thong: a post between the first two toes and two flat straps over
    the foot to either side of the arch."""
    p = Garment("feet_slippers", "shoes")
    p._ctx = ctx
    kw = dict(room=0.004, lift=0.0, toe=0.014, heel=0.008, box=0.0, sole=(0.017, 0.015))
    for s in (1, -1):
        lev = [(0.0, 0.001, SOLE_RUBBER), (0.004, 0.0048, "shoes"), (("top", -0.002), 0.005, "shoes"),
               (("top", 0.0), 0.0025, "shoes")]
        sole_unit(p, ctx, s, lev, n=SOLE_SIDES, top_cap=True, spring=0.005, last_kw=kw)
    b = ctx.b
    for s in (1, -1):
        fl = FootLocal(b, s)
        fd = ctx.skin.feet[s]
        ids = np.asarray(fd["ids"])
        F = fl.local(ctx.P0[ids])
        top_ids = ids[ctx.N0[ids][:, 1] > 0.2]
        last = Last(ctx.base, s, **kw)
        post = np.array([-0.019 * fl.f, 0.0, 0.152 * fl.f])
        for side, z_end in ((-1, 0.068), (1, 0.06)):
            pts = []
            for t in np.linspace(0, 1, 7):
                z = post[2] + (z_end * fl.f - post[2]) * t
                hw = np.interp(z, last.zs, last.hw)
                x = post[0] + (side * (hw + 0.002) - post[0]) * t ** 0.85
                pts.append([x, 0.06, z])
            W_ = fl.world(np.array(pts))
            # Down onto the top of the foot.
            for q in W_:
                d = np.linalg.norm(ctx.P0[top_ids][:, [0, 2]] - q[[0, 2]], axis=1)
                q[1] = ctx.P0[top_ids][np.argsort(d)[:4], 1].max()
            lifts = np.array([0.003, 0.0035, 0.0035, 0.0035, 0.0035, 0.003, 0.002])
            pin = SkinPin(ctx, top_ids, W_, lifts)
            m = len(W_)

            def place(frame, P, Nn, pin=pin, s=s, m=m):
                X, N = pin.at(frame)
                last_ = Last(frame, s, **kw)
                flf = last_.fl
                # The ends go down to the sole's top edge at the sides.
                Lx = flf.local(X[-1:])
                Lx[0, 1] = last_.sole_top(Lx[0, 2]) + 0.001
                X[-1] = flf.world(Lx)[0]
                V = MK.tube_points(X, 0.002, 6, up=N.mean(0), flat=3.2)
                return V, np.zeros_like(V)
            ids_ = p.block(m * 6 + 2, place, pin.bind() * 6 + pin.bind()[:2])
            Ft, _x = MK.tube_mesh(m, 6)
            p.add_faces(MK.shift(Ft, ids_[0]), "shoes")
        # The post: from the sole up between the toes to where the straps meet.
        pq = fl.world(np.array([post]))[0]
        d = np.linalg.norm(ctx.P0[top_ids][:, [0, 2]] - pq[[0, 2]], axis=1)
        pq[1] = ctx.P0[top_ids][np.argsort(d)[:4], 1].max()
        pin = SkinPin(ctx, top_ids, pq, 0.003)

        def place_post(frame, P, Nn, pin=pin, s=s):
            X, N = pin.at(frame)
            last_ = Last(frame, s, **kw)
            Lx = last_.fl.local(X)
            Lb = Lx.copy()
            Lb[0, 1] = last_.sole_top(Lb[0, 2])
            C = np.vstack([last_.fl.world(Lb), (last_.fl.world(Lb) + X) / 2, X])
            V = MK.tube_points(C, 0.0032, 6, up=np.array([0.0, 0.0, 1.0]))
            return V, np.zeros_like(V)
        ids_ = p.block(3 * 6 + 2, place_post, pin.bind() * 20)
        Ft, _x = MK.tube_mesh(3, 6)
        p.add_faces(MK.shift(Ft, ids_[0]), "shoes")
    import outfits
    outfits.orient_components(p, ctx)
    p.refresh(ctx)
    cached(p)
    p.covers = set()
    import clothfx
    clothfx.slipper_detail(ctx, p, kw)
    return [p]


def socks_sandals(ctx):
    """White socks under sport sandals: the sock is a thin shell over the
    foot and ankle with a ribbed top; the sandal a moulded sole and two
    padded straps across the foot."""
    p = Garment("feet_socks_sandals", "fixed_f4f2ee_cloth")
    skin = ctx.skin
    foot_faces = [i for s in (1, -1) for i in range(*skin.feet[s]["face_range"])]

    def ok(ids):
        return (ctx.kind[ids] == "foot") | ((ctx.kind[ids] == "leg") & (ctx.row[ids] >= 11))
    fids = ctx.faces_where(ok)
    shell = Shell(p, ctx, fids, 0.0035, smooth_boundary=1)
    p.shells = [shell]
    p.covers = set(shell.inner_faces) & set(foot_faces) | set(shell.inner_faces)
    p.refresh(ctx)
    par = shell.parent
    for L in shell.loops:
        c = band(p, L, par, 0.012, 0.0015)
        hem(p, c, par, depth=0.005)
    p.refresh(ctx)
    cached(p)
    q = Garment("feet_socks_sandals#sandal", "shoes")
    q._ctx = ctx
    kw = dict(room=0.007, lift=0.0, toe=0.012, heel=0.008, box=0.0, sole=(0.02, 0.016))
    for s in (1, -1):
        lev = [(0.0, 0.001, SOLE_RUBBER), (0.004, 0.004, SOLE_RUBBER), (0.005, 0.0045, "shoes"),
               (("top", 0.0), 0.0035, "shoes")]
        sole_unit(q, ctx, s, lev, n=SOLE_SIDES, top_cap=True, spring=0.004, last_kw=kw)
    for s in (1, -1):
        fd = ctx.skin.feet[s]
        for zz in (0.12, 0.045):
            m = 9

            def place(frame, P, Nn, s=s, zz=zz):
                C = foot_arch(frame, s, zz, m, 0.0085)
                V = MK.tube_points(C, 0.009, 4, up=np.array([0, 0, 1.0]), flat=0.3)
                return V, np.zeros_like(V)
            ids = q.block(m * 4 + 2, place, [([int(fd["ids"][0])], [1.0])] * (m * 4 + 2))
            F, _x = MK.tube_mesh(m, 4)
            q.add_faces(MK.shift(F, ids[0]), "shoes")
    import outfits
    outfits.orient_components(q, ctx, 0, len(q.faces))
    q.covers = set()
    import clothfx
    clothfx.socks_detail(ctx, p)
    return [p, q]


def foot_arch(frame, s, zz, m, off):
    """Points arching over foot s at a distance zz (x foot size) in front of
    the ankle, `off` clear of its surface, from sole to sole."""
    b = frame.b
    an = np.asarray(b.ankle[s], float)
    yaw = s * 0.1
    fwd = np.array([math.sin(yaw), 0.0, math.cos(yaw)])
    lat = np.array([math.cos(yaw), 0.0, -math.sin(yaw)])
    F = frame.S[frame.skin.feet[s]["ids"]]
    q = F - an
    sel = np.abs(q @ fwd - zz * b.feet) < 0.016
    X = q[sel] @ lat
    Y = F[sel, 1]
    cx = X.mean()
    ang = np.linspace(math.radians(8), math.radians(172), m)
    a = np.arctan2(Y - 0.004, X - cx)
    r = np.hypot(X - cx, Y - 0.004)
    out = []
    for t in ang:
        near = np.abs(np.angle(np.exp(1j * (a - t)))) < 0.3
        rr = (r[near].max() if near.any() else r.max()) + off
        x = cx + math.cos(t) * rr
        y = 0.004 + math.sin(t) * rr
        out.append(an + lat * x + fwd * zz * b.feet + np.array([0, y - an[1], 0]))
    return np.array(out)

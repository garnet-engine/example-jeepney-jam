"""Body, head and hand sculpts for the Jeepney Jam cast.

Every body is described by a `Build` (proportions) and turned into tagged SDF
primitives. Tags name the rig bone a primitive moves with; the same tagged
primitives later paint the skin weights, so garments that hug a body deform
exactly like the skin beneath them.
"""
import math
import numpy as np
from sdf import (vec, normalize, rot_x, rot_y, rot_z, Sphere, Ellipsoid, Cone, Capsule, Box, Torus, Union, Fn)

BONES = ["pelvis", "torso", "head", "arm_l", "forearm_l", "arm_r", "forearm_r", "thigh_l", "shin_l", "thigh_r", "shin_r"]
PARENT = {"pelvis": None, "torso": "pelvis", "head": "torso", "arm_l": "torso", "forearm_l": "arm_l", "arm_r": "torso",
          "forearm_r": "arm_r", "thigh_l": "pelvis", "shin_l": "thigh_l", "thigh_r": "pelvis", "shin_r": "thigh_r"}
ARM_OUT = math.radians(7.0)


HEAD_RISE = 0.175


class Build:
    """Proportions of one body type. Lengths in metres, game frame."""

    def __init__(self, name, **kw):
        self.name = name
        # Defaults: average Filipino man, ~1.68 m, cartoon head and hands.
        d = dict(
            female=False, height=1.68, head=1.0, hands=1.0, feet=1.0,
            hip_y=0.855, hip_x=0.092, knee_y=0.475, ankle_y=0.078,
            neck_y=1.395, shoulder_x=0.198, shoulder_drop=0.042, upper=0.27, fore=0.245,
            thigh=(0.088, 0.057), shin=(0.054, 0.035), arm=(0.048, 0.039), forearm=(0.040, 0.030),
            chest=(0.142, 0.165, 0.104), waist=(0.128, 0.12, 0.096), hips=(0.148, 0.1, 0.104),
            pecs=1.0, bust=0.0, belly=0.0, glutes=1.0, neck=0.057, trap=1.0, slouch=0.0, age=0.3,
            jaw=1.0, chin=1.0, nose=1.0, cheeks=1.0, brow=1.0, ears=1.0, eye=1.0, double_chin=0.0,
            skull=1.0, face_long=1.0, lips=0.0, lids=0.0,
            # Character-builder face sliders (see builder.py); 1.0 or 0.0 is average.
            face_wide=1.0, skull_long=1.0, skull_wide=1.0, jaw_angle=1.0, chin_out=0.0, chin_wide=1.0,
            cheek_y=0.0, cheek_full=1.0, brow_y=0.0, brow_thick=1.0, brow_arch=1.0, eye_gap=1.0, eye_tilt=0.0,
            nose_len=1.0, nose_bridge=1.0, nose_wide=1.0, nose_tip=1.0, mouth_wide=1.0, lip_up=1.0, lip_low=1.0,
            philtrum=1.0, ear_out=1.0, crease=0.0,
        )
        d.update(kw)
        self.kw = dict(kw)
        self.__dict__.update(d)
        H = self.height
        self.pelvis = vec(0, self.hip_y + 0.055, 0)
        self.torso = vec(0, self.hip_y + 0.125, 0)
        self.headp = vec(0, self.neck_y, -0.005)
        self.shoulder = {s: vec(s * self.shoulder_x, self.neck_y - self.shoulder_drop, -0.008) for s in (1, -1)}
        self.armdir = {s: vec(s * math.sin(ARM_OUT), -math.cos(ARM_OUT), 0) for s in (1, -1)}
        self.elbow = {s: self.shoulder[s] + self.armdir[s] * self.upper for s in (1, -1)}
        self.wrist = {s: self.elbow[s] + self.armdir[s] * self.fore for s in (1, -1)}
        self.hip = {s: vec(s * self.hip_x, self.hip_y, 0.0) for s in (1, -1)}
        self.knee = {s: vec(s * (self.hip_x - 0.004), self.knee_y, 0.008) for s in (1, -1)}
        self.ankle = {s: vec(s * (self.hip_x - 0.006), self.ankle_y, -0.012) for s in (1, -1)}

    def pivots(self):
        return {
            "pelvis": self.pelvis, "torso": self.torso, "head": self.headp,
            "arm_l": self.shoulder[1], "forearm_l": self.elbow[1], "arm_r": self.shoulder[-1], "forearm_r": self.elbow[-1],
            "thigh_l": self.hip[1], "shin_l": self.knee[1], "thigh_r": self.hip[-1], "shin_r": self.knee[-1],
        }

    # Head frame helpers: the face is built around a head centre and scale.
    @property
    def head_center(self):
        # The anatomical head's origin is at eye height between the ears; the chin
        # sits about 0.07 m above the neck base.
        # 0.175: chin to jugular notch about 7.5 cm, a natural visible neck.
        return vec(0, self.neck_y + HEAD_RISE * self.head * self.face_long, 0.0)

    @property
    def hs(self):
        return 1.0 * self.head


def side_name(base, s):
    return f"{base}_{'l' if s > 0 else 'r'}"


# --- Body ---------------------------------------------------------------------

def _sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _gs(x, c, s):
    return np.exp(-((x - c) / s) ** 2)


def _euclid(f, e=4e-4):
    """Rescale a field whose zero set is right but whose values are not metric
    (profile and section shapes) by its gradient length, so blends, offsets and
    shrinkwrapping see true distances near the surface."""
    def g(X, Y, Z):
        X, Y, Z = (np.asarray(a, np.float64) for a in (X, Y, Z))
        d = f(X, Y, Z)
        gx = (f(X + e, Y, Z) - d) / e
        gy = (f(X, Y + e, Z) - d) / e
        gz = (f(X, Y, Z + e) - d) / e
        return d / np.clip(np.sqrt(gx * gx + gy * gy + gz * gz), 0.3, 3.0)
    return g


def _muscle(b):
    """Muscularity (-1..1) and leanness the body sliders imply."""
    m = float(np.clip((b.trap - 1.0) / 0.25, -1, 1))
    return m


def body_landmarks(b):
    """Heights and widths the body sculpt and the base mesh are laid out on."""
    hy, ny = b.hip_y, b.neck_y
    L = ny - hy
    return dict(
        L=L, hip=hy, crotch=hy - 0.15 * L, fold=hy - 0.13 * L, iliac=hy + 0.2 * L, navel=hy + 0.29 * L,
        waist=hy + 0.36 * L, ribs=hy + 0.47 * L, nipple=hy + 0.62 * L, armpit=hy + 0.7 * L,
        acromion=ny - b.shoulder_drop + 0.024, neck_point=ny + 0.02, notch=ny - 0.022,
        acromion_x=b.shoulder_x - 0.004, neck_r=b.neck,
    )


def trunk_shape(b):
    """Signed distance of the trunk (pelvis to neck, no limbs) at world points.

    Horizontal sections are superellipses with their own half-width, front and
    back depth and squareness at each height, drawn from the build's chest,
    waist and hip measurements and its shoulder and neck. Surface forms are
    added as displacements: clavicles and the hollows round them, the jugular
    notch, pectorals, the sternal and spinal furrows, shoulder blades, the
    flare of the lats, the iliac crest and inguinal groove, navel and belly.
    """
    lm = body_landmarks(b)
    hy, ny, L = b.hip_y, b.neck_y, lm["L"]
    cw, _ch, cd = b.chest
    ww, _wh, wd = b.waist
    hw, _hh, hd = b.hips
    fem = 1.0 if b.female else 0.0
    m = _muscle(b)
    ac, npy, rn = lm["acromion"], lm["neck_point"], b.neck * 0.93
    sxa = lm["acromion_x"]
    # The trunk stops short of the acromion; the deltoid caps the shoulder.
    sxt = sxa * 0.82
    sl = b.slouch

    def Y(u):
        return hy + u * L

    # Knots: (height, half-width, front depth, back depth, squareness, axis z).
    # Front and back depths are measured from the axis; male reference values
    # are chest (0.142, 0.104), waist (0.128, 0.096), hips (0.14, 0.103).
    c = cd / 0.104
    # The build's waist was an ellipsoid radius softened by a wide blend.
    wa = ww + 0.012
    w = wd / 0.096
    h = hd / 0.103
    knots = [
        # The trunk closes just under the crotch; the thighs fill out the rest.
        (lm["crotch"] - 0.03, 0.02, 0.015, 0.02, 2.0, 0.0),
        (lm["crotch"] - 0.008, 0.05, 0.03, 0.035, 2.0, 0.0),
        (lm["crotch"] + 0.015, 0.085, 0.045 * h, 0.055 * h, 2.1, 0.0),
        (Y(-0.07), 1.0 * hw, 0.068 * h, 0.07 * h, 2.3, 0.0),
        (Y(-0.02), 1.06 * hw, 0.08 * h, 0.082 * h, 2.4, 0.0),
        (Y(0.08), 1.03 * hw, 0.087 * h, 0.084 * h, 2.4, 0.0),
        (Y(0.2), 0.5 * (hw * 0.98 + wa * 1.04), 0.092 * (h + w) / 2, 0.075 * (h + w) / 2, 2.3, 0.004),
        (Y(0.29), 1.015 * wa, 0.096 * w, 0.069 * w, 2.2, 0.006),
        (Y(0.36), wa, 0.095 * w, 0.071 * w, 2.2, 0.006),
        (Y(0.46), 0.5 * (wa + cw) * 1.0, 0.093 * (w + c) / 2, 0.08 * (w + c) / 2, 2.3, 0.004),
        (Y(0.55), 0.975 * cw, 0.1 * c, 0.089 * c, 2.45, 0.0),
        (Y(0.62), cw, 0.104 * c, 0.094 * c, 2.5, 0.0),
        (Y(0.7), 1.035 * cw, 0.097 * c, 0.095 * c, 2.6, -0.002),
        (Y(0.78), 1.035 * cw + (sxt - 1.035 * cw) * 0.5, 0.09 * c, 0.095 * c, 2.7, -0.004),
        (Y(0.86), 1.035 * cw + (sxt - 1.035 * cw) * 0.85, 0.08 * c, 0.091 * c, 2.7, -0.007),
        (ac - 0.016, sxt, 0.07, 0.083, 2.7, -0.01),
        (ac, sxt * 0.92, 0.062, 0.076, 2.6, -0.012),
    ]
    # Trapezius: from just above the acromion up to the side of the neck,
    # steeper toward the neck.
    for s in (0.25, 0.5, 0.75, 1.0):
        y = ac + (npy - ac) * s
        # Steep where it rises up the neck, flattening over the shoulder.
        wx = rn * 1.1 + (sxt * 0.92 - rn * 1.1) * (1 - s) ** 1.6
        knots.append((y, wx, 0.062 + (rn * 1.0 - 0.062) * s, 0.076 + (rn * 1.08 - 0.076) * s, 2.6 - 0.6 * s,
                      -0.012 - 0.006 * s))
    knots += [(npy + 0.025, rn, rn * 0.98, rn * 1.04, 2.0, -0.019), (ny + 0.09, rn * 0.95, rn * 0.93, rn, 2.0, -0.022)]
    ys = [k[0] for k in knots]
    assert all(a < b_ for a, b_ in zip(ys, ys[1:])), ys
    tables = [_spline([(k[0], k[i]) for k in knots], n=900) for i in range(1, 6)]
    y_lo, y_hi = lm["crotch"] - 0.03, ny + 0.09
    # Clavicle line (height of the bone's ridge by |x|).
    cl0 = (0.022, lm["notch"] - 0.004)
    cl1 = (sxa - 0.012, ac - 0.006)
    pec = b.pecs * (1 + 0.3 * m) * (1 - 0.25 * b.age)
    belly = b.belly

    def dist(x, y, z):
        ax = np.abs(x)
        W, Df, Db, n, zc = (np.interp(y, *t) for t in tables)
        u = (y - hy) / L
        # Posture: the upper back rounds and the chest sinks a little.
        Db = Db + 0.02 * sl * _gs(u, 0.82, 0.13)
        Df = Df - 0.006 * sl * _gs(u, 0.72, 0.1) + 0.012 * sl * _gs(u, 0.3, 0.12)
        zc = zc + 0.01 * sl * _gs(u, 0.98, 0.1)
        # Belly: forward and out to the sides, lowest in front. Above its
        # crest it fills out slowly up to the ribs and chest (a real paunch
        # rounds the whole front, not a ball under a flat chest); below, it
        # turns in toward the pubis.
        Df = Df + 0.042 * belly * _gs(u, 0.25, np.where(u > 0.25, 0.24, 0.16)) * (1 + 0.2 * fem)
        W = W * (1 + 0.1 * belly * _gs(u, 0.3, 0.16))
        dz = z - zc
        back = _sm(0.0, -0.03, dz)
        # Lats flare the back below the armpits.
        W = W * (1 + (0.02 + 0.025 * m) * (1 - fem * 0.5) * _gs(u, 0.58, 0.12) * back)
        D = np.where(dz > 0, Df, Db)
        rho = ((ax / W) ** n + (np.abs(dz) / D) ** n) ** (1.0 / n)
        d = (rho - 1.0) * np.minimum(W, 0.5 * (Df + Db))
        front = _sm(0.2, 0.75, dz / Df)
        bk = _sm(0.2, 0.75, -dz / Db)
        bump = 0.0
        # Clavicles, with the hollows above and below them.
        t = np.clip((ax - cl0[0]) / (cl1[0] - cl0[0]), 0, 1)
        ycl = cl0[1] + (cl1[1] - cl0[1]) * t ** 1.3
        span = _sm(cl0[0] - 0.01, cl0[0] + 0.01, ax) * _sm(cl1[0] + 0.012, cl1[0] - 0.01, ax)
        bump = bump + (0.004 - 0.0012 * fem) * _gs(y, ycl, 0.0065) * span * front
        bump = bump - 0.0045 * _gs(y, ycl + 0.02, 0.01) * _gs(ax, 0.075, 0.032) * front
        bump = bump - 0.0025 * _gs(y, ycl - 0.022, 0.012) * _gs(ax, 0.125 * sxa / 0.19, 0.02) * front
        # Jugular notch between the clavicles' heads.
        bump = bump - 0.006 * _gs(ax, 0.0, 0.013) * _gs(y, lm["notch"] + 0.004, 0.012) * front
        # Pectorals: a plate thickening down to a crisp lower border that
        # rises toward the armpit, parted by the sternum.
        ylb = lm["nipple"] - 0.03 + 0.32 * np.maximum(ax - 0.06, 0)
        ytop = ycl - 0.012
        tt = np.clip((y - ylb) / np.maximum(ytop - ylb, 0.02), 0, 1.2)
        prof = _sm(0.0, 0.16, tt) * (1 - 0.75 * np.clip((tt - 0.3) / 0.7, 0, 1))
        across = _sm(0.008, 0.04, ax) * _sm(0.17 * cw / 0.142, 0.1 * cw / 0.142, ax)
        bump = bump + 0.019 * pec * prof * across * front
        # Sternal and abdominal midline furrow.
        bump = bump - 0.0016 * (1 + 0.5 * m) * _gs(ax, 0, 0.008) * _sm(lm["navel"], lm["ribs"], y) * \
            _sm(lm["nipple"] + 0.06, lm["nipple"], y) * front * (1 - 0.6 * min(belly, 1.0))
        # Rib cage edge.
        bump = bump + 0.002 * _gs(y, lm["ribs"] + 0.02 - 0.12 * ax, 0.015) * _sm(0.03, 0.06, ax) * front
        # Navel.
        bump = bump - 0.005 * _gs(ax, 0, 0.007) * _gs(y, lm["navel"], 0.0075) * front
        # Iliac crest and the inguinal groove from it to the pubis.
        asis = np.array([0.11 * hw / 0.14, Y(0.12)])
        pub = np.array([0.022, lm["crotch"] + 0.03])
        seg = asis - pub
        tq = np.clip(((ax - pub[0]) * seg[0] + (y - pub[1]) * seg[1]) / (seg @ seg), 0, 1)
        dl = np.hypot(ax - pub[0] - tq * seg[0], y - pub[1] - tq * seg[1])
        bump = bump - 0.0035 * _gs(dl, 0, 0.009) * front * (tq > 0) * _sm(1.08, 0.9, tq + 0 * ax)
        bump = bump + 0.003 * _gs(ax, asis[0], 0.02) * _gs(y, asis[1] + 0.01, 0.02) * _sm(-0.2, 0.5, dz / Df)
        # Back: spinal furrow, erector ridges, shoulder blades.
        bump = bump - 0.0028 * _gs(ax, 0, 0.012) * _sm(Y(0.05), Y(0.2), y) * _sm(Y(0.88), Y(0.72), y) * bk
        bump = bump + 0.0035 * _gs(ax, 0.028, 0.014) * _gs(u, 0.26, 0.12) * bk
        bump = bump + (0.007 + 0.003 * m) * _gs(ax, 0.085, 0.038) * _gs(u, 0.81, 0.07) * bk
        bump = bump - 0.002 * _gs(ax, 0.045, 0.012) * _gs(u, 0.8, 0.08) * bk
        d = d - bump
        d = np.maximum(d, y_lo - y)
        d = np.maximum(d, y - y_hi)
        return d

    return _euclid(dist)


def _ellipsoid(c, radii, R=None):
    """An ellipsoid with near-true distances (the plain bound is poor a few
    centimetres out, where wide blends read it, and leaves creases)."""
    e = Ellipsoid(c, radii, R)
    rmin = float(np.min(radii))

    def f(X, Y, Z):
        x, y, z = e.local(X, Y, Z)
        a, b_, c_ = e.rad
        return (np.sqrt((x / a) ** 2 + (y / b_) ** 2 + (z / c_) ** 2) - 1.0) * rmin
    return Fn(_euclid(f), e.lo - 0.08, e.hi + 0.08)


def _frame(axis, s):
    """Unit axis and an outward and forward vector square to it."""
    axis = normalize(axis)
    fwd = np.array([0.0, 0.0, 1.0])
    out = np.cross(axis, fwd) * (-1.0 if axis[1] < 0 else 1.0)
    out = normalize(out) * (1 if out[0] * s > 0 else -1)
    fwd = normalize(np.cross(out, axis))
    if fwd[2] < 0:
        fwd = -fwd
    return axis, out, fwd


def limb_coords(a, bpt, s, X, Y, Z, frame=None):
    """Fraction t along a->bpt, distance from the axis and angle round it
    (0 outward, +pi/2 forward, pi inward)."""
    a = np.asarray(a, float)
    axis = np.asarray(bpt, float) - a
    Lh = float(np.linalg.norm(axis))
    u, out, fwd = frame or _frame(axis, s)
    px, py, pz = X - a[0], Y - a[1], Z - a[2]
    along = px * u[0] + py * u[1] + pz * u[2]
    qx, qy, qz = px - along * u[0], py - along * u[1], pz - along * u[2]
    lx = qx * out[0] + qy * out[1] + qz * out[2]
    lz = qx * fwd[0] + qy * fwd[1] + qz * fwd[2]
    return along / Lh, np.hypot(lx, lz), np.arctan2(lz, lx), Lh


def _tube(a, bpt, s, radius, t_lo, t_hi, cap_lo=0.1, cap_hi=0.1):
    """A limb segment whose radius depends on t along it and the angle round
    it. Each end is rounded off over a cap length (a fraction of the segment)."""
    frame = _frame(np.asarray(bpt, float) - np.asarray(a, float), s)

    def dist(X, Y, Z):
        t, rho, ph, Lh = limb_coords(a, bpt, s, X, Y, Z, frame)
        tc = np.clip(t, t_lo, t_hi)
        r = radius(tc, ph)
        d = rho - r
        # Ends close as half-ellipsoids (radius r across, the cap length
        # along), so a buried end never shows a rim. The field there is an
        # ellipsoid's, which meets the side's at the end and stays smooth
        # well away from the surface, where blends read it.
        for beyond, cap in (((t_lo - t), cap_lo), ((t - t_hi), cap_hi)):
            e = np.sqrt((rho / r) ** 2 + (np.maximum(beyond, 0) / cap) ** 2)
            d = np.where(beyond > 0, (e - 1) * r, d)
        return d
    a_, b_ = np.asarray(a, float), np.asarray(bpt, float)
    ax = b_ - a_
    lo = np.minimum(a_ + ax * (t_lo - cap_lo), a_ + ax * (t_hi + cap_hi)) - 0.1
    hi = np.maximum(a_ + ax * (t_lo - cap_lo), a_ + ax * (t_hi + cap_hi)) + 0.1
    return Fn(_euclid(dist), lo, hi)


def _ang(ph, c, w):
    """Angular Gaussian round a limb, centred on angle c."""
    d = np.angle(np.exp(1j * (ph - c)))
    return np.exp(-(d / w) ** 2)


def upper_arm_radius(b):
    a0, a1 = b.arm
    m = _muscle(b)
    tone = (1 + 0.5 * m) * (1 - 0.3 * b.age) * (0.75 if b.female else 1.0)
    k = a0 / 0.048

    def r(t, ph):
        base = a0 * 0.84 + (a1 - a0 * 0.84) * _sm(0.1, 1.0, t)
        # Front-to-back the arm is a little deeper than it is wide.
        # Narrower across the shoulder's cap than deep: the deltoid wraps the
        # joint front and back more than it stands out to the side.
        base = base * (1 - (0.06 + 0.09 * _sm(0.55, 0.05, t)) * np.cos(ph) ** 2)
        # Flatter on the inside, where the arm hangs against the chest.
        base = base * (1 - 0.08 * _ang(ph, 3.14, 0.8) * _sm(-0.1, 0.25, t))
        # Deltoid: a cap over the shoulder narrowing to its insertion halfway down the outside.
        delt = 0.008 * k * (1 + 0.3 * m) * _sm(0.5, 0.15, t) * _sm(-0.12, 0.1, t) * \
            (0.35 + 0.65 * np.clip(np.cos(ph) + 0.2, 0, 1)) * (1 - 0.6 * _sm(0.2, 0.45, t) * (1 - _ang(ph, 0, 0.5)))
        bic = 0.0055 * tone * k * _gs(t, 0.62, 0.22) * _ang(ph, 1.57, 0.8)
        tri = 0.006 * tone * k * _gs(t, 0.42, 0.25) * _ang(ph, -1.6, 0.9)
        # Elbow: epicondyles either side, the inner one more prominent.
        epi = 0.004 * _gs(t, 0.97, 0.05) * (_ang(ph, 3.14, 0.45) + 0.6 * _ang(ph, 0, 0.4))
        return base + delt + bic + tri + epi
    return r


def forearm_radius(b):
    f0, f1 = b.forearm
    m = _muscle(b)
    tone = (1 + 0.4 * m) * (0.8 if b.female else 1.0)
    k = f0 / 0.04

    def r(t, ph):
        base = np.interp(t, [-0.1, 0.0, 0.2, 0.45, 0.75, 1.0, 1.1],
                         [0.97 * f0, 0.98 * f0, 1.04 * f0, 0.94 * f0, 1.08 * f1, f1, f1])
        # Toward the wrist the section flattens: wider front to back (palm
        # toward the thigh) than across.
        flat = 0.05 + 0.17 * _sm(0.35, 1.0, t)
        base = base * (1 - flat * np.cos(ph) ** 2 + flat * 0.5 * np.sin(ph) ** 2)
        brach = 0.006 * tone * k * _gs(t, 0.2, 0.2) * _ang(ph, 0.6, 0.7)
        flex = 0.004 * tone * k * _gs(t, 0.22, 0.2) * _ang(ph, 2.4, 0.7)
        olec = 0.005 * _gs(t, 0.0, 0.06) * _ang(ph, -1.7, 0.6)
        fossa = -0.003 * _gs(t, 0.02, 0.08) * _ang(ph, 1.6, 0.6)
        styl = 0.0025 * _gs(t, 0.97, 0.05) * (_ang(ph, -1.0, 0.5) + _ang(ph, 1.0, 0.5))
        return base + brach + flex + olec + fossa + styl
    return r


def thigh_radius(b):
    t0, t1 = b.thigh
    s0 = b.shin[0]
    m = _muscle(b)
    fem = 1.0 if b.female else 0.0
    k = t0 / 0.088

    def r(t, ph):
        base = np.interp(t, [-0.3, 0.0, 0.25, 0.5, 0.75, 0.92, 1.0, 1.1],
                         [0.9 * t0, t0, 0.955 * t0, 0.87 * t0, 0.42 * t0 + 0.55 * t1, 1.03 * t1, t1, 0.94 * min(t1, s0)])
        # The inner thigh is flatter near the crotch; the outer hip fuller,
        # more so in women.
        base = base * (1 - 0.16 * _sm(0.45, -0.1, t) * _ang(ph, 3.14, 0.8) - 0.15 * _sm(0.45, 0.0, t) * _ang(ph, 0, 0.9))
        quad = 0.005 * (1 + 0.5 * m) * k * _gs(t, 0.45, 0.25) * _ang(ph, 1.4, 0.8)
        vmo = 0.007 * (1 + 0.5 * m) * (1 - 0.4 * fem) * k * _gs(t, 0.8, 0.09) * _ang(ph, 2.35, 0.5)
        ham = 0.004 * k * _gs(t, 0.4, 0.25) * _ang(ph, -1.7, 0.8)
        # Knee: kneecap in front, condyles either side, a flatter hollow behind.
        pat = 0.006 * _gs(t, 0.985, 0.045) * _ang(ph, 1.57, 0.4)
        cond = 0.0025 * _gs(t, 1.0, 0.06) * (_ang(ph, 0.2, 0.5) + _ang(ph, 2.9, 0.5))
        pop = -0.004 * _gs(t, 1.0, 0.07) * _ang(ph, -1.57, 0.6)
        return base + quad + vmo + ham + pat + cond + pop
    return r


def shin_radius(b):
    s0, s1 = b.shin
    kn = max(b.thigh[1] * 0.97, s0)
    m = _muscle(b)
    fem = 1.0 if b.female else 0.0
    k = s0 / 0.054

    def r(t, ph):
        base = np.interp(t, [-0.1, 0.0, 0.15, 0.4, 0.7, 0.88, 1.0, 1.1], [kn, kn * 0.98, s0 * 0.93, s0 * 0.85,
                                                                       s1 * 1.15, s1 * 1.0, s1 * 1.02, s1])
        # Egg-shaped section: the shin bone in front, the calf behind.
        base = base * (1 - 0.1 * _ang(ph, 1.57, 0.7) * _sm(0.05, 0.25, t))
        calf = (0.022 * (1 + 0.3 * m) * (1 - 0.15 * fem)) * k * (_gs(t, 0.3, 0.17) * _ang(ph, -1.95, 0.65)
                                                                + 0.8 * _gs(t, 0.25, 0.14) * _ang(ph, -1.15, 0.55))
        tib = 0.004 * k * _gs(t, 0.2, 0.15) * _ang(ph, 0.9, 0.5)
        tub = 0.004 * _gs(t, 0.07, 0.04) * _ang(ph, 1.57, 0.4)
        ach = -0.005 * _sm(0.6, 0.9, t) * _ang(ph, -1.57, 0.9) * _sm(1.06, 0.95, t)
        mal = 0.0065 * (_gs(t, 0.975, 0.045) * _ang(ph, 3.14, 0.5) + _gs(t, 1.02, 0.045) * _ang(ph, 0.0, 0.5))
        return base + calf + tib + tub + ach + mal
    return r


def neck_cone(b):
    """The neck as the head piece builds it (see head_prims), started a little
    higher so it stays inside the trunk below the collar."""
    c, u = head_frame(b)
    k = u / 0.1
    top = c + vec(0, -0.05 * b.face_long, -0.03) * k
    bot = b.headp + vec(0, -0.04, -0.005)
    f = 0.2
    start = bot + (top - bot) * f
    return Cone(start, top, b.neck * (1.06 + (0.84 - 1.06) * f), b.neck * 0.84)


def body_prims(b):
    """Ordered (prim, k) list with bone tags for the body below the head."""
    out = []

    def add(p, k, group):
        out.append((p.tag(group), k))

    lm = body_landmarks(b)
    trunk = trunk_shape(b)
    split = b.hip_y + 0.12
    cw, ch, cd = b.chest
    lo = vec(-b.shoulder_x - 0.08, b.hip_y - 0.25, -0.2 - 0.04 * b.slouch)
    hi = vec(b.shoulder_x + 0.08, b.neck_y + 0.12, 0.2 + 0.08 * b.belly)
    # The trunk's lower and upper halves follow the pelvis and torso bones.
    # They overlap by a band, so the union is the trunk itself: halves cut at
    # one plane would leave zero inside the body along it.
    band = 0.04
    add(Fn(lambda X, Y, Z: np.maximum(trunk(X, Y, Z), Y - split - band), lo, vec(hi[0], split + band, hi[2])), 0.0,
        "pelvis")
    add(Fn(lambda X, Y, Z: np.maximum(trunk(X, Y, Z), split - band - Y), vec(lo[0], split - band, lo[2]), hi), 0.0,
        "torso")
    hw = b.hips[0]
    for s in (1, -1):
        # Buttocks, hanging over the backs of the thighs to the gluteal fold.
        g = b.glutes
        add(_ellipsoid((s * 0.068 * hw / 0.14, b.hip_y - 0.012 * g, -0.044 - 0.004 * (g - 1)),
                       (0.074 * g ** 0.5, 0.092, 0.06 * g ** 0.6), rot_z(s * 0.2) @ rot_x(-0.15)), 0.045, "pelvis")
        if b.bust > 0:
            r = 0.05 * (0.55 + 0.45 * b.bust)
            sag = 0.012 * max(b.bust - 0.6, 0) + 0.01 * b.age
            add(_ellipsoid((s * 0.075 * cw / 0.128, lm["nipple"] - 0.008 - sag, cd * 0.98 - r * 0.4),
                           (r * 1.05, r * 1.0, r * 0.85), rot_y(s * 0.3) @ rot_x(0.25)), 0.045, "torso")
    add(neck_cone(b), 0.02, "head")
    # Arms.
    for s in (1, -1):
        sh, el, wr = b.shoulder[s], b.elbow[s], b.wrist[s]
        # The arm hangs from its pivot, but its flesh is centred a little
        # inside it at the top, under the acromion.
        top = sh - vec(s * 0.029, 0.012, 0)
        add(_tube(top, el, s, upper_arm_radius(b), -0.02, 1.06, cap_lo=0.13), 0.025, side_name("arm", s))
        # Small blends where segments overlap end to end: a wide one would
        # swell the joint by a quarter of its width.
        add(_tube(el, wr, s, forearm_radius(b), -0.08, 1.0, cap_hi=0.06), 0.006, side_name("forearm", s))
    # Legs.
    for s in (1, -1):
        hp, kn, an = b.hip[s], b.knee[s], b.ankle[s]
        add(_tube(hp, kn, s, thigh_radius(b), -0.12, 1.06, cap_lo=0.22, cap_hi=0.1), 0.022, side_name("thigh", s))
        add(_tube(kn, an, s, shin_radius(b), -0.06, 1.03), 0.006, side_name("shin", s))
        # Foot: heel, arch and toes, splayed a little.
        f = b.feet
        s1 = b.shin[1]
        yaw = rot_y(s * 0.1)
        heel = an + vec(0, -0.04, -0.035) * f
        toe = an + yaw @ vec(0, -0.055, 0.17) * f
        add(Sphere(an + vec(0, -0.01, 0), s1 * 1.1), 0.02, side_name("shin", s))
        add(Cone(heel, toe, 0.036 * f, 0.03 * f), 0.03, side_name("shin", s))
        add(Ellipsoid(an + yaw @ vec(0, -0.058, 0.15) * f, (0.042 * f, 0.022 * f, 0.042 * f)), 0.025, side_name("shin", s))
    return out


def body_bounds(b, pad=0.06):
    lo = vec(-b.shoulder_x - 0.2, -0.02, -0.26 - 0.04 * b.belly)
    hi = vec(b.shoulder_x + 0.2, b.neck_y + 0.16, 0.32 + 0.14 * b.belly)
    return lo - pad * 0, hi


# --- Head ---------------------------------------------------------------------

def head_frame(b):
    """Head centre and a unit used to scale facial features."""
    return b.head_center, 0.1 * b.head


def _spline(knots, n=400):
    """Catmull-Rom through (y, value) knots sorted by y, tabulated for np.interp."""
    ys = np.array([k[0] for k in knots], float)
    vs = np.array([k[1] for k in knots], float)
    order = np.argsort(ys)
    ys, vs = ys[order], vs[order]
    out_y, out_v = [], []
    for i in range(len(ys) - 1):
        p0 = vs[max(i - 1, 0)]
        p1, p2 = vs[i], vs[i + 1]
        p3 = vs[min(i + 2, len(vs) - 1)]
        for t in np.linspace(0, 1, n // len(ys), endpoint=False):
            out_y.append(ys[i] + (ys[i + 1] - ys[i]) * t)
            out_v.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                                + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out_y.append(ys[-1])
    out_v.append(vs[-1])
    return np.array(out_y), np.array(out_v)


def _g(x, c, s):
    return np.exp(-((x - c) / s) ** 2)


def _ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# Head-local frame for the anatomical head: metres for an average adult,
# origin between the ear canals at eye height, Y up, Z toward the face.
# Eye line y = 0, vertex y = 0.115, chin y = -0.122.
EYE_X, EYE_Y, EYE_R = 0.0315, 0.0, 0.0122


LOWER_FACE = -0.043


def face_length(b):
    """Vertical scale the head applies to its profile (shorter for women)."""
    return b.face_long * (1 - 0.03 * (1.0 if b.female else 0.0))


def lower_face_scale(b):
    """How much shorter than average the face is below the nose bridge."""
    return 1.0 - 0.06 * (1.0 if b.female else 0.0)


def head_landmarks(b):
    """Where the anatomical head puts its features, in head-local metres."""
    fem = 1.0 if b.female else 0.0
    lid_open = 0.0041 * b.eye * (1 + 0.08 * fem)
    # Profile-space height (head_shape stretches the profile below LOWER_FACE
    # by the build's lower-face scale, so this is not scaled again here).
    mouth_y = -0.065 - 0.007 * (b.philtrum - 1)
    return dict(
        eye=EYE_X * (0.97 + 0.03 * b.eye) * b.eye_gap, eye_y=EYE_Y, eye_r=EYE_R * (0.96 + 0.04 * b.eye),
        eye_z=0.0655, upper_lid=lid_open * (1 - 0.5 * b.lids), lower_lid=0.0047, tilt=0.0012 + 0.0016 * b.eye_tilt,
        brow_y=0.021 + 0.003 * fem + 0.004 * b.brow_y, mouth_y=mouth_y,
        mouth_w=0.0255 * (1 + 0.1 * b.lips) * (1 - 0.04 * fem) * b.mouth_wide,
        nose_tip_y=nose_y(b, -0.030), female=fem,
    )


def nose_y(b, y):
    """Where a point `y` of the average nose lands for this nose length."""
    return 0.008 + (y - 0.008) * b.nose_len


def head_shape(b):
    """Signed distance (in head-local units) of the anatomical head without ears.

    The average head is a set of midline and width profiles; the character
    builder's sliders (see builder.py) reshape it: skull length and breadth,
    face width and length, jaw, chin, cheekbones, brow, nose, lips.
    """
    fem = 1.0 if b.female else 0.0
    L = face_length(b)
    # Sexual dimorphism: women have a softer brow ridge, a narrower, rounder jaw
    # and chin, a smaller nose and fuller, higher cheeks.
    jaw = b.jaw * (1 - 0.1 * fem)
    chin = b.chin * (1 - 0.15 * fem)
    nose = b.nose * (1 - 0.15 * fem)
    cheeks = b.cheeks * (1 + 0.12 * fem)
    brow = b.brow * (1 - 0.65 * fem)
    skull = b.skull * (1 - 0.03 * fem)
    lips = 1 + 0.35 * b.lips
    hollow = (1 - 0.8 * fem) * (2 - b.cheek_full)
    crease = 1 - 0.65 * fem + 1.4 * b.crease
    lower = lower_face_scale(b)
    jaw_soft = (1 - 0.8 * fem) * b.jaw_angle
    chin_w = b.chin_wide
    # Profile at the midline: front of the face plane (nose and lips added below).
    # Midline landmarks (head-local metres, eye line y = 0, ear axis z = 0):
    # glabella 0.018, nasion 0.006, subnasale -0.043, stomion -0.065,
    # mentolabial sulcus -0.083, pogonion -0.097, menton -0.113 (adult norms:
    # n-sn 51, sn-sto 22, sto-gn 48 mm). Nose and lips are added below as forms
    # on this face plane.
    front = _spline([(0.117, 0.0), (0.110, 0.038), (0.098, 0.060), (0.078, 0.078), (0.052, 0.088), (0.030, 0.094),
                     (0.018, 0.0965), (0.006, 0.091), (-0.010, 0.092), (-0.028, 0.095), (-0.043, 0.097),
                     (-0.056, 0.0965), (-0.068, 0.0955), (-0.083, 0.0885), (-0.097, 0.0862 + 0.004 * (chin - 1)),
                     (-0.104, 0.0835), (-0.110, 0.075), (-0.115, 0.062), (-0.119, 0.044), (-0.122, 0.024),
                     (-0.124, 0.0)])
    back = _spline([(0.117, 0.0), (0.108, 0.046), (0.090, 0.073), (0.060, 0.089), (0.030, 0.094), (0.000, 0.091),
                    (-0.030, 0.081), (-0.060, 0.064), (-0.090, 0.048), (-0.110, 0.040), (-0.118, 0.036)])
    # Widths: parietal (eu) 155, zygomatic 140, gonial 108 mm.
    width = _spline([(0.117, 0.0), (0.112, 0.032), (0.100, 0.056), (0.080, 0.071), (0.055, 0.0775), (0.030, 0.0775),
                     (0.010, 0.0735), (-0.010, 0.0695 * (0.97 + 0.03 * cheeks)), (-0.030, 0.0665),
                     (-0.052, 0.0605 * jaw), (-0.078, 0.0525 * jaw), (-0.090, 0.046 * (jaw * 0.6 + chin_w * 0.4)),
                     (-0.100, 0.040 * (0.85 + 0.15 * chin) * chin_w), (-0.108, 0.030 * chin_w),
                     (-0.115, 0.020 * chin_w), (-0.120, 0.010 * chin_w), (-0.124, 0.0)])
    nose_h = _spline([(0.008, 0.0), (0.0, 0.0022), (-0.010, 0.0055), (-0.019, 0.009), (-0.026, 0.0118),
                      (-0.030, 0.0125), (-0.034, 0.0108), (-0.038, 0.0068), (-0.042, 0.002), (-0.044, 0.0)])
    nose_w = _spline([(0.008, 0.006), (0.0, 0.0062), (-0.013, 0.0072), (-0.024, 0.0088), (-0.031, 0.0102),
                      (-0.038, 0.0098), (-0.044, 0.009)])
    lm = head_landmarks(b)
    cheek_y = -0.022 + 0.008 * b.cheek_y
    ridge_y = 0.019 + 0.004 * b.brow_y

    def dist(x, y, z):
        y = y / L
        # A shorter lower face: sample the average profile further down.
        y = np.where(y < LOWER_FACE, LOWER_FACE + (y - LOWER_FACE) / lower, y)
        ax = np.abs(x)
        below = _ss(0.03, -0.01, y)
        F = np.interp(y, *front) * skull ** 0.3 - 0.0035 * fem * _g(y, -0.07, 0.02)
        F = F + 0.005 * b.chin_out * _g(y, -0.116, 0.014)
        B = np.interp(y, *back) * skull * b.skull_long * (1 - 0.04 * fem)
        W = np.interp(y, *width) * skull ** 0.5 * b.skull_wide * (1 + (b.face_wide - 1 - 0.05 * fem) * below)
        # Superellipse cross-section: flatter across the face, rounder behind.
        D = np.where(z > 0, F, B)
        n = np.where(z > 0, 2.35, 2.05)
        Wc = np.maximum(W, 1e-4)
        Dc = np.maximum(D, 1e-4)
        rho = ((ax / Wc) ** n + (np.abs(z) / Dc) ** n) ** (1.0 / n)
        d = (rho - 1.0) * np.maximum(np.minimum(Wc, Dc), 0.025) * 0.92
        # Above the crown and below the jaw the section vanishes: stay outside.
        d = np.maximum(d, y - 0.117)
        # Under the jaw the section closes smoothly (a hard cut here leaves
        # creases where the neck joins).
        lo = -0.125 - y
        hk = np.maximum(0.012 - np.abs(d - lo), 0) / 0.012
        d = np.maximum(d, lo) + hk * hk * 0.012 * 0.25
        # Facial forms, as outward displacement on the front of the face.
        face = _ss(0.015, 0.06, z)
        bump = np.zeros_like(d)
        # Brow ridge and glabella over sunken eye sockets.
        bump += (0.0045 * brow) * _g(ax, 0.028, 0.022) * _g(y, ridge_y, 0.0075)
        bump += 0.0025 * brow * _g(ax, 0.0, 0.012) * _g(y, ridge_y - 0.005, 0.008)
        bump -= 0.0085 * _g(ax, lm["eye"], 0.0175) * _g(y, 0.0015, 0.0125)
        # Puffiness under the eyes with age.
        bump += 0.0012 * b.crease * _g(ax, lm["eye"], 0.012) * _g(y, -0.016, 0.0045)
        # Cheekbones, the hollow beneath them, cheek fat and temples.
        bump += 0.0055 * cheeks * _g(ax, 0.050 * b.face_wide, 0.017) * _g(y, cheek_y, 0.012)
        bump -= 0.0016 * hollow * _g(ax, 0.048, 0.013) * _g(y, -0.052, 0.013)
        bump += 0.0035 * (b.cheek_full - 1) * _g(ax, 0.042, 0.018) * _g(y, -0.062, 0.02)
        bump -= 0.0035 * _g(ax, 0.066, 0.012) * _g(y, 0.036, 0.018)
        # Nose: bridge to tip, then alar wings either side of the tip. Its
        # length stretches the profile down from the bridge.
        yn = 0.008 + (y - 0.008) / b.nose_len
        bridge = 1 + (b.nose_bridge - 1) * _ss(-0.036, -0.005, yn)
        nh = np.interp(yn, *nose_h) * nose * bridge
        nw = np.interp(yn, *nose_w) * (0.85 + 0.15 * nose) * (1 - 0.1 * fem) * b.nose_wide
        bump += nh * np.clip(1 - (ax / nw) ** 2, 0, 1) ** 1.4
        bump += 0.003 * (b.nose_tip - 1) * _g(ax, 0.0, 0.009) * _g(yn, -0.031, 0.006)
        # Alae: rounded wings either side of the tip, edged by the alar crease.
        ala_x = 0.0128 * (0.9 + 0.1 * nose) * b.nose_wide
        bump += 0.0062 * nose * _g(ax, ala_x, 0.0045) * _g(yn, -0.037, 0.0052)
        bump -= 0.0012 * nose * _g(ax, ala_x + 0.0058, 0.0016) * _g(yn, -0.036, 0.007)
        # Nostrils: shallow dents under the tip, either side of the columella.
        bump -= 0.0018 * nose * _g(ax, 0.0062 * b.nose_wide, 0.0028) * _g(yn, -0.041, 0.002)
        # Nasolabial folds: a crease from the nose wings to past the mouth corners, cheek fat above.
        t = np.clip((y - (-0.036)) / (-0.077 - (-0.036)), 0, 1)
        fold_x = (0.0215 + 0.0085 * t) * (0.6 + 0.4 * b.mouth_wide)
        on_line = _g(ax, fold_x, 0.0026 + 0.001 * b.crease) * _g(y, -0.055, 0.019)
        bump -= 0.0014 * crease * on_line
        bump += 0.0018 * (1 + 0.5 * fem) * b.cheek_full * _g(ax, fold_x + 0.007, 0.006) * _g(y, -0.054, 0.016)
        # Philtrum: a shallow groove with two ridges.
        mw = lm["mouth_w"]
        my = lm["mouth_y"]
        py = (my + nose_y(b, -0.043)) / 2
        bump -= 0.0011 * _g(ax, 0.0, 0.0028) * _g(y, py, 0.006)
        bump += 0.0007 * _g(ax, 0.0042, 0.0022) * _g(y, py, 0.006)
        # The lips themselves are modelled by the head mesh's mouth loops
        # (headmesh._model_lips); the sculpt only carries the face around them.
        # Mentolabial groove under the lower lip, then the chin pad.
        bump -= 0.0026 * _g(ax, 0.0, 0.016) * _g(y, -0.083, 0.005)
        bump += 0.004 * b.chin * _g(ax, 0.0, 0.015 * chin / b.chin * chin_w) * _g(y, -0.098, 0.009)
        d = d - bump * face
        # Jaw angle: a crisper corner below and behind the cheek.
        d -= 0.002 * jaw * jaw_soft * _g(ax, 0.054 * jaw, 0.01) * _g(y, -0.082, 0.011) * _ss(-0.03, 0.02, z)
        return d

    return dist


def head_prims(b, ears=True, head=True):
    """The head sculpt as ordered SDF operations; `ears` and `head` pick the parts."""
    c, u = head_frame(b)
    L = b.face_long
    k = u / 0.1
    out = []

    def add(p, kk, op="union", part="head"):
        if (part == "head" and head) or (part == "ears" and ears):
            out.append((p.tag("head"), kk * k, op))

    def at(x, y, z):
        return c + vec(x, y * L, z) * k

    shape = head_shape(b)
    lo, hi = c + vec(-0.09, -0.16, -0.12) * k, c + vec(0.09, 0.13, 0.13) * k
    add(Fn(lambda X, Y, Z: shape((X - c[0]) / k, (Y - c[1]) / k, (Z - c[2]) / k) * k, lo, hi), 0)
    # Soft tissue under the chin (submental fullness), so the jaw's underside
    # runs smoothly into the throat instead of undercutting the chin.
    add(Ellipsoid(at(0, -0.118, 0.028), vec(0.04, 0.014, 0.045) * k), 0.025)
    if b.double_chin > 0:
        dc = min(b.double_chin, 1.5)
        # Fat under the jaw, toward the throat rather than below the chin point.
        add(Ellipsoid(at(0, -0.108, -0.006 + 0.022 * dc), vec(0.045, 0.018, 0.035) * (0.75 + 0.25 * dc) * k), 0.03)
    lm = head_landmarks(b)
    # Eye sockets hold the eyeballs (drawn separately); eyelids close around them.
    for s in (1, -1):
        e = at(s * lm["eye"], lm["eye_y"], lm["eye_z"])
        r = lm["eye_r"] * k
        add(Sphere(e, r + 0.0005 * k), 0.0012, "subtract")
        up, low = lm["upper_lid"] * k, lm["lower_lid"] * k
        half = 0.0152 * k * (0.97 + 0.03 * b.eye)

        def lid(X, Y, Z, e=e, r=r, up=up, low=low, half=half, upper=True, s=s):
            dx = (X - e[0]) * s
            # Almond opening: lid edges meet at the corners; the outer corner sits a little higher.
            t = np.clip(dx / half, -1, 1)
            corner = lm["tilt"] * k * t
            edge = (up if upper else -low) * np.sqrt(np.clip(1 - t * t, 0, 1)) + corner
            shell = np.abs(np.sqrt((X - e[0]) ** 2 + (Y - e[1]) ** 2 + (Z - e[2]) ** 2) - (r + 0.0011 * k)) - 0.0011 * k
            cut = (e[1] + edge - Y) if upper else (Y - (e[1] + edge))
            front = (e[2] - 0.004 * k) - Z
            return np.maximum(np.maximum(shell, cut), front)

        lo_e, hi_e = e - vec(0.03, 0.03, 0.03) * k, e + vec(0.03, 0.03, 0.03) * k
        add(Fn(lambda X, Y, Z, f=lid: f(X, Y, Z, upper=True), lo_e, hi_e), 0.0018)
        add(Fn(lambda X, Y, Z, f=lid: f(X, Y, Z, upper=False), lo_e, hi_e), 0.0018)
    # Ears: helix rim, concha bowl and lobe, tilted back.
    for s in (1, -1):
        e = b.ears * k
        ear = at(s * 0.0745 * b.skull_wide, -0.014, -0.012)
        tilt = rot_z(-s * 0.08) @ rot_x(0.22) @ rot_y(s * 0.32 * b.ear_out)
        add(Ellipsoid(ear, vec(0.0085, 0.029, 0.018) * e, tilt), 0.008, part="ears")
        add(Torus(ear + vec(s * 0.006, 0.003, 0.0) * e, 0.0135 * e, 0.0028 * e, tilt @ rot_z(math.pi / 2)), 0.003,
            part="ears")
        add(Ellipsoid(ear + vec(s * 0.0085, 0.002, 0.003) * e, vec(0.0055, 0.0145, 0.0095) * e, tilt), 0.004, "subtract",
            part="ears")
        add(Ellipsoid(ear + vec(s * 0.002, -0.024, 0.002) * e, vec(0.005, 0.008, 0.007) * e, tilt), 0.004, part="ears")
    # Neck, kept inside the body neck.
    # Neck: just wider than the body's neck where they meet, so the body's
    # neck stays hidden inside it.
    add(Cone(at(0, -0.05, -0.03), b.headp + vec(0, -0.04, -0.005), b.neck * 0.84, b.neck * 1.06), 0.035)
    return out


def head_points(b):
    """Named facial landmarks used to place eyes, brows and mouth."""
    c, u = head_frame(b)
    L = b.face_long
    k = u / 0.1

    def at(x, y, z):
        return c + vec(x, y * L, z) * k

    return dict(
        eye={s: at(s * 0.037, 0.0, 0.088) for s in (1, -1)},
        brow={s: at(s * 0.04, 0.035, 0.1) for s in (1, -1)},
        mouth=at(0, -0.071, 0.1),
        nose=at(0, -0.03, 0.12),
        crown=at(0, 0.115, -0.01),
        unit=k,
    )


def head_bounds(b):
    c, u = head_frame(b)
    k = u / 0.1
    return c - vec(0.16, 0.22, 0.16) * k, c + vec(0.16, 0.16, 0.17) * k


# --- Hands --------------------------------------------------------------------

def hand_prims(b, s, grip=False):
    """A hand in the game frame hanging from the wrist, palm toward the thigh.

    Local frame: origin at the wrist, -Y along the hand, -X toward the palm side
    (for the left hand; mirrored for the right), +Z toward the thumb.
    """
    k = 0.1 * b.hands * (1.0 if not b.female else 0.9)
    s_ = float(s)
    frame = rot_z(s_ * ARM_OUT)

    def X(p):
        p = np.asarray(p, float) * (k / 0.1)
        p = np.array([p[0] * s_, p[1], p[2]])
        return b.wrist[s] + frame @ p

    out = []

    def add(p, kk):
        out.append((p.tag(side_name("forearm", s)), kk))

    add(Cone(X((0, 0.03, 0)), X((0, -0.01, 0)), 0.026 * k / 0.1, 0.026 * k / 0.1), 0)
    add(Box(X((0.0, -0.052, 0.004)), vec(0.017, 0.046, 0.039) * (k / 0.1), 0.016 * k / 0.1, frame), 0.02)
    # Fingers: index at the front (+Z), curled toward the palm (-X).
    fingers = [(0.026, 0.07), (0.008, 0.078), (-0.01, 0.072), (-0.027, 0.058)]
    for i, (z, length) in enumerate(fingers):
        base = np.array([0.002, -0.092, z])
        curl = [0.18 + 0.05 * i, 0.32 + 0.05 * i, 0.3] if not grip else [1.25, 1.45, 1.05]
        p = base
        ang = 0.0
        seg = [0.44, 0.32, 0.24]
        r = 0.0098 if i < 3 else 0.0088
        for j in range(3):
            ang += curl[j]
            dvec = np.array([-math.sin(ang), -math.cos(ang), (z * 0.08)])
            q = p + dvec * length * seg[j]
            add(Cone(X(p), X(q), r * k / 0.1, (r - 0.0008) * k / 0.1), 0.006 if j == 0 else 0.003)
            p = q
            r -= 0.0006
    # Thumb from the heel of the palm, angled forward and across.
    t0 = np.array([-0.008, -0.03, 0.032])
    t1 = t0 + (np.array([-0.012, -0.035, 0.02]) if not grip else np.array([-0.03, -0.03, 0.006]))
    t2 = t1 + (np.array([-0.012, -0.03, 0.006]) if not grip else np.array([-0.022, -0.012, -0.018]))
    add(Cone(X(t0), X(t1), 0.0135 * k / 0.1, 0.011 * k / 0.1), 0.012)
    add(Cone(X(t1), X(t2), 0.011 * k / 0.1, 0.0095 * k / 0.1), 0.004)
    return out


def grip_point(b, s=-1):
    """Where a gripping right hand holds a handle (handle runs along Z)."""
    k = b.hands * (1.0 if not b.female else 0.9)
    p = np.array([s * -0.022, -0.105, 0.0]) * k
    return b.wrist[s] + rot_z(s * ARM_OUT) @ p


def hand_bounds(b, s):
    w = b.wrist[s]
    return w - vec(0.09, 0.24, 0.09), w + vec(0.09, 0.06, 0.09)


# --- Weights ------------------------------------------------------------------

TAU = {"pelvis": 0.03, "torso": 0.03, "head": 0.012, "arm_l": 0.014, "arm_r": 0.014, "forearm_l": 0.011,
       "forearm_r": 0.011, "thigh_l": 0.02, "thigh_r": 0.02, "shin_l": 0.011, "shin_r": 0.011}


def paint_weights(P, prims, allowed=None):
    """Soft ownership weights from tagged primitive distances: max four bones, normalised."""
    P = np.asarray(P, float)
    X, Y, Z = P[:, 0], P[:, 1], P[:, 2]
    groups = {}
    for p, _k in prims:
        if allowed is not None and p.group not in allowed:
            continue
        d = p.dist(X, Y, Z)
        groups[p.group] = d if p.group not in groups else np.minimum(groups[p.group], d)
    names = list(groups)
    D = np.stack([groups[n] for n in names], 1)
    dmin = D.min(1, keepdims=True)
    tau = np.array([TAU[n] for n in names])[None, :]
    W = np.exp(-(D - dmin) / tau)
    out = np.zeros((len(P), len(BONES)))
    for i, n in enumerate(names):
        out[:, BONES.index(n)] = W[:, i]
    return limit4(out)


def limit4(W):
    W = W.copy()
    W[W < 0.01] = 0
    order = np.argsort(-W, axis=1)
    keep = np.zeros_like(W, dtype=bool)
    rows = np.arange(len(W))[:, None]
    keep[rows, order[:, :4]] = True
    W[~keep] = 0
    s = W.sum(1, keepdims=True)
    s[s == 0] = 1
    return W / s


def rigid(n, bone):
    W = np.zeros((n, len(BONES)))
    W[:, BONES.index(bone)] = 1
    return W

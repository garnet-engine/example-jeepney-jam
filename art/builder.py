"""Character builder: sliders with realistic ranges, sampled into varied people.

Like the character creators in many games, a person is a set of slider values
rather than a fixed preset. Each slider has a range and, per sex, a population
distribution (mean and spread) drawn from anthropometric data for Southeast
Asian adults. `sample()` draws a random person; `body_build()` and
`face_params()` turn slider values into the measurements `anatomy.Build`
sculpts from.

Sliders are split in two:

* body sliders (stature, weight, muscle, proportions, skull shape) shape the
  body and skull and are shared by every face baked into one body model, since
  clothes and hair are fitted to them;
* face sliders (jaw, chin, cheeks, brow, eyes, nose, lips, ears, age marks)
  vary per head.
"""
import math
import random

import anatomy as A


class Slider:
    def __init__(self, name, lo, hi, male, female=None, doc=""):
        self.name, self.lo, self.hi = name, lo, hi
        self.male = male              # (mean, sd)
        self.female = female or male  # (mean, sd)
        self.doc = doc

    def draw(self, rng, female):
        mean, sd = self.female if female else self.male
        return min(max(rng.gauss(mean, sd), self.lo), self.hi)


# --- Body ---------------------------------------------------------------------
# Stature in metres (Filipino adults: men ~1.64 m, women ~1.52 m). The rest are
# unitless: -1..1 around average, or multipliers around 1.
BODY = [
    Slider("stature", 1.45, 1.85, (1.645, 0.06), (1.525, 0.055), "standing height, metres"),
    Slider("weight", -1.0, 1.6, (0.1, 0.55), (0.15, 0.55), "thin (-1) to obese (1.6)"),
    Slider("muscle", -1.0, 1.0, (0.05, 0.4), (-0.15, 0.35), "slight to muscular"),
    Slider("legs", -1.0, 1.0, (0.0, 0.4), (0.0, 0.4), "leg length relative to torso"),
    Slider("arms", -1.0, 1.0, (0.0, 0.35), (0.0, 0.35), "arm length"),
    Slider("shoulders", -1.0, 1.0, (0.0, 0.4), (0.0, 0.4), "shoulder breadth"),
    Slider("hips", -1.0, 1.0, (0.0, 0.4), (0.0, 0.45), "pelvis breadth"),
    Slider("bust", 0.5, 1.6, (0.0, 0.0), (1.0, 0.2), "bust size (women)"),
    Slider("belly", -1.0, 1.0, (0.0, 0.4), (0.0, 0.4), "belly beyond what weight gives"),
    Slider("glutes", -1.0, 1.0, (0.0, 0.35), (0.1, 0.35), "seat"),
    Slider("neck", -1.0, 1.0, (0.0, 0.35), (0.0, 0.35), "neck thickness"),
    Slider("posture", 0.0, 1.0, (0.2, 0.2), (0.15, 0.2), "upright to slouched"),
    Slider("age", 0.0, 1.0, (0.35, 0.25), (0.35, 0.25), "18 (0) to 75 (1)"),
    # Skull: shared by all faces on a body so hair and hats fit.
    Slider("head", 0.94, 1.06, (1.0, 0.02), (1.0, 0.02), "head size"),
    Slider("skull_long", 0.93, 1.07, (1.0, 0.025), (1.0, 0.025), "skull length front to back"),
    Slider("skull_wide", 0.94, 1.07, (1.01, 0.02), (1.0, 0.02), "skull breadth"),
    Slider("face_long", 0.94, 1.06, (1.0, 0.02), (1.0, 0.02), "face height"),
]

# --- Face ---------------------------------------------------------------------
FACE = [
    Slider("face_wide", 0.93, 1.07, (1.0, 0.025), (1.0, 0.025), "cheekbone-to-jaw breadth"),
    Slider("jaw", 0.88, 1.12, (1.0, 0.045), (1.0, 0.045), "jaw breadth"),
    Slider("jaw_angle", 0.4, 1.6, (1.0, 0.25), (0.8, 0.2), "soft to angular jaw corner"),
    Slider("chin", 0.85, 1.2, (1.0, 0.06), (0.98, 0.06), "chin height and mass"),
    Slider("chin_out", -1.0, 1.0, (0.0, 0.35), (-0.1, 0.3), "receding to projecting chin"),
    Slider("chin_wide", 0.8, 1.2, (1.0, 0.07), (0.95, 0.06), "chin breadth"),
    Slider("cheeks", 0.8, 1.3, (1.05, 0.08), (1.05, 0.08), "cheekbone prominence"),
    Slider("cheek_y", -1.0, 1.0, (0.0, 0.35), (0.15, 0.35), "cheekbone height"),
    Slider("cheek_full", 0.6, 1.5, (1.0, 0.15), (1.08, 0.15), "cheek fat"),
    Slider("brow", 0.6, 1.5, (1.0, 0.15), (1.0, 0.15), "brow ridge"),
    Slider("brow_y", -1.0, 1.0, (0.0, 0.35), (0.1, 0.35), "eyebrow height"),
    Slider("brow_thick", 0.6, 1.5, (1.05, 0.15), (0.9, 0.15), "eyebrow thickness"),
    Slider("brow_arch", 0.3, 1.8, (0.8, 0.25), (1.2, 0.3), "eyebrow arch"),
    Slider("eye", 0.85, 1.2, (1.0, 0.06), (1.05, 0.06), "eye size"),
    Slider("eye_gap", 0.98, 1.14, (1.055, 0.03), (1.05, 0.03), "eye spacing (Southeast Asian intercanthal ~35 mm)"),
    Slider("eye_tilt", -1.0, 1.0, (0.1, 0.35), (0.25, 0.35), "canthal tilt"),
    Slider("lids", 0.0, 0.7, (0.15, 0.12), (0.12, 0.1), "heavy upper lids"),
    Slider("nose", 0.8, 1.3, (1.0, 0.08), (1.0, 0.07), "nose size"),
    Slider("nose_len", 0.88, 1.12, (1.0, 0.04), (1.0, 0.04), "nose length"),
    Slider("nose_bridge", 0.5, 1.4, (0.85, 0.15), (0.82, 0.15), "nose bridge height (low bridges are common)"),
    Slider("nose_wide", 0.85, 1.2, (1.0, 0.06), (1.0, 0.06), "nose breadth"),
    Slider("nose_tip", 0.7, 1.5, (1.05, 0.15), (1.0, 0.15), "nose tip size"),
    Slider("mouth_wide", 0.88, 1.14, (1.0, 0.04), (0.98, 0.04), "mouth width"),
    Slider("lip_up", 0.6, 1.5, (0.95, 0.15), (1.05, 0.15), "upper lip fullness"),
    Slider("lip_low", 0.6, 1.5, (1.0, 0.15), (1.1, 0.15), "lower lip fullness"),
    Slider("philtrum", 0.85, 1.2, (1.0, 0.06), (0.97, 0.05), "nose-to-mouth length"),
    Slider("ears", 0.85, 1.2, (1.0, 0.06), (0.97, 0.06), "ear size"),
    Slider("ear_out", 0.6, 1.6, (1.0, 0.2), (1.0, 0.2), "ear protrusion"),
]

BODY_NAMES = [s.name for s in BODY]
FACE_NAMES = [s.name for s in FACE]


def sample(rng, female, sliders=BODY + FACE, **fixed):
    """Random slider values for one person; `fixed` pins any slider."""
    out = {s.name: s.draw(rng, female) for s in sliders}
    out.update(fixed)
    return out


# Reference measurements (game frame, metres) for an average man and woman.
REF_MALE = dict(
    height=1.68, hip_y=0.855, hip_x=0.088, knee_y=0.475, ankle_y=0.078, neck_y=1.395, shoulder_x=0.198,
    shoulder_drop=0.042, upper=0.289, fore=0.245, thigh=(0.082, 0.054), shin=(0.054, 0.035), arm=(0.0515, 0.042),
    forearm=(0.040, 0.030), chest=(0.1375, 0.165, 0.104), waist=(0.118, 0.12, 0.108), hips=(0.13, 0.1, 0.125),
    neck=0.0535, glutes=1.5, hands=1.0, feet=1.0,
)
REF_FEMALE = dict(
    height=1.57, hip_y=0.81, hip_x=0.085, knee_y=0.448, ankle_y=0.074, neck_y=1.3, shoulder_x=0.181,
    shoulder_drop=0.036, upper=0.27, fore=0.225, thigh=(0.085, 0.052), shin=(0.05, 0.032), arm=(0.048, 0.039),
    forearm=(0.035, 0.026), chest=(0.128, 0.15, 0.097), waist=(0.1035, 0.11, 0.096), hips=(0.135, 0.1, 0.108),
    neck=0.046, glutes=1.12, hands=0.94, feet=0.9,
)


def body_build(name, female, s, face=None):
    """An anatomy.Build from body slider values `s` (plus an optional face)."""
    ref = REF_FEMALE if female else REF_MALE
    w, m = s["weight"], s["muscle"]
    fat = max(w, 0.0)
    thin = min(w, 0.0)
    age = s["age"]
    k = s["stature"] / ref["height"]
    leg = 1 + 0.03 * s["legs"]
    arm = 1 + 0.035 * s["arms"]

    def g(base, f):
        return tuple(v * f for v in base) if isinstance(base, tuple) else base * f

    kw = dict(
        female=female, height=s["stature"],
        hip_y=ref["hip_y"] * k * leg, knee_y=ref["knee_y"] * k * leg, ankle_y=ref["ankle_y"] * k,
        neck_y=ref["neck_y"] * k, shoulder_drop=ref["shoulder_drop"] * (1 + 0.2 * age),
        upper=ref["upper"] * k * arm, fore=ref["fore"] * k * arm,
        # The acromions are bone: fat fills out the deltoids (arm girth), not this.
        shoulder_x=ref["shoulder_x"] * k ** 0.5 * (1 + 0.065 * s["shoulders"] + 0.035 * m),
        # Narrow hips narrow the pelvis's flesh, not the hip joints: closer
        # joints would press the inner thighs into each other.
        hip_x=ref["hip_x"] * (1 + 0.04 * max(s["hips"], 0.0) + 0.03 * fat),
        # Girths: fat adds most around the middle, muscle to limbs and chest.
        chest=(ref["chest"][0] * (1 + 0.06 * fat + 0.11 * thin + 0.03 * m), ref["chest"][1] * k * (1 + 0.04 * fat),
               ref["chest"][2] * (1 + 0.17 * fat + 0.12 * thin + 0.05 * m)),
        waist=(ref["waist"][0] * (1 + 0.1 * fat + 0.1 * thin - 0.03 * m), ref["waist"][1] * k * (1 + 0.08 * fat),
               ref["waist"][2] * (1 + 0.2 * fat + 0.12 * thin)),
        hips=(ref["hips"][0] * (1 + 0.06 * s["hips"] + 0.08 * fat + 0.06 * thin), ref["hips"][1] * k * (1 + 0.06 * fat),
              ref["hips"][2] * (1 + 0.2 * fat + 0.06 * thin)),
        thigh=g(ref["thigh"], 1 + 0.15 * fat + 0.11 * thin + 0.06 * m),
        shin=g(ref["shin"], 1 + 0.1 * w + 0.05 * m),
        arm=g(ref["arm"], 1 + 0.13 * fat + 0.11 * thin + 0.09 * m),
        forearm=g(ref["forearm"], 1 + 0.12 * w + 0.08 * m),
        neck=ref["neck"] * (1 + 0.1 * w + 0.07 * m + 0.06 * s["neck"]),
        pecs=0.0 if female else max(0.85 + 0.35 * m + 0.25 * fat, 0.45),
        bust=s["bust"] * (1 + 0.35 * fat + 0.12 * thin) if female else 0.0,
        # A belly only as big as the rest of the build carries: it grows with
        # weight (and a little with age), and the slider only shifts it within
        # what that weight allows.
        belly=min(max(0.0, 0.5 * (w - 0.2) + 0.2 * age * fat + 0.15 * s["belly"] * fat), 0.15 + 0.5 * fat, 0.8),
        glutes=ref["glutes"] * (1 + 0.18 * w + 0.1 * s["glutes"]),
        trap=1 + 0.25 * m,
        slouch=0.6 * s["posture"] + 0.4 * age,
        hands=ref["hands"] * k ** 0.5 * (1 + 0.04 * w), feet=ref["feet"] * k ** 0.6,
        head=s["head"] * (0.96 if female else 1.0) * k ** 0.25,
        skull_long=s["skull_long"], skull_wide=s["skull_wide"], face_long=s["face_long"], age=age,
    )
    if face:
        kw.update(face_build(female, face, weight=w, age=age))
    return A.Build(name, **kw)


def face_build(female, f, weight=0.0, age=0.3):
    """Build fields for face slider values `f`; weight and age leave their marks."""
    fat = max(weight, 0.0)
    kw = {n: f[n] for n in FACE_NAMES if n in f}
    age = f.get("age", age)
    kw["cheek_full"] = f["cheek_full"] * (1 + 0.15 * weight) * (1 - 0.15 * max(age - 0.5, 0))
    kw["double_chin"] = max(0.0, 0.7 * (fat - 0.3)) + 0.25 * max(age - 0.5, 0)
    kw["crease"] = max(0.0, age - 0.25) * 1.2
    kw["lids"] = min(f["lids"] + 0.4 * max(age - 0.4, 0), 0.8)
    kw["lips"] = -0.4 * max(age - 0.5, 0)
    kw["jaw"] = f["jaw"] * (1 + 0.03 * fat)
    return kw


def describe(values):
    return ", ".join(f"{k}={v:.2f}" for k, v in values.items())


def girth(s):
    """The runtime girth a body's weight and muscle correspond to."""
    return 1.07 + 0.3 * s["weight"] + 0.05 * s["muscle"]


if __name__ == "__main__":
    rng = random.Random(1)
    for female in (False, True):
        print("female" if female else "male", describe(sample(rng, female)))

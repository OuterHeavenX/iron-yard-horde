"""High-detail zombie sculpts: a CC0 human body shaped, dressed, torn and painted by code.

sculpt(kind) returns the high-detail Blender objects plus the shaped Human, ready for baking.
"""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import numpy as np
from scipy.spatial import cKDTree
import bpy
import bl
from human import Human
from noise3 import perlin, fbm, ridged, worley, smooth, mix, warp

EXPR = "expression/units/caucasian/"

REGIONS = {
    "head": ["head"], "neck": ["neck_01"], "torso": ["spine_01", "spine_02", "spine_03", "pelvis", "clavicle_l", "clavicle_r"],
    "uarm": ["upperarm_l", "upperarm_r"], "larm": ["lowerarm_l", "lowerarm_r"],
    "hand": ["hand_l", "hand_r"] + [f"{f}_0{i}_{s}" for f in ("index", "middle", "ring", "pinky", "thumb") for i in (1, 2, 3) for s in "lr"],
    "thigh": ["thigh_l", "thigh_r"], "calf": ["calf_l", "calf_r"], "foot": ["foot_l", "foot_r", "ball_l", "ball_r"],
}

KINDS = {
    # Slow, common: flannel shirt and jeans
    "walker": dict(macro=("male", "old", 0.32, 0.22, 0.52), morphs=[(EXPR + "mouth-open", .85), (EXPR + "mouth-retraction", .6),
        ("cheek/l-cheek-volume-decr", 1), ("cheek/r-cheek-volume-decr", 1), (EXPR + "neck-platysma", .9),
        (EXPR + "eyebrows-left-down", .8), (EXPR + "eyebrows-right-down", .8), ("asym/asym-jaw-1-l", .8)],
        skin=[(.50, .52, .42), (.36, .33, .34), (.58, .54, .40)], shirt="plaid", shirt_hem=0.02, sleeve=0.55, pants="denim", pants_hem=0.05,
        shoes=True, hair=.75, rib_wound=(1, 1.22), seed=3, eye=(1.0, .82, .45)),
    # Fast and thin: dark T-shirt with a white print, bare feet
    "runner": dict(macro=("female", "young", 0.45, 0.08, 0.5), morphs=[(EXPR + "mouth-open", 1.0), (EXPR + "mouth-retraction", .8),
        ("cheek/l-cheek-volume-decr", 1), ("cheek/r-cheek-volume-decr", 1), (EXPR + "neck-platysma", 1),
        (EXPR + "eyebrows-left-down", 1), (EXPR + "eyebrows-right-down", 1), ("asym/asym-jaw-2-r", .7)],
        skin=[(.56, .52, .46), (.44, .33, .34), (.42, .44, .38)], shirt="tee", shirt_hem=0.03, sleeve=0.40, pants="cargo", pants_hem=0.20,
        shoes=False, hair=1.0, rib_wound=(-1, 1.16), seed=11, eye=(1.0, .35, .2)),
    # Fat, swollen, glowing: bursts when killed
    "bloater": dict(macro=("male", "young", 0.1, 1.0, 0.55), morphs=[(EXPR + "mouth-open", .7), (EXPR + "neck-platysma", .3),
        ("asym/asym-cheek-1-l", 1), ("asym/asym-cheek-2-r", 1), (EXPR + "eyebrows-left-down", 1)],
        skin=[(.52, .55, .36), (.40, .34, .30), (.60, .58, .30)], shirt="torn_white", shirt_hem=0.16, sleeve=0.25, pants="work", pants_hem=0.16,
        shoes=True, hair=.2, rib_wound=None, pustules=True, belly=1.0, seed=23, eye=(.75, 1.0, .25)),
    # Huge: the tank and the boss
    "brute": dict(macro=("male", "young", 1.0, 0.85, 1.0), morphs=[(EXPR + "mouth-open", .9), (EXPR + "mouth-retraction", 1),
        (EXPR + "neck-platysma", 1), (EXPR + "eyebrows-left-down", 1), (EXPR + "eyebrows-right-down", 1),
        ("asym/asym-jaw-3-l", 1)],
        skin=[(.46, .44, .40), (.40, .26, .26), (.34, .38, .34)], shirt=None, shirt_hem=0, sleeve=0, pants="cargo", pants_hem=0.30,
        shoes=False, hair=0.0, rib_wound=(1, 1.45), spikes=True, seed=41, eye=(1.0, .25, .1)),
    # Tall, thin and pale in a hospital gown: screams, and the others come
    "screamer": dict(macro=("female", "old", 0.22, 0.03, 0.80), morphs=[(EXPR + "mouth-open", 2.3), (EXPR + "mouth-retraction", 1.0),
        ("cheek/l-cheek-volume-decr", 1.3), ("cheek/r-cheek-volume-decr", 1.3), (EXPR + "neck-platysma", 1.4),
        (EXPR + "eyebrows-left-down", .5), (EXPR + "eyebrows-right-down", .5)],
        skin=[(.66, .66, .67), (.47, .42, .50), (.72, .70, .64)], shirt="gown", shirt_hem=0.02, sleeve=0.34, pants=None, pants_hem=0,
        shoes=False, hair=1.25, long_hair=True, rib_wound=None, throat=True, seed=57, eye=(1.0, .95, .85)),
    # Alive! Somebody to rescue: orange safety vest with reflecting bands, so that nobody shoots them by mistake
    "survivor": dict(macro=("male", "young", 0.56, 0.5, 0.5), morphs=[(EXPR + "mouth-open", .22)], living=True,
        skin=[(.80, .60, .48), (.72, .50, .40), (.84, .65, .53)], shirt="vest", shirt_hem=-0.03, sleeve=0.93, pants="denim", pants_hem=0.03,
        shoes=True, hair=2.0, rib_wound=None, seed=7, eye=(.24, .15, .09)),
}


def srgb(c):
    c = np.asarray(c, np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


class Field:
    """Region weights at any point, interpolated from the base mesh."""

    def __init__(self, h, world, verts):
        self.tree = cKDTree(world[verts])
        ww = h.weights()["weights"]
        dense = {}
        for r, names in REGIONS.items():
            a = np.zeros(len(world), np.float32)
            for n in names:
                for i, w in ww[n]:
                    a[int(i)] += w
            dense[r] = a[verts]
        side = np.zeros(len(world), np.float32)
        self.dense = dense

    def __call__(self, p):
        d, i = self.tree.query(p, k=4, workers=-1)
        w = 1.0 / (d + 1e-4) ** 2
        w /= w.sum(1, keepdims=True)
        return {r: (a[i] * w).sum(1) for r, a in self.dense.items()}


def fold_noise(p, t, freq_t, freq_a, seed, amt=1.0):
    """Creases across a limb: quick changes along t, slow around it."""
    q = np.stack([p[:, 0] * freq_a, p[:, 1] * freq_a, t * freq_t], 1)
    q = warp(q, 0.8, 0.55, seed)
    return amt * (ridged(q, 1.0, 2, seed) - 0.62)


def sculpt(kind, detail=2):
    cfg = KINDS[kind]; living = cfg.get("living", False)
    seed = cfg["seed"]
    g, age, mus, wei, hei = cfg["macro"]
    h = Human()
    h.macro(g, age, mus, wei, hei)
    for t, w in cfg["morphs"]:
        h.target(t, w)
    W = h.world()
    bodyv = np.concatenate([h._group_verts("body"), h._group_verts("helper-tights")])
    field = Field(h, W, bodyv)
    J = {k: h.joint(k, W) for k in ("joint-l-shoulder", "joint-l-elbow", "joint-l-hand", "joint-l-knee", "joint-l-ankle", "joint-l-upper-leg",
                                    "joint-pelvis", "joint-spine-1", "joint-spine-2", "joint-spine-4", "joint-head", "joint-head-2", "joint-mouth", "joint-l-eye", "joint-r-eye", "joint-neck")}
    H = J["joint-head-2"][2]
    out = []

    def arm_t(p):
        """0 at the shoulder, 1 at the wrist (either side)."""
        a, b, c = J["joint-l-shoulder"], J["joint-l-elbow"], J["joint-l-hand"]
        q = p.copy()
        q[:, 0] = np.abs(q[:, 0])
        l1, l2 = np.linalg.norm(b - a), np.linalg.norm(c - b)
        t1 = ((q - a) @ (b - a)) / l1
        t2 = ((q - b) @ (c - b)) / l2
        return np.where(t2 > 0, (l1 + t2), np.minimum(t1, l1)) / (l1 + l2)

    # ---------------------------------------------------------------- skin
    v, f, _ = h.submesh(["body"], W)
    body = bl.make_mesh("skin", v, f)
    bl.apply_mod(body, "SUBSURF", levels=detail, render_levels=detail)
    p, n = bl.co(body), bl.normals(body)
    R = field(p)
    S = [srgb(c) for c in cfg["skin"]]
    m1 = smooth(-.25, .35, fbm(p, 7, 4, seed))
    m2 = smooth(.05, .5, fbm(p, 13, 3, seed + 5))
    col = mix(S[0], S[1], m1)
    col = mix(col, S[2], m2 * .6)
    col *= (1 + .18 * fbm(p, 60, 3, seed + 9))[:, None]
    disp = .0016 * fbm(p, 45, 3, seed + 2) + .0006 * perlin(p, 190, seed + 4)
    rough = .58 + .12 * fbm(p, 30, 2, seed + 7)
    # Loose, wrinkled skin
    wr = ridged(warp(p, 9, .03, seed), 38, 2, seed + 6)
    disp += -.0016 * smooth(.78, .97, wr)
    # Veins
    q = warp(p, 6, .05, seed + 1)
    vein = smooth(.90, .985, 1 - np.abs(perlin(q, 11, seed + 12)) * 1.6) * smooth(-.1, .35, fbm(p, 3.2, 2, seed + 13))
    if living: vein = vein * 0
    col = mix(col, srgb((.20, .13, .22)), vein * .75)
    disp += .0018 * vein
    # Dead shadows round the eyes, darker hands and feet
    ex = np.minimum(np.linalg.norm(p - J["joint-l-eye"], axis=1), np.linalg.norm(p - J["joint-r-eye"], axis=1))
    sock = smooth(.050, .018, ex) * R["head"]
    col = mix(col, srgb((.13, .07, .08)), sock * (.22 if living else .85))
    disp -= (.0008 if living else .0035) * smooth(.046, .024, ex) * R["head"]
    grime = np.clip(R["hand"] * smooth(-.4, .5, fbm(p, 16, 3, seed + 21)) + smooth(.30, .02, p[:, 2]) * .8, 0, 1)
    col = mix(col, srgb((.12, .09, .07)), grime * (.18 if living else .72))
    # Ragged wounds: dark wet flesh sunk below the skin
    d1, d2 = worley(warp(p, 14, .02, seed + 3), 5.2, seed + 31, True)
    pick = smooth(.12, .3, fbm(p, 2.7, 2, seed + 33))
    wound = smooth(.30, .20, d1 + .10 * fbm(p, 42, 3, seed + 35)) * pick
    wound *= 1 - smooth(.10, .035, ex)
    if living: wound = wound * 0
    rib = np.zeros(len(p), np.float32)
    if cfg.get("rib_wound"):
        side, zc = cfg["rib_wound"]
        c = np.array([side * .115, -.075, zc * H / 1.80])
        q = (p - c) / np.array([.085, .11, .115])
        rad = np.linalg.norm(q, axis=1) + .22 * fbm(p, 22, 3, seed + 41)
        rib = smooth(1.02, .86, rad) * (R["torso"] > .3)
        wound = np.maximum(wound, rib)
    edge = np.clip(wound * (1 - wound) * 4, 0, 1)
    flesh = mix(srgb((.34, .035, .025)), srgb((.12, .012, .012)), smooth(-.3, .4, fbm(p, 55, 3, seed + 37)))
    flesh = mix(flesh, srgb((.48, .16, .11)), smooth(.55, .85, ridged(p, 70, 2, seed + 38)) * .5)
    col = mix(col, flesh, wound)
    disp += -.0075 * wound + .0035 * edge + .002 * wound * fbm(p, 60, 2, seed + 39)
    rough = np.where(wound > .3, .28, rough)
    if rib.max() > 0:
        bone = .5 + .5 * np.sin((p[:, 2] + .35 * np.abs(p[:, 0]) + .25 * p[:, 1]) * 2 * np.pi / .034)
        bone = smooth(.45, .8, bone) * smooth(.75, 1.0, rib)
        col = mix(col, srgb((.70, .60, .43)) * (1 + .25 * fbm(p, 50, 3, seed))[:, None], bone * .92)
        col = mix(col, srgb((.03, .006, .006)), (1 - bone) * smooth(.8, 1, rib) * .8)
        disp += -.018 * rib * (1 - bone) + .004 * bone
        rough = np.where(bone > .5, .5, rough)
    # Blood round the mouth, down the chin, and on the hands
    dm = np.linalg.norm((p - (J["joint-mouth"] + np.array([0, -.075, -.03]))) * np.array([1, 1, .62]), axis=1)
    streak = fbm(p * np.array([1, 1, .16]), 60, 3, seed + 51)
    blood = smooth(.060, .022, dm + .030 * streak) * (R["head"] + R["neck"])
    chest = smooth(.15, .0, np.abs(p[:, 0]) + .05 * streak) * smooth(J["joint-spine-2"][2] - .1, J["joint-neck"][2], p[:, 2]) * (p[:, 1] < 0) * smooth(-.1, .35, streak + .15)
    hands = R["hand"] * smooth(-.25, .3, fbm(p, 18, 3, seed + 53)) * .9
    blood = np.clip(np.maximum.reduce([blood, chest * .8, hands]), 0, 1) * (0 if living else 1)
    if living:                    # warm lips and cheeks, a day's beard
        col = mix(col, srgb((.62, .30, .27)), smooth(.030, .012, dm) * R["head"] * .55); jaw = smooth(.085, .045, dm) * R["head"] * smooth(-.03, -.07, p[:, 1] - J["joint-head"][1]); col = mix(col, srgb((.24, .17, .14)), jaw * (.30 + .25 * fbm(p, 220, 2, seed)))
    col = mix(col, srgb((.23, .018, .014)), blood * .92)
    rough = mix(rough, np.full(len(p), .34, np.float32), blood * .8)
    # Hair: patchy, matted
    if cfg["hair"] > 0:
        hd = (p[:, 2] - J["joint-head"][2]) / (J["joint-head-2"][2] - J["joint-head"][2])
        back = p[:, 1] - J["joint-head"][1]
        scalp = smooth(.50, .62, hd + 1.9 * back + .06 * fbm(p, 40, 2, seed)) * R["head"] * smooth(.02, .05, ex)
        scalp *= (np.abs(p[:, 0]) < .066 + .3 * np.maximum(0, hd - .7)) | (hd > .62) | (back > .02)
        patch = smooth(1.05 - cfg["hair"] * 1.2, 1.25 - cfg["hair"] * 1.2, .5 + .5 * fbm(p, 14, 3, seed + 61))
        hairm = np.clip(scalp * patch, 0, 1)
        strands = ridged(np.stack([p[:, 0] * 200, p[:, 1] * 55, p[:, 2] * 28], 1), 1, 2, seed + 63)
        col = mix(col, srgb((.26, .16, .09) if living else (.09, .07, .055)) * (.5 + 1.2 * strands)[:, None], hairm * .95)
        disp += hairm * (.006 + .008 * strands)
        rough = np.where(hairm > .4, .62, rough)
    emis = np.zeros((len(p), 3), np.float32)
    if cfg.get("pustules"):
        w1 = worley(warp(p, 5, .04, seed + 71), 8.5, seed + 72)
        area = np.clip(R["torso"] + R["uarm"] + R["neck"] * .7 + R["head"] * .35 + R["thigh"] * .25, 0, 1) * smooth(-.18, .22, fbm(p, 2.4, 2, seed + 73))
        area = np.maximum(area, R["torso"] * smooth(.05, -.09, p[:, 1]) * .9)
        pus = smooth(.36, .10, w1) * area
        disp += .040 * pus ** .7
        core = smooth(.30, .75, pus)
        col = mix(col, srgb((.62, .74, .18)), core * .9)
        col = mix(col, srgb((.35, .10, .08)), np.clip(pus * (1 - pus) * 3.2, 0, 1) * .55)
        emis += core[:, None] * srgb((.45, .85, .10)) * .85
        rough = mix(rough, np.full(len(p), .18, np.float32), core)
        disp += .05 * cfg["belly"] * smooth(.33, 0, np.linalg.norm((p - np.array([0, -.16, J["joint-spine-4"][2] + .02])) * np.array([1, .7, 1.05]), axis=1))
    if cfg.get("throat"):
        nk = J["joint-neck"]; c = np.array([0, nk[1] - .040, nk[2] + .022]); d = np.linalg.norm((p - c) / np.array([.062, .060, .070]), axis=1)
        sac = smooth(1.15, .15, d) * smooth(.05, -.03, p[:, 1] - nk[1]); lump = .5 + .5 * (1 - worley(p, 34, seed + 81)); disp += .052 * sac ** .8 * (.8 + .4 * lump)
        web = smooth(.86, .98, 1 - np.abs(perlin(warp(p, 14, .02, seed), 26, seed + 82)) * 1.7); col = mix(col, srgb((.62, .16, .13)), np.clip(sac * 1.5, 0, 1) * .85); col = mix(col, srgb((.12, .02, .04)), web * sac * .9)
        core = smooth(.35, .95, sac) * (1 - .7 * web); emis += core[:, None] * srgb((1.0, .22, .16)) * .95; rough = mix(rough, np.full(len(p), .22, np.float32), np.clip(sac * 1.4, 0, 1))
    spikes = []
    if cfg.get("spikes"):
        # Bone tearing out of the shoulders, spine and forearms; swollen right arm
        w1 = worley(warp(p, 5, .05, seed + 81), 7.0, seed + 82)
        area = np.clip(R["uarm"] + smooth(.0, .12, p[:, 1]) * R["torso"] + (p[:, 2] > J["joint-l-shoulder"][2] - .04) * R["torso"] + R["larm"] * .9, 0, 1)
        lump = smooth(.45, .05, w1) * area
        disp += .030 * lump
        rs = p[:, 0] < 0
        disp += rs * (R["larm"] * .035 + R["hand"] * .018 + R["uarm"] * .02) * (1 + .5 * fbm(p, 9, 2, seed))
        muscle = ridged(p * np.array([1, 1, .35]), 34, 2, seed + 83)
        raw = smooth(.05, .35, fbm(p, 4.5, 3, seed + 84)) * np.clip(R["uarm"] + R["larm"] + R["torso"] * .7, 0, 1)
        col = mix(col, mix(srgb((.36, .06, .05)), srgb((.60, .30, .24)), smooth(.6, .9, muscle)), raw * .8)
        disp += raw * .004 * (muscle - .6)
        rough = mix(rough, np.full(len(p), .33, np.float32), raw * .8)
        rng = np.random.default_rng(seed)
        cand = np.nonzero((lump > .75) & (R["head"] < .1))[0]
        chosen = []
        for i in rng.permutation(cand):
            if all(np.linalg.norm(p[i] - p[k]) > .085 for k in chosen):
                chosen.append(i)
            if len(chosen) >= 26:
                break
        for i in chosen:
            spikes.append((p[i] + n[i] * .01, n[i] * .75 + np.array([0, .35, .35]) * .6, rng.uniform(.07, .19), rng.uniform(.016, .030)))
    keep_cloth = []
    bl.set_co(body, p + n * disp[:, None])
    paint(body, col, rough, np.zeros(len(p)), emis)
    out.append(body)

    # ---------------------------------------------------------------- eyes and teeth
    v, f, _ = h.submesh(["helper-l-eye", "helper-r-eye"], W)
    eye = bl.make_mesh("eyes", v, f)
    bl.apply_mod(eye, "SUBSURF", levels=2, render_levels=2)
    p = bl.co(eye)
    c = np.where((p[:, 0] > 0)[:, None], J["joint-l-eye"], J["joint-r-eye"])
    fr = p - c
    iris = smooth(.45, .25, np.hypot(fr[:, 0], fr[:, 2]) / .0125) * (fr[:, 1] < 0)
    ec = srgb(cfg["eye"])
    col = mix(srgb((.75, .68, .52)), ec, iris)
    if living: col = mix(srgb((.90, .88, .85)), ec, iris)
    paint(eye, col, np.full(len(p), .12), np.zeros(len(p)), np.outer(.35 + .65 * iris, ec) * (0 if living else .9))
    out.append(eye)
    v, f, _ = h.submesh(["helper-upper-teeth", "helper-lower-teeth", "helper-tongue"], W)
    te = bl.make_mesh("teeth", v, f)
    bl.apply_mod(te, "SUBSURF", levels=1, render_levels=1)
    p = bl.co(te)
    gap = smooth(.55, .95, ridged(p * np.array([1, .4, 0]), 75, 1, 5)) * (0 if living else 1)
    col = mix(srgb((.62, .52, .33)), srgb((.16, .02, .02)), np.clip(gap * .6 + .7 * smooth(-.1, .4, fbm(p, 60, 2, seed)), 0, 1))
    paint(te, col, np.full(len(p), .3), np.zeros(len(p)), np.zeros((len(p), 3)))
    out.append(te)

    # ---------------------------------------------------------------- clothes
    tv, tf, _ = h.submesh(["helper-tights"], W)
    pel = J["joint-pelvis"][2]
    waist = J["joint-spine-4"][2] + .015
    ankle = J["joint-l-ankle"][2]

    def garment(name, select, base_off, shape, src=None):
        ob = bl.make_mesh(name, *(src or (tv, tf)))
        bl.apply_mod(ob, "SUBSURF", levels=detail + 1, render_levels=detail + 1)
        p, n = bl.co(ob), bl.normals(ob)
        R = field(p)
        keep = select(p, R)
        off, col, rough, tint, *glow = shape(p, n, R)
        bl.set_co(ob, p + n * (base_off + off)[:, None])
        paint(ob, col, rough, tint, glow[0] if glow else np.zeros((len(p), 3)))
        bl.delete_verts(ob, ~keep)
        out.append(ob)
        return ob

    def soil(p, col, rough, amount=1.0):
        d = smooth(-.35, .45, fbm(p, 5, 4, seed + 91)) * .55 + smooth(.75, .05, p[:, 2]) * .6
        col = mix(col, srgb((.13, .105, .08)), np.clip(d * amount * (.42 if living else 1), 0, .82))
        if living: return col, rough
        st = fbm(p * np.array([1, 1, .3]), 14, 4, seed + 93)
        mask = smooth(.02, .28, st + .35 * smooth(.28, .0, np.abs(p[:, 0])) * (p[:, 1] < 0) * smooth(.9, 1.4, p[:, 2]) - .06)
        col = mix(col, srgb((.17, .02, .017)), mask * .9)
        rough = mix(rough, np.full(len(p), .45, np.float32), mask * .7)
        return col, rough

    def gown_cloth(p):
        """Hospital cotton with a small faded pattern."""
        u = (np.arctan2(p[:, 0], -p[:, 1]) * .16 / .045) % 1.0; w = (p[:, 2] / .045) % 1.0; dot = (np.hypot(u - .5, w - .5) < .15) & (fbm(p, 50, 2, seed + 109) > -.12)
        col = np.repeat((.74 + .05 * fbm(p, 30, 2, seed))[:, None], 3, 1) * np.array([.93, 1.0, 1.0]); col = mix(col, np.tile(np.array([.32, .52, .58]), (len(p), 1)), dot * .6); return col, np.full(len(p), .12, np.float32)

    if cfg["shirt"]:
        hem = pel + cfg["shirt_hem"]
        sl = cfg["sleeve"]

        def sel(p, R):
            ta = arm_t(p)
            jag = .035 * fbm(p, 26, 3, seed + 95) * (.12 if living else 1)
            k = (p[:, 2] > hem + jag * 1.6) & (R["thigh"] < .75) & (R["calf"] < .1)
            arm = (R["uarm"] + R["larm"]) > .5
            k &= ~arm | (ta < sl + jag)
            nk = J["joint-neck"][2]
            k &= ~((np.hypot(p[:, 0], p[:, 1] - J["joint-neck"][1]) < .088) & (p[:, 2] > nk - .040 + .55 * (p[:, 1] - J["joint-neck"][1]))) if living else ~(p[:, 2] > nk - .030 + .9 * p[:, 1] + jag * .4)
            k &= R["hand"] < .2
            if cfg["shirt"] == "tank":
                k &= ~((R["uarm"] > .32))
                k &= ~((p[:, 2] > nk - .115 + .05 * np.abs(p[:, 0]) / .1) & (np.abs(p[:, 0]) < .060) & (p[:, 1] < .03))
            holes = fbm(warp(p, 9, .03, seed), 7.5, 3, seed + 97)
            lim = .36 if cfg["shirt"] != "torn_white" else .22
            if not living: k &= ~(holes > lim)
            if cfg.get("rib_wound"):
                side, zc = cfg["rib_wound"]
                c = np.array([side * .115, -.075, zc * H / 1.80])
                q = (p - c) / np.array([.105, .13, .135])
                k &= ~(np.linalg.norm(q, axis=1) + .30 * fbm(p, 20, 3, seed + 41) < 1.0)
            return k

        def shp(p, n, R):
            ta = arm_t(p)
            arm = np.clip(R["uarm"] + R["larm"], 0, 1)
            dia = p[:, 2] + .55 * np.abs(p[:, 0]) * np.sign(p[:, 1] + .02)
            folds = fold_noise(p, dia, 17, 3.2, seed + 101) * (1 - arm) + fold_noise(p, ta * .58, 34, 5, seed + 102) * arm
            off = .016 * folds + .0035 * fbm(p, 40, 2, seed + 103) + .012 * smooth(waist + .15, hem, p[:, 2]) * (1 - arm)
            ang = np.arctan2(p[:, 0], -(p[:, 1])) * .16
            ang = np.where(arm > .5, np.arctan2(p[:, 2] - J["joint-l-elbow"][2], p[:, 1]) * .05, ang)
            zz = np.where(arm > .5, ta * .58, p[:, 2])
            if cfg["shirt"] == "plaid":
                def bands(x, w):
                    u = (x / w) % 1.0
                    return (np.abs(u - .5) < .24).astype(np.float32), (np.abs(u - .02) < .035).astype(np.float32)
                a1, a2 = bands(ang, .075)
                b1, b2 = bands(zz, .075)
                base = .62 - .24 * a1 - .24 * b1 + .22 * a2 + .22 * b2
                col = np.repeat(base[:, None], 3, 1) * np.array([1.0, .95, .9])
                tint = np.ones(len(p), np.float32)
            elif cfg["shirt"] == "tee":
                base = .36 + .04 * fbm(p, 30, 2, seed)
                rib = smooth(.018, .010, np.abs(ta - sl + .035)) * (arm > .5) + smooth(.016, .009, np.abs(p[:, 2] - hem - .035)) * (arm < .5)
                q = np.hypot(p[:, 0] / .085, (p[:, 2] - J["joint-neck"][2] + .20) / .085)          # a faded ring and a bolt on the front
                ink = ((np.abs(q - 1) < .13) | (np.abs(p[:, 0] + (p[:, 2] - J["joint-neck"][2] + .20) * .35 * np.sign(np.sin((p[:, 2] - J["joint-neck"][2] + .20) * 42))) < .014) & (q < .8)) & (p[:, 1] < 0) & (arm < .5)
                ink = ink * smooth(.35, .0, fbm(p, 60, 3, seed + 107))
                col = np.repeat((base * (1 - .35 * rib))[:, None], 3, 1) * np.array([.90, .96, 1.0])
                col = mix(col, np.tile(np.array([.80, .78, .72]), (len(p), 1)), ink * .85)
                tint = 1 - ink * .8
            elif cfg["shirt"] == "gown":
                col, tint = gown_cloth(p); col = srgb(np.clip(col, 0, 1)) * (1 + 1.1 * np.clip(folds, -.35, .25))[:, None]; col, rough = soil(p, col, np.full(len(p), .86, np.float32)); return off, col, rough, tint
            elif cfg["shirt"] == "vest":
                nk = J["joint-neck"][2]; col = np.repeat((.62 + .05 * fbm(p, 30, 2, seed))[:, None], 3, 1) * np.array([1.0, .98, .95]); tint = np.ones(len(p), np.float32); shx = J["joint-l-shoulder"][0]
                body = (arm < .42) & (np.abs(p[:, 0]) < shx * .93) & ~((p[:, 1] < 0) & (np.abs(p[:, 0]) < np.clip((p[:, 2] - nk + .20) * .42, 0, 1)))      # open at the neck
                off = off + .009 * body; z0, z1 = nk - .30, nk - .41; band = (np.abs(p[:, 2] - z0) < .021) | (np.abs(p[:, 2] - z1) < .021) | ((np.abs(np.abs(p[:, 0]) - .098) < .019) & (p[:, 2] > z0)); trim = (np.abs(p[:, 2] - z0) < .030) | (np.abs(p[:, 2] - z1) < .030) | ((np.abs(np.abs(p[:, 0]) - .098) < .027) & (p[:, 2] > z0))
                col = mix(col, np.tile(np.array([1.0, .40, .04]), (len(p), 1)), body.astype(np.float32)); col = mix(col, np.tile(np.array([.86, .95, .10]), (len(p), 1)), (body & trim).astype(np.float32)); col = mix(col, np.tile(np.array([.92, .94, .96]), (len(p), 1)), (body & band).astype(np.float32)); tint = np.where(body, 0, tint)
                col = srgb(np.clip(col, 0, 1)) * (1 + 1.0 * np.clip(folds, -.35, .25))[:, None]; col, rough = soil(p, col, np.full(len(p), .80, np.float32)); glow = np.zeros((len(p), 3), np.float32); glow += (body & band)[:, None] * np.array([.36, .38, .40]) + (body & ~band)[:, None] * np.array([.16, .055, .004])
                return off, col, rough, tint.astype(np.float32), glow
            else:
                col = np.repeat((.66 + .05 * fbm(p, 30, 2, seed))[:, None], 3, 1) * np.array([1, .97, .88])
                tint = np.full(len(p), .55, np.float32)
            weave = 1 + .06 * np.sin(p[:, 2] * 2500) * np.sin(p[:, 0] * 2500)
            col = srgb(np.clip(col, 0, 1)) * weave[:, None] * (1 + 1.1 * np.clip(folds, -.35, .25))[:, None]
            col, rough = soil(p, col, np.full(len(p), .86, np.float32))
            return off, col, rough, tint
        garment("shirt", sel, .012, shp)
    if cfg["shirt"] == "gown":
        knee = J["joint-l-knee"][2]
        def sel(p, R):
            jag = .10 * fbm(p * np.array([1, 1, .25]), 11, 3, seed + 121) + .03 * fbm(p, 40, 2, seed + 122); rip = (np.abs(p[:, 0] - .10) < .030 + .16 * smooth(knee + .30, knee - .1, p[:, 2])) & (p[:, 1] < 0) & (p[:, 2] < knee + .30)
            return (p[:, 2] > knee - .10 + jag) & (p[:, 2] < waist + .10) & ~rip & ~(fbm(warp(p, 9, .03, seed + 5), 7.5, 3, seed + 123) > .33)
        def shp(p, n, R):
            a = np.arctan2(p[:, 0], -p[:, 1]); f = np.sin(a * 13 + 3 * fbm(p * np.array([1, 1, .2]), 4, 2, seed + 124)) * smooth(waist, knee, p[:, 2]); off = .016 * f + .006 * fbm(p, 30, 2, seed + 125) - .035 * smooth(waist - .05, knee + .05, p[:, 2])
            col, tint = gown_cloth(p); col = srgb(np.clip(col, 0, 1)) * (1 + .30 * f)[:, None]; col, rough = soil(p, col, np.full(len(p), .86, np.float32), 1.2); return off, col, rough, tint
        v, f, _ = h.submesh(["helper-skirt"], W); garment("skirt", sel, .010, shp, (v, f))
    if cfg.get("long_hair"):
        def sel(p, R):
            hx = J["joint-head-2"]; y = p[:, 1] - J["joint-head"][1]; ragged = .22 * ridged(np.stack([np.arctan2(p[:, 0], p[:, 1]) * 5, p[:, 2] * .8, p[:, 0] * 0], 1), 1.6, 2, seed + 131); face = (y < -.010 - .02 * fbm(p, 20, 2, seed)) & (p[:, 2] < hx[2] - .035) & (np.abs(p[:, 0]) < .062)
            return ~face & (p[:, 2] > hx[2] - .62 + ragged)
        def shp(p, n, R):
            a = np.arctan2(p[:, 0], p[:, 1] - J["joint-head"][1]); st = ridged(np.stack([a * 9, p[:, 2] * 1.3, p[:, 0] * 0], 1), 2.4, 3, seed + 133); fine = ridged(np.stack([a * 60, p[:, 2] * 4, p[:, 0] * 0], 1), 1.5, 2, seed + 134)
            off = -.012 + .020 * (st - .55) + .004 * (fine - .5); col = srgb((.10, .085, .075)) * (.35 + 1.5 * fine * st)[:, None]; return off, col, .46 + .2 * (1 - fine), np.zeros(len(p), np.float32)
        v, f, _ = h.submesh(["helper-hair"], W); garment("hair", sel, .004, shp, (v, f))

    if cfg["pants"]:
        phem = ankle + cfg["pants_hem"]

        def sel(p, R):
            jag = .03 * fbm(p, 24, 3, seed + 111) * (.12 if living else 1)
            k = (p[:, 2] < waist + .01 + .3 * jag) & (p[:, 2] > phem + jag * (2.2 if cfg["pants_hem"] > .1 else .5)) & ((R["thigh"] + R["calf"] + R["torso"] + R["foot"]) > .5) & (R["hand"] + R["larm"] + R["uarm"] < .2)
            knee = np.linalg.norm((p - np.stack([np.sign(p[:, 0]) * J["joint-l-knee"][0], np.full(len(p), J["joint-l-knee"][1] - .05), np.full(len(p), J["joint-l-knee"][2] + .02)], 1)) * np.array([1.1, .7, 1]), axis=1)
            torn = smooth(.075, .045, knee + .05 * fbm(p, 24, 3, seed + 113)) * ((p[:, 0] > 0) if seed % 2 else (p[:, 0] < 0))
            if living: return k
            k &= torn < .5
            k &= ~(fbm(warp(p, 9, .03, seed + 7), 7.5, 3, seed + 115) > .43)
            return k

        def shp(p, n, R):
            kz = J["joint-l-knee"][2]
            near = np.exp(-((p[:, 2] - kz) / .10) ** 2) + np.exp(-((p[:, 2] - ankle - .06) / .09) ** 2) * 1.3 + np.exp(-((p[:, 2] - pel) / .08) ** 2) * .7
            folds = fold_noise(p, p[:, 2], 30, 4, seed + 121) * (.35 + near)
            loose = {"denim": .010, "cargo": .020, "work": .014}[cfg["pants"]]
            off = loose * smooth(waist, pel - .15, p[:, 2]) + .017 * folds + .003 * fbm(p, 40, 2, seed + 123)
            seam = np.abs(np.arctan2(np.abs(p[:, 0]) - J["joint-l-knee"][0], -(p[:, 1] - J["joint-l-knee"][1])) - np.pi / 2) < .06
            off += .002 * seam
            if cfg["pants"] == "denim":
                fade = smooth(.0, .5, .3 + fbm(p, 6, 3, seed + 125)) * (p[:, 1] < J["joint-l-knee"][1])
                col = mix(srgb((.17, .22, .31)), srgb((.36, .42, .50)), fade * .8)
                col *= (1 + .15 * np.sin((p[:, 2] + p[:, 0]) * 2200))[:, None]
            elif cfg["pants"] == "cargo":
                col = mix(srgb((.25, .24, .17)), srgb((.17, .18, .12)), smooth(.02, .12, fbm(p, 9, 3, seed + 127)))
            else:
                col = np.tile(srgb((.23, .22, .22)), (len(p), 1))
            col = col * (1 + 1.1 * np.clip(folds, -.35, .25))[:, None]
            belt = smooth(.020, .014, np.abs(p[:, 2] - waist + .022))
            col = mix(col, srgb((.07, .045, .03)), belt)
            off = off + belt * .006
            col, rough = soil(p, col, np.full(len(p), .84, np.float32), .9)
            return off, col, rough, np.full(len(p), .35, np.float32) * (1 - belt)
        garment("pants", sel, .010, shp)

    if cfg["shoes"]:
        def sel(p, R):
            return (p[:, 2] < ankle + .055) & (R["foot"] + R["calf"] > .5)

        def shp(p, n, R):
            sole = smooth(.030, .024, p[:, 2])
            lace = (np.abs(((p[:, 1] * 38 + p[:, 2] * 38) % 1) - .5) < .2) & (n[:, 2] > .45) & (p[:, 1] < J["joint-l-ankle"][1] - .03) & (p[:, 1] > J["joint-l-ankle"][1] - .12)
            off = .004 + .010 * sole * (n[:, 2] > -.6) + .004 * lace + .003 * fbm(p, 30, 2, seed + 131)
            off += .006 * smooth(ankle + .03, ankle + .055, p[:, 2])
            col = mix(srgb((.15, .11, .08)), srgb((.05, .045, .04)), sole)
            col = mix(col, srgb((.35, .32, .27)), lace.astype(np.float32) * .6)
            col = mix(col, srgb((.20, .17, .13)), smooth(-.1, .4, fbm(p, 20, 3, seed + 133)) * .6)
            return off, col, np.full(len(p), .7, np.float32), np.zeros(len(p), np.float32)
        garment("shoes", sel, .006, shp)

    if spikes:
        out.append(make_spikes(spikes, seed))
    return out, h, W


def make_spikes(spikes, seed):
    vs, fs, cols = [], [], []
    rng = np.random.default_rng(seed + 5)
    for base, d, length, r in spikes:
        d = d / np.linalg.norm(d)
        a = np.cross(d, [0.3, 0.2, 0.9])
        a /= np.linalg.norm(a)
        b = np.cross(d, a)
        bend = rng.normal(size=3) * .25
        rings, seg = 7, 8
        start = len(vs)
        for i in range(rings):
            t = i / (rings - 1)
            c = base + d * length * t + bend * length * t * t * .6 - d * .02
            rr = r * (1 - t) ** .8 * (1.25 if i == 0 else 1) + .0008
            for k in range(seg):
                an = 2 * np.pi * k / seg
                vs.append(c + (a * np.cos(an) + b * np.sin(an)) * rr * (1 + .15 * rng.normal()))
                cols.append(t)
        for i in range(rings - 1):
            for k in range(seg):
                fs.append([start + i * seg + k, start + i * seg + (k + 1) % seg, start + (i + 1) * seg + (k + 1) % seg, start + (i + 1) * seg + k])
    ob = bl.make_mesh("spikes", vs, fs)
    t = np.array(cols)
    p = bl.co(ob)
    col = mix(srgb((.30, .06, .04)), srgb((.74, .66, .50)), smooth(.1, .5, t))
    col = mix(col, srgb((.30, .22, .15)), smooth(0, .4, fbm(p, 50, 2, 3)) * .6)
    paint(ob, col, np.full(len(p), .45), np.zeros(len(p)), np.zeros((len(p), 3)))
    return ob


def paint(ob, col, rough, tint, emis):
    """Store what the bakes read: linear colour, (roughness, tint mask, metal), emission."""
    n = len(ob.data.vertices)
    bl.set_color(ob, "Col", np.clip(col, 0, 1))
    bl.set_color(ob, "Orm", np.stack([np.clip(np.broadcast_to(rough, n), .05, 1), np.broadcast_to(tint, n), np.zeros(n)], 1))
    bl.set_color(ob, "Emi", np.clip(emis, 0, 1))


def preview_material():
    m = bpy.data.materials.new("preview")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    for attr, sock in (("Col", "Base Color"), ("Emi", "Emission Color")):
        a = nt.nodes.new("ShaderNodeAttribute")
        a.attribute_name = attr
        nt.links.new(a.outputs["Color"], b.inputs[sock])
    b.inputs["Emission Strength"].default_value = 2.0
    a = nt.nodes.new("ShaderNodeAttribute")
    a.attribute_name = "Orm"
    s = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(a.outputs["Color"], s.inputs[0])
    nt.links.new(s.outputs[0], b.inputs["Roughness"])
    return m


if __name__ == "__main__":
    kinds = sys.argv[1].split(",")
    sc = bl.reset()
    mat = preview_material()
    for i, k in enumerate(kinds):
        obs, h, W = sculpt(k)
        for o in obs:
            o.data.materials.clear()
            o.data.materials.append(mat)
            o.location.x += i * 1.45
        print(k, sum(len(o.data.vertices) for o in obs), "verts", flush=True)
    mid = (len(kinds) - 1) * 1.45 / 2
    bl.world_color((.42, .47, .55), .55)
    bl.light("AREA", (mid + 3, -4, 4), (mid, 0, 1), 350, (1, .82, .62), 2)
    bl.light("AREA", (mid - 4, 3, 3), (mid, 0, 1.2), 420, (.45, .65, 1), 2)
    d = 5.2 if len(kinds) > 1 else 4.0
    bl.camera((mid, -d - len(kinds) * 1.2, 1.35), (mid, 0, .98), 50)
    bl.render(sys.argv[2], 420 * len(kinds) + 160, 760, 24)
    if len(sys.argv) > 3:
        hd = h.joint("joint-head", W)
        bl.camera((mid + .35, -1.15, hd[2] + .05), (mid, 0, hd[2] - .10), 50)
        bl.render(sys.argv[3], 720, 720, 32)

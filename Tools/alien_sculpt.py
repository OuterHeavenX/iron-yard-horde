"""The alien half of the horde, sculpted from distance fields: skitter, stalker, drifter and the matriarch.

Facing -Y, Z up, metres. Parts: 1 chitin, 2 flesh, 3 glowing tissue, 4 claw / horn, 5 eye.
"""
import sys, os, time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
import bpy, bl, lowpoly
from sdf import Sculpt
from noise3 import perlin, fbm, ridged, worley, smooth, mix, warp

CH, FL, GL, CL, EY = 1, 2, 3, 4, 5


def rx(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]], np.float32)

def rz(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]], np.float32)

def ry(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]], np.float32)

def srgb(c):
    c = np.asarray(c, np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def detail(seed, scale=1.0):
    def fn(p, part):
        q = p / scale
        d = np.zeros(len(p), np.float32)
        gro = ridged(warp(q * np.array([1, .45, 1]), 6, .05, seed), 26, 2, seed + 1)
        d += np.where(part == CH, .0035 * fbm(q, 18, 3, seed + 2) - .0045 * smooth(.80, .97, gro), 0)
        wr = ridged(warp(q, 8, .04, seed + 3), 34, 2, seed + 4)
        d += np.where(part == FL, .004 * (wr - .6) + .004 * fbm(q, 16, 3, seed + 5), 0)
        d += np.where(part == GL, .006 * (1 - worley(q, 24, seed + 6)) - .003, 0)
        d += np.where(part == CL, -.0025 * smooth(.6, .95, ridged(q * np.array([1, 1, .4]), 30, 1, seed + 7)), 0)
        return d * scale
    return fn


def colour(sc, p, n, part, pal, seed, scale=1.0):
    q = p / scale
    cav = sc.cavity(p, .018 * scale)       # >.5 in creases, <.5 on edges
    edge = smooth(.46, .30, cav)
    deep = smooth(.54, .74, cav)
    N = len(p)
    f1, f2 = fbm(q, 5, 4, seed + 11), fbm(q, 22, 3, seed + 12)
    chit = mix(srgb(pal["chitin"]), srgb(pal["chitin2"]), smooth(-.3, .4, f1 + .5 * n[:, 2]))
    band = smooth(.55, .9, ridged(warp(q * np.array([.6, 1, .6]), 4, .06, seed + 13), 7, 2, seed + 14))
    chit = mix(chit, srgb(pal["stripe"]), band * .55)
    chit = mix(chit, srgb(pal["edge"]), edge * .75)
    fle = mix(srgb(pal["flesh"]), srgb(pal["flesh2"]), smooth(-.3, .4, f1))
    vein = smooth(.90, .985, 1 - np.abs(perlin(warp(q, 6, .05, seed), 12, seed + 15)) * 1.5)
    vein = vein * smooth(-.02, .30, fbm(q, 2.6, 2, seed + 17))
    fle = mix(fle, srgb(pal["glow"]) * .6, vein * .7)
    glo = np.tile(srgb(pal["glow"]), (N, 1)) * (.55 + .45 * smooth(.1, .5, 1 - worley(q, 24, seed + 6)))[:, None]
    claw = mix(srgb((.62, .55, .50)), srgb((.12, .09, .11)), smooth(-.2, .35, f1 + f2 * .5))
    eye = np.tile(srgb(pal["eye"]), (N, 1))
    k = part[:, None]
    col = np.where(k == CH, chit, np.where(k == FL, fle, np.where(k == GL, glo, np.where(k == EY, eye, claw))))
    col = col * (1 - .75 * deep[:, None] * (k != GL) * (k != EY)) * (1 + .22 * f2)[:, None]
    rough = np.select([part == CH, part == FL, part == GL, part == EY], [.30 + .14 * f2 + .25 * deep, .42 + .1 * f2, np.full(N, .16), np.full(N, .08)], .42 + .1 * f2)
    em = np.zeros((N, 3), np.float32)
    em += (part == GL)[:, None] * glo * (1.05 - .5 * smooth(.45, .7, cav))[:, None]
    em += (part == EY)[:, None] * eye
    em += ((part == FL) * vein * .45)[:, None] * srgb(pal["glow"])
    # Light leaking from under the plates
    seam = (part == CH) * smooth(.60, .72, cav) * smooth(-.05, .3, fbm(q, 3, 2, seed + 16))
    em += seam[:, None] * srgb(pal["glow"]) * .55
    return col, rough, em


TEAL = dict(chitin=(.13, .12, .20), chitin2=(.24, .22, .38), stripe=(.10, .30, .38), edge=(.52, .54, .68), flesh=(.34, .16, .32),
            flesh2=(.20, .10, .24), glow=(.10, .95, .88), eye=(.55, 1.0, .95))
VIOLET = dict(chitin=(.12, .10, .17), chitin2=(.22, .17, .31), stripe=(.30, .12, .40), edge=(.54, .48, .66), flesh=(.33, .13, .27),
              flesh2=(.18, .07, .17), glow=(.80, .28, 1.0), eye=(1.0, .75, 1.0))
QUEEN = dict(chitin=(.12, .09, .13), chitin2=(.27, .17, .22), stripe=(.40, .10, .20), edge=(.66, .55, .58), flesh=(.45, .13, .22),
             flesh2=(.24, .07, .14), glow=(1.0, .30, .55), eye=(1.0, .85, .5))
ACID = dict(chitin=(.17, .14, .11), chitin2=(.36, .30, .21), stripe=(.24, .34, .10), edge=(.70, .64, .50), flesh=(.46, .22, .20),
            flesh2=(.24, .10, .13), glow=(.58, 1.0, .14), eye=(.90, 1.0, .40))
EMBER = dict(chitin=(.10, .11, .16), chitin2=(.21, .21, .30), stripe=(.40, .22, .10), edge=(.62, .57, .52), flesh=(.36, .17, .15),
             flesh2=(.17, .08, .11), glow=(1.0, .56, .12), eye=(1.0, .92, .55))


# --------------------------------------------------------------------------- skitter
def skitter():
    s = Sculpt((-1.05, -1.02, -.03), (1.05, .98, 1.22), .0060)
    # Body: a low thorax with a raised, glowing abdomen
    s.ell((0, -.06, .52), (.17, .30, .13), .05, FL)
    s.ell((0, .42, .64), (.17, .32, .17), .06, FL, rx(.35))
    for i, (y, z, r, sy) in enumerate([(-.24, .555, .185, .13), (-.05, .575, .215, .15), (.15, .60, .205, .14)]):
        s.ell((0, y, z), (r, sy, .115), .008, CH, rx(.28), shell=.012, clip=[((0, 0, -1), -.004)])
    for i, (y, z, r) in enumerate([(.30, .685, .20), (.46, .755, .205), (.62, .785, .17), (.75, .775, .11)]):
        s.ell((0, y, z), (r, .125, .135), .008, CH, rx(.42), shell=.011, clip=[((0, 0, -1), -.018)])
    # Glowing sacs breaking through the back
    rng = np.random.default_rng(4)
    for i in range(9):
        a = rng.uniform(-1, 1)
        y = .26 + i * .062
        s.ell((a * .11, y, .80 + .05 * np.sin(i) - abs(a) * .05 + .03 * (i > 3)), (.040, .046, .045 + .02 * rng.random()), .012, GL)
    s.ell((0, .50, .53), (.12, .22, .10), .03, GL)
    # Head: a wedge under a split crest
    s.cone((0, -.30, .53), (0, -.44, .50), .085, .080, .04, FL)
    s.ell((0, -.54, .485), (.105, .17, .070), .03, FL, rx(-.15))
    s.ell((0, -.52, .512), (.126, .225, .086), .005, CH, rx(-.10), shell=.013, clip=[((0, 0, -1), .004)])
    for sx in (-1, 1):
        s.cone((sx * .07, -.42, .575), (sx * .17, -.14, .74), .045, .012, .02, CH)
        s.cone((sx * .10, -.52, .56), (sx * .235, -.34, .67), .030, .008, .015, CH)
        for j, (ex, ey, ez, r) in enumerate([(.062, -.675, .512, .020), (.092, -.625, .520, .017), (.105, -.565, .528, .013)]):
            s.ell((sx * ex, ey, ez), (r, r, r), .004, EY)
        # Mandibles
        s.tube([(sx * .06, -.62, .445), (sx * .115, -.74, .43), (sx * .085, -.86, .40), (sx * .02, -.925, .385)], [.032, .028, .018, .005], .012, CL)
        for t in (.3, .55, .8):
            s.cone((sx * (.105 - .02 * t), -.70 - .15 * t, .425), (sx * (.055 - .02 * t), -.72 - .16 * t, .42), .010, .003, .004, CL)
        # Scythe arms
        s.tube([(sx * .13, -.24, .52), (sx * .34, -.40, .80), (sx * .40, -.56, .90)], [.052, .046, .040], .03, FL)
        s.tube([(sx * .20, -.29, .625), (sx * .355, -.41, .845), (sx * .42, -.57, .95)], [.036, .050, .030], .01, CH)
        s.tube([(sx * .40, -.56, .90), (sx * .41, -.76, .72), (sx * .36, -.90, .44), (sx * .27, -.95, .20)], [.044, .036, .024, .004], .015, CL)
        # Walking legs
        for y0, ky, fy, kx in ((-.02, -.10, -.16, .50), (.16, .36, .58, .48)):
            k = (sx * kx, ky, .86)
            s.tube([(sx * .12, y0, .50), (sx * .30, (y0 + ky) / 2, .72), k], [.058, .050, .036], .03, FL)
            s.tube([(sx * .20, y0 * .8 + ky * .2, .64), (sx * .36, y0 * .3 + ky * .7, .81), (k[0], k[1], k[2] + .02)], [.032, .046, .036], .01, CH)
            m = (sx * (kx + .16), (ky + fy) / 2, .46)
            s.tube([k, m], [.040, .030], .012, CH)
            s.tube([m, (sx * (kx + .24), fy, .0)], [.030, .006], .012, CL)
            s.cone((k[0], k[1], k[2] + .01), (k[0] + sx * .09, k[1] + .03, k[2] + .13), .022, .003, .012, CL)
    s.displace(detail(4), .05)
    J, seg = [], []
    names = ["thorax", "abdomen", "head", "mand_l", "mand_r"]
    par = [-1, 0, 0, 2, 2]
    J += [(0, -.02, .52), (0, .20, .58), (0, -.32, .53), (.06, -.62, .445), (-.06, -.62, .445)]
    seg += [((0, -.25, .54), (0, .18, .56), .15), ((0, .30, .64), (0, .72, .74), .16), ((0, -.40, .51), (0, -.66, .49), .09),
            ((.08, -.66, .44), (.05, -.90, .39), .02), ((-.08, -.66, .44), (-.05, -.90, .39), .02)]
    for sx, t in ((1, "l"), (-1, "r")):
        names += [f"scy1_{t}", f"scy2_{t}"]; par += [0, len(names) - 2]
        J += [(sx * .13, -.24, .52), (sx * .40, -.56, .90)]
        seg += [((sx * .18, -.28, .60), (sx * .39, -.53, .88), .04), ((sx * .41, -.62, .86), (sx * .29, -.93, .26), .03)]
        for nm, y0, ky, fy, kx in (("mid", -.02, -.10, -.16, .50), ("rear", .16, .36, .58, .48)):
            names += [f"{nm}1_{t}", f"{nm}2_{t}"]; par += [0, len(names) - 2]
            J += [(sx * .12, y0, .50), (sx * kx, ky, .86)]
            seg += [((sx * .20, y0, .62), (sx * kx * .95, ky, .84), .04), ((sx * (kx + .03), ky, .78), (sx * (kx + .24), fy, .02), .02)]
    return s, TEAL, 4, 1.0, names, par, J, seg, dict(tris=3600, lods=(1200, 380), voxel=.006, ray=.05, grow=[((0, -.62, .48), .30, 1.35)])


# --------------------------------------------------------------------------- stalker
def stalker():
    s = Sculpt((-.86, -1.05, -.03), (.86, .75, 2.42), .0078)
    s.ell((0, .10, 1.13), (.17, .14, .15), .06, FL)
    s.tube([(0, .10, 1.13), (0, .06, 1.36), (0, -.08, 1.60)], [.13, .125, .17], .07, FL)
    s.ell((0, -.12, 1.66), (.27, .19, .24), .07, FL, rx(.35))
    # Chest plates and a glowing slit between them
    for sx in (-1, 1):
        for top, bot, g in ((.30, .085, .012), (.10, -.045, .004), (-.03, -.165, -.004)):
            s.ell((0, -.115, 1.655), (.275 + g, .205 + g, .250 + g), .004, CH, rx(.35), shell=.015,
                  clip=[((0, 0, 1), top), ((0, 0, -1), -bot), ((-sx, -.35, 0), -.004)])
    s.ell((0, -.265, 1.60), (.030, .055, .16), .010, GL, rx(.35))
    for i, z in enumerate((1.42, 1.31, 1.20)):
        s.ell((0, .02 + .025 * i, z), (.155 - .008 * i, .135, .062), .006, CH, rx(.2), shell=.011, clip=[((0, 1, 0), .02)])
    # Back carapace: overlapping plates with raised fins
    for i, (y, z, r) in enumerate([(.10, 1.86, .25), (.17, 1.70, .27), (.20, 1.53, .23), (.215, 1.36, .19)]):
        s.ell((0, y - .06, z), (r, .17, .13), .006, CH, rx(-.55), shell=.014, clip=[((0, -1, 0), .0)])
        s.cone((0, y + .06, z + .03), (0, y + .30 - .03 * i, z + .20 - .03 * i), .040, .006, .02, CL)
        for sx in (-1, 1):
            s.cone((sx * r * .55, y + .035, z + .02), (sx * (r * .55 + .10), y + .20 - .03 * i, z + .15 - .02 * i), .028, .005, .015, CL)
    # Neck and a broad, flat, forked head with a column of eyes
    s.tube([(0, -.14, 1.84), (0, -.30, 1.95), (0, -.42, 1.985)], [.105, .085, .080], .05, FL)
    s.ell((0, -.52, 1.97), (.115, .19, .095), .03, FL, rx(-.12))
    s.ell((0, -.49, 1.995), (.132, .235, .108), .005, CH, rx(-.14), shell=.014, clip=[((0, 0, -1), .012)])
    s.tube([(0, -.70, 2.030), (0, -.52, 2.105), (0, -.30, 2.13), (0, -.10, 2.20)], [.020, .032, .030, .005], .018, CL)
    for sx in (-1, 1):
        s.tube([(sx * .09, -.40, 2.06), (sx * .25, -.24, 2.17), (sx * .34, -.02, 2.30)], [.060, .042, .006], .025, CH)
        s.tube([(sx * .12, -.46, 2.02), (sx * .27, -.36, 2.04), (sx * .37, -.20, 2.08)], [.042, .028, .005], .02, CH)
        for j in range(3):
            s.ell((sx * (.040 + .026 * j), -.695 + .036 * j, 2.002 + .010 * j), (.019 - .003 * j,) * 3, .004, EY)
        s.tube([(sx * .070, -.60, 1.915), (sx * .085, -.72, 1.87), (sx * .045, -.80, 1.80)], [.026, .021, .004], .01, CL)
    s.ell((0, -.62, 1.885), (.060, .10, .034), .015, GL)
    for sx in (-1, 1):
        # Shoulders
        s.ell((sx * .31, -.09, 1.82), (.105, .105, .10), .05, FL)
        s.ell((sx * .345, -.075, 1.865), (.165, .165, .125), .006, CH, ry(sx * .5), shell=.016, clip=[((0, 0, -1), -.005)])
        s.cone((sx * .40, -.03, 1.95), (sx * .55, .09, 2.13), .045, .006, .02, CL)
        # Digitigrade legs
        hip, knee, hock, ball = (sx * .13, .10, 1.10), (sx * .235, -.20, .80), (sx * .25, .20, .42), (sx * .26, -.02, .07)
        s.tube([hip, tuple((np.array(hip) + knee) / 2 + np.array([sx * .03, 0, .02])), knee], [.125, .115, .070], .05, FL)
        s.tube([knee, tuple((np.array(knee) + hock) / 2 + np.array([0, .02, .03])), hock], [.066, .062, .038], .02, FL)
        s.tube([hock, ball], [.040, .042], .02, FL)
        s.ell(tuple((np.array(hip) + knee) / 2 + np.array([sx * .05, -.03, .02])), (.11, .13, .21), .006, CH, rx(-.75), shell=.013, clip=[((-sx, .25, 0), -.005)])
        s.ell((knee[0], knee[1] - .02, knee[2]), (.075, .07, .095), .008, CH)
        s.cone((knee[0], knee[1] - .06, knee[2] + .05), (knee[0] + sx * .02, knee[1] - .16, knee[2] + .20), .030, .004, .015, CL)
        s.tube([(knee[0], knee[1] - .02, .77), (sx * .245, .02, .60), (hock[0], hock[1] + .01, hock[2] + .03)], [.050, .046, .034], .01, CH)
        s.cone((hock[0], hock[1] + .02, hock[2]), (hock[0], hock[1] + .16, hock[2] + .06), .026, .004, .012, CL)
        for tx, ty in ((-.09, -.20), (.0, -.25), (.10, -.19)):
            s.tube([(ball[0], ball[1], .06), (ball[0] + tx * .6, ball[1] + ty * .55, .055), (ball[0] + tx, ball[1] + ty, .012)], [.036, .028, .005], .012, CL)
        s.cone((ball[0], ball[1] + .02, .05), (ball[0], ball[1] + .15, .012), .026, .005, .012, CL)
    # Left arm: long, three hooked claws
    el, ha = (.50, .02, 1.42), (.46, -.36, 1.17)
    s.tube([(.32, -.09, 1.80), (.43, -.03, 1.62), el], [.082, .074, .052], .04, FL)
    s.tube([el, (.50, -.17, 1.33), ha], [.054, .062, .040], .02, FL)
    s.tube([(.515, .03, 1.42), (.525, -.16, 1.345), (.475, -.33, 1.21)], [.045, .056, .034], .008, CH)
    s.cone((.52, .05, 1.42), (.56, .24, 1.50), .032, .004, .015, CL)
    for a, b in (((.40, -.47, 1.10), (.34, -.60, .93)), ((.47, -.50, 1.08), (.46, -.66, .90)), ((.53, -.46, 1.10), (.57, -.60, .93))):
        s.tube([ha, a, b], [.036, .030, .004], .012, CL)
    # Right arm: a living plasma cannon
    el, ha = (-.50, .02, 1.42), (-.47, -.34, 1.30)
    s.tube([(-.32, -.09, 1.80), (-.43, -.03, 1.62), el], [.088, .082, .066], .04, FL)
    s.tube([el, (-.485, -.18, 1.36), ha], [.075, .098, .105], .02, FL)
    s.tube([(-.52, .05, 1.45), (-.50, -.17, 1.42), (-.475, -.40, 1.36)], [.055, .086, .078], .008, CH)
    s.ell((-.49, -.20, 1.300), (.070, .13, .070), .012, GL)
    s.tube([(-.47, -.36, 1.30), (-.455, -.60, 1.25)], [.092, .072], .01, CH)
    s.cone((-.455, -.50, 1.27), (-.448, -.74, 1.225), .052, .058, 0.004, sub=True, part=GL)
    s.ell((-.460, -.55, 1.262), (.046, .05, .046), .004, GL)
    for a in range(4):
        t = a * np.pi / 2 + .6
        o = np.array([np.cos(t) * .075, 0, np.sin(t) * .075])
        s.cone(np.array((-.458, -.55, 1.258)) + o, np.array((-.446, -.80, 1.21)) + o * .75, .020, .004, .01, CL)
    s.displace(detail(9), .06)
    names, par, J, seg = [], [], [], []
    def B(n, p, j, a, b, r):
        names.append(n); par.append(names.index(p) if p else -1); J.append(j); seg.append((a, b, r))
    B("pelvis", None, (0, .10, 1.13), (0, .12, 1.08), (0, .09, 1.18), .13)
    B("spine", "pelvis", (0, .09, 1.24), (0, .08, 1.28), (0, .02, 1.45), .13)
    B("chest", "spine", (0, .02, 1.48), (0, -.05, 1.56), (0, -.10, 1.80), .20)
    B("neck", "chest", (0, -.14, 1.84), (0, -.18, 1.87), (0, -.34, 1.96), .09)
    B("head", "neck", (0, -.38, 1.98), (0, -.42, 1.99), (0, -.70, 1.96), .13)
    for sx, t in ((1, "l"), (-1, "r")):
        B(f"arm1_{t}", "chest", (sx * .30, -.09, 1.80), (sx * .33, -.08, 1.80), (sx * .49, .01, 1.45), .08)
        B(f"arm2_{t}", f"arm1_{t}", (sx * .50, .02, 1.42), (sx * .50, -.04, 1.39), (sx * .47, -.33, 1.20 if sx > 0 else 1.31), .06)
        B(f"hand_{t}", f"arm2_{t}", (.46, -.36, 1.17) if sx > 0 else (-.47, -.36, 1.30), (sx * .46, -.42, 1.12 if sx > 0 else 1.28), (sx * .45, -.62, .95 if sx > 0 else 1.24), .05)
        B(f"thigh_{t}", "pelvis", (sx * .13, .10, 1.10), (sx * .16, .03, 1.02), (sx * .23, -.17, .83), .10)
        B(f"shin_{t}", f"thigh_{t}", (sx * .235, -.20, .80), (sx * .24, -.14, .74), (sx * .25, .16, .46), .05)
        B(f"foot_{t}", f"shin_{t}", (sx * .25, .20, .42), (sx * .25, .16, .36), (sx * .26, .0, .10), .04)
        B(f"toe_{t}", f"foot_{t}", (sx * .26, -.02, .07), (sx * .26, .06, .04), (sx * .26, -.22, .03), .04)
    return s, VIOLET, 9, 1.0, names, par, J, seg, dict(tris=4800, lods=(1600, 520), voxel=.008, ray=.06, grow=[((0, -.52, 1.98), .32, 1.45)])


# --------------------------------------------------------------------------- drifter
def drifter():
    s = Sculpt((-1.02, -1.02, -.03), (1.02, 1.02, 2.62), .0092)
    s.ell((0, 0, 2.02), (.70, .70, .40), .01, CH, shell=.018, clip=[((0, 0, -1), .07)])
    for i in range(8):
        a = i * np.pi / 4 + np.pi / 8
        d = np.array([np.cos(a), np.sin(a), 0])
        s.tube([(0, 0, 2.45), tuple(d * .36 + [0, 0, 2.39]), tuple(d * .62 + [0, 0, 2.21]), tuple(d * .74 + [0, 0, 1.98]), tuple(d * .90 + [0, 0, 1.84])], [.040, .046, .048, .040, .006], .02, CL)
        b = a + np.pi / 8
        e = np.array([np.cos(b), np.sin(b), 0])
        s.ell(tuple(e * .47 + [0, 0, 2.27]), (.085, .085, .06), .012, GL)
    s.ell((0, 0, 1.96), (.44, .44, .25), .05, FL)
    s.ell((0, 0, 1.76), (.25, .25, .21), .04, GL)
    # Face plate with one great eye, ringed by small ones
    s.ell((0, -.56, 1.90), (.17, .13, .17), .03, CH)
    s.ell((0, -.66, 1.90), (.090, .065, .090), .005, EY)
    for i in range(6):
        a = i * np.pi / 3
        s.ell((np.cos(a) * .155, -.62, 1.90 + np.sin(a) * .155), (.022, .022, .022), .004, EY)
    names, par, J, seg = ["bell", "core"], [-1, 0], [(0, 0, 2.05), (0, 0, 1.85)], [((-.4, 0, 2.15), (.4, 0, 2.15), .3), ((0, 0, 1.82), (0, 0, 1.70), .2)]
    for i in range(6):
        a = i * np.pi / 3 + np.pi / 6
        d = np.array([np.cos(a), np.sin(a), 0])
        pts = [d * .30 + [0, 0, 1.80], d * .40 + [0, 0, 1.42], d * .33 + [0, 0, .98], d * .42 + [0, 0, .50]]
        s.tube([tuple(q) for q in pts], [.075, .055, .038, .026], .03, FL)
        s.tube([tuple(q + d * .022) for q in pts[:3]], [.055, .042, .026], .008, CH)
        s.tube([tuple(pts[3]), tuple(pts[3] + d * .07 + [0, 0, -.16]), tuple(pts[3] - d * .02 + [0, 0, -.33])], [.030, .024, .004], .012, CL)
        for t in (.25, .55, .85):
            q = pts[1] * (1 - t) + pts[2] * t
            s.ell(tuple(q - d * .035), (.016, .016, .024), .005, GL)
        for k in range(3):
            names.append(f"t{i}_{k}"); par.append(0 if k == 0 else len(names) - 2); J.append(tuple(pts[k]))
            e = pts[k + 1] if k < 2 else pts[3] + [0, 0, -.2]
            seg.append((tuple(pts[k] * .92 + pts[k + 1] * .08), tuple(e), .04))
    s.displace(detail(15, 1.2), .06)
    return s, TEAL, 15, 1.2, names, par, J, seg, dict(tris=3800, lods=(1200, 380), voxel=.0095, ray=.06, grow=[((0, -.60, 1.90), .28, 1.4)])


# --------------------------------------------------------------------------- burrower (only what comes out of the ground)
def burrower():
    s = Sculpt((-1.30, -2.05, -1.10), (1.30, 1.05, 3.35), .0125); r = np.random.default_rng(8)
    T = [(0, .30, -1.05), (0, .34, -.35), (0, .38, .35), (0, .34, 1.05), (0, .14, 1.70), (0, -.22, 2.20), (0, -.62, 2.48)]; R = [.40, .44, .45, .42, .38, .33, .27]
    s.tube(T, R, .10, FL)
    # Overlapping plates down the back, each with a hooked spine; ribs of soft belly in front
    A, B = np.array(T), np.array(R); P = np.linspace(.35, 5.6, 9)
    for i, u in enumerate(P):
        j = int(u); f = u - j; c = A[j] * (1 - f) + A[j + 1] * f; w = B[j] * (1 - f) + B[j + 1] * f; d = A[j + 1] - A[j]; d /= np.linalg.norm(d); th = np.arctan2(-d[1], d[2])
        s.ell(tuple(c + d * .02), (w + .085, w + .075, .36), .006, CH, rx(th), shell=.022, clip=[((0, -1, 0), .06), ((0, 0, -1), .10)])
        back = np.array([0, np.cos(th), np.sin(th)]); q = c + back * (w + .05); s.cone(tuple(q), tuple(q + back * .30 + d * .20), .075, .008, .02, CL)
        for sx in (-1, 1): q2 = c + back * (w * .80) + np.array([sx * w * .72, 0, 0]); s.cone(tuple(q2), tuple(q2 + back * .16 + d * .14 + [sx * .13, 0, 0]), .050, .006, .02, CL)
    for i, u in enumerate(np.linspace(.5, 5.4, 15)):
        j = int(u); f = u - j; c = A[j] * (1 - f) + A[j + 1] * f; w = B[j] * (1 - f) + B[j + 1] * f; d = A[j + 1] - A[j]; d /= np.linalg.norm(d); th = np.arctan2(-d[1], d[2]); fr = -np.array([0, np.cos(th), np.sin(th)])
        s.ell(tuple(c + fr * w * .42), (w * .80, w * .72, .085), .03, FL, rx(th))
        if i % 2: [s.ell(tuple(c + fr * w * .86 + np.array([sx * w * .52, 0, 0])), (.050, .040, .055), .012, GL) for sx in (-1, 1)]
    # The head opens in four, like a flower full of teeth
    h = np.array([0, -.70, 2.52]); ax = np.array([0, -.94, .34]); ax /= np.linalg.norm(ax); up = np.array([0, .34, .94]); up /= np.linalg.norm(up); rt = np.array([1., 0, 0])
    s.ell(tuple(h + ax * .02), (.29, .22, .29), .05, CH); s.ell(tuple(h + ax * .20), (.20, .16, .20), .02, GL)
    names = ["base", "s1", "s2", "s3", "neck", "head"]; par = [-1, 0, 1, 2, 3, 4]; J = [T[1], T[2], T[3], T[4], T[5], tuple(h - ax * .12)]
    seg = [(T[0], T[1], .30), (T[1], T[2], .32), (T[2], T[3], .32), (T[3], T[4], .30), (T[4], T[5], .26), (tuple(h - ax * .10), tuple(h + ax * .10), .20)]
    for i in range(4):
        a = np.pi / 4 + i * np.pi / 2; o = rt * np.cos(a) + up * np.sin(a); t = rt * -np.sin(a) + up * np.cos(a); b = h + o * .19 + ax * .06; m = b + o * .30 + ax * .36; e = b + o * .24 + ax * .84
        s.tube([tuple(b), tuple(m), tuple(e)], [.115, .120, .020], .03, FL); s.tube([tuple(b + o * .045), tuple(m + o * .050), tuple(e + o * .02)], [.110, .112, .016], .008, CH)
        s.cone(tuple(m + o * .10), tuple(m + o * .30 - ax * .04), .045, .006, .015, CL); s.cone(tuple(e - ax * .03), tuple(e + ax * .15 - o * .14), .034, .004, .012, CL)
        for q in np.linspace(.12, .92, 7):
            c = (b * (1 - q / .5) + m * q / .5) if q < .5 else (m * (1 - (q - .5) / .5) + e * (q - .5) / .5); w = .10 * (1 - .7 * q)
            for g in (-1, 1): s.cone(tuple(c + t * g * w - o * .05), tuple(c + t * g * w * .8 - o * (.19 - .06 * q) + ax * .02), .022, .003, .006, CL)
        s.ell(tuple(b * .4 + m * .6 - o * .085), (.050, .050, .050), .015, GL); names.append(f"p{i}"); par.append(5); J.append(tuple(b)); seg.append((tuple(b + (m - b) * .25), tuple(e), .08))
    # Digging arms
    for sx, n in ((1, "l"), (-1, "r")):
        a, b, c, d = (sx * .30, .10, 1.52), (sx * .82, -.02, 2.02), (sx * .98, -.70, 1.72), (sx * .66, -1.38, .92)
        s.tube([a, b], [.135, .105], .05, FL); s.tube([(sx * .44, .06, 1.72), (sx * .86, -.03, 2.10)], [.100, .125], .012, CH); s.tube([b, c, d], [.105, .085, .008], .02, CL); s.cone((sx * .90, .02, 2.10), (sx * 1.06, .30, 2.42), .060, .006, .02, CL)
        for q in (.25, .5, .75): m = np.array(c) * (1 - q) + np.array(d) * q; s.cone(tuple(m), tuple(m + np.array([-sx * .05, .14, -.10])), .035, .004, .01, CL)
        s.tube([(sx * .34, .05, .72), (sx * .66, -.30, .92), (sx * .60, -.62, .50)], [.060, .045, .005], .02, CL); s.tube([(sx * .36, .08, .02), (sx * .70, -.22, .20), (sx * .66, -.52, -.18)], [.060, .045, .005], .02, CL)
        names += [f"arm1_{n}", f"arm2_{n}"]; par += [3, len(names) - 2]; J += [a, b]; seg += [((sx * .42, .06, 1.66), (sx * .80, -.02, 1.98), .09), ((sx * .90, -.30, 1.92), d, .05)]
    s.displace(detail(31, 1.6), .08)
    return s, ACID, 31, 1.6, names, par, J, seg, dict(tris=5200, lods=(1700, 520), voxel=.0125, ray=.09, close=1.5, grow=[((0, -1.05, 2.65), .75, 1.9)])


# --------------------------------------------------------------------------- harbinger (flying boss, modelled at a fifth of its size)
def harbinger():
    s = Sculpt((-1.98, -1.42, -.42), (1.98, 2.42, 1.46), .0102); r = np.random.default_rng(12)
    s.ell((0, -.02, .80), (.27, .62, .20), .06, FL); s.ell((0, -.62, .84), (.24, .26, .15), .08, FL)
    s.tube([(0, .50, .80), (0, 1.05, .79), (0, 1.62, .74), (0, 2.12, .80)], [.17, .105, .058, .022], .08, FL)
    # Back armour
    for i, (y, z, rx_, sy) in enumerate([(-.44, .905, .33, .22), (-.20, .930, .375, .23), (.05, .930, .36, .22), (.29, .910, .31, .21), (.51, .885, .25, .19)]):
        s.ell((0, y, z), (rx_, sy, .135), .006, CH, rx(.20), shell=.016, clip=[((0, 0, -1), .0)]); s.cone((0, y + .10, z + .11), (0, y + .30, z + .27), .040, .005, .015, CL)
        for sx in (-1, 1): s.ell((sx * (rx_ - .07), y + .09, z + .040), (.030, .045, .022), .008, GL)
    for i, y in enumerate((.74, .95, 1.16, 1.37, 1.57)): w = .165 - i * .021; s.ell((0, y, .80 - i * .008), (w, .125, w * .82), .005, CH, rx(.22), shell=.012, clip=[((0, 0, -1), .01)]); s.ell((0, y + .11, .80 - i * .01 + w * .55), (.018, .028, .016), .006, GL)
    s.cone((0, 2.02, .79), (0, 2.38, .98), .030, .004, .01, CL); s.cone((0, 2.02, .79), (0, 2.36, .62), .030, .004, .01, CL); [s.cone((0, 1.98, .79), (sx * .26, 2.32, .80), .026, .004, .01, CL) for sx in (-1, 1)]
    # Head: a broad shield with a row of eyes, mandibles below
    s.ell((0, -.84, .90), (.50, .27, .115), .02, CH, rx(-.16)); s.ell((0, -.92, .80), (.27, .20, .10), .03, FL)
    for sx in (-1, 1):
        s.cone((sx * .40, -.80, .93), (sx * .84, -.52, 1.12), .090, .008, .03, CH); s.cone((sx * .22, -.72, 1.00), (sx * .38, -.30, 1.26), .060, .006, .02, CH); s.cone((sx * .08, -.68, 1.01), (sx * .12, -.36, 1.24), .042, .005, .02, CH)
        for x, y, z, q in ((.10, -1.105, .885, .040), (.205, -1.075, .895, .034), (.30, -1.02, .905, .028), (.385, -.945, .915, .022)): s.ell((sx * x, y, z), (q, q, q * .85), .005, EY)
        s.tube([(sx * .17, -.98, .74), (sx * .30, -1.18, .66), (sx * .20, -1.35, .60), (sx * .05, -1.39, .58)], [.060, .052, .032, .006], .015, CL)
        for q in (.35, .6, .85): s.cone((sx * (.31 - .10 * q), -1.10 - .22 * q, .64), (sx * (.20 - .10 * q), -1.13 - .23 * q, .63), .018, .003, .006, CL)
    # The furnace in its belly
    s.ell((0, -.16, .615), (.185, .27, .12), .02, GL); [s.tube([(sx * .20, y, .70), (sx * .19, y, .58), (sx * .07, y, .505)], [.030, .024, .006], .01, CH) for sx in (-1, 1) for y in (-.34, -.20, -.06, .08)]
    # Wings: an arm, fingers, and skin between them
    names, par = ["body", "head", "jaw_l", "jaw_r"], [-1, 0, 1, 1]; J = [(0, 0, .80), (0, -.55, .84), (.17, -.98, .74), (-.17, -.98, .74)]
    seg = [((0, -.35, .80), (0, .45, .80), .22), ((0, -.75, .86), (0, -.98, .86), .22), ((.27, -1.10, .68), (.10, -1.36, .60), .04), ((-.27, -1.10, .68), (-.10, -1.36, .60), .04)]
    for sx, n in ((1, "l"), (-1, "r")):
        m = lambda p: (sx * p[0], p[1], p[2])
        a, e, t = (.20, -.34, .86), (.98, -.66, 1.02), (1.90, -.12, .92); F = [(1.72, .46, .86), (1.34, .82, .84), (.92, .98, .83), (.50, .82, .82), (.22, .46, .82)]
        s.tube([m(a), m((.60, -.60, .99)), m(e)], [.115, .085, .072], .04, FL); s.tube([m((.34, -.46, .93)), m((.66, -.63, 1.01)), m((1.00, -.69, 1.05))], [.070, .078, .060], .01, CH); s.tube([m(e), m((1.50, -.50, 1.00)), m(t)], [.066, .042, .008], .02, CH)
        s.cone(m((.98, -.70, 1.04)), m((1.02, -.98, 1.16)), .046, .005, .015, CL); s.cone(m((1.45, -.52, 1.01)), m((1.58, -.70, 1.08)), .026, .004, .01, CL)
        ring = [t] + F
        for q in F[:4]: mid = [(e[k] + q[k]) / 2 + (.045 if k == 2 else 0) for k in range(3)]; s.tube([m(e), m(mid), m(q)], [.044, .028, .006], .012, FL); s.cone(m(q), m((q[0] + .05 * (q[0] - e[0]), q[1] + .14, q[2] - .03)), .014, .003, .006, CL)
        for p, q in zip(ring, ring[1:]):
            mid = [(p[k] + q[k]) / 2 * .86 + e[k] * .14 for k in range(3)]; mp = [(e[k] + p[k]) / 2 + (.03 if k == 2 else 0) for k in range(3)]; mq = [(e[k] + q[k]) / 2 + (.03 if k == 2 else 0) for k in range(3)]
            for tri in ((e, mp, mq), (mp, p, mid), (mp, mid, mq), (mq, mid, q)): s.sheet(*[m(v) for v in tri], .0135, .008, FL)
        s.sheet(m(e), m(F[4]), m(a), .0135, .01, FL); s.sheet(m(a), m(F[4]), m((.10, .30, .84)), .0135, .01, FL)
        for i in range(7): u, v = r.uniform(.25, .9), r.uniform(.15, .85); q = [e[k] * (1 - u) + (F[1][k] * (1 - v) + F[3][k] * v) * u for k in range(3)]; w = r.uniform(.020, .042); s.ell(m((q[0], q[1], q[2] + .02)), (w, w, w * .6), .010, GL)
        # small wings behind
        b, c = (.16, .36, .84), (.80, .56, .92); s.tube([m(b), m(c)], [.060, .012], .03, CH); s.sheet(m(b), m(c), m((.62, 1.16, .80)), .0125, .008, FL); s.sheet(m(b), m((.62, 1.16, .80)), m((.16, 1.00, .80)), .0125, .008, FL); s.tube([m(b), m((.40, .80, .84)), m((.62, 1.18, .80))], [.030, .020, .005], .01, FL)
        k = len(names); names += [f"wing1_{n}", f"wing2_{n}", f"hind_{n}"]; par += [0, k, 0]; J += [m(a), m(e), m(b)]
        seg += [(m((.40, -.40, .94)), m((.90, -.30, .98)), .10), (m((1.12, -.40, 1.0)), m((1.75, .15, .90)), .10), (m((.32, .60, .86)), m((.55, .85, .84)), .08)]
    k = len(names); names += ["tail1", "tail2", "tail3"]; par += [0, k, k + 1]; J += [(0, .62, .80), (0, 1.12, .79), (0, 1.62, .74)]; seg += [((0, .72, .80), (0, 1.05, .79), .12), ((0, 1.2, .78), (0, 1.55, .75), .08), ((0, 1.7, .75), (0, 2.25, .80), .06)]
    # Arms that pick things up
    for i, (x, y) in enumerate(((.17, -.40), (-.17, -.40), (.17, .20), (-.17, .20))):
        o = np.array([np.sign(x), -.6 if y < 0 else .6, 0]); o /= np.linalg.norm(o); a = np.array([x, y, .66]); b = a + o * .20 + [0, 0, -.34]; c = b + o * .02 + [0, 0, -.40]; d = c - o * .10 + [0, 0, -.22]
        s.tube([tuple(a), tuple(b), tuple(c)], [.062, .042, .030], .03, FL); s.tube([tuple(a * .7 + b * .3 + o * .02), tuple(b + o * .02)], [.050, .046], .008, CH); s.tube([tuple(c), tuple(d)], [.034, .004], .01, CL); s.cone(tuple(c), tuple(c + o * .12 + [0, 0, -.18]), .026, .003, .01, CL); s.ell(tuple(b * .5 + c * .5 - o * .03), (.018, .018, .03), .006, GL)
        k = len(names); names += [f"t{i}_0", f"t{i}_1"]; par += [0, k]; J += [tuple(a), tuple(b)]; seg += [(tuple(a * .7 + b * .3), tuple(b * .9 + a * .1), .045), (tuple(b * .85 + c * .15), tuple(d), .03)]
    s.displace(detail(27, 1.2), .05)
    return s, EMBER, 27, 1.2, names, par, J, seg, dict(tris=6400, lods=(2400, 800), voxel=.0100, ray=.05, size=2048, grow=[((0, -1.0, .85), .50, 1.45)])


# --------------------------------------------------------------------------- matriarch (boss, modelled at 1/3 size)
def matriarch():
    s = Sculpt((-1.34, -1.42, -.03), (1.34, 1.30, 2.40), .0100)
    # Hulking front, small back: knuckle-walker under a mountain of plates
    s.tube([(0, .62, .98), (0, .30, 1.22), (0, -.12, 1.42)], [.24, .31, .40], .10, FL)
    s.ell((0, -.18, 1.44), (.50, .38, .40), .10, FL, rx(.25))
    s.ell((0, .66, .95), (.25, .25, .22), .08, FL)
    # The heart: a glowing core behind ribs - the weak spot
    s.ell((0, -.46, 1.30), (.17, .13, .21), .02, GL)
    for i in range(4):
        z = 1.47 - i * .115
        for sx in (-1, 1):
            s.tube([(sx * .33, -.36, z + .05), (sx * .24, -.56, z), (sx * .07, -.63, z - .035)], [.040, .032, .007], .012, CL)
    # Back plates and spore chimneys
    for i, (y, z, r, h) in enumerate([(-.28, 1.80, .46, .20), (-.02, 1.80, .52, .22), (.26, 1.66, .46, .20), (.50, 1.42, .37, .18), (.72, 1.16, .27, .15)]):
        s.ell((0, y, z - .10), (r, .27, h + .05), .008, CH, rx(-.30 - i * .13), shell=.022, clip=[((0, 0, -1), -.02)])
        for sx in (-1, 1):
            s.cone((sx * r * .62, y + .06, z + .0), (sx * (r * .62 + .20), y + .30, z + .26 - i * .03), .062, .008, .03, CL)
    for sx, y, z, h in ((-.20, .02, 1.94, .34), (.17, .12, 1.90, .40), (-.13, .34, 1.74, .32), (.20, .40, 1.66, .26), (0, -.18, 1.96, .26)):
        s.tube([(sx, y, z - .10), (sx * 1.25, y + .06, z + h * .6), (sx * 1.35, y + .10, z + h)], [.095, .070, .078], .03, CH)
        s.cone((sx * 1.28, y + .07, z + h * .55), (sx * 1.38, y + .11, z + h + .05), .045, .056, .004, sub=True, part=GL)
        s.ell((sx * 1.30, y + .08, z + h * .74), (.044, .044, .05), .004, GL)
    # Neck, head, jaw and a great crown of horn
    s.tube([(0, -.42, 1.62), (0, -.68, 1.66), (0, -.84, 1.62)], [.22, .18, .16], .07, FL)
    s.ell((0, -.98, 1.60), (.17, .27, .14), .05, FL, rx(-.10))
    s.ell((0, -.94, 1.635), (.198, .33, .150), .008, CH, rx(-.12), shell=.020, clip=[((0, 0, -1), .012)])
    for i, a in enumerate(np.linspace(-1.15, 1.15, 9)):
        L = .62 - .22 * abs(a) / 1.15 + (.06 if i % 2 == 0 else -.04)
        b = np.array([np.sin(a) * .20, -.74, 1.72 + np.cos(a) * .06])
        e = b + np.array([np.sin(a) * L * .95, .34, np.cos(a) * L * .80])
        m = (b + e) / 2 + np.array([np.sin(a) * .03, .05, .05])
        s.tube([tuple(b), tuple(m), tuple(e)], [.060, .042, .006], .02, CL)
    for i, a in enumerate(np.linspace(-.9, .9, 6)):
        s.ell((np.sin(a) * .26, -.70, 1.80 + np.cos(a) * .10), (.050, .030, .085), .012, GL, ry(a))
    for sx in (-1, 1):
        for j in range(4):
            s.ell((sx * (.070 + .034 * j), -1.215 + .060 * j, 1.655 + .010 * j), (.028 - .003 * j,) * 3, .005, EY)
        s.tube([(sx * .11, -1.08, 1.50), (sx * .155, -1.26, 1.42), (sx * .085, -1.37, 1.28)], [.045, .036, .006], .012, CL)
    s.ell((0, -1.05, 1.475), (.115, .19, .055), .02, FL, rx(.12))
    for i in range(7):
        a = (i - 3) / 3
        s.cone((a * .10, -1.20 + .06 * a * a, 1.495), (a * .105, -1.235 + .06 * a * a, 1.575), .014, .003, .004, CL)
        s.cone((a * .12, -1.22 + .07 * a * a, 1.60), (a * .125, -1.255 + .07 * a * a, 1.51), .016, .003, .004, CL)
    s.ell((0, -1.00, 1.53), (.09, .14, .030), .01, GL)
    for sx in (-1, 1):
        # Great forearms
        sh, el, wr = (sx * .56, -.22, 1.52), (sx * .86, -.16, .98), (sx * .80, -.52, .40)
        s.ell(sh, (.24, .24, .24), .08, FL)
        s.ell((sx * .62, -.20, 1.62), (.33, .33, .26), .008, CH, ry(sx * .55), shell=.024, clip=[((0, 0, -1), -.01)])
        for q, e, r in (((.70, -.12, 1.82), (.98, .10, 2.14), .075), ((.84, -.22, 1.70), (1.16, -.10, 1.92), .062), ((.62, -.36, 1.82), (.74, -.42, 2.10), .055)):
            s.cone((sx * q[0], q[1], q[2]), (sx * e[0], e[1], e[2]), r, .008, .03, CL)
        s.tube([sh, (sx * .76, -.16, 1.25), el], [.20, .185, .135], .07, FL)
        s.tube([el, (sx * .89, -.32, .72), wr], [.145, .175, .13], .04, FL)
        s.tube([(sx * .92, -.13, .98), (sx * .97, -.31, .73), (sx * .87, -.52, .45)], [.11, .145, .10], .01, CH)
        for i in range(4):
            t = i / 3
            b = np.array([sx * (.96 + .02 * t), -.16 - .30 * t, .98 - .46 * t])
            s.cone(tuple(b), tuple(b + np.array([sx * .20, .18 - .04 * i, .10])), .045, .005, .018, CL)
        s.ell((sx * .90, -.36, .74), (.05, .12, .10), .015, GL)
        s.ell((sx * .79, -.57, .24), (.145, .15, .17), .04, CH)
        for k, tx in enumerate((-.12, .0, .12)):
            s.tube([(sx * .79 + tx, -.66, .20), (sx * .79 + tx * 1.3, -.86, .16), (sx * .79 + tx * 1.4, -1.00, .02)], [.062, .050, .007], .02, CL)
        # Hind legs
        hip, kn, an = (sx * .24, .64, .92), (sx * .42, .42, .56), (sx * .42, .78, .20)
        s.tube([hip, kn], [.18, .105], .05, FL)
        s.tube([kn, an], [.10, .062], .03, FL)
        s.tube([an, (sx * .43, .62, .05)], [.062, .058], .02, FL)
        s.ell((sx * .38, .52, .76), (.13, .16, .22), .008, CH, rx(-.5), shell=.018, clip=[((-sx, .1, 0), -.01)])
        s.tube([(sx * .43, .40, .56), (sx * .44, .60, .40), (sx * .43, .79, .23)], [.075, .066, .045], .01, CH)
        for tx in (-.08, .02, .11):
            s.tube([(sx * .43, .60, .06), (sx * (.43 + tx * .7), .45, .06), (sx * (.43 + tx), .33, .01)], [.045, .034, .005], .012, CL)
    s.displace(detail(27, 1.7), .08)
    names, par, J, seg = [], [], [], []
    def B(n, p, j, a, b, r):
        names.append(n); par.append(names.index(p) if p else -1); J.append(j); seg.append((a, b, r))
    B("pelvis", None, (0, .62, .98), (0, .70, .95), (0, .52, 1.06), .24)
    B("spine", "pelvis", (0, .42, 1.14), (0, .38, 1.17), (0, .16, 1.32), .28)
    B("chest", "spine", (0, .05, 1.38), (0, .0, 1.45), (0, -.28, 1.50), .40)
    B("neck", "chest", (0, -.42, 1.62), (0, -.50, 1.64), (0, -.76, 1.64), .17)
    B("head", "neck", (0, -.80, 1.64), (0, -.82, 1.70), (0, -1.18, 1.62), .20)
    B("jaw", "head", (0, -.90, 1.52), (0, -1.00, 1.47), (0, -1.22, 1.46), .05)
    for sx, t in ((1, "l"), (-1, "r")):
        B(f"arm1_{t}", "chest", (sx * .52, -.22, 1.54), (sx * .60, -.21, 1.52), (sx * .85, -.16, 1.05), .20)
        B(f"arm2_{t}", f"arm1_{t}", (sx * .86, -.16, .98), (sx * .88, -.22, .90), (sx * .82, -.48, .48), .14)
        B(f"hand_{t}", f"arm2_{t}", (sx * .80, -.52, .40), (sx * .79, -.56, .28), (sx * .79, -.88, .12), .11)
        B(f"thigh_{t}", "pelvis", (sx * .24, .64, .92), (sx * .27, .60, .86), (sx * .41, .44, .60), .13)
        B(f"shin_{t}", f"thigh_{t}", (sx * .42, .42, .56), (sx * .42, .47, .50), (sx * .42, .74, .25), .08)
        B(f"foot_{t}", f"shin_{t}", (sx * .42, .78, .20), (sx * .43, .70, .12), (sx * .43, .42, .04), .05)
    return s, QUEEN, 27, 1.7, names, par, J, seg, dict(tris=9000, lods=(3600, 1100), voxel=.010, ray=.08, size=2048, grow=[((0, -.98, 1.62), .45, 1.35)])


MAKERS = dict(skitter=skitter, stalker=stalker, drifter=drifter, matriarch=matriarch, burrower=burrower, harbinger=harbinger)


def seg_weights(names, par, seg, power=5.0):
    A = np.array([s[0] for s in seg], np.float32)
    B = np.array([s[1] for s in seg], np.float32)
    R = np.array([s[2] for s in seg], np.float32)

    def fn(p, k=4):
        W = np.zeros((len(p), len(seg)), np.float32)
        for i in range(len(seg)):
            ba = B[i] - A[i]
            t = np.clip(((p - A[i]) @ ba) / (ba @ ba + 1e-9), 0, 1)
            d = np.linalg.norm(p - A[i] - t[:, None] * ba, axis=1)
            W[:, i] = 1.0 / (np.maximum(d - R[i] * .7, .006) + .010) ** power
        order = np.argsort(-W, 1)[:, :k]
        w = np.take_along_axis(W, order, 1)
        w /= w.sum(1, keepdims=True)
        w[w < .04] = 0
        w /= w.sum(1, keepdims=True)
        return order.astype(np.uint8), w.astype(np.float32)
    return fn


def high(kind):
    global LAST
    s, pal, seed, scale, names, par, J, seg, opt = MAKERS[kind](); LAST = s
    v, f, part = s.mesh()
    ob = bl.make_mesh("high", v, f)
    n = bl.normals(ob)
    col, rough, em = colour(s, bl.co(ob), n, part, pal, seed, scale)
    bl.set_color(ob, "Col", np.clip(col, 0, 1))
    bl.set_color(ob, "Orm", np.stack([np.clip(rough, .06, 1), np.zeros(len(v)), np.zeros(len(v))], 1))
    bl.set_color(ob, "Emi", np.clip(em, 0, 1))
    return ob, names, par, J, seg, opt


def closed(s, r):
    """The sculpt with every gap narrower than about 2 r voxels filled in."""
    from scipy.ndimage import distance_transform_edt, gaussian_filter, label
    from skimage.measure import marching_cubes
    solid = s.d < 0; grown = distance_transform_edt(~solid) < r; lab, _ = label(~grown); grown = lab != lab[0, 0, 0]          # hollows inside count as body
    shut = distance_transform_edt(grown) > r; f = gaussian_filter((shut | solid).astype(np.float32), .85); v, t, n, _ = marching_cubes(f, .5); return bl.make_mesh("low", v * s.h + s.lo, t)


def build(kind):
    from build_creatures import finish
    sc = bl.reset()
    t = time.time()
    ob, names, par, J, seg, opt = high(kind)
    print(kind, "sculpt %.0f s" % (time.time() - t), len(ob.data.vertices), "verts", flush=True)
    if opt.get("close"):
        # Thin plates over a body leave thousands of tiny tunnels that no reduction can remove: plug them first
        low = closed(LAST, opt["close"]); bl.activate(low)
    else:
        low = ob.copy(); low.data = ob.data.copy()
        sc.collection.objects.link(low)
        low.data.remesh_voxel_size = opt["voxel"] * 1.15
        bl.activate(low)
        bpy.ops.object.voxel_remesh()
    lowpoly.keep_largest(low)
    p = bl.co(low)
    centre = np.zeros((len(p), 3), np.float32)
    grow = np.ones(len(p), np.float32)
    for c, r, g in opt.get("grow", []):
        d = np.linalg.norm(p - np.array(c, np.float32), axis=1)
        w = smooth(r, r * .4, d)
        centre[w > 0] = c
        grow += (g - 1) * w
    lowpoly.decimate(low, opt["tris"], (centre, grow))
    size = opt.get("size", 1024)
    lowpoly.unwrap(low, size)
    maps = lowpoly.bake_maps(low, [ob], size, .007, ray=opt["ray"])
    finish(kind, low, maps, np.array(J, np.float32), np.array(par), seg_weights(names, par, seg), names, opt["lods"])


if __name__ == "__main__":
    import zombie_sculpt as zs
    kinds = sys.argv[1].split(",")
    sc = bl.reset()
    mat = zs.preview_material()
    x = 0
    for k in kinds:
        t = time.time()
        ob = high(k)[0]
        ob.data.materials.append(mat)
        p = bl.co(ob)
        w = p[:, 0].max()
        x += w + .1
        ob.location.x = x
        x += w
        print(k, "%.0f s" % (time.time() - t), len(ob.data.vertices), flush=True)
    mid = x / 2
    bl.world_color((.30, .34, .42), .55)
    bl.light("AREA", (mid + 3, -4, 5), (mid, 0, 1), 520, (1, .82, .62), 2)
    bl.light("AREA", (mid - 4, 3, 4), (mid, 0, 1.2), 700, (.45, .65, 1), 2)
    ang = float(sys.argv[3]) if len(sys.argv) > 3 else .5
    d = 2.6 + x * 1.15
    bl.camera((mid + np.sin(ang) * d, -np.cos(ang) * d, 1.9), (mid, 0, 1.0), 45)
    bl.render(sys.argv[2], int(min(1700, 400 * x)), 760, 24)

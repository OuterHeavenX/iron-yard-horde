"""Sculpts the city's vehicles and paints them:  python3 build_cars.py [sedan pickup van burnt bus truck]

Each one is a formula: how far any point in space is from the bodywork (panel gaps, lamps, handles, dents and all).
From that come a light mesh for the game, a lighter one for far away, and one 1024 px page of colour, bumps, shine
and paint mask, so that the same car can be any colour. x: across, y: up, z: forward. Metres.

build/layers/car_<name>_{a,n}.png   build/cars/<name>.npz   (then join_layers.py, pack_world_textures.py, make_cars.gd)"""
import os, sys, math, time
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter, distance_transform_edt
from noise3 import fbm, smooth
OUT = os.path.join(HERE, "..", "build", "cars"); LAY = os.path.join(HERE, "..", "build", "layers"); os.makedirs(OUT, exist_ok=True); S = 1024

# ------------------------------------------------------------------------------ shapes
def smin(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)
def smax(a, b, k): return -smin(-a, -b, k)
def poly(u, v, P):
    """Signed distance to a polygon in a plane"""
    P = np.asarray(P, np.float32); d = np.full(u.shape, 1e9, np.float32); s = np.ones(u.shape, np.float32); n = len(P)
    for i in range(n):
        a, b = P[i], P[i - 1]; ex, ey = b - a; wx, wy = u - a[0], v - a[1]; t = np.clip((wx * ex + wy * ey) / (ex * ex + ey * ey + 1e-12), 0, 1); qx, qy = wx - ex * t, wy - ey * t; d = np.minimum(d, qx * qx + qy * qy); c1, c2, c3 = v >= a[1], v < b[1], ex * wy > ey * wx; f = (c1 & c2 & c3) | (~c1 & ~c2 & ~c3); s = np.where(f, -s, s)
    return s * np.sqrt(d)
def path(u, v, P):
    """Distance to an open line"""
    P = np.asarray(P, np.float32); d = np.full(u.shape, 1e9, np.float32)
    for a, b in zip(P[:-1], P[1:]): ex, ey = b - a; wx, wy = u - a[0], v - a[1]; t = np.clip((wx * ex + wy * ey) / (ex * ex + ey * ey + 1e-12), 0, 1); d = np.minimum(d, (wx - ex * t) ** 2 + (wy - ey * t) ** 2)
    return np.sqrt(d)
def rbox(x, y, z, hx, hy, hz, r): qx, qy, qz = np.abs(x) - hx + r, np.abs(y) - hy + r, np.abs(z) - hz + r; return np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2 + np.maximum(qz, 0) ** 2) + np.minimum(np.maximum(qx, np.maximum(qy, qz)), 0) - r
def capsule(x, y, z, a, b, r): p = np.stack([x - a[0], y - a[1], z - a[2]]); e = np.array(b, float) - a; t = np.clip((p[0] * e[0] + p[1] * e[1] + p[2] * e[2]) / (e @ e), 0, 1); return np.sqrt((p[0] - e[0] * t) ** 2 + (p[1] - e[1] * t) ** 2 + (p[2] - e[2] * t) ** 2) - r
curve = lambda t, pts: np.interp(t, *zip(*pts))
gap = lambda d, w=.0045, deep=.012: deep * np.clip(1 - (d / w) ** 2, 0, 1)      # a panel gap
srgb = lambda c: np.where(np.clip(c, 0, 1) <= .0031308, np.clip(c, 0, 1) * 12.92, 1.055 * np.clip(c, 1e-6, 1) ** (1 / 2.4) - .055)


class Vehicle:
    """What all of them share. Subclasses give body(x, y, z) and skin(x, y, z, n)."""
    name = "?"; lo = (-1.05, .10, -2.45); hi = (1.05, 1.6, 2.45); axles = (1.36, -1.32); wheel = (.315, .60, .84); tris = 2100; far = 420; arch = .375; seed = 1; glass_out = False; mirrors = None; wheels_at = None
    def arches(s, d, x, y, z, lip=.012):
        for a in s.axles:
            r = np.hypot(z - a, y - s.wheel[0]); ring = np.maximum(np.abs(r - s.arch - .012) - .016, -(np.abs(x) - .40)); d = np.where(ring < 0, d - lip * np.clip(-ring / .010, 0, 1) * (y > .22), d); d = np.maximum(d, -np.maximum(r - s.arch, .50 - np.abs(x)))
        return d
    def inner(s, c, n): return np.zeros(len(c), bool)                       # faces inside something: painted from the top
    def sdf(s, p): return s.body(p[..., 0], p[..., 1], p[..., 2])
    def grad(s, p, e=.0022):
        g = np.stack([s.sdf(p + np.eye(3, dtype=np.float32)[k] * e) - s.sdf(p - np.eye(3, dtype=np.float32)[k] * e) for k in range(3)], -1); return g / (np.linalg.norm(g, axis=-1, keepdims=True) + 1e-9)


def noise(p, f, seed, o=4): return fbm(np.stack([p[:, 0] * f + seed * 3.1, p[:, 1] * f, p[:, 2] * f], 1), 1, o, seed)
MAT = dict(paint=0, glass=1, black=2, chrome=3, lamp=4, red=5, orange=6, plate=7, dark=8, steel=9, canvas=10, white=11)
BASE = np.array([(.62, .62, .62), (.010, .012, .014), (.020, .020, .021), (.55, .55, .56), (.50, .50, .47), (.30, .012, .010), (.50, .16, .01), (.52, .50, .42), (.010, .010, .010), (.17, .165, .16), (.10, .11, .065), (.60, .59, .55)])
RUF = np.array([.30, .07, .58, .20, .10, .14, .14, .5, .95, .50, .95, .45]); MET = np.array([.0, 0, 0, .95, .0, 0, 0, 0, 0, .7, 0, 0])


class Sedan(Vehicle):
    name = "sedan"; W = .87
    BELT = [(-2.25, .84), (-2.12, .925), (-1.60, .955), (.95, .925), (1.45, .87), (1.95, .775), (2.20, .70)]
    CAB = [(-1.62, .90), (1.10, .88), (.92, .955), (.40, 1.335), (.18, 1.375), (-.35, 1.395), (-.82, 1.365), (-1.02, 1.325), (-1.56, .97)]
    WIN = [[(.72, .965), (.80, .985), (.40, 1.275), (.30, 1.31), (-.12, 1.325), (-.12, .965)], [(-.20, .965), (-.20, 1.325), (-.72, 1.305), (-.98, 1.23), (-1.02, .965)]]
    DOOR = [[(.80, .955), (.80, .56), (.74, .30), (-.16, .30), (-.16, .955)], [(-.16, .955), (-.16, .30), (-.86, .30), (-.90, .52), (-1.10, .72), (-1.10, .955)]]
    def side(s, y): return curve(y, [(.15, .79), (.25, .835), (.45, .868), (.70, .872), (.725, .862), (.92, .835), (1.0, .80)])
    def body(s, x, y, z, bare=False):
        X = np.abs(x); taper = .115 * smooth(1.05, 2.35, np.abs(z)) ** 2 * (1 + .25 * (z > 0)); w = s.side(y) - taper; top = curve(z, s.BELT); edge = np.stack([z, y])
        prof = np.maximum.reduce([(y - top) * .97, .20 + .10 * smooth(1.6, 2.25, np.abs(z)) - y, z - (2.185 - .05 * smooth(.55, .80, y)), -z - (2.205 - .04 * smooth(.6, .95, y))]); d = smax(prof, (X - w) * .985, .055)
        cw = curve(y, [(.9, .775), (1.0, .755), (1.40, .575)]) - .03 * smooth(.3, 1.4, np.abs(z + .25)); cab = smax(poly(z, y, s.CAB) - .02, (X - cw) * .93, .06); d = smin(d, cab, .022)
        # bumpers wrap round the corners
        for sg, z0 in ((1, 1.70), (-1, 1.72)):
            b = smax(np.abs(y - .455) - .092, smax((X - (w + .030)) * .98, sg * z - 2.265 + .05 * (X / .85) ** 4, .07), .03); b = np.maximum(b, z0 - sg * z); d = np.minimum(d, b)
        d = s.arches(d, X, y, z)
        # glass sits a little deeper than the metal
        side = X > .52; self_ = np.zeros_like(d)
        for q in s.WIN: k = poly(z, y, q); self_ = np.maximum(self_, np.where(side & (y > .9), np.clip(-k / .012, 0, 1) * .014, 0))
        fw = np.minimum(np.minimum(.62 - .25 * (y - .95) - X, y - .975), 1.322 - y); self_ = np.maximum(self_, np.where((z > .30) & (y > .93) & ~(side & (X > cw - .05)), np.clip(fw / .012, 0, 1) * .010, 0)); bw = np.minimum(np.minimum(.58 - .22 * (y - .95) - X, y - 1.0), 1.300 - y); self_ = np.maximum(self_, np.where((z < -.98) & (y > .96), np.clip(bw / .012, 0, 1) * .010, 0)); d = d + self_
        # gaps between panels
        g = np.zeros_like(d); onside = (X > .60) & (y < .97)
        for q in s.DOOR: g = np.maximum(g, np.where(onside, gap(np.abs(poly(z, y, q))), 0))
        ontop = (y > .66) & (X < .80); g = np.maximum(g, np.where(ontop & (z > .98) & (z < 2.17), gap(np.minimum(np.abs(X - .695 + .06 * smooth(1.2, 2.2, z)), np.abs(z - 1.06 + .05 * X * X))), 0)); g = np.maximum(g, np.where((y > .60) & (X < .70) & (z < -1.55), gap(np.minimum(np.abs(X - .665), np.where(y > .9, np.abs(z + 1.66), 9))), 0)); g = np.maximum(g, np.where(z < -2.1, np.where(X < .67, gap(np.abs(y - .62)), 0), 0)); d = d + g
        # rubbing strip, handles, grille and lamps
        d = np.where((X > .7) & (np.abs(y - .575) < .022) & (np.abs(z) < 1.9), d - .010 * np.clip((.022 - np.abs(y - .575)) / .006, 0, 1), d)
        for zz in (-.02, -.96): d = np.minimum(d, rbox(X - .855, y - .795, z - zz, .018, .014, .075, .010));
        front = z > 1.9; gr = np.minimum(.40 - X, np.minimum(y - .585, .705 - y)); d = np.where(front & (gr > 0), d + .022 * np.clip(gr / .008, 0, 1) - .012 * (np.abs(((y - .585) / .024) % 1 - .5) < .22) * np.clip(gr / .02, 0, 1), d)
        hl = np.minimum(np.minimum(X - .445, .80 - X), np.minimum(y - .585, .715 - y)); d = np.where(front & (hl > 0), d + .008 * np.clip(hl / .006, 0, 1), d); tl = np.minimum(X - .42, np.minimum(y - .665, .845 - y)); d = np.where((z < -2.0) & (tl > 0), d + .006 * np.clip(tl / .006, 0, 1), d); pl = np.minimum(.26 - X, .055 - np.abs(y - .755)); d = np.where((z < -2.0) & (pl > 0), d - .006 * np.clip(pl / .005, 0, 1), d)
        if not bare: d = np.minimum(d, np.minimum(rbox(X - .925, y - 1.005, z - .745, .080, .055, .040, .030), capsule(X, y, z, (.80, .965, .76), (.90, .985, .75), .020)))
        for q in ((-.42, .10), (.10, .52)): d = np.minimum(d, capsule(x, y, z, (q[0], .955, .955), (q[1], .985 + .03, .895), .0085))      # wipers
        d = np.minimum(d, np.maximum(np.hypot(x - .52, y - .27) - .030, np.abs(z + 2.18) - .07)); return d.astype(np.float32)
    def kind(s, x, y, z, n):
        X = np.abs(x); m = np.zeros(len(x), int); side = np.abs(n[:, 0]) > .5
        cw = curve(y, [(.9, .775), (1.0, .755), (1.40, .575)]); fw = np.minimum(np.minimum(.62 - .25 * (y - .95) - X, y - .975), 1.322 - y); bw = np.minimum(np.minimum(.58 - .22 * (y - .95) - X, y - 1.0), 1.300 - y); g = np.full(len(x), -1.0)
        for q in s.WIN: g = np.maximum(g, np.where(side & (y > .9), -poly(z, y, q), -1))
        g = np.maximum(g, np.where((z > .30) & (n[:, 2] > .25) & ~side, fw, -1)); g = np.maximum(g, np.where((z < -.98) & (n[:, 2] < -.2) & ~side, bw, -1)); m[g > -.016] = MAT["black"]; m[g > 0] = MAT["glass"]
        m[(np.abs(y - .455) < .098) & (np.abs(z) > 1.70) & (np.abs(z) - 2.0 + .55 * (X > .80) > .0)] = MAT["black"]; m[(np.abs(y - .575) < .021) & (X > .72) & (np.abs(z) < 1.9)] = MAT["black"]
        gr = np.minimum(.40 - X, np.minimum(y - .585, .705 - y)); m[(z > 1.9) & (gr > -.008)] = MAT["chrome"]; m[(z > 1.9) & (gr > .004)] = MAT["black"]
        hl = np.minimum(np.minimum(X - .445, .80 - X), np.minimum(y - .585, .715 - y)); m[(z > 1.7) & (hl > -.007)] = MAT["black"]; m[(z > 1.7) & (hl > 0)] = MAT["lamp"]; m[(z > 1.7) & (hl > 0) & (X > .705)] = MAT["orange"]
        tl = np.minimum(X - .42, np.minimum(y - .665, .845 - y)); m[(z < -1.98) & (tl > -.006)] = MAT["black"]; m[(z < -1.98) & (tl > 0)] = MAT["red"]; m[(z < -1.98) & (tl > 0) & (y < .725) & (X < .60)] = MAT["white"]; m[(z < -1.98) & (tl > 0) & (y > .785) & (X > .62)] = MAT["orange"]
        m[(z < -2.0) & (np.abs(y - .755) < .055) & (X < .26)] = MAT["plate"]; m[(z > 2.2) & (np.abs(y - .455) < .055) & (X < .26)] = MAT["plate"]
        m[(X > .845) & (y > .94) & (np.abs(z - .75) < .06)] = MAT["black"]; m[(X > .845) & (y > .955) & (y < 1.05) & (n[:, 2] < -.8) & (np.abs(z - .71) < .03)] = MAT["glass"]
        for zz in (-.02, -.96): m[(X > .855) & (np.abs(y - .795) < .017) & (np.abs(z - zz) < .08)] = MAT["chrome"]
        for a in s.axles: m[(np.hypot(z - a, y - s.wheel[0]) < s.arch + .001) & (X < .855)] = MAT["dark"]
        m[(y < .215) | ((n[:, 1] < -.7) & (y < .5))] = MAT["dark"]; m[(np.abs(z - .925) < .05) & (y > .945) & (np.abs(n[:, 0]) < .3) & (X < .55) & (s.wip(x, y, z) < .004)] = MAT["black"]; return m
    def wip(s, x, y, z): return np.minimum(*[capsule(x, y, z, (q[0], .955, .955), (q[1], 1.015, .895), .0085) for q in ((-.42, .10), (.10, .52))])


class Burnt(Sedan):
    """The same car after a fire: no glass, no colour, sagging on bare rims."""
    name = "burnt"; seed = 9; glass_out = True
    def body(s, x, y, z, bare=False):
        p = np.stack([x, y, z], -1).reshape(-1, 3); q = (noise(p, 1.3, 31, 2) * .055 + noise(p, 4.0, 32, 2) * .012).reshape(x.shape).astype(np.float32); crush = smooth(1.4, 2.3, z) * .10 * (1 + np.sin(x * 5 + 1)); d = super().body(x, y + crush * .5, z + crush, True) + q * smooth(.3, .6, y)
        X = np.abs(x); cw = curve(y, [(.9, .775), (1.0, .755), (1.40, .575)]); hole = np.full(d.shape, 1e9, np.float32)
        for w in s.WIN: hole = np.minimum(hole, np.where(X > .30, poly(z, y, w), 1e9))
        hole = np.minimum(hole, np.where(z > .2, np.maximum.reduce([X - .62 + .25 * (y - .95), .985 - y, y - 1.31]), 1e9)); hole = np.minimum(hole, np.where(z < -.9, np.maximum.reduce([X - .58 + .22 * (y - .95), 1.01 - y, y - 1.285]), 1e9)); inner = np.maximum(d + .045, .62 - y); d = np.maximum(d, -np.maximum(hole, d - .001 - .10)); d = np.maximum(d, -inner)
        for zz in (.30, -.62):                                               # what is left of the seats
            for xx in (-.36, .36): d = np.minimum(d, np.minimum(rbox(x - xx, y - .82, z - zz + .16, .22, .26, .035, .03), rbox(x - xx, y - .62, z - zz - .08, .23, .05, .22, .03)))
        return np.minimum(d, np.abs(np.hypot(np.hypot(x + .36, (y - .93) * .94) - .17, z - .62) - .0) - .012).astype(np.float32)


class Pickup(Vehicle):
    def inner(s, c, n): return (np.abs(c[:, 0]) < .82) & (c[:, 2] < -.66) & (c[:, 2] > -2.46) & (c[:, 1] > .58) & (c[:, 1] < 1.08)
    name = "pickup"; lo = (-1.15, .15, -2.75); hi = (1.15, 1.95, 2.75); axles = (1.62, -1.55); wheel = (.385, .66, .92); arch = .455; seed = 4; tris = 2300
    BELT = [(-2.6, 1.10), (.95, 1.12), (1.30, 1.10), (2.2, 1.04), (2.45, .98)]; CAB = [(-.62, 1.06), (1.30, 1.04), (1.14, 1.14), (.66, 1.66), (.45, 1.71), (-.30, 1.72), (-.50, 1.68), (-.58, 1.10)]; WIN = [[(.90, 1.145), (.94, 1.18), (.60, 1.59), (.50, 1.625), (-.30, 1.63), (-.36, 1.145)]]; DOOR = [[(.98, 1.12), (.98, .62), (.90, .44), (-.44, .44), (-.44, 1.12)]]
    def body(s, x, y, z, bare=False):
        X = np.abs(x); taper = .05 * smooth(1.6, 2.6, np.abs(z)) ** 2; w = curve(y, [(.3, .90), (.5, .955), (.86, .965), (.89, .945), (1.1, .93)]) - taper; top = curve(z, s.BELT); prof = np.maximum.reduce([y - top, .42 - y, z - (2.42 - .03 * smooth(.8, 1.0, y)), -z - 2.52]); d = smax(prof, X - w, .045)
        cw = curve(y, [(1.05, .87), (1.15, .85), (1.72, .68)]); cab = smax(poly(z, y, s.CAB) - .02, (X - cw) * .95, .055); d = smin(d, cab, .02); bed = np.maximum.reduce([X - .80, .62 - y, z + .70, -z - 2.44]); d = np.maximum(d, -bed); d = np.minimum(d, np.maximum(np.maximum(X - .30, .30 - y), np.maximum(y - .46, np.abs(z) - 2.4)))     # the open back, and a frame below
        for sg, zz in ((1, 2.44), (-1, 2.54)): b = np.maximum(smax(np.abs(y - .60) - .10, smax(X - .955, sg * z - zz - .06 + .05 * (X / .95) ** 4, .04), .025), 2.30 - sg * z); d = np.minimum(d, b)
        d = s.arches(d, X, y, z, .030); inn = np.zeros_like(d); k = poly(z, y, s.WIN[0]); inn = np.where((X > .58) & (y > 1.1), np.clip(-k / .012, 0, 1) * .014, 0); fw = np.minimum(np.minimum(.72 - .28 * (y - 1.1) - X, y - 1.155), 1.63 - y); inn = np.maximum(inn, np.where((z > .5) & (y > 1.1) & (X < cw - .06), np.clip(fw / .012, 0, 1) * .010, 0)); bw = np.minimum(.52 - X, np.minimum(y - 1.22, 1.60 - y)); inn = np.maximum(inn, np.where((z < -.4) & (y > 1.12), np.clip(bw / .012, 0, 1) * .010, 0)); d = d + inn
        g = np.where((X > .7) & (y < 1.13), gap(np.abs(poly(z, y, s.DOOR[0])), .0055), 0); g = np.maximum(g, np.where((X > .7) & (y < 1.12) & (np.abs(z + .64) < .02), gap(np.abs(z + .64), .009, .02), 0)); g = np.maximum(g, np.where((y > .98) & (z > 1.1) & (z < 2.4), gap(np.minimum(np.abs(X - .80), np.abs(z - 1.28)), .0055), 0)); g = np.maximum(g, np.where((z < -2.45) & (y > .70), gap(np.minimum(np.abs(X - .80), np.abs(y - .73)), .006), 0)); d = d + g
        d = np.minimum(d, rbox(X - .955, y - .98, z + .28, .018, .015, .08, .010)); fr = z > 2.2; gr = np.minimum(.52 - X, np.minimum(y - .735, .945 - y)); d = np.where(fr & (gr > 0), d + .035 * np.clip(gr / .01, 0, 1) - .024 * ((np.abs(((y - .735) / .07) % 1 - .5) < .20) | (X < .025)) * np.clip(gr / .02, 0, 1), d); hl = np.minimum(np.minimum(X - .57, .88 - X), np.minimum(y - .76, .92 - y)); d = np.where(fr & (hl > 0), d + .010 * np.clip(hl / .006, 0, 1), d)
        d = np.minimum(d, np.minimum(rbox(X - 1.03, y - 1.20, z - .93, .085, .095, .035, .025), np.minimum(capsule(X, y, z, (.90, 1.13, .95), (1.02, 1.15, .94), .016), capsule(X, y, z, (.90, 1.24, .90), (1.02, 1.25, .93), .014))))
        for q in ((-.50, .10), (.10, .60)): d = np.minimum(d, capsule(x, y, z, (q[0], 1.135, 1.165), (q[1], 1.21, 1.10), .009))
        d = np.minimum(d, np.maximum(np.abs(np.hypot(X - .66, y - 1.42) - .0) - .030, np.maximum(-(z + 1.0), np.abs(z + .78) - .03)) if False else d)
        for zz in (-.74,): d = np.minimum(d, np.minimum(capsule(X, y, z, (.76, 1.10, zz), (.70, 1.70, zz), .028), capsule(X, y, z, (0, 1.70, zz), (.70, 1.70, zz), .028)))      # roll bar
        return d.astype(np.float32)
    def kind(s, x, y, z, n):
        X = np.abs(x); m = np.zeros(len(x), int); side = np.abs(n[:, 0]) > .5; g = np.where(side & (y > 1.1) & (z > -.45), -poly(z, y, s.WIN[0]), -1); fw = np.minimum(np.minimum(.72 - .28 * (y - 1.1) - X, y - 1.155), 1.63 - y); bw = np.minimum(.52 - X, np.minimum(y - 1.22, 1.60 - y)); g = np.maximum(g, np.where((z > .5) & (n[:, 2] > .3) & ~side, fw, -1)); g = np.maximum(g, np.where((z < -.4) & (z > -.66) & (n[:, 2] < -.4), bw, -1)); m[g > -.018] = MAT["black"]; m[g > 0] = MAT["glass"]
        m[(np.abs(y - .60) < .106) & (np.abs(z) > 2.32)] = MAT["chrome"]; gr = np.minimum(.52 - X, np.minimum(y - .735, .945 - y)); m[(z > 2.2) & (gr > -.012)] = MAT["chrome"]; ins = (z > 2.2) & (gr > .004); m[ins] = MAT["black"]; m[ins & ((np.abs(((y - .735) / .07) % 1 - .5) < .20) | (X < .025))] = MAT["chrome"]; hl = np.minimum(np.minimum(X - .57, .88 - X), np.minimum(y - .76, .92 - y)); m[(z > 2.2) & (hl > -.010)] = MAT["chrome"]; m[(z > 2.2) & (hl > 0)] = MAT["lamp"]; m[(z > 2.2) & (hl > 0) & (y < .795)] = MAT["orange"]
        tl = np.minimum(X - .835, np.minimum(y - .74, 1.03 - y)); m[(z < -2.44) & (tl > 0)] = MAT["red"]; m[(z < -2.44) & (tl > 0) & (np.abs(y - .85) < .035)] = MAT["white"]; m[(np.abs(z) > 2.35) & (np.abs(y - .60) < .055) & (X < .25)] = MAT["plate"]; m[(X > .945) & (np.abs(y - .98) < .017) & (np.abs(z + .28) < .085)] = MAT["chrome"]; m[(X > .94) & (y > 1.09)] = MAT["black"]; m[(X > .955) & (y > 1.125) & (y < 1.275) & (n[:, 2] < -.8)] = MAT["glass"]
        for a in s.axles: m[(np.hypot(z - a, y - s.wheel[0]) < s.arch + .001) & (X < .95)] = MAT["dark"]
        m[(y < .44) | ((n[:, 1] < -.7) & (y < .6))] = MAT["dark"]; m[(X < .802) & (z < -.68) & (z > -2.46) & (y < 1.09) & (y > .60)] = MAT["steel"]; m[(np.abs(z + .74) < .035) & (y > 1.115)] = MAT["black"]; return m


class Van(Vehicle):
    name = "van"; lo = (-1.2, .12, -2.95); hi = (1.2, 2.35, 2.75); axles = (1.80, -1.62); wheel = (.345, .70, .95); arch = .41; seed = 6; tris = 2200
    PROF = [(-2.74, .34), (2.46, .34), (2.58, .50), (2.56, .84), (2.40, .98), (1.96, 1.12), (1.28, 1.95), (1.10, 2.12), (.70, 2.20), (-2.60, 2.22), (-2.72, 2.10)]; WIN = [[(1.44, 1.16), (1.66, 1.20), (1.22, 1.79), (.62, 1.82), (.62, 1.16)]]; DOOR = [[(1.80, 1.10), (1.40, .72), (1.34, .42), (.50, .42), (.50, 1.95), (1.10, 1.95)], [(.42, .42), (.42, 1.98), (-.92, 1.98), (-.92, .42)]]
    def body(s, x, y, z, bare=False):
        X = np.abs(x); w = curve(y, [(.3, .93), (.5, .985), (1.0, 1.0), (1.12, .995), (2.2, .885)]) - .10 * smooth(1.5, 2.7, z) ** 2; d = smax(poly(z, y, s.PROF) - .0, (X - w) * .985, .075)
        for sg, zz in ((1, 2.60), (-1, 2.76)): d = np.minimum(d, np.maximum(smax(np.abs(y - .45) - .115, smax(X - w - .025, sg * z - zz - .04 + .07 * (X / .95) ** 4, .06), .03), (2.05 if sg > 0 else 2.60) - sg * z))
        d = s.arches(d, X, y, z); k = poly(z, y, s.WIN[0]); inn = np.where((X > .7) & (y > 1.1), np.clip(-k / .012, 0, 1) * .014, 0); fw = np.minimum(np.minimum(.80 - .13 * (y - 1.1) - X, y - 1.16), 1.90 - y); inn = np.maximum(inn, np.where((z > 1.15) & (y > 1.12) & (X < w - .09), np.clip(fw / .012, 0, 1) * .010, 0)); bw = np.minimum(np.minimum(X - .10, .72 - X), np.minimum(y - 1.22, 1.86 - y)); inn = np.maximum(inn, np.where(z < -2.5, np.clip(bw / .012, 0, 1) * .010, 0)); d = d + inn
        g = np.zeros_like(d)
        for q in s.DOOR: g = np.maximum(g, np.where(X > .75, gap(np.abs(poly(z, y, q)), .0055), 0))
        g = np.maximum(g, np.where((X > .75) & (np.abs(y - 1.05) < .02) & (z < .4), gap(np.abs(y - 1.05), .012, .010), 0)); g = np.maximum(g, np.where((X > .75) & (z < -.95) & (np.abs(y - 1.88) < .02), gap(np.abs(y - 1.88), .010, .009), 0)); g = np.maximum(g, np.where((z < -2.5) & (y > .56) & (y < 2.0), gap(np.minimum(X, np.abs(X - .86)), .006), 0)); g = np.maximum(g, np.where((y > .84) & (z > 1.9), gap(np.minimum(np.abs(X - .74), np.abs(z - 2.02)), .0055), 0)); d = d + g
        for zz, yy in ((.62, .98), (.30, 1.02)): d = np.minimum(d, rbox(X - .995, y - yy, z - zz, .020, .016, .08, .010))
        fr = z > 2.2; gr = np.minimum(.50 - X, np.minimum(y - .64, .80 - y)); d = np.where(fr & (gr > 0), d + .024 * np.clip(gr / .01, 0, 1) - .015 * (np.abs(((y - .64) / .04) % 1 - .5) < .22) * np.clip(gr / .02, 0, 1), d); hl = np.minimum(np.minimum(X - .56, .86 - X), np.minimum(y - .64, .83 - y)); d = np.where(fr & (hl > 0), d + .008 * np.clip(hl / .006, 0, 1), d)
        d = np.minimum(d, np.minimum(rbox(X - 1.09, y - 1.32, z - 1.60, .075, .125, .035, .025), capsule(X, y, z, (.95, 1.20, 1.60), (1.07, 1.24, 1.60), .018)))
        for q in ((-.55, .08), (.08, .62)): d = np.minimum(d, capsule(x, y, z, (q[0], 1.135, 1.985), (q[1], 1.23, 1.90), .010))
        return d.astype(np.float32)
    def kind(s, x, y, z, n):
        X = np.abs(x); m = np.zeros(len(x), int); side = np.abs(n[:, 0]) > .5; g = np.where(side & (y > 1.1), -poly(z, y, s.WIN[0]), -1); fw = np.minimum(np.minimum(.80 - .13 * (y - 1.1) - X, y - 1.16), 1.90 - y); bw = np.minimum(np.minimum(X - .10, .72 - X), np.minimum(y - 1.22, 1.86 - y)); g = np.maximum(g, np.where((z > 1.15) & (n[:, 2] > .3) & ~side, fw, -1)); g = np.maximum(g, np.where((z < -2.5) & (n[:, 2] < -.5), bw, -1)); m[g > -.02] = MAT["black"]; m[g > 0] = MAT["glass"]
        m[(np.abs(y - .45) < .121) & ((z > 2.10) | (z < -2.62))] = MAT["black"]; gr = np.minimum(.50 - X, np.minimum(y - .64, .80 - y)); m[(z > 2.2) & (gr > -.006)] = MAT["black"]; hl = np.minimum(np.minimum(X - .56, .86 - X), np.minimum(y - .64, .83 - y)); m[(z > 2.2) & (hl > -.010)] = MAT["black"]; m[(z > 2.2) & (hl > 0)] = MAT["lamp"]; m[(z > 2.2) & (hl > 0) & (X > .77)] = MAT["orange"]
        tl = np.minimum(X - .875, np.minimum(y - .70, 1.12 - y)); m[(z < -2.55) & (tl > 0)] = MAT["red"]; m[(z < -2.55) & (tl > 0) & (np.abs(y - .84) < .05)] = MAT["orange"]; m[(z < -2.6) & (np.abs(y - 1.03) < .055) & (np.abs(x - .42) < .25)] = MAT["plate"]; m[(X > 1.02) & (y > 1.16)] = MAT["black"]; m[(X > 1.03) & (np.abs(y - 1.32) < .10) & (n[:, 2] < -.8)] = MAT["glass"]
        for zz, yy in ((.62, .98), (.30, 1.02)): m[(X > .99) & (np.abs(y - yy) < .019) & (np.abs(z - zz) < .083)] = MAT["black"]
        for a in s.axles: m[(np.hypot(z - a, y - s.wheel[0]) < s.arch + .001) & (X < .97)] = MAT["dark"]
        m[(y < .355) | ((n[:, 1] < -.7) & (y < .6))] = MAT["dark"]; return m


class Bus(Vehicle):
    name = "bus"; lo = (-1.45, .15, -5.95); hi = (1.45, 3.15, 5.95); axles = (3.55, -2.95); wheel = (.48, .92, 1.24); arch = .56; seed = 7; tris = 1900; far = 360
    PROF = [(-5.68, .42), (5.62, .42), (5.72, .60), (5.70, 1.20), (5.58, 2.70), (5.44, 2.94), (5.20, 3.02), (-5.50, 3.02), (-5.68, 2.84)]; N = [(-5.1 + i * 1.32, -5.1 + i * 1.32 + 1.20) for i in range(7)]; DR = [(4.35, 5.35), (.0, 0.0)]
    def rects(s, z, y): r = np.full(z.shape, 1e9, np.float32); [r.__setitem__(slice(None), np.minimum(r, np.maximum(np.abs(z - (a + b) / 2) - (b - a) / 2, np.abs(y - 2.02) - .50))) for a, b in s.N]; return np.minimum(r, np.minimum(np.maximum(np.abs(z - 3.70) - .52, np.abs(y - 2.02) - .50), np.maximum(np.minimum(np.abs(z - 4.60) - .22, np.abs(z - 5.10) - .22), np.abs(y - 1.62) - 1.02)))
    def body(s, x, y, z, bare=False):
        X = np.abs(x); w = 1.25 - .04 * smooth(2.4, 3.0, y); d = smax(poly(z, y, s.PROF) - .0, X - w, .10)
        for sg, zz in ((1, 5.74), (-1, 5.72)): d = np.minimum(d, np.maximum(smax(np.abs(y - .56) - .14, smax(X - 1.27, sg * z - zz - .05, .08), .04), 5.45 - sg * z))
        d = s.arches(d, X, y, z, .016); r = s.rects(z, y); d = d + np.where(X > 1.1, np.clip(-r / .016, 0, 1) * .020, 0); fw = np.minimum(np.minimum(1.10 - X, y - 1.30), 2.52 - y); d = d + np.where(z > 5.4, np.clip(fw / .016, 0, 1) * .016, 0); hd = np.minimum(.95 - X, .12 - np.abs(y - 2.72)); d = d + np.where(z > 5.3, np.clip(hd / .012, 0, 1) * .012, 0); bw = np.minimum(.85 - X, .36 - np.abs(y - 2.18)); d = d + np.where(z < -5.5, np.clip(bw / .016, 0, 1) * .016, 0)
        g = np.zeros_like(d)
        for yy in (.98, 1.22, 1.38): g = np.maximum(g, np.where((X > 1.1) & (z < 4.2), gap(np.abs(y - yy), .010, .010), 0))
        for zz in np.arange(-5.2, 3.0, 1.32): g = np.maximum(g, np.where((X > 1.1) & (y < .98), gap(np.abs(z - zz), .008, .012), 0))
        g = np.maximum(g, np.where((z < -5.5) & (y < 1.6), gap(np.abs(((y - .8) / .10 + .5) % 1 - .5) * .10, .025, .02) * (X < .8), 0)); g = np.maximum(g, np.where((X > 1.1), gap(np.minimum(np.abs(z - 4.32), np.minimum(np.abs(z - 4.85), np.abs(z - 5.38))), .009, .015) * (y > .5) * (y < 2.72), 0)); d = d + g
        hl = np.minimum(.13 - np.hypot(X - .92, y - .92), 1.0); d = d + np.where(z > 5.4, np.clip(hl / .01, 0, 1) * .014, 0); d = np.minimum(d, np.minimum(rbox(X - 1.36, y - 2.30, z - 5.62, .055, .19, .11, .04), capsule(X, y, z, (1.18, 2.62, 5.45), (1.36, 2.46, 5.62), .022))); d = np.minimum(d, rbox(x, y - 3.06, z + 1.6, .55, .07, .85, .04)); return d.astype(np.float32)
    def kind(s, x, y, z, n):
        X = np.abs(x); m = np.zeros(len(x), int); side = np.abs(n[:, 0]) > .5; m[side & (np.abs(y - 1.30) < .08) & (z < 4.3)] = MAT["white"]; r = s.rects(z, y); m[side & (r < .025)] = MAT["black"]; m[side & (r < 0)] = MAT["glass"]; fw = np.minimum(np.minimum(1.10 - X, y - 1.30), 2.52 - y); m[(z > 5.4) & (n[:, 2] > .5) & (fw > -.03)] = MAT["black"]; m[(z > 5.4) & (n[:, 2] > .5) & (fw > 0)] = MAT["glass"]; m[(z > 5.3) & (np.abs(y - 2.72) < .13) & (X < .96) & (n[:, 2] > .3)] = MAT["dark"]
        bw = np.minimum(.85 - X, .36 - np.abs(y - 2.18)); m[(z < -5.5) & (bw > -.025)] = MAT["black"]; m[(z < -5.5) & (bw > 0)] = MAT["glass"]; m[(z < -5.5) & (y < 1.6) & (y > .74) & (X < .8)] = MAT["dark"]; m[(np.abs(y - .56) < .146) & (np.abs(z) > 5.50)] = MAT["black"]; hl = np.hypot(X - .92, y - .92); m[(z > 5.4) & (hl < .145)] = MAT["chrome"]; m[(z > 5.4) & (hl < .125)] = MAT["lamp"]; m[(z > 5.4) & (np.hypot(X - .66, y - .92) < .06)] = MAT["orange"]
        m[(z < -5.5) & (np.hypot(X - 1.02, y - 1.05) < .085)] = MAT["red"]; m[(z < -5.5) & (np.hypot(X - 1.02, y - 1.28) < .085)] = MAT["orange"]; m[(z < -5.5) & (np.abs(y - 1.74) < .06) & (X < .26)] = MAT["plate"]; m[(X > 1.29) & (y > 2.0)] = MAT["black"]; m[y > 3.02] = MAT["white"]
        for a in s.axles: m[(np.hypot(z - a, y - s.wheel[0]) < s.arch + .001) & (X < 1.24)] = MAT["dark"]
        m[(y < .435) | ((n[:, 1] < -.7) & (y < .7))] = MAT["dark"]; return m


class Truck(Vehicle):
    def inner(s, c, n): return ((np.hypot(c[:, 0], np.maximum(c[:, 1] - 1.86, 0) * 1.18) < 1.085) & (np.abs(c[:, 2] + 1.2) < 2.09) & (c[:, 1] > 1.1)).astype(int) * 2
    """Army lorry with a canvas back"""
    name = "truck"; lo = (-1.45, .25, -3.65); hi = (1.45, 3.0, 3.85); axles = (2.55, -1.30, -2.50); wheel = (.55, .80, 1.14); arch = .64; seed = 8; tris = 2300; far = 420
    def body(s, x, y, z, bare=False):
        X = np.abs(x); hood = smax(poly(z, y, [(1.50, .88), (3.42, .88), (3.50, 1.05), (3.46, 1.46), (3.30, 1.58), (2.35, 1.66), (1.5, 1.66)]) - .0, X - (.68 + .06 * smooth(3.4, 1.8, z)), .05); fend = smax(np.maximum.reduce([y - curve(z, [(1.5, .98), (1.9, 1.22), (2.15, 1.30), (3.0, 1.30), (3.45, 1.12)]), .84 - y, z - 3.45, 1.5 - z]), X - 1.16, .04); cab = smax(poly(z, y, [(1.02, .90), (2.02, .90), (2.02, 1.68), (1.76, 2.36), (1.66, 2.44), (1.10, 2.46), (1.02, 2.38)]), X - curve(y, [(.9, 1.10), (1.6, 1.08), (2.46, .96)]), .05); d = np.minimum(np.minimum(hood, fend), cab)
        bed = rbox(x, y - 1.28, z + 1.20, 1.18, .30, 2.12, .03); roof = np.maximum(np.hypot(X / 1.0, np.maximum(y - 1.86, 0) * 1.18) - 1.14, np.maximum(1.55 - y, np.abs(z + 1.20) - 2.10)); rib = .020 * np.cos((z + 1.2) * 2 * np.pi / .84) + .008 * np.sin(z * 9 + y * 6) * np.cos(x * 5); roof = roof - rib * smooth(1.6, 1.9, y); inside = np.maximum.reduce([np.hypot(X, np.maximum(y - 1.86, 0) * 1.18) - 1.06, 1.60 - y, z - .82]); roof = np.maximum(roof, -np.maximum(inside, -(z + 3.6))); inbed = np.maximum.reduce([X - 1.08, 1.12 - y, np.abs(z + 1.20) - 2.02]); d = np.minimum(d, np.minimum(np.maximum(bed, -inbed), roof)); frame = np.minimum(rbox(X - .36, y - .82, z, .06, .11, 3.30, .02), rbox(x, y - .78, z - 3.50, 1.12, .12, .09, .03)); d = np.minimum(d, frame)
        for a in s.axles: d = np.maximum(d, -np.maximum(np.hypot(z - a, y - s.wheel[0]) - s.arch, .55 - X)) if a > 0 else d
        for a in s.axles: d = np.minimum(d, np.maximum(np.hypot(y - .55, z - a) - .09, X - .80))
        for a, b in ((-3.05, -2.0),): d = np.minimum(d, np.maximum(np.abs(np.hypot(z - a - .55 + .0, y - .55) - .66) - .015, np.maximum(.72 - X, np.maximum(X - 1.18, 1.0 - y)))) if False else d
        win = np.maximum(np.abs(z - 1.42) - .28, np.abs(y - 2.02) - .24); d = d + np.where((X > .85) & (y > 1.7), np.clip(-win / .014, 0, 1) * .016, 0); fw = np.minimum(np.minimum(X - .03, .84 - X), np.minimum(y - 1.76, 2.28 - y)); d = d + np.where((z > 1.6) & (y > 1.68), np.clip(fw / .014, 0, 1) * .014, 0)
        g = np.where((X > .8) & (z > 1.0) & (z < 2.05), gap(np.abs(np.maximum(np.abs(z - 1.44) - .40, np.abs(y - 1.62) - .68)), .007), 0); g = np.maximum(g, np.where((X > 1.1) & (z < 1), gap(np.abs(((z + 1.2) / .84) % 1 - .5) * .84, .010, .012) * (y < 1.58) * (y > 1.0), 0)); g = np.maximum(g, np.where((y > 1.4) & (z > 1.9), gap(np.minimum(X, np.abs(X - .60)), .006), 0)); d = d + g
        gr = np.minimum(.46 - X, np.minimum(y - .98, 1.44 - y)); d = np.where((z > 3.3) & (gr > 0), d + .04 * np.clip(gr / .01, 0, 1) - .036 * (np.abs(((x + .46) / .092) % 1 - .5) < .20) * np.clip(gr / .02, 0, 1), d); d = np.minimum(d, np.maximum(np.hypot(X - .90, y - 1.20) - .13, np.abs(z - 3.42) - .06)); d = np.minimum(d, np.minimum(rbox(X - 1.26, y - 1.95, z - 1.86, .07, .15, .025, .02), capsule(X, y, z, (1.04, 1.72, 1.84), (1.24, 1.86, 1.86), .016)))
        d = np.minimum(d, rbox(X - .88, y - .78, z - .52, .26, .20, .34, .05)); d = np.minimum(d, np.maximum(np.hypot(x - .98, z - .92) - .055, np.maximum(1.0 - y, y - 2.55))); return d.astype(np.float32)
    def kind(s, x, y, z, n):
        X = np.abs(x); m = np.zeros(len(x), int); m[(y > 1.585) & (z < .95)] = MAT["canvas"]; win = np.maximum(np.abs(z - 1.42) - .28, np.abs(y - 2.02) - .24); m[(np.abs(n[:, 0]) > .6) & (z > .9) & (win < .02)] = MAT["black"]; m[(np.abs(n[:, 0]) > .6) & (z > .9) & (win < 0)] = MAT["glass"]; fw = np.minimum(np.minimum(X - .03, .84 - X), np.minimum(y - 1.76, 2.28 - y)); m[(z > 1.6) & (n[:, 2] > .4) & (fw > -.02) & (y > 1.7)] = MAT["black"]; m[(z > 1.6) & (n[:, 2] > .4) & (fw > 0) & (y > 1.7)] = MAT["glass"]
        gr = np.minimum(.46 - X, np.minimum(y - .98, 1.44 - y)); m[(z > 3.3) & (gr > 0)] = MAT["dark"]; m[(z > 3.36) & (gr > 0) & (np.abs(((x + .46) / .092) % 1 - .5) < .24)] = MAT["paint"]; m[(z > 3.35) & (np.hypot(X - .90, y - 1.20) < .115) & (n[:, 2] > .6)] = MAT["lamp"]; m[(X > 1.19) & (y > 1.75) & (z > 1.8)] = MAT["black"]; m[(np.abs(x - .98) < .07) & (np.abs(z - .92) < .07) & (y > 1.0) & (x > 0)] = MAT["steel"]; m[(z < -3.28) & (np.hypot(X - 1.0, y - 1.18) < .06)] = MAT["red"]; m[(z > 3.55) & (np.abs(y - .78) < .055) & (X < .25)] = MAT["plate"]
        m[(y < .95) & (X < .6) & (z < 3.38)] = MAT["dark"]; m[(np.hypot(z - 2.55, y - .55) < .641) & (X < 1.14)] = MAT["dark"]; m[(n[:, 1] < -.6) & (y < 1.1)] = MAT["dark"]; m[(X < 1.09) & (np.abs(z + 1.2) < 2.05) & (y < 1.57) & (y > 1.1)] = MAT["steel"]; m[(y > 1.6) & (z < .84) & (np.hypot(X, np.maximum(y - 1.86, 0) * 1.18) < 1.075)] = MAT["dark"]; return m

ALL = dict(sedan=Sedan, burnt=Burnt, pickup=Pickup, van=Van, bus=Bus, truck=Truck)
# How the page is shared out: (x, y, w, h) in pixels for side, top, front, back, wheel, tread, dark patch, mirror/etc.
def layout(v):
    L_ = v.hi[2] - v.lo[2]; Hh = v.hi[1] - v.lo[1]; Wd = v.hi[0] - v.lo[0]; k = min(1016 / L_, (1024 - 16) / (Hh * 2 + Wd)); a, b, c = L_ * k, Hh * k, Wd * k
    r = dict(side=(4, 4, a, b), top=(4, 8 + b, a, c), front=(4, 12 + b + c, c, b), back=(8 + c, 12 + b + c, c, b)); x = 12 + 2 * c; r["wheel"] = (x, 12 + b + c, min(b, 1020 - x), min(b, 1020 - x)); r["k"] = k
    if r["wheel"][2] < 150: r["wheel"] = (min(a + 10, 850), 8 + b, 170, 170) if a < 850 else (1020 - 170, 1020 - 170, 170, 170)
    return r


def mesh_of(v, step):
    from skimage.measure import marching_cubes
    ax = [np.arange(v.lo[k], v.hi[k] + step, step, dtype=np.float32) for k in range(3)]; D = np.empty([len(a) for a in ax], np.float32); Y, Z = np.meshgrid(ax[1], ax[2], indexing="ij")
    half = (len(ax[0]) + 1) // 2; sym = v.name not in ("burnt", "truck")
    for i, x in enumerate(ax[0]): D[i] = v.body(np.full(Y.shape, x, np.float32), Y, Z)
    D[0] = D[-1] = 1; D[:, 0] = D[:, -1] = 1; D[:, :, 0] = D[:, :, -1] = 1; P, F, _, _ = marching_cubes(D, 0, spacing=(step,) * 3); P = P + np.array(v.lo); a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]; F = F if (np.cross(a, b) * c).sum() > 0 else F[:, ::-1]; return P.astype(np.float32), F


def decimate(P, F, n, sym=False):
    """Fewer triangles: a quick pass down to a few thousand, then Blender's careful one"""
    import fast_simplification as fs
    p, f = np.asarray(P, np.float32), np.asarray(F, np.int32)
    if len(f) > n * 4 + 4000: p, f = fs.simplify(p, f, target_count=int(n * 4 + 4000), agg=3)
    if n < 12000:
        import bpy, bl
        me = bpy.data.meshes.new("m"); me.from_pydata(p.tolist(), [], f.tolist()); me.validate(); ob = bpy.data.objects.new("m", me); bpy.context.scene.collection.objects.link(ob); bl.apply_mod(ob, "DECIMATE", decimate_type="COLLAPSE", ratio=min(1, n / len(f)), use_collapse_triangulate=True); me = ob.data; me.calc_loop_triangles(); p = bl.co(ob).astype(np.float32); t = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("vertices", t); f = t.reshape(-1, 3); bpy.data.objects.remove(ob)
    a, b, c = p[f[:, 0]], p[f[:, 1]], p[f[:, 2]]; f = f[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-9]; return p.astype(np.float32), f.astype(np.int32)


def wheel_mesh(v, lay, z, side, seg=14):
    """Tyre and rim in the page's wheel patch"""
    r, x0, x1 = v.wheel; wx, wy, ww, wh = lay["wheel"]; c = np.array([wx + ww / 2, wy + wh / 2]); R_ = ww / 2 - 2; flat = v.name == "burnt"; r_ = r * (.70 if flat else 1); a = np.arange(seg + 1) / seg * 2 * np.pi; P, N, U, F = [], [], [], []
    rings = [(r_, x0, 1.0, 0.), (r_, x0 + .02, 1.0, .0), (r_, x1 - .035, .985, .1), (r_ * .93, x1, .92, .8), (r_ * .66, x1 - .005, .66, 1.), (r_ * .60, x1 - .045, .60, 1.), (r_ * .22, x1 - .030, .22, 1.), (0.02, x1 - .012, .0, 1.)]; rings = rings[1:]
    for rr, xx, q, nx in rings:
        for t in a: P.append([side * xx, r + rr * math.sin(t) - (0 if not flat else r * .02), z + rr * math.cos(t)]); n = np.array([side * nx, math.sin(t) * (1 - nx), math.cos(t) * (1 - nx)]); N.append(n / np.linalg.norm(n)); U.append((c + np.array([math.cos(t) * side, -math.sin(t)]) * R_ * q) / S)
    m = seg + 1
    for i in range(len(rings) - 1):
        for j in range(seg): q = (i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j); f = [(q[0], q[1], q[2]), (q[0], q[2], q[3])]; F += f if side < 0 else [g[::-1] for g in f]
    P, N, U, F = np.array(P), np.array(N), np.array(U), np.array(F); t = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]); keep = np.linalg.norm(t, axis=1) > 1e-9; F = F[keep]; t = t[keep]; bad = (t * N[F].mean(1)).sum(1) < 0; F[bad] = F[bad][:, ::-1]; return P, N, U, F


def flat_uv(v, lay, P, F, G):
    """Every triangle is painted from the side, the top, the front or the back, whichever it faces most."""
    n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12; w = np.stack([np.abs(n[:, 0]), np.abs(n[:, 1]) * 1.05, np.maximum(n[:, 2], 0) * 1.08, np.maximum(-n[:, 2], 0) * 1.08], 1); f = w.argmax(1); k = lay["k"]
    q_ = v.inner(P[F].mean(1), n).astype(int); f = np.where(q_ == 1, 1, np.where(q_ == 2, 4, f)); pos, nrm_, uv, fac, seen, idx = [], [], [], [], {}, []
    for t, face in enumerate(F):
        row = []
        for i in face:
            key = (int(i), int(f[t]), int(n[t, 1] < 0) if f[t] == 1 else 0)
            if key not in seen:
                seen[key] = len(pos); x, y, z = P[i]; a = f[t]
                if a == 0: r = lay["side"]; u = (r[0] + (z - v.lo[2]) * k, r[1] + (v.hi[1] - y) * k)
                elif a == 1: r = lay["top"]; u = (r[0] + (z - v.lo[2]) * k, r[1] + (x - v.lo[0]) * k)
                elif a == 4: r = lay["side"]; u = (r[0] + (v.axles[0] - v.lo[2]) * k + (x + y) * 9, r[1] + (v.hi[1] - v.wheel[0] - v.arch * .55) * k + z * 3)
                elif a == 2: r = lay["front"]; u = (r[0] + (x - v.lo[0]) * k, r[1] + (v.hi[1] - y) * k)
                else: r = lay["back"]; u = (r[0] + (v.hi[0] - x) * k, r[1] + (v.hi[1] - y) * k)
                pos.append(P[i]); nrm_.append(G[i]); uv.append((u[0] / S, u[1] / S)); fac.append(a)
            row.append(seen[key])
        idx.append(row)
    return np.array(pos, np.float32), np.array(nrm_, np.float32), np.array(uv, np.float32), np.array(idx, np.int32), f, n


def raster(uv, idx, order):
    """Which triangle covers each texel, and where in it"""
    T = np.full((S, S), -1, np.int32); B = np.zeros((S, S, 3), np.float32)
    for t in order:
        a, b, c = uv[idx[t]] * S - .5; x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 1; x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 2; x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, S), min(y1, S)
        if x1 <= x0 or y1 <= y0: continue
        X, Y = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1)); den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-9: continue
        l0 = ((b[1] - c[1]) * (X - c[0]) + (c[0] - b[0]) * (Y - c[1])) / den; l1 = ((c[1] - a[1]) * (X - c[0]) + (a[0] - c[0]) * (Y - c[1])) / den; l2 = 1 - l0 - l1; m = (l0 > -.02) & (l1 > -.02) & (l2 > -.02); T[y0:y1, x0:x1][m] = t; B[y0:y1, x0:x1][m] = np.stack([l0, l1, l2], -1)[m]
    return T, B


def paint(v, p, n, ao, cav):
    """Colour, roughness, metal and paint mask of points on the bodywork"""
    x, y, z = p.T; k = v.kind(x, y, z, n); c = BASE[k].copy(); r = RUF[k].copy(); mt = MET[k].copy(); mask = (k == 0).astype(float); X = np.abs(x); sd = v.seed; h = y - .2; low = np.exp(-np.maximum(h, 0) / .32)
    n1, n2, n3 = noise(p, 1.6, sd), noise(p, 7.0, sd + 1), noise(p, 34.0, sd + 2, 3); is_ = lambda a: k == MAT[a]
    # lamps: fluted glass over a mirror
    L = is_("lamp"); c[L] *= (.45 + .75 * (np.abs(((X[L]) / .022) % 1 - .5) * 2))[:, None]; q = is_("red") | is_("orange"); c[q] *= (.55 + .8 * (np.abs((y[q] / .02) % 1 - .5) * 2) * (np.abs((X[q] / .02) % 1 - .5) * 2))[:, None]
    # through the glass: seats and a wheel, barely
    g = is_("glass"); inner = np.zeros(len(x)); seat = np.zeros(len(x))
    if v.name in ("sedan", "pickup", "van"):
        top = v.hi[1]; yb = {"sedan": .95, "pickup": 1.12, "van": 1.14}[v.name]
        for zz in ((.16, -.72) if v.name == "sedan" else (.12,) if v.name == "pickup" else (.72,)): seat = np.maximum(seat, smooth(.03, -.02, np.maximum(np.abs(z - zz) - .10, y - yb - .24)) * (np.abs(n[:, 0]) > .5));
        seat = np.maximum(seat, (np.abs(n[:, 2]) > .3) * smooth(.03, -.02, np.maximum(np.abs(X - .36) - .13, y - yb - .22)))
    c[g] = c[g] + seat[g][:, None] * np.array([.030, .026, .022]); crack = np.zeros(len(x))
    for i in range(5):                                                       # shot and shattered panes
        rr = np.random.default_rng(sd * 10 + i); gi = np.nonzero(g)[0]
        if len(gi) < 50: break
        a = p[gi[rr.integers(len(gi))]]; d = np.linalg.norm(p - a, axis=1); tt = np.stack([np.where(np.abs(n[:, 0]) > .6, z - a[2], x - a[0]), y - a[1]], 1); an = np.arctan2(tt[:, 1], tt[:, 0] + 1e-9); R_ = rr.uniform(.22, .50); ray = np.abs(((an * rr.integers(7, 12) / (2 * np.pi)) + .12 * np.sin(d * 40 + i)) % 1 - .5) * d; ring = np.abs((d / .055 + .25 * np.sin(an * 7 + i)) % 1 - .5) * .055; crack = np.maximum(crack, g * smooth(R_, R_ * .2, d) * np.maximum(smooth(.0045, .0015, ray), smooth(.005, .002, ring) * (d < R_ * .6))); hole = g & (d < .035 + .012 * np.sin(an * 5 + i)); c[hole] = .002; r[hole] = .9
    c[g] = c[g] * (1 - crack[g][:, None]) + crack[g][:, None] * .34; r[g] = r[g] + crack[g] * .5
    # number plate
    q = is_("plate"); back = z < 0
    if q.any(): F_ = ImageFont.truetype(os.path.join(HERE, "source", "fonts", "bebas-neue.ttf"), 92); im = Image.new("L", (400, 90)); d_ = ImageDraw.Draw(im); t_ = "%03d %s" % (sd * 137 % 1000, "KLMNRTVX"[sd % 8] + "AEHPSWYZ"[sd * 3 % 8] + "BCDFGJQU"[sd * 5 % 8]); b_ = d_.textbbox((0, 0), t_, font=F_); d_.text((200 - (b_[2] + b_[0]) / 2, 45 - (b_[3] + b_[1]) / 2), t_, font=F_, fill=255); A = np.asarray(im, np.float32) / 255; cx, cy = np.median(x[q & back]) if (q & back).any() else 0, 0; xm = np.where(back, -(x - cx), x); ym = np.where(back, y - np.median(y[q & back]) if (q & back).any() else y, y - np.median(y[q & ~back]) if (q & ~back).any() else y); u_ = np.clip(((xm + .25) / .5 * 400), 0, 399).astype(int); w_ = np.clip((.055 - ym) / .11 * 90, 0, 89).astype(int); c[q] = c[q] * (1 - A[w_[q], u_[q]])[:, None] + A[w_[q], u_[q]][:, None] * np.array([.03, .05, .16])
    pt = is_("paint"); soft = pt | is_("white") | is_("canvas")
    # stone chips and scratches down to primer, rust that starts at arches, sills and seams
    edge = np.full(len(x), 9.0)
    for a in v.axles: edge = np.minimum(edge, np.abs(np.hypot(z - a, y - v.wheel[0]) - v.arch))
    rusty = smooth(.18, .50, n2 * .9 + n1 * .5 + .85 * np.exp(-edge / .07) + .55 * low + cav * 1.4 - .30) * soft; burnt = v.name == "burnt"
    if burnt: rusty = np.where(is_("dark"), .55, np.clip(.97 + n1 * .5 + n2 * .3, .84, 1)); mask[:] = 0; c[is_("red") | is_("orange") | is_("lamp") | is_("plate") | is_("white")] = .03; c[pt] = .10
    rust = np.array([.17, .062, .022]) * (.55 + 1.1 * smooth(-.4, .5, n3)[:, None]) + smooth(.1, .5, n2)[:, None] * np.array([.13, .055, .015])
    if burnt: ash = smooth(.22, .62, n1 + n2 * .5) * .8; rust = rust * .85 * (1 - ash[:, None] * .75) + ash[:, None] * np.array([.105, .098, .095]) * (.6 + .6 * n3[:, None]); soot = smooth(-.12, .34, noise(p, 1.1, sd + 7) + .5 * np.exp(-np.abs(y - 1.0) / .28)); rust = rust * (1 - .88 * soot[:, None])
    scr = smooth(.74, .82, fbm(np.stack([z * 2.2 + sd, y * 95, x * 2], 1), 1, 2, sd + 5) + .28 * n1 + .25) * soft * (np.abs(n[:, 1]) < .7); c = c * (1 - scr[:, None] * .6) + scr[:, None] * .6 * .42; mask = mask * (1 - scr * .7)
    c = c * (1 - rusty[:, None]) + rust * rusty[:, None]; mask = mask * (1 - rusty); r = r * (1 - rusty) + .86 * rusty; mt = mt * (1 - rusty)
    # road dirt from below, dust from above, streaks
    streak = smooth(.05, .5, fbm(np.stack([z * 16 + x * 16, y * 1.2, np.full(len(x), sd * 1.0)], 1), 1, 3, sd + 6)); dirt = np.clip(.95 * low * (.6 + .9 * smooth(-.3, .3, n2)) + .30 * streak * (n[:, 1] < .5) * smooth(.0, .4, n1 + .2) + .5 * smooth(.45, 1, n[:, 1]) * smooth(-.35, .5, n1 + .5 * n2) + cav * .8, 0, .92); dirt = np.where(g, dirt * .62, dirt); dc = np.array([.105, .088, .068]) * (.75 + .5 * n3[:, None]) * (1 + .7 * smooth(.5, 1, n[:, 1])[:, None])
    c = c * (1 - dirt[:, None]) + dc * dirt[:, None]; mask = mask * (1 - dirt); r = r * (1 - dirt) + .92 * dirt; mt = mt * (1 - dirt)
    # blood by the driver's door, and bullet holes
    if v.name in ("sedan", "van", "pickup"):
        a = {"sedan": (.30, .80), "van": (.92, 1.02), "pickup": (.2, .98)}[v.name]; d = np.hypot((z - a[0]) * 1.0, (y - a[1]) * (1.0 if v.name != "van" else .9)); run = smooth(.0, .35, fbm(np.stack([z * 30, y * 2.0, np.zeros(len(x))], 1), 1, 2, sd + 8) + .1) * smooth(.50, .10, a[1] - y) * (y < a[1]) * (np.abs(z - a[0]) < .28); b_ = np.clip(smooth(.05, .30, .30 - d + n2 * .32) + run * .85, 0, 1) * (np.abs(n[:, 0]) > .4) * (.85 if v.name != "van" else .75); c = c * (1 - b_[:, None]) + np.array([.115, .006, .004]) * b_[:, None]; mask = mask * (1 - b_); r = r * (1 - b_) + .22 * b_
    if v.name not in ("bus",):
        rr = np.random.default_rng(sd + 77); a0 = rr.uniform(v.lo[2] * .7, v.hi[2] * .6)
        for i in range(11): a = np.array([0, rr.uniform(.45, v.hi[1] * .75), a0 + rr.normal(0, .55)]); d = np.hypot(z - a[2], y - a[1]); on = np.abs(n[:, 0]) > .6; sp = smooth(.026, .016, d) * on; c = c * (1 - sp[:, None]) + sp[:, None] * .34; mask = mask * (1 - sp); mt = np.maximum(mt, sp * .8); r = r * (1 - sp) + .4 * sp; hl = smooth(.010, .007, d) * on; c = c * (1 - hl[:, None]); r = np.maximum(r, hl)
    c = c * (.30 + .70 * ao[:, None]) * (1 - .75 * np.clip(cav * 1.6, 0, 1))[:, None]; return c, np.clip(r, .05, 1), np.clip(mt, 0, 1), np.clip(mask, 0, 1)


def wheel_page(v, lay, A, M, Nn, Rg, Mt):
    wx, wy, ww, wh = [int(q) for q in lay["wheel"]]; q = np.arange(ww); X, Y = np.meshgrid((q + .5) / ww * 2 - 1, (q + .5) / ww * 2 - 1); r = np.hypot(X, Y) * (ww / (ww - 4)); a = np.arctan2(Y, X); p = np.stack([X.ravel() * 2, Y.ravel() * 2, np.full(ww * ww, v.seed * 2.0)], 1); n = fbm(p * 3, 1, 4, 9).reshape(ww, ww); n2 = fbm(p * 14, 1, 3, 10).reshape(ww, ww)
    tyre = r > .655; h = np.zeros_like(r); h += np.where(tyre, .5 + .10 * smooth(.012, .004, np.abs(r - .73)) + .12 * smooth(.012, .004, np.abs(r - .88)) + .10 * (np.sin(a * 46) > .2) * (np.abs(r - .81) < .035) + .16 * (np.sin(a * 60) > 0) * (r > .93), 0); big = v.name in ("bus", "truck"); k = 10 if big else 5; hole = smooth(.0, .02, (.075 if big else .085) - np.hypot(r - .46, ((a * k / (2 * np.pi) + .25) % 1 - .5) * 2 * np.pi * .46 / k * (.8 if big else .62))); h += np.where(~tyre, .62 - .35 * smooth(.2, .5, r) * (r < .60) - .5 * hole + .22 * smooth(.21, .19, r) + .10 * smooth(.62, .645, r) + .08 * smooth(.018, .010, np.hypot(r - .13, ((a * 5 / (2 * np.pi)) % 1 - .5) * 2 * np.pi * .13 / 5)), 0)
    c = np.where(tyre[..., None], np.array([.018, .018, .019]) * (1 + .5 * n[..., None]), np.array([.30, .30, .31]) * (1 + .4 * n[..., None])); c = np.where((~tyre & (hole > .4))[..., None], .006, c); rust = smooth(.05, .45, n + n2 * .5 + (.35 if v.name == "burnt" else .05)) * ~tyre; c = c * (1 - rust[..., None]) + np.array([.16, .062, .022]) * (.7 + .8 * n2[..., None]) * rust[..., None]; d = np.clip(.42 + n * .8, 0, .8) * (1 - .4 * (hole > .4)); c = c * (1 - d[..., None] * .75) + np.array([.075, .062, .048]) * d[..., None] * .75; c = np.clip(c, 0, 1)
    if v.name == "burnt": c = np.where(tyre[..., None], np.array([.05, .035, .025]) * (1 + n2[..., None]), c)
    gx, gy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 3.2, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 3.2; nn = np.stack([-gx, gy, np.ones_like(h)], -1); nn /= np.linalg.norm(nn, axis=-1, keepdims=True); ok = r < 1.06; sl = (slice(wy, wy + ww), slice(wx, wx + ww)); A[sl][ok] = c[ok]; M[sl][ok] = 0; Nn[sl][ok] = nn[ok]; Rg[sl][ok] = np.where(tyre, .85, .5 + .3 * d)[ok]; Mt[sl][ok] = np.where(tyre, 0, .6 * (1 - rust) * (1 - d))[ok]


def build(name):
    import trimesh
    from trimesh.ray.ray_pyembree import RayMeshIntersector
    t0 = time.time(); v = ALL[name](); lay = layout(v); size = v.hi[2] - v.lo[2]; hp, hf = mesh_of(v, .0145 if size < 7 else .024); print(name, "sculpt", len(hf), "%.0f s" % (time.time() - t0), flush=True)
    lp, lf = decimate(hp, hf, v.tris, name not in ("burnt", "truck")); fp, ff = decimate(lp, lf, v.far); meshes = []
    for P, F, seg in ((lp, lf, 14), (fp, ff, 7)):
        G = v.grad(P, .02 if seg < 10 else .010); pos, nrm_, uv, idx, fac, fn = flat_uv(v, lay, P, F, G); down = (fn[:, 1] < -.6) & (P[F].mean(1)[:, 1] < v.lo[1] + .35); keep = ~down; idx2 = idx[keep]
        # normals that point through their own triangle are replaced by the triangle's
        t = np.cross(pos[idx[:, 1]] - pos[idx[:, 0]], pos[idx[:, 2]] - pos[idx[:, 0]]); t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-12; acc = np.zeros_like(pos); [np.add.at(acc, idx[:, j], t) for j in range(3)]; acc /= np.linalg.norm(acc, axis=1, keepdims=True) + 1e-9; nrm_ = np.where(((nrm_ * acc).sum(1) < .55)[:, None], acc, nrm_); meshes.append((pos, nrm_, uv, idx, keep, fac))
    pos, nrm_, uv, idx, keep, fac = meshes[0]; cen = pos[idx].mean(1); depth = np.choose(fac, [np.abs(cen[:, 0]), cen[:, 1], cen[:, 2], -cen[:, 2], cen[:, 1] - 99]); right = np.where(fac == 0, pos[idx].mean(1)[:, 0] > 0, True); order = np.lexsort((depth, right)); T, B = raster(uv, idx, order[keep[order]]); on = T >= 0; ti, bc = T[on], B[on]; P = (pos[idx[ti]] * bc[..., None]).sum(1); N = (nrm_[idx[ti]] * bc[..., None]).sum(1); N /= np.linalg.norm(N, axis=1, keepdims=True); print("  texels", len(P), "%.0f s" % (time.time() - t0), flush=True)
    # walk from just outside the light mesh on to the real surface
    R_ = .05 if size < 7 else .08; q = (P + N * R_).astype(np.float32); trav = np.zeros(len(P), np.float32); live = np.ones(len(P), bool)
    for _ in range(46):
        i = np.nonzero(live)[0]
        if not len(i): break
        d = v.sdf(q[i]) * .8; st = np.where(np.abs(d) < .0004, 0, np.clip(d, -.01, .03)); q[i] -= N[i] * st[:, None]; trav[i] += st; live[i] = (np.abs(d) > .0004) & (trav[i] < R_ * 2.2)
    miss = trav >= R_ * 2.15; q[miss] = P[miss]; n = v.grad(q, .0022); n2 = v.grad(q, .011); n = np.where(miss[:, None], N, n); print("  traced, missed", int(miss.sum()), "%.0f s" % (time.time() - t0), flush=True)
    cav = np.clip((v.sdf(q + n2 * .010) - .010) * -60, 0, 1) * ~miss                                         # seams and corners collect dirt
    # open sky, over the whole car and the road under it
    hm = trimesh.Trimesh(*decimate(hp, hf, 26000), process=False); g_ = 40.0; ground = trimesh.Trimesh(np.array([[-g_, 0, -g_], [g_, 0, -g_], [g_, 0, g_], [-g_, 0, g_]]), [[0, 2, 1], [0, 3, 2]], process=False); ray = RayMeshIntersector(trimesh.util.concatenate([hm, ground])); sel = np.arange(0, len(q), 3); o = q[sel] + n2[sel] * .012; rng = np.random.default_rng(3); a = np.zeros(len(sel)); nn = n2[sel]; t1 = np.cross(nn, np.where((np.abs(nn[:, 0]) > .8)[:, None], [0, 1, 0], [1, 0, 0])); t1 /= np.linalg.norm(t1, axis=1, keepdims=True); t2 = np.cross(nn, t1)
    for i in range(28): r1 = (i + rng.random(len(o))) / 28; ph = rng.random(len(o)) * 6.2832; s_ = np.sqrt(r1); dr = t1 * (s_ * np.cos(ph))[:, None] + t2 * (s_ * np.sin(ph))[:, None] + nn * np.sqrt(1 - r1)[:, None]; hit = ray.intersects_first(o.astype(np.float32), dr.astype(np.float32)); a += np.where(hit < 0, 1, np.where(hit >= len(hm.faces), .45, 0))
    a = np.clip(a / 28 * 1.15, 0, 1); img = np.zeros((S, S)); w = np.zeros((S, S)); yy, xx = np.nonzero(on); img[yy[sel], xx[sel]] = a; w[yy[sel], xx[sel]] = 1; ao = (gaussian_filter(img, 2.0) / np.maximum(gaussian_filter(w, 2.0), 1e-4))[on]; print("  sky %.0f s" % (time.time() - t0), flush=True)
    c, rough, metal, mask = paint(v, q.astype(np.float64), n2, ao, cav); A = np.zeros((S, S, 3)); M = np.zeros((S, S)); Nn = np.zeros((S, S, 3)); Nn[..., 2] = 1; Rg = np.full((S, S), .8); Mt = np.zeros((S, S)); A[on], M[on], Rg[on], Mt[on] = c, mask, rough, metal
    # bumps in each triangle's own frame
    from kit import tangents
    tan = tangents(pos, nrm_, uv, idx); tt = (tan[idx[ti]][..., :3] * bc[..., None]).sum(1); tt -= N * (tt * N).sum(1, keepdims=True); tt /= np.linalg.norm(tt, axis=1, keepdims=True) + 1e-9; w_ = tan[idx[ti][:, 0], 3]; bt = np.cross(N, tt) * w_[:, None]; Nn[on] = np.stack([(n * tt).sum(1), (n * bt).sum(1), np.maximum((n * N).sum(1), .15)], 1); Nn /= np.linalg.norm(Nn, axis=-1, keepdims=True)
    # fill the space between the pieces with their nearest colour
    near = distance_transform_edt(~on, return_distances=False, return_indices=True); A, M, Nn, Rg, Mt = [q_[near[0], near[1]] for q_ in (A, M, Nn, Rg, Mt)]; wheel_page(v, lay, A, M, Nn, Rg, Mt)
    Image.fromarray(np.concatenate([(srgb(A) * 255 + .5).astype(np.uint8), np.clip(M * 255, 1, 255).astype(np.uint8)[..., None]], -1)).save(f"{LAY}/car_{name}_a.png", compress_level=1); h = lambda q_: q_.reshape(S // 2, 2, S // 2, 2, -1).mean((1, 3)); nn = h(Nn); nn /= np.linalg.norm(nn, axis=-1, keepdims=True); xy = np.clip(nn[..., :2] / np.maximum(nn[..., 2:], .4) / 1.2 * .5 + .5, 0, 1); Image.fromarray((np.clip(np.concatenate([xy, h(Rg), h(Mt)], -1), 1 / 255, 1) * 255 + .5).astype(np.uint8)).save(f"{LAY}/car_{name}_n.png", compress_level=1)
    data = {}
    for li, (pos, nrm_, uv, idx, keep, fac) in enumerate(meshes):
        idx = idx[keep]; u_, inv = np.unique(idx, return_inverse=True); parts = [(pos[u_], nrm_[u_], uv[u_], inv.reshape(-1, 3))]
        for i, zz in enumerate(v.axles): parts += [wheel_mesh(v, lay, zz, sg, 14 if li == 0 else 7) for sg in (-1, 1) if not (name == "burnt" and i == 1 and sg > 0)]
        off = np.cumsum([0] + [len(q_[0]) for q_ in parts[:-1]]); P, N, U = [np.concatenate([q_[j] for q_ in parts]).astype(np.float32) for j in range(3)]; I = np.concatenate([q_[3] + o_ for q_, o_ in zip(parts, off)]).astype(np.int32); data.update({f"lod{li}_pos": P, f"lod{li}_nrm": N, f"lod{li}_uv": U, f"lod{li}_idx": I, f"lod{li}_tan": tangents(P, N, U, I)}); print("  lod%d" % li, len(I), "tris", len(P), "verts", flush=True)
    np.savez_compressed(f"{OUT}/{name}.npz", **data)
    with open(f"{OUT}/{name}.bin", "wb") as fh:
        for li in (0, 1):
            fh.write(np.array([len(data[f"lod{li}_pos"]), len(data[f"lod{li}_idx"]) * 3], "<i4").tobytes()); [fh.write(np.ascontiguousarray(data[f"lod{li}_{k_}"]).astype("<f4").tobytes()) for k_ in ("pos", "nrm", "tan", "uv")]; fh.write(np.ascontiguousarray(data[f"lod{li}_idx"][:, ::-1]).astype("<i4").tobytes())
    print("  done %.0f s" % (time.time() - t0), flush=True)


if __name__ == "__main__":
    for q in sys.argv[1:] or list(ALL): build(q)

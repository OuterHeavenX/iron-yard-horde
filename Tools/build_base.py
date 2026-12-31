"""What the player builds in the Yard: workshop, medic tent, garage, kennel, wall guns, trophy wall. Every level is a mesh of
its own in the city's materials, lit like the rest of the map.   python3 build_base.py   then   make_base.gd"""
import os, sys, math, json
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
import geo; geo.L["glow"] = 99
from geo import Kit, rot_y, hexc
import kit as K
BUILD = os.path.join(HERE, "..", "build"); DST = os.path.join(BUILD, "import"); C, S, PI = math.cos, math.sin, math.pi; H90 = PI / 2
P = K.scanned(); RED, STEEL, DARK, IRON, YEL = (.62, .035, .03), (.55, .56, .60), (.20, .21, .23), (.42, .43, .46), (.95, .58, .04); WARM, CYAN, GREEN, HOT = (1, .70, .36), (.25, .80, 1.0), (.25, 1.0, .62), (1.0, .34, .06)
G = 1.5; rng = np.random.default_rng(3)


class B:
    def __init__(b): b.k = Kit(); b.lights = []; b.boxes = []; b.marks = {}
    def box(b, c, s, layer, tint=(1, 1, 1), size=2.4, solid=False, **kw): kw.setdefault("step", (G, G)); b.k.box(c, s, layer, tint, size, **kw); b.block(c, s, kw.get("yaw", 0)) if solid else None
    def block(b, c, s, yaw=0): b.boxes.append([c[0], c[1] + s[1] / 2, c[2], *s, yaw])
    def cyl(b, a, c, r, layer, tint=(1, 1, 1), size=1.6, r2=None, n=12, caps=True): b.k.cyl(a, c, r, r if r2 is None else r2, layer, tint, size, n, caps)
    def put(b, name, x, z, yaw=0, s=1, y=.14, tint=(1, 1, 1), solid=None): m = P[name] if isinstance(name, str) else name; b.k.mesh(m, (x, y, z), yaw, s, tint); b.block((x, y, z), solid) if solid else None
    def glow(b, c, s, col, power=1.0, **kw): b.box(c, s, "glow", tuple(np.array(col) * power), 1, **kw)
    def disc(b, c, r, col, power=1.0, h=.02, axis=(0, 1, 0), n=16): c = np.array(c, float); b.cyl(tuple(c), tuple(c + np.array(axis) * h), r, "glow", tuple(np.array(col) * power), 1, n=n)
    def tyres(b, x, z, n, r=.46, h=.27, y=.14):
        """Truck tyres lying on top of each other."""
        for i in range(n):
            q = rng.uniform(-.045, .045, 2); c, k = (x + q[0], z + q[1]), rng.uniform(.8, 1.15); t = (.055 * k, .056 * k, .062 * k); at = lambda u: (c[0], y + i * h + u * h, c[1])
            for u, v, ra, rb in ((0, .22, .86, 1.0), (.22, .78, 1.0, 1.0), (.78, 1.0, 1.0, .86)): b.cyl(at(u), at(v), r * ra, "rust", t, .5, r2=r * rb, n=20, caps=v == 1.0)
            for a in range(20): w = a * PI / 10; b.box((c[0] + C(w) * r, y + i * h + .24 * h, c[1] + S(w) * r), (.035, h * .52, .05), "rust", (.035, .036, .04), 1, yaw=-w)
        b.cyl((c[0], y + n * h - .02, c[1]), (c[0], y + n * h + .004, c[1]), r * .56, "rust", (.004, .004, .005), 1, n=18); b.cyl((c[0], y + n * h + .002, c[1]), (c[0], y + n * h + .012, c[1]), r * .72, "rust", (.03, .031, .035), 1, r2=r * .70, n=20, caps=False)
    def lamp(b, x, y, z, col=WARM, e=70, drop=.7):
        """A tin lamp shade on a cable."""
        b.cyl((x, y, z), (x, y + drop, z), .012, "rust", (.2, .2, .2), 1, n=5, caps=False); b.cyl((x, y - .02, z), (x, y + .20, z), .26, "paint", (.16, .30, .22), 1, r2=.06, n=14, caps=False); b.disc((x, y - .02, z), .13, col, 5); b.lights.append([x, y - .22, z, *col, e, .12])
    def bench(b, x, z, w, d=.9, h=.92, yaw=0):
        b.box((x, h, z), (w, .09, d), "wood", (.9, .75, .6), 1.4, yaw=yaw); R = rot_y(yaw)
        for sx in (-1, 1):
            for sz in (-1, 1): q = R @ np.array([sx * (w / 2 - .1), 0, sz * (d / 2 - .1)]); b.box((x + q[0], .14, z + q[2]), (.09, h - .14, .09), "rust", (.4, .4, .42), 1, yaw=yaw)
        b.box((x, .40, z), (w - .2, .04, d - .15), "metal", IRON, 1.6, yaw=yaw); b.block((x, .14, z), (w, h, d), yaw)
    def chest(b, x, z, w=1.1, h=1.0, yaw=0, tint=RED):
        R = rot_y(yaw); b.box((x, .14, z), (w, h, .58), "paint", tint, 2, yaw=yaw, solid=True)
        for i in range(5): q = R @ np.array([0, 0, .295]); b.box((x + q[0], .24 + i * (h - .16) / 5, z + q[2]), (w - .08, .012, .012), "paint", (.05, .05, .05), 1, yaw=yaw); b.box((x + q[0], .30 + i * (h - .16) / 5, z + q[2]), (w * .4, .022, .03), "metal", (1.2, 1.2, 1.2), 1, yaw=yaw)
    def strip(b, x0, x1, y, z, col, power=2.4, d=.04): b.glow(((x0 + x1) / 2, y, z), (abs(x1 - x0), d, d), col, power); b.lights += [[x0 + (x1 - x0) * t, y - .1, z + .35, *col, 26, .2] for t in (.2, .5, .8)]
    def bone(b, x, y, z, s, col, power):
        b.cyl((x - s, y, z), (x + s, y, z), .16 * s, "glow", tuple(np.array(col) * power), 1, n=8); [b.cyl((x + a * s, y + c * .17 * s, z - .13 * s), (x + a * s, y + c * .17 * s, z + .13 * s), .24 * s, "glow", tuple(np.array(col) * power), 1, n=12) for a in (-1.05, 1.05) for c in (-1, 1)]
    def cross(b, x, y, z, s, col, power, d=.05): b.glow((x, y - s / 6, z), (s, s / 3, d), col, power); b.glow((x, y - s / 2, z), (s / 3, s, d), col, power)
    def seg(b, text, x, y, z, h, col, power, d=.06):
        w = h * .52; t = h * .13; SEG = dict(zip("0123456789", ("abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abfgcd")))
        for i, ch in enumerate(text):
            cx = x + (i - (len(text) - 1) / 2) * h * .76
            for q in SEG[ch]: dx, dy, sx, sy = dict(a=(0, h / 2, w, t), d=(0, -h / 2, w, t), g=(0, 0, w, t), b=(w / 2, h / 4, t, h / 2), c=(w / 2, -h / 4, t, h / 2), f=(-w / 2, h / 4, t, h / 2), e=(-w / 2, -h / 4, t, h / 2))[q]; b.glow((cx + dx, y + dy - sy / 2, z), (sx, sy, d), col, power)
    def arm(b, pts, tint, rs=(.16, .12, .08)):
        """A robot arm through its joints."""
        for a, c, r in zip(pts, pts[1:], rs): b.cyl(a, c, r, "paint", tint, 2, r2=r * .8, n=10)
        for p, r in zip(pts, (.24, .20, .14, .09)): b.cyl((p[0] - r * .9, p[1], p[2]), (p[0] + r * .9, p[1], p[2]), r, "metal", IRON, 1.6, n=12)
    def rail(b, x0, x1, y, z, axis="x", h=.95):
        n = max(2, int(abs(x1 - x0) / 1.3)); q = lambda t, yy: (x0 + (x1 - x0) * t, yy, z) if axis == "x" else (z, yy, x0 + (x1 - x0) * t)
        for i in range(n + 1): b.cyl(q(i / n, y), q(i / n, y + h), .025, "rust", YEL, 1, n=5, caps=False)
        for yy in (h * .5, h): b.cyl(q(0, y + yy), q(1, y + yy), .025, "rust", YEL, 1, n=5, caps=False)


# ---------------------------------------------------------------- workshop (12 wide, 5 deep, open to +z)
def shop1(b):
    b.box((0, 0, 0), (12.3, .14, 5.3), "concrete", (.72, .72, .74), 3); b.box((0, .14, 2.58), (12.3, .012, .14), "paint", YEL, 1)
    for x in (-5.95, -2, 2, 5.95): b.box((x, .14, 2.35), (.15, 3.34, .15), "rust", (.42, .44, .48), 1.5, solid=True); b.box((x, .14, -2.35), (.15, 2.8, .15), "rust", (.42, .44, .48), 1.5)
    b.box((0, 3.36, 2.35), (12.1, .18, .16), "rust", (.42, .44, .48), 1.5); b.box((0, 2.84, -2.35), (12.1, .16, .16), "rust", (.42, .44, .48), 1.5); [b.k.cyl((x, 2.98, -2.3), (x, 3.50, 2.35), .05, .05, "rust", (.4, .42, .45), 1, 6, False) for x in (-4, 0, 4)]
    b.box((0, 3.24, 0), (12.7, .07, 5.75), "rustiron", (.90, .90, .92), 2.4, pitch=-.114); b.box((0, .14, -2.46), (12.1, 2.74, .07), "container", hexc("46564c"), 2.44); b.block((0, .14, -2.46), (12.1, 2.8, .2))
    b.box((-3.7, 1.18, -2.38), (3.5, 1.34, .05), "wood", (.62, .50, .40), 1.4)
    for i in range(9): x = -5.15 + i * .36; h = .30 + .28 * ((i * 7) % 5) / 5; b.box((x, 1.36 + (.62 - h) * .6, -2.33), (.05, h, .025), "metal", (1.25, 1.25, 1.3), 1); b.box((x, 1.36 + (.62 - h) * .6 + h, -2.33), (.13, .09, .035), "metal" if i % 2 else "paint", (1.2, 1.2, 1.2) if i % 2 else RED, 1)
    for x, r in ((-2.55, .20), (-2.10, .15)): b.cyl((x, 2.12, -2.36), (x, 2.12, -2.32), r, "metal", (1.3, 1.3, 1.35), 1, n=20)
    b.bench(-3.7, -1.80, 3.9); b.box((-5.1, 1.01, -1.55), (.24, .20, .34), "paint", (.12, .22, .32), 1); b.box((-5.1, 1.10, -1.33), (.26, .16, .07), "metal", STEEL, 1); b.cyl((-5.1, 1.10, -1.30), (-5.1, 1.10, -1.08), .02, "metal", (1.2, 1.2, 1.2), 1, n=6)
    b.box((-3.6, 1.01, -1.75), (.95, .05, .10), "metal", (.16, .16, .18), 1, yaw=.2); b.box((-3.95, .98, -1.68), (.30, .13, .07), "metal", (.16, .16, .18), 1, yaw=.2); b.cyl((-3.15, 1.045, -1.84), (-2.75, 1.045, -1.92), .022, "metal", (.3, .3, .33), 1, n=8); [b.cyl((-2.4 + i * .09, 1.01, -1.7), (-2.4 + i * .09, 1.13, -1.7), .025, "metal", (1.5, 1.0, .35), 1, n=8) for i in range(5)]
    b.chest(-1.05, -1.95); b.box((.15, .14, -1.7), (.36, .42, .36), "wood", (.6, .45, .35), 1); b.box((.15, .56, -1.7), (.22, .16, .20), "metal", DARK, 1); b.box((.15, .72, -1.7), (.66, .15, .24), "metal", DARK, 1); b.cyl((.48, .795, -1.7), (.74, .79, -1.7), .08, "metal", DARK, 1, r2=.02, n=10)
    b.put("rack", 5.0, -1.95, 0, 1.0); b.put("crate", 5.2, .6, .3, 1.05, solid=(1, .8, 1)); b.put("barrel", -5.5, .3, 0, 1, solid=(.7, 1, .7)); b.put("toolbox", -4.4, -1.6, .3, 1.2, 1.01) if "toolbox" in P else None
    b.lamp(-3.7, 2.35, -1.0); b.lamp(2.6, 2.35, -.6); b.marks["Crew"] = [[-3.4, .14, -.85, PI], [1.2, .14, .9, .3]]; b.marks["Shop"] = [[0, .14, 3.9]]
def shop2(b):
    b.box((6.06, .14, 0), (.07, 2.95, 4.6), "container", hexc("46564c"), 2.44); b.block((6.06, .14, 0), (.2, 3, 4.6)); b.box((-6.06, .14, -1.2), (.07, 2.75, 2.3), "container", hexc("46564c"), 2.44)
    for x in (2.05, 3.55): b.box((x, .14, -1.55), (.30, 2.45, .42), "paint", YEL, 2, solid=True)
    b.box((2.8, 2.42, -1.55), (1.85, .42, .50), "paint", YEL, 2); b.box((2.8, .14, -1.55), (1.9, .62, .95), "metal", IRON, 1.6, solid=True); b.cyl((2.8, 2.42, -1.55), (2.8, 1.45, -1.55), .13, "metal", (1.4, 1.4, 1.45), 1, n=14); b.box((2.8, 1.28, -1.55), (.55, .18, .55), "metal", STEEL, 1.6); b.glow((2.8, .76, -1.55), (.46, .10, .20), HOT, 3.5); b.lights.append([2.8, 1.0, -1.0, *HOT, 40, .12]); [b.box((2.8 + (i - 2) * .30, 2.52, -1.29), (.16, .20, .01), "paint", (.05, .05, .05), 1) for i in range(5)]
    b.cyl((4.9, .14, 1.2), (4.9, .42, 1.2), .36, "metal", IRON, 1.6, n=16); b.arm([(4.9, .55, 1.2), (4.75, 1.55, 1.0), (4.0, 1.95, .5), (3.55, 1.35, .1)], (1.0, .30, .03)); b.disc((3.53, 1.27, .08), .05, CYAN, 7, h=.05); b.block((4.9, .14, 1.2), (.8, 1.6, .8)); b.bench(3.4, .05, 1.0, .7, .95) if False else None
    b.strip(-5.8, 5.8, 3.30, 2.46, (1, .55, .12), 3.0); b.put("aircon", -4.6, .2, 0, 1.0, 3.28); b.chest(-5.35, -.55, .9, .9, H90, (.06, .16, .30)); b.cyl((1.2, .14, -1.9), (1.2, 1.55, -1.9), .13, "paint", (.05, .22, .12), 1, n=12); b.cyl((1.5, .14, -1.95), (1.5, 1.45, -1.95), .13, "paint", RED, 1, n=12)
    b.marks["Tip"] = [[3.53, 1.3, .08]]
def shop3(b):
    y = 3.52; b.k.mesh(K.container(hexc("38474f")), (-2.4, y, -.75), H90, 1.0); b.box((-2.4, y - .06, 1.05), (6.4, .06, 1.15), "metal", IRON, 1.6); b.rail(-5.55, .75, y, 1.58)
    for x in (-4.4, -2.4, -.4): b.glow((x, y + 1.05, .50), (1.15, .72, .03), WARM, 1.7); b.box((x, y + 1.0, .51), (1.27, .06, .06), "rust", DARK, 1); b.box((x, y + 1.77, .51), (1.27, .06, .06), "rust", DARK, 1); b.box((x, y + 1.0, .515), (.05, .8, .05), "rust", DARK, 1)
    b.lights += [[-3.4, y + 1.3, 1.5, *WARM, 60, .4], [-1.4, y + 1.3, 1.5, *WARM, 60, .4]]; [b.cyl((-5.85, .14, z), (-5.85, y + .9, z), .03, "rust", YEL, 1, n=6, caps=False) for z in (1.3, 1.8)]; [b.cyl((-5.85, .5 + i * .32, 1.3), (-5.85, .5 + i * .32, 1.8), .02, "rust", YEL, 1, n=5, caps=False) for i in range(10)]
    b.cyl((4.9, 3.0, -1.5), (4.9, 6.6, -1.5), .30, "rust", (.42, .40, .38), 1.4, n=14); b.cyl((4.9, 6.6, -1.5), (4.9, 6.72, -1.5), .38, "metal", DARK, 1, n=14); b.disc((4.9, 6.70, -1.5), .26, HOT, 1.6, h=.03); [b.cyl((4.9, yy, -1.5), (4.9, yy + .1, -1.5), .34, "metal", DARK, 1, n=14) for yy in (4.0, 5.3)]; b.marks["Smoke"] = [[4.9, 6.8, -1.5]]
    # the gear sign
    gx, gy, gz = 3.35, 4.75, 2.05; b.cyl((gx, gy, gz - .09), (gx, gy, gz + .09), .84, "metal", (.50, .40, .26), 1.6, n=24)
    for i in range(10): a = i * PI / 5; b.box((gx + C(a) * .95 - 0, gy + S(a) * .95 - .13, gz), (.26, .26, .17), "metal", (.50, .40, .26), 1.6, roll=a) if False else b.cyl((gx + C(a) * .80, gy + S(a) * .80, gz), (gx + C(a) * 1.10, gy + S(a) * 1.10, gz), .14, "metal", (.50, .40, .26), 1.6, r2=.10, n=4)
    [b.cyl((gx + C(a) * .60, gy + S(a) * .60, gz + .10), (gx + C(a + PI / 12) * .60, gy + S(a + PI / 12) * .60, gz + .10), .035, "glow", tuple(np.array((1, .55, .12)) * 4), 1, n=6) for a in np.arange(24) * PI / 12]; b.cyl((gx, gy, gz + .08), (gx, gy, gz + .12), .30, "glow", (3.2, 1.7, .4), 1, n=6); [b.cyl((gx + q * .5, 3.4, gz), (gx + q * .35, gy - .6, gz), .05, "rust", DARK, 1, n=6) for q in (-1, 1)]; b.lights.append([gx, gy, gz + 1.0, 1, .6, .2, 60, .4])


# ---------------------------------------------------------------- medic tent (5.8 wide, 9.4 deep, open to +z)
def med1(b):
    b.box((0, 0, 1.3), (5.4, .10, 6.2), "metal", (.62, .63, .64), 1.6); W = (1.55, 1.55, 1.50); b.k.mesh(K.tent(tuple(np.array(W) / 1.3 * .62), 4.6, 5.6, 2.9), (0, .08, 1.2)); [b.block((s * 2.3, 0, 1.2), (.15, 2.2, 5.6)) for s in (-1, 1)]
    for s in (-1, 1): b.box((s * 1.17, 2.36, 1.2), (.95, .02, .32), "paint", RED, 1, roll=-s * .482); b.box((s * 1.17, 2.355, 1.2), (.32, .02, .95), "paint", RED, 1, roll=-s * .482)
    for x, z in ((-1.45, .6), (1.45, .6), (-1.45, -.95 + .3), (1.45, 2.6)):
        b.box((x, .52, z), (.72, .06, 1.75), "canvas", (.55, .62, .50), 1.2); b.box((x, .58, z - .65), (.52, .10, .32), "canvas", (1.6, 1.6, 1.55), 1); [b.cyl((x + a * .33, .1, z + c * .8), (x + a * .33, .55, z + c * .8), .02, "metal", (1.1, 1.1, 1.1), 1, n=5, caps=False) for a in (-1, 1) for c in (-1, 1)]; b.block((x, 0, z), (.75, .6, 1.8))
    b.cyl((-.95, .1, .1), (-.95, 1.75, .1), .018, "metal", (1.2, 1.2, 1.2), 1, n=6, caps=False); b.box((-.95, 1.42, .1), (.16, .26, .05), "glow", (.9, .06, .05), 1); b.put("pcrate", 2.0, 4.2, .2, 1.2, .1); b.lamp(0, 2.15, 1.9, (.86, 1, .94), 90, .55)
    b.cyl((2.45, 0, 4.55), (2.45, 1.75, 4.55), .045, "rust", (.6, .6, .6), 1, n=8); b.box((2.45, 1.70, 4.55), (.92, .92, .10), "paint", (.85, .85, .82), 1); [b.cross(2.45, 2.16, 4.55 + s * .06, .66, (1, .05, .04), 2.2, .03) for s in (-1, 1)]; b.lights.append([2.45, 2.1, 5.3, 1, .2, .16, 30, .3]); b.marks["Crew"] = [[-.4, .1, .9, 1.2], [.9, .1, 4.6, .2]]; b.marks["Shop"] = [[0, .1, 5.6]]
def med2(b):
    k = .90; b.k.mesh(K.container(tuple(np.array(hexc("d8dcd8")) * 1.15)), (0, .02, -3.25), H90, k); b.block((0, 0, -3.25), (5.5, 2.4, 2.25)); y = 2.36
    for s in (-1, 1): b.box((s * 2.73, .95, -3.25), (.03, .8, 1.3), "glow", tuple(np.array(CYAN) * .9), 1); b.box((s * 2.745, .90, -3.25), (.03, .05, 1.42), "rust", DARK, 1); b.box((s * 2.745, 1.74, -3.25), (.03, .05, 1.42), "rust", DARK, 1); b.lights.append([s * 3.3, 1.4, -3.25, *CYAN, 40, .3])
    b.put("aircon", -1.7, -3.3, 0, 1.0, y); b.cyl((.2, y + .42, -3.5), (2.2, y + .42, -3.5), .36, "paint", (.85, .85, .82), 2, n=16); [b.cyl((x, y + .42, -3.5), (x + .10, y + .42, -3.5), .37, "paint", RED, 1, n=16) for x in (.7, 1.6)]; [b.box((x, y, -3.5), (.12, .2, .6), "rust", DARK, 1) for x in (.5, 1.9)]
    [b.cyl((q, .12, -2.1), (q * .8, .12, -1.5), .05, "paint", (.06, .06, .06), 1, n=6) for q in (-.6, -.4, .5)]; b.box((-2.1, .1, 4.0), (.75, .95, .55), "metal", (.9, .92, .95), 1.6); b.glow((-2.1, .72, 4.285), (.52, .24, .01), GREEN, 1.8); b.block((-2.1, 0, 4.0), (.8, 1, .6)); b.strip(-2.4, 2.4, .13, 4.42, GREEN, 2.0, .03)
def med3(b):
    for s in (-1, 1):
        x, z = s * 2.62, 3.05; b.cyl((x, 0, z), (x, .34, z), .46, "metal", STEEL, 1.6, n=18); b.cyl((x, .34, z), (x, 1.95, z), .30, "glow", tuple(np.array(GREEN) * .85), 1, n=18, caps=False); [b.cyl((x + C(a) * .36, .34, z + S(a) * .36), (x + C(a) * .36, 1.95, z + S(a) * .36), .022, "metal", (1.2, 1.2, 1.2), 1, n=5, caps=False) for a in np.arange(6) * PI / 3]; b.cyl((x, 1.95, z), (x, 2.28, z), .46, "metal", STEEL, 1.6, r2=.34, n=18); b.cyl((x, 2.28, z), (x, 2.45, z), .10, "rust", DARK, 1, n=8); b.k.cyl((x, 2.40, z), (s * 1.9, 2.55, -2.2), .05, .05, "metal", (.9, .9, .95), 1, 7, False); b.lights.append([x + s * .5, 1.2, z + .7, *GREEN, 70, .3]); b.block((x, 0, z), (.95, 2.4, .95))
    b.cyl((0, 2.36, -3.0), (0, 5.4, -3.0), .07, "rust", (.55, .56, .6), 1, n=8); b.box((0, 5.25, -3.0), (1.62, 1.62, .16), "paint", (.86, .86, .84), 1); [b.cross(0, 6.06, -3.0 + s * .10, 1.20, (1, .06, .05), 3.0, .04) for s in (-1, 1)]; b.lights.append([0, 6.0, -1.8, 1, .2, .16, 110, .5]); b.marks["Beacon"] = [[0, 7.0, -3.0]]


# ---------------------------------------------------------------- garage (10.6 wide, 8.6 deep, open to +z)
def gar1(b):
    b.box((0, 0, 0), (10.6, .14, 8.6), "concrete", (.66, .66, .68), 3); b.box((0, .14, 4.22), (10.6, .012, .16), "paint", YEL, 1); [b.box((x, .14, .4), (.10, .012, 6.8), "paint", YEL, 1) for x in (-1.6, 1.9 + 1.4)]
    for x in (-5.1, 5.1):
        for z in (-4.05, 0, 4.05): b.box((x, .14, z), (.20, 4.05, .20), "rust", (.50, .33, .20), 1.5, solid=True)
    for z in (-4.05, 0, 4.05): b.box((0, 4.1, z), (10.4, .20, .18), "rust", (.50, .33, .20), 1.5); [b.k.cyl((x, 4.2, z), (0, 5.15, z), .05, .05, "rust", (.50, .33, .20), 1, 6, False) for x in (-5.1, 5.1)]; b.cyl((0, 4.2, z), (0, 5.15, z), .05, "rust", (.50, .33, .20), 1, n=6, caps=False)
    for x in (-5.1, 0, 5.1): b.box((x, 4.1 if x else 5.1, 0), (.14, .14, 8.3), "rust", (.50, .33, .20), 1.5)
    b.bench(-3.6, -3.55, 2.6); b.chest(-1.55, -3.65, 1.2, 1.05); b.chest(4.6, -1.6, 1.0, .95, -H90, (.06, .16, .30)); [b.tyres(x, z, n) for x, z, n in ((-4.35, 2.7, 4), (-3.4, 3.2, 2))]; [b.block((x, 0, z), (1, h, 1)) for x, z, h in ((-4.35, 2.7, 1.1), (-3.4, 3.2, .6))]
    [b.put("barrel", 4.5, z, z, 1, solid=(.7, 1, .7)) for z in (2.0, 2.85)]; b.put("barrel_red", 4.4, 3.65, 0, 1, solid=(.7, 1, .7)); [b.box((-4.55 + i * .34, 1.01, -3.6), (.22, .34, .30), "paint", (.10, .16, .08) if i != 1 else RED, 1) for i in range(3)]; b.cyl((-2.7, 1.01, -3.5), (-2.7, 1.25, -3.5), .13, "metal", STEEL, 1, n=14)
    b.box((1.2, .14, -3.3), (.9, .10, 1.5), "paint", RED, 1); [b.cyl((1.2 + q * .35, .17, -3.3 + r * .6), (1.2 + q * .45, .17, -3.3 + r * .6), .08, "rust", DARK, 1, n=8) for q in (-1, 1) for r in (-1, 1)]; b.lamp(-2.4, 3.05, -1.4, WARM, 95, 1.05); b.lamp(2.4, 3.05, .8, WARM, 95, 1.05); b.marks["Crew"] = [[-3.1, .14, -2.5, PI], [2.6, .14, 2.2, -.8]]; b.marks["Shop"] = [[0, .14, 5.5]]; b.marks["Park"] = [[1.0, .14, .2, 0]]
def gar2(b):
    for s in (-1, 1): b.box((s * 2.68, 4.72, 0), (5.62, .08, 9.0), "rustiron", (.86, .88, .92), 2.4, roll=-s * .185)
    T = hexc("3a4c5c"); b.box((0, .14, -4.22), (10.4, 4.0, .08), "container", T, 2.44); b.block((0, .14, -4.22), (10.4, 4, .2)); b.k.w.add([(-5.2, 4.14, -4.18), (5.2, 4.14, -4.18), (0, 5.12, -4.18)], np.tile([0, 0, 1.], (3, 1)), np.tile([1., 0, 0, 1], (3, 1)), [(0, 0), (4.2, 0), (2.1, -.4)], [(0, 1, 2)], "container", T); b.box((5.24, .14, -2.0), (.08, 3.96, 4.2), "container", T, 2.44); b.block((5.24, .14, -2.0), (.2, 4, 4.2))
    b.box((1.0, 3.72, 0), (.16, .26, 8.2), "metal", YEL, 1.6); b.box((1.0, 3.42, .9), (.46, .32, .5), "paint", RED, 1); b.cyl((1.0, 3.42, .9), (1.0, 2.55, .9), .025, "metal", (.8, .8, .85), 1, n=5, caps=False); b.cyl((1.0, 2.55, .9), (1.0, 2.38, .9), .07, "metal", YEL, 1, n=8); b.cyl((1.0, 2.38, .9), (1.12, 2.26, .9), .03, "metal", DARK, 1, n=6)
    for i, t in enumerate(((.05, .22, .12), RED)): b.cyl((3.5 + i * .34, .14, -3.75), (3.5 + i * .34, 1.62, -3.75), .14, "paint", t, 1, n=12); b.cyl((3.5 + i * .34, 1.62, -3.75), (3.5 + i * .34, 1.78, -3.75), .05, "metal", (1.3, .95, .4), 1, n=8)
    for i in range(4): b.box((-4.95 + i * .10, .16, -.9 + i * .1), (.05, 1.5 - .15 * i, 1.6 - .2 * i), "rustiron" if i % 2 else "metal", (.8, .8, .82), 1.6, roll=.16)
    b.strip(-4.9, 4.9, 4.05, 4.18, (1, .5, .1), 3.0)
def gar3(b):
    b.box((3.6, .14, -2.6), (1.5, 1.05, .70), "metal", (.24, .30, .20), 1.6, solid=True); [b.cyl((3.02 + i * .23, 1.19, -2.72 + j * .24), (3.02 + i * .23, 1.62, -2.72 + j * .24), .075, "metal", (1.5, 1.05, .42), 1, n=10) for i in range(6) for j in range(2)]; [b.cyl((3.02 + i * .23, 1.62, -2.72 + j * .24), (3.02 + i * .23, 1.84, -2.72 + j * .24), .072, "paint", RED if j else (.10, .11, .12), 1, r2=.015, n=10) for i in range(6) for j in range(2)]
    b.cyl((-3.4, 2.7, -4.17), (-3.4, 2.7, -4.05), 1.02, "metal", DARK, 1.6, n=24); [b.cyl((-3.4, 2.7, -4.03), (-3.4 + C(a) * .92, 2.7 + S(a) * .92, -4.0), .11, "metal", STEEL, 1, r2=.17, n=4) for a in np.arange(5) * PI * .4]; b.cyl((-3.4, 2.7, -4.05), (-3.4, 2.7, -3.9), .18, "paint", YEL, 1, n=12)
    for i in range(3): z = 2.2 - i * 2.2; b.box((-5.0, 3.0, z), (.10, .5, 1.5), "metal", DARK, 1); b.glow((-4.93, 3.05, z), (.03, .40, 1.36), (.9, .95, 1), 1.8); b.lights.append([-4.4, 3.1, z, .85, .92, 1, 50, .4])
def gar4(b):
    b.box((0, 5.30, 4.2), (5.4, 2.05, .18), "metal", DARK, 1.6); b.seg("07", 0, 6.33, 4.32, 1.42, (1, .42, .06), 4.0); [b.box((0, yy, 4.31), (5.2, .04, .04), "glow", (3.4, 1.5, .3), 1) for yy in (5.36, 7.26)]; [b.k.cyl((q * 2.2, 5.0, 3.0), (q * 2.2, 6.6, 4.1), .05, .05, "rust", DARK, 1, 6, False) for q in (-1, 1)]; b.lights += [[-1.4, 6.3, 5.6, 1, .5, .12, 130, .5], [1.4, 6.3, 5.6, 1, .5, .12, 130, .5]]
    for s in (-1, 1): b.cyl((s * 4.9, 4.4, 4.1), (s * 4.9, 5.6, 4.1), .05, "rust", DARK, 1, n=6); b.box((s * 4.9, 5.55, 4.22), (.62, .42, .22), "metal", DARK, 1); b.glow((s * 4.9, 5.60, 4.345), (.52, .32, .02), (.95, .97, 1), 5); b.lights.append([s * 4.6, 5.2, 5.4, .92, .96, 1, 160, .4])
    [b.cyl((-1.05 + i * .42, .14, -3.95), (-1.05 + i * .42, 1.5, -3.95), .16, "paint", (.05, .35, .75), 1, n=12) for i in range(3)]; [b.disc((-1.05 + i * .42, 1.52, -3.95), .09, CYAN, 3, h=.06) for i in range(3)]


# ---------------------------------------------------------------- kennel (4.2 wide, 4.6 deep, open to +z)
def ken1(b):
    b.box((0, 0, 0), (4.3, .12, 4.5), "concrete", (.70, .70, .72), 3); b.box((0, .12, 2.2), (4.3, .012, .10), "paint", YEL, 1); W = hexc("5a4a36"); b.box((0, .12, -1.15), (2.0, 1.15, 1.95), "container", tuple(np.array(W) * 1.4), 1.8); b.block((0, .12, -1.15), (2.1, 2.1, 2.0)); b.cyl((0, 1.24, -2.18), (0, 1.24, -.12), 1.05, "rustiron", (.92, .92, .95), 2.0, n=20)
    b.box((0, .12, -.17), (.92, .92, .05), "paint", (.02, .02, .02), 1); b.cyl((0, 1.02, -.17), (0, 1.02, -.115), .46, "paint", (.02, .02, .02), 1, n=20); [b.cyl((C(a) * .50, 1.02 + S(a) * .50, -.10), (C(a + PI / 10) * .50, 1.02 + S(a + PI / 10) * .50, -.10), .028, "glow", tuple(np.array((1, .5, .1)) * 3.4), 1, n=6) for a in np.arange(10) * PI / 10]; [b.glow((s * .50, .12, -.10), (.05, .90, .05), (1, .5, .1), 3.4) for s in (-1, 1)]
    b.bone(0, 1.85, -.08, .34, (1, .95, .85), 1.8); b.cyl((0, .12, 1.05), (0, .20, 1.05), .82, "metal", STEEL, 1.6, n=24); [b.cyl((C(a) * .66, .205, 1.05 + S(a) * .66), (C(a + PI / 12) * .66, .205, 1.05 + S(a + PI / 12) * .66), .022, "glow", tuple(np.array(CYAN) * 3), 1, n=5) for a in np.arange(24) * PI / 12]; b.lights += [[0, .8, .9, *CYAN, 34, .4], [0, 1.1, .5, 1, .55, .15, 34, .3]]
    b.cyl((1.5, .12, .4), (1.5, .28, .4), .22, "metal", (.9, .3, .2), 1, r2=.27, n=16); [b.cyl((1.5 + C(a) * .11, .27, .4 + S(a) * .11), (1.5 + C(a) * .11, .33, .4 + S(a) * .11), .05, "metal", (1.3, 1.3, 1.3), 1, n=6) for a in np.arange(5) * 1.26]; b.marks["Dog"] = [[0, .20, 1.05, 0]]; b.marks["Crew"] = [[-1.5, .12, .9, 1.4]]; b.marks["Shop"] = [[0, .12, 3.2]]
def ken2(b):
    b.box((1.62, .12, -1.2), (.62, 1.7, .9), "metal", DARK, 1.6, solid=True); [b.cyl((1.29, .42 + i * .40, -1.4 + j * .4), (1.29, .74 + i * .40, -1.4 + j * .4), .08, "glow", tuple(np.array(CYAN) * 1.8), 1, n=10) for i in range(3) for j in range(2)]; b.lights.append([.9, 1.1, -1.0, *CYAN, 26, .3])
    b.arm([(1.62, 1.95, -1.2), (1.75, 2.65, -.5), (1.2, 2.55, .35), (.75, 1.75, .80)], (1.0, .30, .03), (.10, .08, .06)); b.disc((.74, 1.68, .82), .04, CYAN, 7, h=.05); b.box((-1.66, .12, -1.3), (.55, .05, 1.5), "metal", IRON, 1); [b.box((-1.66, .75 + i * .6, -1.3), (.55, .04, 1.5), "metal", IRON, 1.6) for i in range(2)]; [b.box((-1.66 + sx * .25, .12, -1.3 + sz * .72), (.05, 1.5, .05), "rust", DARK, 1) for sx in (-1, 1) for sz in (-1, 1)]; b.block((-1.66, .12, -1.3), (.6, 1.6, 1.6))
    [b.cyl((-1.8, .86 + (i % 2) * .6, -1.85 + i * .24), (-1.45, .92 + (i % 2) * .6, -1.80 + i * .24), .035, "metal", (1.0, .8, .45) if i % 3 else (1.2, 1.2, 1.2), 1, n=8) for i in range(5)]; b.put("pcrate", -1.6, .35, .1, .9, .12)
def ken3(b):
    b.cyl((0, 2.2, -1.5), (0, 3.0, -1.5), .05, "rust", (.6, .6, .62), 1, n=8); b.cyl((0, 3.05, -1.35), (0, 3.18, -1.15), .62, "metal", (.95, .97, 1.0), 1.6, r2=.70, n=20); b.cyl((0, 3.05, -1.35), (0, 3.0, -1.42), .60, "metal", STEEL, 1.6, r2=.12, n=20); b.cyl((0, 3.12, -1.25), (0, 3.42, -.80), .018, "metal", (1.2, 1.2, 1.2), 1, n=5); b.disc((0, 3.42, -.82), .05, HOT, 6, h=.05)
    for sx in (-1, 1): b.cyl((sx * 2.05, .12, 2.1), (sx * 2.05, 1.05, 2.1), .06, "rust", YEL, 1, n=8); b.cyl((sx * 2.05, 1.05, 2.1), (sx * 2.05, 1.18, 2.1), .08, "glow", tuple(np.array(CYAN) * 3), 1, n=10); b.rail(-2.1, 2.1, .12, sx * 2.05, "z", .75); b.lights.append([sx * 2.05, 1.3, 2.3, *CYAN, 26, .2])
    b.cyl((-1.45, .12, 1.55), (-1.45, 1.05, 1.55), .05, "wood", (.7, .55, .4), 1, n=6); b.box((-1.45, .85, 1.55), (.52, .70, .06), "wood", (.55, .60, .40), 1); b.cyl((-1.45, 1.72, 1.52), (-1.45, 1.72, 1.58), .19, "wood", (.55, .60, .40), 1, n=14); [b.cyl((-1.45, 1.20, 1.585 + i * .004), (-1.45, 1.20, 1.59 + i * .004), r, "paint", t, 1, n=16) for i, (r, t) in enumerate(((.20, (.8, .8, .78)), (.13, RED), (.06, (.8, .8, .78))))]


# ---------------------------------------------------------------- gun mount on the wall (stands on the wall, +z looks out)
def gun1(b):
    b.box((0, 0, 0), (1.9, .10, 1.15), "metal", DARK, 1.6); b.cyl((0, .10, 0), (0, .52, 0), .34, "metal", IRON, 1.6, r2=.26, n=16); b.cyl((0, .52, 0), (0, .60, 0), .46, "metal", STEEL, 1.6, n=18); b.box((-.72, .10, -.1), (.34, .46, .62), "paint", (.13, .18, .09), 1); b.glow((-.72, .40, -.415), (.20, .05, .01), GREEN, 3); b.k.cyl((-.62, .56, .05), (-.22, .72, .05), .05, .05, "metal", (1.4, 1.0, .4), 1, 6)
    [b.cyl((sx, -4.8, -.72), (sx, .75, -.72), .028, "rust", YEL, 1, n=6, caps=False) for sx in (.45, .85)]; [b.cyl((.45, -4.6 + i * .34, -.72), (.85, -4.6 + i * .34, -.72), .02, "rust", YEL, 1, n=5, caps=False) for i in range(15)]; b.marks["Gun"] = [[0, .60, 0, 0]]
def gun2(b):
    for s in (-1, 1): b.box((s * .72, .10, .42), (.85, 1.05, .07), "metal", (.36, .38, .36), 1.6, yaw=-s * .45); b.box((s * .74, .55, .46), (.62, .12, .03), "paint", YEL, 1, yaw=-s * .45)
    b.cyl((.72, .10, -.25), (.72, 1.9, -.25), .025, "rust", DARK, 1, n=5); b.disc((.72, 1.9, -.25), .05, (1, .06, .03), 6, h=.07); b.box((-.72, .56, -.1), (.36, .30, .60), "paint", (.13, .18, .09), 1)


# ---------------------------------------------------------------- trophy wall (8.4 wide, front +z)
def wall1(b):
    b.box((0, 0, .05), (8.6, .46, 1.35), "concrete", (.62, .62, .64), 3); b.box((0, .46, .05), (8.6, .05, 1.35), "metal", DARK, 1.6); b.block((0, 0, .05), (8.6, 3.6, 1.3)); b.box((0, .5, -.42), (8.4, 2.95, .22), "precast", (.34, .35, .38), 2.4)
    for x in (-4.12, 4.12): b.box((x, .5, -.05), (.34, 3.05, .95), "metal", IRON, 1.6); b.glow((x, .62, .435), (.05, 2.75, .02), WARM, 3.2); b.lights.append([x * .9, 2.0, 1.1, *WARM, 42, .3])
    for y in (1.46, 2.40): b.box((0, y, -.06), (7.9, .055, .62), "metal", STEEL, 1.6)
    for y in (1.43, 2.37, 3.30): b.glow((0, y, .20), (7.8, .022, .03), WARM, 2.6); b.lights += [[x, y - .10, .34, *WARM, 9, .1] for x in np.linspace(-3.5, 3.5, 8)]
    b.box((0, 3.36, -.05), (8.6, .58, 1.0), "metal", IRON, 1.6); b.box((0, 3.94, -.05), (8.8, .07, 1.15), "metal", DARK, 1.6); b.glow((0, 3.42, .47), (8.2, .03, .02), (1, .62, .2), 3.4); b.glow((0, 3.86, .47), (8.2, .03, .02), (1, .62, .2), 3.4)
    b.marks["Shop"] = [[0, 0, 2.4]]; b.marks["Slot"] = [[(i - 3.5) * .98, y, .04, 0] for y in (.51, 1.515, 2.455) for i in range(8)]


PLOTS = {"shop": ((14.6, 0, -21.2), 0, [shop1, shop2, shop3]), "med": ((-16.6, 0, 20.6), H90, [med1, med2, med3]), "garage": ((19.2, 0, 13.6), -H90, [gar1, gar2, gar3, gar4]), "kennel": ((-19.6, 0, 7.2), H90, [ken1, ken2, ken3]), "wall": ((12.4, 0, 24.55), PI, [wall1]),
         **{f"gun{i}": ((x, 4.88, z), a, [gun1, gun2]) for i, (x, z, a) in enumerate(((9.5, -26, PI), (-9.5, 26, 0), (-26, -9.5, -H90), (26, 9.5, H90), (-9.5, -26, PI), (9.5, 26, 0), (-26, 9.5, -H90), (26, -9.5, H90)))}}
LAMP = 1 / (4 * PI) * 1.15; SKY = np.array([.34, .36, .52]) * .8; SUN = np.array([-.835, .335, -.436]); SUN /= np.linalg.norm(SUN)


def main():
    import trimesh; from trimesh.ray.ray_pyembree import RayMeshIntersector
    parts, info = {}, {}
    for name, (at, yaw, levels) in PLOTS.items():
        R = rot_y(yaw); at = np.array(at, float); info[name] = dict(at=[round(float(q), 3) for q in at], yaw=yaw, levels=[])
        for i, f in enumerate(levels):
            b = B(); f(b); m = b.k.done(); p = dict(pos=m["pos"] @ R.T + at, nrm=m["nrm"] @ R.T, tan=np.concatenate([m["tan"][:, :3] @ R.T, m["tan"][:, 3:]], 1), uv=m["uv"], layer=m["layer"], tint=m["tint"], idx=m["idx"]); parts[(name, i)] = p
            li = np.array(b.lights, float).reshape(-1, 8); li[:, :3] = li[:, :3] @ R.T + at; p["lights"] = li; w = lambda q: [round(float(v), 3) for v in R @ np.array(q[:3], float) + at] + ([round(q[3] + yaw, 3)] if len(q) > 3 else [])
            info[name]["levels"].append(dict(boxes=[w(q[:3])[:3] + [round(float(v), 3) for v in q[3:6]] + [round(q[6] + yaw, 3)] for q in b.boxes], marks={k: [w(q) for q in v] for k, v in b.marks.items()}))
    d = np.load(os.path.join(BUILD, "world_raw.npz")); near = lambda pos, idx: idx[(np.abs(pos[idx].mean(1)[:, [0, 2]]) < 60).all(1)]; V, F, o = [], [], 0; F_glow = []
    for k in ("solid", "ground"): i = near(d[k + "_pos"], d[k + "_idx"]); u, j = np.unique(i, return_inverse=True); V.append(d[k + "_pos"][u]); F.append(j.reshape(-1, 3) + o); o += len(u)
    for p in parts.values(): keep = p["layer"][p["idx"][:, 0]] != 99; V.append(p["pos"]); F.append(p["idx"][keep] + o); o += len(p["pos"])
    V = np.concatenate(V).astype(np.float32); F = np.concatenate(F); ray = RayMeshIntersector(trimesh.Trimesh(V, F, process=False)); rng = np.random.default_rng(3); L = d["lights"]; L = L[(np.abs(L[:, 0]) < 34) & (np.abs(L[:, 2]) < 34)]; index = {}; tot = 0
    for (name, lv), p in parts.items():
        lay = p["layer"][p["idx"][:, 0]]; own = [q["lights"] for (n, l), q in parts.items() if n == name and l <= lv or n != name and l == 0]; lights = np.concatenate([L] + own)
        for kind, sel in (("solid", lay != 99), ("glow", lay == 99)):
            if not sel.any(): continue
            u, j = np.unique(p["idx"][sel], return_inverse=True); idx = j.reshape(-1, 3); pos, N = p["pos"][u], p["nrm"][u]; n = len(u)
            if kind == "solid":
                c = np.zeros_like(pos); cnt = np.zeros(n); t = pos[idx].mean(1); [np.add.at(c, idx[:, k], t) for k in range(3)]; [np.add.at(cnt, idx[:, k], 1) for k in range(3)]; pull = c / cnt[:, None] - pos; ln = np.linalg.norm(pull, axis=1, keepdims=True); Q = (pos + pull / np.maximum(ln, 1e-6) * np.minimum(ln * .3, .08) + N * .02).astype(np.float32); D = np.zeros((n, 3))
                for q in lights:
                    t = q[:3] - Q; ds = np.linalg.norm(t, axis=1); w = t / ds[:, None]; cs = (w * N).sum(1); Rm = math.sqrt(q[6] * LAMP / .012); k = np.nonzero((cs > .01) & (ds < Rm))[0]
                    if not len(k): continue
                    vis = np.zeros(len(k))
                    for s in range(3): e = q[:3] + rng.normal(size=(len(k), 3)) * q[7] * .6; tt = e - Q[k]; dd = np.linalg.norm(tt, axis=1); dr = (tt / dd[:, None]).astype(np.float32); h, ri, _ = ray.intersects_location(Q[k] + dr * .02, dr, multiple_hits=False); blk = np.zeros(len(k), bool); blk[ri] = np.linalg.norm(h - Q[k][ri], axis=1) < dd[ri] - .06; vis += ~blk
                    f = np.clip(1 - (ds[k] / Rm) ** 4, 0, 1) ** 2; D[k] += (q[6] * LAMP * cs[k] * f * vis / 3 / (ds[k] ** 2 + .35))[:, None] * q[3:6]
                A = np.zeros(n); Su = np.zeros(n); hx = np.abs(N[:, 0]) > .8; t1 = np.cross(N, np.where(hx[:, None], [0, 1, 0], [1, 0, 0])); t1 /= np.linalg.norm(t1, axis=1, keepdims=True) + 1e-9; t2 = np.cross(N, t1); RN = 48
                for s in range(RN): r1 = (s + rng.random(n)) / RN; r2 = rng.random(n) * 2 * PI; r = np.sqrt(r1); dr = (t1 * (r * np.cos(r2))[:, None] + t2 * (r * np.sin(r2))[:, None] + N * np.sqrt(1 - r1)[:, None]).astype(np.float32); A += np.where(ray.intersects_any(Q, dr), 0, .55 + .45 * np.clip(dr[:, 1] * 1.6, -.4, 1))
                for s in range(6): j_ = SUN + rng.normal(size=(n, 3)) * .012; j_ /= np.linalg.norm(j_, axis=1, keepdims=True); Su += ~ray.intersects_any(Q, j_.astype(np.float32))
                A = np.clip(A / RN, .04, 1); D = D * 1.15 + D.mean(0) * .10; col = np.concatenate([np.sqrt(np.clip(D, 0, 4) / 4), A[:, None]], 1); t = np.clip(p["tint"][u] / 2, 0, .999); code = np.floor(t[:, 0] * 256) * 65536 + np.floor(t[:, 1] * 256) * 256 + np.floor(t[:, 2] * 256); uv2 = np.stack([p["layer"][u] + np.round(Su / 6 * 7) / 8, code], 1)
            else: col = np.concatenate([np.clip(p["tint"][u] / 8, 0, 1) ** .5, np.ones((n, 1))], 1); uv2 = np.zeros((n, 2))
            q = lambda a, s: (np.round(a * s) / s).astype("<f4"); arr = dict(pos=q(pos, 512), nrm=q(N, 127), tan=q(p["tan"][u], 127), uv=q(p["uv"][u], 2048), uv2=uv2.astype("<f4"), col=(np.clip(col, 0, 1) * 255 + .5).astype(np.uint8), idx=idx[:, ::-1].astype("<i4")); blob = bytearray(); ps = {}
            for k2, a in arr.items(): ps[k2] = [len(blob), a.nbytes]; blob.extend(a.tobytes())
            key = f"{name}_{lv + 1}_{kind}"; open(f"{DST}/base_{key}.bin", "wb").write(blob); index[key] = dict(parts=ps); tot += len(idx)
        print(name, lv + 1, "tris", len(p["idx"]), flush=True)
    json.dump(index, open(f"{DST}/base.json", "w")); os.makedirs(os.path.join(HERE, "..", "Godot", "assets", "base"), exist_ok=True); json.dump(info, open(os.path.join(HERE, "..", "Godot", "assets", "base", "base.json"), "w"), separators=(",", ":")); print("all", tot, "triangles")


if __name__ == "__main__": main()

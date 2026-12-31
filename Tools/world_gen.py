"""Lays out the whole sector: 512 x 512 m around the Yard. Writes build/world_raw.npz for the light bake.

North   downtown: dense blocks, plaza with the relay tower, parking structure, construction site
East    foundry, container yard, substation, rail line, smokestacks
South   park, Radio Hill, gas station, houses;  south-west church and cemetery;  south-east scrapyard
West    the crash site: crater, wreck, hives, the Matriarch's lair;  north-west quarantine camp
"""
import os, sys, math, json, time
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
from scipy.ndimage import gaussian_filter
from geo import World, Kit, V, hexc, nrm, rot_y, HALF, L
import kit as K
from noise3 import fbm, smooth

R = np.random.default_rng(20); MIRROR = []; HALO = []                      # things that glow: for the puddles, for the air round them
w = World()
P = K.scanned(); H = K.hives()
CARS = [("sedan",), ("sedan",), ("pickup",), ("burnt",), ("sedan",), ("burnt",), ("van",)]          # what the streets are full of; colours are drawn later
VANS = [("van", (.94, .93, .89)), ("van", (.42, .62, .74))]; BUS = ("bus", (1.05, .66, .12)); TRUCK = ("truck", (.30, .33, .19)); TREES = [K.dead_tree(i, h) for i, h in enumerate((7, 8.5, 6, 9))]
CONT = [K.container(hexc(c)) for c in ("6d2c22", "2f5468", "3d5a3a", "8a6a2c", "77787a", "7c3c1c")]; OPEN = K.container(hexc("4d5a3f"), True); TENT = K.tent((.33, .36, .24)); TENTW = K.tent((.50, .50, .47), 6, 10, 3.4); PAL = K.pallet_stack(5); SAND = K.sandbags(5, 4)
FULL, HALF_LANE = 2 * math.pi, math.pi / 2

# -------------------------------------------------------------------- ground paint and shape
N = 1024; SP = np.zeros((N, N, 4), np.float32); SP[..., 0] = 1          # asphalt, pavers, dirt, creep
gx, gz = np.meshgrid((np.arange(N) + .5) / 2 - HALF, (np.arange(N) + .5) / 2 - HALF)
nz = fbm(np.stack([gx.ravel() * .06, gz.ravel() * .06, np.zeros(N * N)], 1), 1, 5, 4).reshape(N, N); nz2 = fbm(np.stack([gx.ravel() * .25, gz.ravel() * .25, np.ones(N * N) * 9], 1), 1, 3, 6).reshape(N, N)

def paint(mask, ch, k=1.0):
    m = np.clip(mask, 0, 1)[..., None] * k; t = np.zeros(4, np.float32); t[ch] = 1; SP[:] = SP * (1 - m) + t * m
def rect(x0, z0, x1, z1, ch, soft=.3, rag=0.0, k=1.0):
    d = np.minimum.reduce([gx - x0, x1 - gx, gz - z0, z1 - gz]) + rag * nz2; paint(smooth(-soft, soft, d), ch, k)
def disc(x, z, r, ch, soft=1.0, rag=0.0, k=1.0): paint(smooth(-soft, soft, r - np.hypot(gx - x, gz - z) + rag * nz), ch, k)

G = np.zeros((129, 129), np.float32)                                      # ground heights on a 4 m lattice
lx, lz = np.meshgrid(np.arange(129) * 4 - HALF, np.arange(129) * 4 - HALF)
CR = (-172, -8)                                                            # crater
d = np.hypot((lx - CR[0]) * 1.0, (lz - CR[1]) * 1.12); G += -7.0 * smooth(50, 22, d) + 2.6 * np.exp(-((d - 57) / 7) ** 2)
HL = (0, 168); d = np.hypot(lx - HL[0], lz - HL[1]); G += 8.0 * smooth(52, 15, d)
far = np.maximum(np.abs(lx), np.abs(lz)); bump = fbm(np.stack([lx.ravel() * .03, lz.ravel() * .03, np.zeros(lx.size)], 1), 1, 3, 8).reshape(lx.shape)
wild = np.clip(smooth(120, 160, lz) * smooth(-40, -70, lx) + smooth(-110, -150, lx) * smooth(-60, -20, lz) + smooth(150, 190, lx) * smooth(100, 130, lz), 0, 1); G += bump * 1.6 * wild
G[np.abs(far) >= 250] *= .2

def ground(x, z):
    """Height of the rendered ground triangle under a point."""
    fx, fz = (np.asarray(x, float) + HALF) / 4, (np.asarray(z, float) + HALF) / 4; i, j = np.clip(fx.astype(int), 0, 127), np.clip(fz.astype(int), 0, 127); u, v = fx - i, fz - j; a, b, c, d_ = G[j, i], G[j, i + 1], G[j + 1, i + 1], G[j + 1, i]
    return np.where(u > v, a + u * (b - a) + v * (c - b), a + v * (d_ - a) + u * (c - d_))
cx, cz = np.meshgrid(np.arange(512) + .5 - HALF, np.arange(512) + .5 - HALF); w.H[:] = ground(cx, cz); BASE = w.H.copy()
gy = lambda x, z: float(ground(np.array(x), np.array(z)))


# -------------------------------------------------------------------- building blocks
VEH, KINDS_ = [], ["sedan", "burnt", "pickup", "van", "bus", "truck"]; C_ = np.random.default_rng(606)
VSIZE = dict(sedan=(1.80, 1.42, 4.45), burnt=(1.80, 1.38, 4.35), pickup=(1.95, 1.72, 5.0), van=(2.0, 2.24, 5.4), bus=(2.55, 3.05, 11.5), truck=(2.4, 2.85, 7.1))
LACQUER = [(.70, .085, .06), (.94, .93, .88), (.72, .75, .80), (.085, .085, .095), (.09, .16, .38), (.08, .22, .14), (.86, .74, .54), (.95, .56, .09), (.30, .54, .70), (.95, .28, .05), (.34, .05, .07), (.55, .58, .62), (1.1, 1.1, 1.08), (.12, .13, .15)]
PROXY = {k_: dict(np.load(os.path.join(HERE, "..", "build", "cars", k_ + ".npz"))) for k_ in KINDS_}
def vehicle(kind, x, z, yaw=0.0, tint=None, y=None, pitch=0.0, roll=0.0, extra=0, solid=True):
    """extra: 1 police, 2 ambulance, 3 taxi, 4 somebody left the lights on"""
    y0 = gy(x, z) if y is None else y; t = LACQUER[C_.integers(len(LACQUER))] if tint is None else tint; t = np.array(t) * C_.uniform(.85, 1.1); VEH.append([KINDS_.index(kind), x, y0, z, yaw, pitch, roll, *t, extra]); W_, H_, L_ = VSIZE[kind]
    a, b, c, d_ = math.cos(pitch), math.sin(pitch), math.cos(roll), math.sin(roll); Rm = rot_y(yaw) @ np.array([[1, 0, 0], [0, a, -b], [0, b, a]]) @ np.array([[c, -d_, 0], [d_, c, 0], [0, 0, 1]]); m = PROXY[kind]; p_ = m["lod1_pos"] @ Rm.T + [x, y0, z]; n_ = len(p_)
    w.parts.append(dict(pos=p_.astype(np.float32), nrm=(m["lod1_nrm"] @ Rm.T).astype(np.float32), tan=np.zeros((n_, 4), np.float32), uv=np.zeros((n_, 2), np.float32), idx=m["lod1_idx"], layer=np.zeros(n_, np.int32), tint=np.ones((n_, 3), np.float32), kind="proxy"))
    if solid: w.collide((x, y0, z), (W_, H_, L_) if abs(roll) < .8 else (H_ + .3, W_, L_), yaw)
    F_ = Rm @ np.array([0, 0, 1.0]); S_ = Rm @ np.array([1.0, 0, 0])
    if extra == 4:
        for s_ in (-1, 1): q = np.array([x, y0, z]) + F_ * (L_ / 2 + .02) + S_ * s_ * .62 + [0, .66, 0]; HALO.append([*(q + F_ * .06), 1.0, .86, .60, 1.5, 1.5]); w.light(q + F_ * 1.3 + [0, .15, 0], (1, .84, .58), 70, .15); w.light(q + F_ * 4.2 + [0, .3, 0], (1, .84, .58), 60, .3); MIRROR.append([*(q + F_ * .4), 1, .84, .58]); q = np.array([x, y0, z]) - F_ * (L_ / 2 + .05) + S_ * s_ * .62 + [0, .76, 0]; HALO.append([*q, .9, .05, .03, 1.0, 1.0]); MIRROR.append([*(q - F_ * .3), .8, .05, .03])
        w.light(np.array([x, y0 + .7, z]) - F_ * (L_ / 2 + .7), (1, .08, .05), 26, .2)

def put(name, x, z, yaw=0.0, s=1.0, y=None, tint=(1, 1, 1), col=True, stamp=True, tilt=None):
    if isinstance(name, tuple): return vehicle(name[0], x, z, yaw, name[1] if len(name) > 1 else None, y, extra=4 if len(name) == 1 and name[0] != "burnt" and C_.random() < .10 else 0)
    m = P[name] if isinstance(name, str) else name; w.mesh(m, (x, gy(x, z) + .0 if y is None else y, z), yaw, s, tint, col, stamp, tilt)

def slab(x0, z0, x1, z1, layer="pavers", y=.10, size=3.0, tint=(1, 1, 1)):
    """Raised pavement with bevelled kerb. Raises the walk grid with it."""
    b = .16; X, Z = x1 - x0, z1 - z0; w.quad((x0 + b, y, z1 - b), (X - 2 * b, 0, 0), (0, 0, -Z + 2 * b), layer, tint, size, (x0 / size, -z1 / size), step=(6.4, 6.4), kind="floor")
    kt = (.72, .71, .68)
    w.quad((x0, 0, z1), (X, 0, 0), (0, y, -b), "concrete", kt, 3, (0, 0), step=(12, 9), kind="floor"); w.quad((x1, 0, z0), (-X, 0, 0), (0, y, b), "concrete", kt, 3, step=(12, 9), kind="floor"); w.quad((x1, 0, z1), (0, 0, -Z), (-b, y, 0), "concrete", kt, 3, step=(12, 9), kind="floor"); w.quad((x0, 0, z0), (0, 0, Z), (b, y, 0), "concrete", kt, 3, step=(12, 9), kind="floor")
    w.stamp((x0 + x1) / 2, (z0 + z1) / 2, X, Z, 0, y, 0)

def mark(x, z, wid, ln, yaw=0.0, q="line", tint=(1, 1, 1)):
    """Road paint. q picks a quarter of the marks layer."""
    u = {"line": (.19, .02, .31, .48), "zebra": (.505, .02, .995, .48), "hazard": (.02, .52, .48, .98), "pad": (.51, .51, .99, .99)}[q]; Rm = rot_y(yaw); y = gy(x, z) + .02
    n = max(1, int(round(ln / wid / 4))) if q == "line" else 1
    for i in range(n):
        c = np.array([x, y, z]) + Rm @ np.array([0, 0, (i - (n - 1) / 2) * ln / n]); w.quad(c + Rm @ np.array([-wid / 2, 0, ln / n / 2]), Rm @ np.array([wid, 0, 0]), Rm @ np.array([0, 0, -ln / n]), "marks", tint, uv0=(u[0], u[3]), uv1=(u[2], u[1]), step=(99, 99), kind="floor")

MATS = {"brick": [("brick", 2.4), ("brick2", 2.2), ("brick", 2.6)], "plaster": [("stucco", 3.0)], "office": [("precast", 3.2), ("concrete", 3.0)], "industrial": [("brick2", 2.2), ("brick", 2.4)]}
WALLS = {"brick": [(1, 1, 1), (.72, .66, .66), (.95, .80, .66), (.60, .52, .50)], "plaster": [(.92, .82, .62), (.78, .80, .82), (.88, .66, .54), (.70, .76, .66), (.95, .93, .88)], "office": [(1, 1, 1), (.80, .84, .92), (.95, .85, .75)], "industrial": [(1, 1, 1), (.75, .8, .85), (.9, .95, .7)]}
B_ = np.random.default_rng(404)                                            # details have their own dice, so they never move the streets

class Side:
    """One wall of a building: helpers to hang things on it."""
    def __init__(s, o, a, ln): s.o, s.a, s.ln = np.array(o, float), np.array(a, float), ln; s.out = np.cross(s.a, [0, 1, 0]); s.yaw = math.atan2(s.out[0], s.out[2])
    def at(s, u, y, d=0.0): return s.o + s.a * u + s.out * d + np.array([0, y, 0])
    def box(s, u, y, d0, ln, h, dp, layer, tint=(1, 1, 1), size=2.4, faces="xXZYy"):
        """u: left end, d0: how far its back is from the wall, dp: depth"""
        c = s.at(u + ln / 2, y, d0 + dp / 2); w.box(c, (ln, h, dp), layer, tint, size, yaw=s.yaw, collide=False, faces=faces, step=(6.4, 6.4))

STONE = np.array([.64, .62, .58])
def balcony(sd, u, y, wd):
    sd.box(u - wd / 2, y - .12, 0, wd, .12, 1.05, "concrete", STONE, 3, "xXZYy"); c = (.17, .16, .16)
    for y1, t in ((.92, .05), (.08, .035)): sd.box(u - wd / 2, y + y1, 1.0, wd, t, .05, "rust", c, 2, "ZzYy"); [w.box(sd.at(u + q * (wd / 2 - .03), y + y1, .52), (.05, t, 1.0) if abs(sd.a[0]) > .5 else (1.0, t, .05), "rust", c, 2, collide=False, faces="xXzZY") for q in (-1, 1)]
    k = int(wd / .22)
    for i in range(k + 1): sd.box(u - wd / 2 + (wd - .03) * i / k, y + .08, 1.01, .025, .86, .025, "rust", c, 2, "xXZ")
def aircon(sd, u, y): sd.box(u - .36, y, 0, .72, .44, .46, "metal", (.80, .80, .76), 1.2); sd.box(u - .30, y + .06, .46, .60, .32, .012, "rust", (.16, .16, .16), .6, "Z")

def uvr(x, y, ww, hh): return dict(uv0=(x / 1024 + 1e-3, (y + hh) / 1024 - 1e-3), uv1=((x + ww) / 1024 - 1e-3, y / 1024 + 1e-3))
NEON = [(1, .12, .08), (.14, 1, .36), None, (1, .55, .12), (.10, .85, 1), (1, .18, .55), None, (.9, .92, 1), None, (.55, .18, 1)]      # colour of each long sign on the first page
NEON2 = [None, (1, .55, .12), (1, .18, .55), None, None, (1, .12, .08), None, (.55, .18, 1)]
BLADE = [(1, .12, .08), (1, .18, .55), (1, .55, .12), (.10, .85, 1), (.16, .38, 1), (.55, .18, 1), (.14, 1, .36), (1, .55, .12), (1, .12, .08), (.9, .92, 1)]
def shopsign(sd, u, g, on):
    """The long sign over a shop. Neon ones light the pavement."""
    if g < 3: return
    pg = int(B_.random() < .42); k = int(B_.integers(0, 8 if pg else 10)); c = (NEON2 if pg else NEON)[k]; ww = min(2.9, g - .8); hh = ww / 4; o = sd.at(u + (g - ww) / 2, 2.87 - hh / 2, .125); w.quad(o, sd.a * ww, (0, hh, 0), f"signs{pg}", (1, 1, 1), step=(9, 9), **uvr((k % 2) * 512, (k // 2) * 128, 512, 128)); m_ = sd.at(u + g / 2, 2.8, .7)
    q_ = B_.random()
    if c is not None and q_ < .90: w.light(m_, c, 46, .4); MIRROR.append([*sd.at(u + g / 2, 2.85, .1), *c]); HALO.append([*sd.at(u + g / 2, 2.85, .2), *(np.array(c) * .55), ww * 1.7, 2.6])
    w.parts[-1]["tint"][:] = (1 if c is None or q_ < .90 else .03, 1.5 if .78 < q_ < .90 else 1, 1)
def blade(sd, u, y):
    """A sign sticking out over the street"""
    k = int(B_.integers(0, 10)); c = BLADE[k]; hh, ww = 2.5, .66; o = sd.at(u, y, .22)
    for s_ in (1, -1): w.quad(o + sd.a * .055 * s_ + (sd.out * ww if s_ < 0 else 0) * 1, sd.out * ww * s_, (0, hh, 0), "signs0", (1, 1, 1), step=(9, 9), **uvr(k * 102, 640, 102, 384)) if s_ > 0 else w.quad(o - sd.a * .055 + sd.out * ww, -sd.out * ww, (0, hh, 0), "signs0", (1, 1, 1), step=(9, 9), **uvr(k * 102, 640, 102, 384))
    c_ = sd.at(u, y - .03, .22 + ww / 2); w.box(c_, (.10, hh + .06, ww + .05), "metal", (.12, .12, .13), 1, yaw=sd.yaw, collide=False, faces="zZYy"); [sd.box(u - .02, y + q, 0, .04, .04, .24, "rust", (.2, .2, .2), 1, "xXYy") for q in (.3, hh - .3)]
    q_ = B_.random()
    for s_ in (-1, 1): w.light(sd.at(u + s_ * .6, y + hh / 2, .8), c, 34, .4)
    HALO.append([*sd.at(u, y + hh / 2, .55), *(np.array(c) * .55), 2.6, 4.2])
    MIRROR.append([*sd.at(u, y + hh * .35, .5), *c]); MIRROR.append([*sd.at(u, y + hh * .7, .5), *c])
TAGS = [(0, 0, 512, 192), (512, 0, 512, 192), (0, 192, 512, 160), (512, 192, 512, 160), (0, 352, 256, 192), (256, 352, 256, 192), (512, 352, 256, 192), (768, 352, 256, 192), (0, 544, 256, 256), (256, 544, 256, 256), (768, 544, 256, 256)]
def tag(o, a, wd, k, tint=(1, 1, 1)):
    """Graffiti: o is the middle of its lower edge"""
    r_ = TAGS[k]; w.quad(np.asarray(o, float) - np.asarray(a, float) * wd / 2, np.asarray(a, float) * wd, (0, wd * r_[3] / r_[2], 0), "tags", tint, step=(9, 9), kind="decal", **uvr(*r_))
def posters(sd, u, n):
    for i in range(n): k = int(B_.integers(0, 8)); q = sd.at(u + (i - n / 2) * .56 + B_.uniform(-.04, .04), 1.15 + B_.uniform(-.12, .14), .018 + i * .002); w.quad(q, sd.a * .50, (0, .664, 0), "tags", (1, 1, 1), step=(9, 9), kind="decal", **uvr(k * 128, 800, 128, 170))
def ivy(sd, u, y, wd, hang=False): w.quad(sd.at(u - wd / 2, y, .07), sd.a * wd, (0, wd, 0), "plants", (.9, .95, .85), step=(3, 3), kind="card", **uvr(0 if hang else 512, 512 if hang else 256, 512, 512))
def dress(sd, ln, floors, style, shop, H):
    n = max(1, int(round(ln / 3.2))); g = ln / n
    if floors >= 2 and ln > 7 and B_.random() < (.72 if shop else .22): blade(sd, float(np.clip(int(B_.integers(1, n)) * g, .8, ln - .8)), 3.75 + 3.2 * int(B_.integers(0, min(2, floors - 1) + (floors > 3))) * .5)
    if not shop:
        for i in range(1, n):
            q = B_.random()
            if q < .20: tag(sd.at(i * g, B_.uniform(.8, 1.4), .02), sd.a, 1.9, int(B_.integers(0, 4)))
            elif q < .40: tag(sd.at(i * g, B_.uniform(.6, 1.3), .02), sd.a, B_.uniform(1.0, 1.5), int(B_.integers(4, 11)))
            elif q < .58: posters(sd, i * g, int(B_.integers(1, 4)))
    if style != "office" and B_.random() < .38:
        for _ in range(int(B_.integers(1, 4))): wd = B_.uniform(3.0, 5.2); ivy(sd, float(B_.uniform(wd / 2, max(wd / 2 + .1, ln - wd / 2))), .0, wd) if not shop else ivy(sd, float(B_.uniform(wd / 2, max(wd / 2 + .1, ln - wd / 2))), H - wd - .1, wd, True)
    elif B_.random() < .30: wd = B_.uniform(3.4, 5.6); ivy(sd, float(B_.uniform(wd / 2, max(wd / 2 + .1, ln - wd / 2))), H - wd + .7, wd, True)

def building(x0, z0, x1, z1, floors, style="brick", shops="xXzZ", tint=None, roofstuff=True, base=0.0, fire=True):
    """x0..z1 are widened to whole bays. shops: which sides get shop fronts on the ground floor."""
    mats = MATS[style]; wall, tile = mats[B_.integers(len(mats))]; t = np.array(tint if tint is not None else WALLS[style][R.integers(len(WALLS[style]))]); u = 3.2; W = max(2, round((x1 - x0) / u)) * u; D = max(2, round((z1 - z0) / u)) * u; mx, mz = (x0 + x1) / 2, (z0 + z1) / 2; x0, x1, z0, z1 = mx - W / 2, mx + W / 2, mz - D / 2, mz + D / 2
    top = base + 3.2 + 3.2 * floors; seed = float(B_.random()); trim = STONE * B_.uniform(.8, 1.15); sides = {"Z": Side((x0, base, z1), (1, 0, 0), W), "X": Side((x1, base, z1), (0, 0, -1), D), "z": Side((x1, base, z0), (-1, 0, 0), W), "x": Side((x0, base, z0), (0, 0, 1), D)}; PAR = .75
    for s, sd in sides.items():
        ln = sd.ln; sh = s in shops and style != "industrial"; n = max(1, int(round(ln / 6.4))) if sh else max(1, int(round(ln / 3.2))); g = ln / n
        if sh:
            for i in range(n):
                q = B_.random(); on = q < .52; w.facade(sd.at(i * g, 0), sd.a, g, 3.2, "shop", wall if style != "office" else "precast", tile, t * .8, 6.4, 3.2, (seed * .97 + i * .0137) % 1 + (10 if on else 20 if q < .78 else 30), step=(1.6, 1.6)); shopsign(sd, i * g, g, on)
                if on: c_ = [(.72, .90, 1.0), (1.0, .78, .48)][int(B_.random() < .5)]; m_ = sd.at(i * g + g * .42, 1.5, 1.1); w.light(m_, c_, 34, .3); MIRROR.append([*sd.at(i * g + g * .42, 1.5, .1), *(np.array(c_) * .8)])
            for i in range(n + 1): sd.box(np.clip(i * g - .17, 0, ln - .34), 0, 0, .34, 3.2, .13, "concrete", trim * .8, 2.4, "xXZ")
            sd.box(.2, 2.62, 0, ln - .4, .50, .10, "metal", hexc(["2a2f33", "3a2420", "22342c", "33302a"][B_.integers(4)]) * 1.4, 2.0, "ZYy")
            for i in range(n):
                if g > 5 and B_.random() < .34:                            # striped canvas awning
                    aw = hexc(["8a2a22", "2f5b44", "9a8250", "34567a"][B_.integers(4)]); q0 = i * g + .4; m_ = 5; ww = (g - 2.0) / m_
                    for j in range(m_): tt = aw if j % 2 else np.array([.72, .69, .62]); q = sd.at(q0 + ww * (j + 1), 2.55, .06); w.quad(sd.at(q0 + ww * j, 2.05, 1.25), sd.a * ww, -sd.out * 1.19 + np.array([0, .55, 0]), "stucco", tt, 2, step=(9, 9)); w.quad(sd.at(q0 + ww * j, 1.83, 1.25), sd.a * ww, (0, .22, 0), "stucco", tt * .8, 2, step=(9, 9)); w.quad(sd.at(q0 + ww * (j + 1), 2.05, 1.24), -sd.a * ww, -sd.out * 1.19 + np.array([0, .55, 0]), "stucco", tt * .35, 2, step=(9, 9))
        else:
            w.facade(sd.o, sd.a, ln, 3.2, "brick" if style in ("plaster", "office") else style, wall, tile, t * .85, 3.2, 3.2, seed + .13, step=(1.6, 1.6))
            sd.box(0, 0, 0, ln, .42, .09, "concrete", trim * .7, 3, "ZY")
            if ln > 5:
                dd = (B_.integers(0, n) + .5) * g; sd.box(dd - .62, 0, 0, 1.24, 2.42, .12, "concrete", trim * .8, 2.4, "xXZY"); q = sd.at(dd - .5, 0, .13); w.quad(q, sd.a * 1.0, (0, 2.28, 0), "metal", hexc(["4a4f45", "5a3a30", "3a4650"][B_.integers(3)]) * 1.5, 1.6, step=(9, 9))
                if B_.random() < .7: sd.box(dd - .8, 2.5, 0, 1.6, .08, .75, "concrete", trim, 2.4, "xXZYy")
        if floors:
            w.facade(sd.at(0, 3.2), sd.a, ln, 3.2 * floors, style, wall, tile, t, 3.2, 3.2, seed + .31, step=(3.2, 3.2)); nb = max(1, int(round(ln / 3.2))); bay = ln / nb; taken = set()
            if fire and style == "brick" and floors >= 2 and ln > 8 and B_.random() < .75: k = int(B_.integers(0, nb)); taken |= {(k, f) for f in range(5)}; escape(sd.at((k + .5) * bay, 0), sd.a, sd.out, floors)
            for f in range(floors):
                for i in range(nb):
                    if (i, f) in taken: continue
                    q = B_.random(); y = 3.2 + f * 3.2; u_ = (i + .5) * bay
                    if style == "plaster" and q < .20: balcony(sd, u_, y + .30, 2.2)
                    elif style != "office" and q > .90: aircon(sd, u_ + B_.uniform(-.2, .2), y + (.58 if style == "brick" else .02))
            if style == "office":
                for i in range(0, nb + 1): sd.box(np.clip(i * bay - .14, 0, ln - .28), 3.2, 0, .28, 3.2 * floors, .20, wall, t * .95, tile, "xXZ")
            elif style == "brick":
                for i in range(int(ln / 1.6)): sd.box(i * 1.6 + .7, top - .52, 0, .17, .36, .30, "concrete", trim * .9, 2, "xXZy")
        for y, h, q in ((3.2 - .06, .30, .20), (top - base - .16, .34, .46)): sd.box(-q, y, 0, ln + 2 * q, h, q, "concrete", trim, 3, "ZYy")
        sd.box(0, top - base + .18, -.30, ln, PAR, .32, wall, t * .9, tile, "ZzY"); sd.box(-.06, top - base + .18 + PAR, -.36, ln + .12, .10, .46, "concrete", trim, 3, "zZYy")
        if ln > 9: pipe(sd.at(ln - .45, 0, .12), top - base)
        dress(sd, ln, floors, style, sh, top - base)
    if style != "office":
        for cx_, cz_ in ((x0, z0), (x1, z0), (x0, z1), (x1, z1)): w.box((cx_, base + 3.2, cz_), (.56, 3.2 * floors - .16, .56), "concrete" if style == "plaster" else wall, trim if style == "plaster" else t * .82, tile, collide=False, faces="xXzZ", step=(6.4, 6.4))
    w.quad((x0, top, z1), (W, 0, 0), (0, 0, -D), "asphalt", (.75, .73, .72), 4, step=(6.4, 6.4)); w.collide((mx, base, mz), (W, top - base, D))
    if roofstuff:
        for _ in range(int(W * D / 70)):
            px, pz = R.uniform(x0 + 1.5, x1 - 1.5), R.uniform(z0 + 1.5, z1 - 1.5); q = R.random()
            if q < .35: bw, bh, bd = R.uniform(1.2, 2.4), R.uniform(.8, 1.6), R.uniform(1.2, 2.4); w.box((px, top + .2, pz), (bw, bh, bd), "container", (.55, .56, .56), 2, collide=False); w.box((px, top + .2 + bh, pz), (bw * .6, .12, bd * .6), "rust", (.2, .2, .2), 1, collide=False); [w.box((px + a_ * bw * .4, top, pz), (.1, .2, bd), "rust", (.3, .3, .3), 1, collide=False, faces="xXzZ") for a_ in (-1, 1)]
            elif q < .55: hh = R.uniform(1, 2.2); w.box((px, top, pz), (.62, hh, .62), "brick2", (1, 1, 1), 2, collide=False); w.box((px, top + hh, pz), (.78, .10, .78), "concrete", trim, 2, collide=False); [w.box((px + a_ * .15, top + hh + .1, pz), (.16, .32, .16), "rust", (.6, .4, .3), 1, collide=False) for a_ in (-1, 1)]
            elif q < .66 and W > 9: tank(px, top, pz)
            elif q < .78: w.box((px, top, pz), (.05, R.uniform(3, 6), .05), "rust", (.3, .3, .3), 2, collide=False, faces="xXzZ"); w.box((px, top + 2.6, pz), (1.3, .04, .04), "rust", (.3, .3, .3), 2, collide=False); w.box((px, top + 2.2, pz), (.9, .04, .04), "rust", (.3, .3, .3), 2, collide=False)
        if W > 7 and D > 7: qx, qz = x0 + W * R.uniform(.3, .7), z0 + D * R.uniform(.3, .7); w.box((qx, top, qz), (3.0, 2.5, 2.6), wall, t * .9, tile, collide=False); w.box((qx, top + 2.5, qz), (3.4, .14, 3.0), "concrete", trim, 2, collide=False); w.quad((qx - .5, top, qz + 1.32), (1.0, 0, 0), (0, 2.1, 0), "metal", (.55, .5, .42), 1.6, step=(9, 9))
    if roofstuff and shops and floors >= 2 and W > 9 and B_.random() < .5:
        s = shops[int(B_.integers(len(shops)))]; sd = sides[s]
        if sd.ln > 8:
            u, k, H_ = sd.ln / 2 + B_.uniform(-1, 1), int(B_.integers(0, 4)), top - base + .95; bw, bh = 6.4, 3.2
            sd.box(u - bw / 2 - .1, H_ + .9, -.75, bw + .2, bh + .2, .16, "rust", (.22, .21, .20), 2, "xXzYy"); w.quad(sd.at(u - bw / 2, H_ + 1.0, -.57), sd.a * bw, (0, bh, 0), "signs1", (.55, 1, 1), step=(3.3, 3.3), **uvr((k % 2) * 512, 512 + (k // 2) * 256, 512, 256))
            for q in (-2.6, -.9, .9, 2.6): sd.box(u + q - .05, H_ - .75, -.8, .10, bh + 2.6, .10, "rust", (.24, .22, .20), 2, "xXzZ"); sd.box(u + q - .04, H_ - .75, -2.2, .08, .08, 1.5, "rust", (.24, .22, .20), 2, "xXYy")
            w.light(sd.at(u, H_ + 1.0, 1.0), (1, .92, .78), 90, .3); MIRROR.append([*sd.at(u, H_ + 2, 0), .6, .55, .45])
    BUILT.append((x0, z0, x1, z1, top, style, sides, shops, seed)); return (x0, z0, x1, z1, top)
BUILT = []                                               # things that glow and should show in puddles: x y z r g b
def far_tower(x, z, ww, hh, dd, yaw, st, t):
    Rm = rot_y(yaw); T = lambda a, b, c: np.array([x, 0, z]) + Rm @ np.array([a, b, c]); mat, tile = MATS[st][0]; sd_ = float(B_.random())
    for o, a, ln in ((T(-ww / 2, -3, dd / 2), Rm @ np.array([1, 0, 0]), ww), (T(ww / 2, -3, dd / 2), Rm @ np.array([0, 0, -1]), dd), (T(ww / 2, -3, -dd / 2), Rm @ np.array([-1, 0, 0]), ww), (T(-ww / 2, -3, -dd / 2), Rm @ np.array([0, 0, 1]), dd)):
        w.facade(o, a, ln, hh, st if st != "plaster" else "brick", mat, tile, t, 3.6, 3.6, sd_, kind="far", step=(400, 400))
    c = T(0, hh - 3, 0); w.box((c[0], c[1], c[2]), (ww + .8, .9, dd + .8), "concrete", np.array(t) * .8, 3, yaw=yaw, collide=False, step=(400, 400), kind="far")
    if B_.random() < .5: c = T(ww * .2, hh - 2.1, 0); w.box((c[0], c[1], c[2]), (ww * .3, 3.2, dd * .4), "concrete", np.array(t) * .7, 3, yaw=yaw, collide=False, step=(400, 400), kind="far")
def wallbox(c, sz, style, tint, tile=2.2, storey=3.2, faces="xXzZ", mat="brick2", kind="solid"):
    """A thin free-standing wall with windows on both of its big sides."""
    ln, dp = max(sz[0], sz[2]), min(sz[0], sz[2]); along = sz[0] >= sz[2]; x, y, z = c; q = ln / 2; e = dp / 2; sd_ = float(B_.random()); st = max(2.6, sz[1] / max(1, round(sz[1] / storey)))
    if along: w.facade((x - q, y, z + e), (1, 0, 0), ln, sz[1], style, mat, tile, tint, 3.2, st, sd_); w.facade((x + q, y, z - e), (-1, 0, 0), ln, sz[1], style, mat, tile, tint, 3.2, st, sd_)
    else: w.facade((x + e, y, z + q), (0, 0, -1), ln, sz[1], style, mat, tile, tint, 3.2, st, sd_); w.facade((x - e, y, z - q), (0, 0, 1), ln, sz[1], style, mat, tile, tint, 3.2, st, sd_)
    w.box(c, sz, mat, tint, tile, collide=False, faces="xXYy" if along else "zZYy")
_pipe = Kit(); _pipe.cyl((0, 0, 0), (0, 1, 0), .06, .06, "rust", (.42, .38, .35), 2, 6, False); _pipe = _pipe.done()
def pipe(at, h): w.mesh(_pipe, at, 0, (1, h, 1))

def tank(x, y, z):
    k = Kit(); [k.box((a * .9, 0, b * .9), (.14, 2.2, .14), "rust", (.4, .36, .33), 2) for a in (-1, 1) for b in (-1, 1)]; k.cyl((0, 2.2, 0), (0, 4.6, 0), 1.35, 1.3, "dirt", (1.5, 1.1, .8), 2, 12); k.cyl((0, 4.6, 0), (0, 5.4, 0), 1.45, .1, "rust", (.45, .4, .38), 2, 12); w.mesh(k.done(), (x, y, z), R.uniform(0, 6))

_esc = {}
def escape(o, a, out, floors):
    """Fire escape: landings with railings and slanted ladders."""
    n = min(floors, 4)
    if n not in _esc:
        k = Kit(); c = (.20, .19, .19)
        for i in range(n):
            y = 3.35 + i * 3.2; k.box((0, y, .65), (3.4, .08, 1.2), "rust", c, 2)
            for z, ww in ((1.22, 3.4),): k.box((0, y + .95, z), (ww, .05, .05), "rust", c, 2); k.box((0, y + .5, z), (ww, .04, .04), "rust", c, 2)
            for x in (-1.68, -.56, .56, 1.68): k.box((x, y, 1.22), (.05, 1.0, .05), "rust", c, 2, faces="xXzZ")
            for x in (-1.68, 1.68): k.box((x, y + .95, .62), (.05, .05, 1.2), "rust", c, 2)
            if i < n - 1:
                s = 1 if i % 2 else -1
                for dz in (.45, .95): k.cyl((-s * 1.1, y + .08, dz), (s * 1.1, y + 3.2, dz), .035, .035, "rust", c, 2, 4, False)
                for t in np.linspace(.08, .92, 8): k.box((-s * 1.1 + s * 2.2 * t, y + .08 + 3.12 * t, .7), (.22, .03, .52), "rust", c, 2, faces="Yy")
        k.box((1.2, .6, .7), (.05, 2.8, .05), "rust", c, 2); k.box((1.6, .6, .7), (.05, 2.8, .05), "rust", c, 2); _esc[n] = k.done()
    w.mesh(_esc[n], o + out * .02, math.atan2(out[0], out[2]))

def rubble(x, z, r, h=.9, tint=(1, 1, 1)):
    """A climbable heap of broken masonry."""
    y0 = gy(x, z); seg = 11; a = np.arange(seg) / seg * 2 * np.pi; rr = r * R.uniform(.75, 1.15, seg); r2 = rr * R.uniform(.35, .55, seg); ring = np.stack([np.cos(a) * rr, np.full(seg, -.08), np.sin(a) * rr], 1); mid = np.stack([np.cos(a) * r2, h * R.uniform(.6, .95, seg), np.sin(a) * r2], 1); pos = np.concatenate([[[0, h, 0]], mid, ring]); i = np.arange(seg); j = (i + 1) % seg; f = np.concatenate([np.stack([np.zeros(seg, int), 1 + j, 1 + i], 1), np.stack([1 + i, 1 + j, 1 + seg + j], 1), np.stack([1 + i, 1 + seg + j, 1 + seg + i], 1)]); N_ = nrm_verts(pos, f)
    w.add(pos + [x, y0, z], N_, np.tile([1, 0, 0, 1], (len(pos), 1)), pos[:, [0, 2]] / 2.4, f, "dirt", (1.5, 1.35, 1.2), "solid")
    for _ in range(int(6 + r * 5)):
        q, b = R.uniform(0, 6.28), R.uniform(0, 1.05) ** .7 * r; s = R.uniform(.18, .62); w.box((x + math.cos(q) * b, y0 + max(0, h * (1 - b / r)) * .9 - .1, z + math.sin(q) * b), (s * R.uniform(.8, 2.2), s * .6, s * R.uniform(.7, 1.3)), ["concrete", "brick", "concrete"][R.integers(3)], np.array([.8, .78, .75]) * tint, 2, yaw=R.uniform(0, 6), pitch=R.uniform(-.5, .5), roll=R.uniform(-.5, .5), collide=False)
    for s, t in ((1.0, .35), (.62, .8)): 
        gx_, gz_ = np.meshgrid(np.arange(-int(r) - 1, int(r) + 2), np.arange(-int(r) - 1, int(r) + 2)); m = np.hypot(gx_, gz_) < r * s
        for ax, az in zip(gx_[m], gz_[m]):
            ii, jj = int(x + ax + HALF), int(z + az + HALF)
            if 0 <= ii < 512 and 0 <= jj < 512: w.H[jj, ii] = max(w.H[jj, ii], y0 + h * t)
    HEAPS.append((x, y0, z, r, h))

def nrm_verts(p, f):
    n = np.zeros_like(p); fn = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]); [np.add.at(n, f[:, k], fn) for k in range(3)]; return n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-9)
HEAPS, RAMPS = [], []

def ramp(x, z, wid, ln, h, yaw=0.0, layer="metal", y0=0.0, tint=(.9, .9, .85)):
    """Slope rising towards local -z. (x, z) is the middle of its footprint."""
    Rm = rot_y(yaw); c = np.array([x, y0, z]); T = lambda a, b, d_: c + Rm @ np.array([a, b, d_]); a = wid / 2; b = ln / 2
    w.quad(T(-a, .02, b), Rm @ np.array([wid, 0, 0]), Rm @ np.array([0, h, -ln]), layer, tint, 2.4)
    for s in (-1, 1):
        p = np.array([T(s * a, 0, b), T(s * a, 0, -b), T(s * a, h, -b)]); n = Rm @ np.array([s, 0, 0]); f = np.array([(0, 1, 2)]) if s > 0 else np.array([(0, 2, 1)]); w.add(p, np.tile(n, (3, 1)), np.tile(np.append(Rm @ np.array([0, 0, -s]), 1), (3, 1)), np.array([[0, 0], [ln / 2.4, 0], [ln / 2.4, -h / 2.4]]), f, "concrete", (.6, .6, .6))
    w.quad(T(a, 0, -b), Rm @ np.array([-wid, 0, 0]), (0, h, 0), "concrete", (.6, .6, .6), 2.4); RAMPS.append([T(-a, 0, b), T(a, 0, b), T(-a, 0, -b), T(a, 0, -b), T(-a, h, -b), T(a, h, -b)])
    r = math.hypot(wid, ln) / 2 + 1; xs = np.arange(math.floor(x - r), math.ceil(x + r)) + .5; zs = np.arange(math.floor(z - r), math.ceil(z + r)) + .5; X, Z = np.meshgrid(xs, zs); lx_ = (X - x) * math.cos(yaw) - (Z - z) * math.sin(yaw); lz_ = (X - x) * math.sin(yaw) + (Z - z) * math.cos(yaw); m = (np.abs(lx_) <= a) & (np.abs(lz_) <= b)
    for X_, Z_, q in zip(X[m], Z[m], lz_[m]): j, i = int(Z_ + HALF), int(X_ + HALF); w.H[j, i] = max(w.H[j, i], y0 + h * (b - q) / ln)

def lamp(x, z, yaw=0.0, on=True, col=(1, .62, .30), e=260):
    put("lamp", x, z, yaw, 1.45, col=(.35, 5.4, .35), stamp=False)
    if on: y = gy(x, z) + 5.2; w.light((x, y, z), col, e, .25); w.lamps.append([x, y, z, *col])

def fire(x, z, barrel=True, e=170, y=None):
    y0 = gy(x, z) if y is None else y
    if barrel: put("barrel", x, z, R.uniform(0, 6), 1.05, y0, (.35, .30, .28))
    w.light((x, y0 + (1.5 if barrel else .8), z), (1, .42, .12), e, .3); w.fires.append([x, y0 + (.95 if barrel else .1), z, .8 if barrel else 1.7])

def glow(x, y, z, col=(.62, .20, 1.0), e=200): w.light((x, y, z), col, e, .4); w.glows.append([x, y, z, *col])

def hive(kind, x, z, s=1.0, lit=True):
    m = H[kind]; put(m, x, z, R.uniform(0, 6.28), s, gy(x, z) - .15 * s, col={"spire": (2.0 * s, 6 * s, 2.0 * s), "pods": (2.2 * s, 1.3 * s, 2.2 * s), "egg": (1.5 * s, 2.1 * s, 1.5 * s)}.get(kind)); disc(x, z, 4.2 * s, 3, 1.6, 2.0)
    if lit: glow(x, gy(x, z) + 1.6 * s, z + 1.6 * s, e=130 * s)

def cars(x, z, yaw, i=None): put(CARS[R.integers(len(CARS)) if i is None else i], x, z, yaw + R.uniform(-.12, .12), 1.0, col=(1.8, 1.45, 4.4))

def fence(x0, z0, x1, z1, h=2.6, solid=True):
    a, b = np.array([x0, 0, z0], float), np.array([x1, 0, z1], float); ln = np.linalg.norm(b - a); u = (b - a) / ln; n = max(1, int(round(ln / 3))); yaw = math.atan2(-(u[2]), u[0])
    for i in range(n + 1): p = a + u * ln * i / n; w.box((p[0], gy(p[0], p[2]) - .1, p[2]), (.08, h + .25, .08), "rust", (.45, .45, .45), 2, collide=False, faces="xXzZ")
    y = gy(*(a[[0, 2]] + b[[0, 2]]) / 2) if False else gy((x0 + x1) / 2, (z0 + z1) / 2); w.quad(a + [0, y, 0], b - a, (0, h, 0), 0, (.8, .8, .8), uv0=(0, 0), uv1=(ln / 2, -h / 2), step=(6, 9), kind="wire")
    if solid: w.collide(((x0 + x1) / 2, y, (z0 + z1) / 2), (ln, h, .12), yaw)

def jersey(x0, z0, x1, z1, n=None, name="barrier"):
    """A line of concrete road barriers."""
    ln = math.hypot(x1 - x0, z1 - z0); n = n or max(1, int(ln / 1.75)); yaw = math.atan2(-(z1 - z0), x1 - x0)
    for i in range(n): t = (i + .5) / n; put(name, x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, yaw + R.uniform(-.06, .06), 1.12, col=(1.75, .95, .66))

def bags(x, z, yaw): put(SAND, x, z, yaw, 1.25, col=(3.5, .75, .65))


# ==================================================================== THE YARD (safe zone, 52 x 52 m)
Y = 26; rect(-Y, -Y, Y, Y, 1, .3, .4, .55); rect(-58, -58, 58, 58, 0, 1)
G0 = 5.0                                                                  # half gate width
wt = (.86, .86, .88)
for sx, sz in ((0, -1), (0, 1), (-1, 0), (1, 0)):
    for s in (-1, 1):
        ln = Y - G0; m = s * (G0 + ln / 2)
        c, sz_ = ((m, 0, sz * Y), (ln, 4.6, .8)) if sz else ((sx * Y, 0, m), (.8, 4.6, ln))
        w.box(c, sz_, "precast", wt, 3.0); w.box((c[0], 4.6, c[2]), (sz_[0] + .25, .28, sz_[2] + .25), "concrete", (.7, .7, .7), 3, collide=False)
        n = int(ln // 4)
        for i in range(n):                                                # buttresses and hazard bands
            q = s * (G0 + 2 + i * 4.0); o = .62; b = ((q, 0, sz * (Y + o)), (.7, 3.6, .6)) if sz else ((sx * (Y + o), 0, q), (.6, 3.6, .7)); w.box(b[0], b[1], "concrete", (.66, .66, .66), 3, collide=False)
        # gate posts with shield emitters
        g = (s * (G0 + .7), sz * Y) if sz else (sx * Y, s * (G0 + .7)); w.box((g[0], 0, g[1]), (1.9, 6.2, 1.9), "metal", (.62, .64, .68), 1.6, top="concrete"); w.box((g[0], 1.0, g[1]), (2.0, .5, 2.0), "marks", (1, 1, 1), 2.2, collide=False, uvo=.02, faces=""); w.box((g[0], 6.2, g[1]), (.8, .9, .8), "hull", (1.6, 1.6, 1.7), 2.0, collide=False); w.light((g[0] * (1 - .10 * abs(sx)), 6.8, g[1] * (1 - .10 * abs(sz))), (.25, .75, 1.0), 240, .3); w.glows.append([g[0], 6.7, g[1], .25, .75, 1.0])
    yaw = 0 if sz else math.pi / 2; w.mark("gate", (sx * Y, 0, sz * Y)); mark(sx * (Y + 2.6), sz * (Y + 2.6), 9.6, 1.6, yaw, "hazard"); mark(sx * (Y - 2.6), sz * (Y - 2.6), 9.6, 1.6, yaw, "hazard")
for sx in (-1, 1):
    for sz in (-1, 1):                                                    # corner towers
        x, z = sx * (Y - 1.4), sz * (Y - 1.4)
        w.box((x, 0, z), (3.6, 6.4, 3.6), "precast", wt, 3.0); w.box((x, 6.4, z), (4.8, .3, 4.8), "metal", (.7, .7, .7), 1.6, collide=False)
        for a in (-1, 1): w.box((x + a * 2.3, 6.7, z), (.12, 1.0, 4.8), "rust", (.45, .47, .5), 2, collide=False); w.box((x, 6.7, z + a * 2.3), (4.8, 1.0, .12), "rust", (.45, .47, .5), 2, collide=False)
        for a in (-1, 1):
            for b in (-1, 1): w.box((x + a * 2.2, 7.7, z + b * 2.2), (.12, 1.7, .12), "rust", (.4, .4, .4), 2, collide=False)
        w.box((x, 9.4, z), (5.4, .2, 5.4), "rustiron", (.8, .8, .8), 2.4, collide=False); w.light((x - sx * 3.0, 6.0, z - sz * 3.0), (.92, .96, 1.0), 620, .4); w.lamps.append([x - sx * 2.2, 6.9, z - sz * 2.2, .9, .95, 1.0]); w.light((x + sx * 5, 7.6, z + sz * 5), (.92, .96, 1.0), 420, .5)
# armoury: open containers around a workbench
put(OPEN, -17.5, -9.5, HALF_LANE, col=(2.44, 2.6, 6.06)); put(OPEN, -17.5, -15.2, HALF_LANE, col=(2.44, 2.6, 6.06)); put(CONT[2], -17.5, -9.5, HALF_LANE, y=2.62, col=(2.44, 2.6, 6.06)); w.box((-12.6, 0, -12.4), (1.1, .95, 5.2), "metal", (.6, .6, .55), 1.6); w.light((-13.8, 2.3, -12.4), (1, .82, .55), 90, .2); w.mark("armory", (-10.8, 0, -12.4))
[put("rack", -15.4 + .0, z, HALF_LANE) for z in (-6.9, -17.6)]; [put("crate", x, z, y_, 1.1) for x, z, y_ in ((-11.6, -17.4, .2), (-10.1, -18.2, 1.2), (-11.3, -7.2, .1))]; put("ammo", -12.6, -11.2, .4, 1.6, .95, col=None); put("toolbox", -12.5, -13.6, .9, 1.3, .95, col=None); put("ammo", -12.7, -12.3, 1.1, 1.6, .95, col=None)
# gear bay: tent with lockers
put(TENT, 16.5, -12.5, HALF_LANE, col=(5, 2.4, 8)); w.mark("gear", (10.6, 0, -12.5)); [put("utility", 11.6, -12.5 + s * 3.4, -HALF_LANE) for s in (-1, 1)]; w.light((11.6, 2.4, -12.5), (.5, .85, 1), 90, .2); [put("pcrate", 22.7, -12.6 + 1.2 * i, .3 * i, 1.5) for i in range(3)]; put("crate", 22.4, -16.2, .4, 1.2)
# med / training bay
put(TENTW, -16.5, 13, HALF_LANE, col=(6, 2.6, 10)); w.mark("skills", (-9.6, 0, 13)); w.light((-10.6, 2.4, 13), (.55, 1, .7), 90, .2); [put("planter", -10.8, 13 + s * 3.8, HALF_LANE, 1.2) for s in (-1, 1)]; put("bench", -10.6, 17.6, .3, 1.1); C_.uniform(.85, 1.1)
# command console and shield generator in the middle
w.box((0, 0, 0), (9, .35, 9), "concrete", (.8, .8, .82), 3, top="metal", top_tint=(.75, .75, .75), top_size=1.6); [ramp(sx * 5.4 * (1 if sx else 0), sz * 5.4, 3.2, 1.8, .35, math.pi * (sz > 0) * 0 + (0 if sz > 0 else math.pi if sz < 0 else HALF_LANE if sx > 0 else -HALF_LANE), "metal") for sx, sz in ((0, 1), (0, -1), (1, 0), (-1, 0))]
k = Kit(); k.cyl((0, 0, 0), (0, .6, 0), 1.9, 1.6, "metal", (.55, .56, .6), 1.6, 16); k.cyl((0, .6, 0), (0, 4.6, 0), .55, .42, "hull", (1.7, 1.7, 1.9), 2.2, 12); k.cyl((0, 4.6, 0), (0, 5.2, 0), 1.0, .7, "metal", (.6, .62, .66), 1.6, 14)
for i in range(4): a = i * math.pi / 2 + .785; k.box((math.cos(a) * 1.25, .3, math.sin(a) * 1.25), (.35, 2.4, .35), "metal", (.42, .43, .46), 1.6, yaw=-a); k.cyl((math.cos(a) * 1.2, 2.6, math.sin(a) * 1.2), (math.cos(a) * .4, 4.3, math.sin(a) * .4), .09, .07, "rust", (.5, .5, .5), 1, 6, False)
w.mesh(k.done(), (0, .35, 0)); w.collide((0, .35, 0), (3.2, 5, 3.2)); w.mark("core", (0, 5.6, 0)); w.light((0, 6.4, 0), (.25, .75, 1), 420, .5); w.light((0, 1.6, 3.2), (.25, .75, 1), 60, .3); w.mark("console", (0, .35, 3.5))
w.box((0, .35, 2.9), (1.8, .95, .7), "metal", (.5, .52, .56), 1.6, top="hull", top_tint=(1.6, 1.6, 1.8), top_size=2)
# yard dressing
[C_.uniform(.85, 1.1) for _ in range(2)]; mark(9.5, 12.5, 7.5, 7.5, .0, "pad");
# room for what the player builds (Tools/build_base.py): a painted outline for each plot
for x, z, a, b in ((14.6, -21.2, 12.4, 5.4), (-16.6, 20.6, 9.4, 5.8), (19.2, 13.6, 8.6, 10.6), (-19.6, 7.2, 4.6, 4.2)):
    [mark(x, z + s * b / 2, .16, a, HALF_LANE) for s in (-1, 1)]; [mark(x + s * a / 2, z, .16, b, 0) for s in (-1, 1)]
[put("barrel", 21.5 + .1 * i, 2.8 + i * .75, i, 1.0) for i in range(3)];  [bags(x, z, y_) for x, z, y_ in ((-7.6, -21.8, 0), (7.6, -21.8, 0), (-7.6, 22.2, 0), (7.4, 21.6, 0), (-22, -5.4, HALF_LANE), (22, -5.2, HALF_LANE))]
for a, b in ((-9, -9), (9, -9), (-9, 6), (9, 3)): lamp(a, b, R.uniform(0, 6), True, (1, .74, .46), 230)
w.mark("start", (0, .4, 9))

# ---- killing ground round the Yard, ring road
for s in (-1, 1):
    for q in (18, 34):
        jersey(s * q - 4, -37 - (q == 34) * 3, s * q + 4, -37 - (q == 34) * 3); jersey(s * q - 4, 37 + (q == 34) * 3, s * q + 4, 37 + (q == 34) * 3); jersey(-37 - (q == 34) * 3, s * q - 4, -37 - (q == 34) * 3, s * q + 4); jersey(37 + (q == 34) * 3, s * q - 4, 37 + (q == 34) * 3, s * q + 4)
for x, z, y_ in ((-31, -31, .8), (33, -30, 2.2), (-30, 33, 4), (32, 31, 5.4), (14, -46, 1.7), (-20, 47, 1.4), (47, 20, .1), (-48, -18, .2), (44, -42, .9), (-42, 44, 2.4)): cars(x, z, y_)
for x, z in ((-44, -44), (44, -44), (-44, 44), (44, 44), (0, -44), (0, 44), (-44, 0), (44, 0)): lamp(x + (8.6 if x == 0 else 0), z + (8.6 if z == 0 else 0), 0, R.random() < .8)
fire(-34, -22); fire(35, 23); fire(-24, 38); fire(27, -39); rubble(-38, 26, 2.6); rubble(39, -14, 2.4)
AVE = 5.0                                                                  # half roadway
for s in (-1, 1):
    for q in np.arange(60, 246, 9.0):
        mark(0, s * q, .16 * 2, 4.0); mark(s * q, 0, .16 * 2, 4.0, HALF_LANE) if s > 0 or q < 108 else None
    for q in (47, 57): mark(0, s * q, 9.4, 3.0, 0, "zebra"); mark(s * q, 0, 9.4, 3.0, HALF_LANE, "zebra")
for s in (-1, 1): [mark(s * 52, q, .28, 4.0) for q in range(-44, 50, 9)]; [mark(q, s * 52, .28, 4.0, HALF_LANE) for q in range(-44, 50, 9)]

# ==================================================================== NORTH: downtown
XS = [(-158, -106), (-94, -58), (-46, -9), (9, 46), (58, 94), (106, 158)]; ZS = [(-98, -60), (-144, -110), (-190, -156), (-240, -202)]
sty = ["brick", "plaster", "office"]; SPECIAL = {(2, 1): "plaza", (3, 1): "plaza", (5, 1): "site", (4, 2): "parking", (1, 0): "ruin", (3, 3): "ruin", (0, 2): "lot"}

def block(x0, z0, x1, z1, style=None, tall=(2, 6)):
    """Buildings round the edge of a block with alleys between."""
    slab(x0, z0, x1, z1); m = 2.4; X0, X1, Z0, Z1 = x0 + m, x1 - m, z0 + m, z1 - m; W, D = X1 - X0, Z1 - Z0; al = 4.4
    if W > 42: cut = [X0, X0 + W * R.uniform(.28, .36), X0 + W * R.uniform(.62, .70), X1]
    elif W > 27: cut = [X0, X0 + W * R.uniform(.42, .58), X1]
    else: cut = [X0, X1]
    deep = D > 27 and R.random() < .75
    for i in range(len(cut) - 1):
        a, b = cut[i] + (al / 2 if i else 0), cut[i + 1] - (al / 2 if i < len(cut) - 2 else 0); st = style or sty[R.choice(3, p=[.45, .33, .22])]
        if deep and R.random() < .8:
            c = Z0 + D * R.uniform(.42, .58); building(a, Z0, b, c - al / 2, int(R.integers(*tall)), st, "z" + ("x" if i == 0 else "") + ("X" if i == len(cut) - 2 else "")); st2 = style or sty[R.choice(3, p=[.45, .33, .22])]; building(a, c + al / 2, b, Z1, int(R.integers(*tall)), st2, "Z" + ("x" if i == 0 else "") + ("X" if i == len(cut) - 2 else ""))
            for _ in range(2): put(["trashcan", "trashbag", "cardboard", "tyre", "pcrate"][R.integers(5)], R.uniform(a, b), c + R.uniform(-1.4, 1.4), R.uniform(0, 6), 1.2, col=None)
        else: building(a, Z0, b, Z1, int(R.integers(*tall)), st, "zZ" + ("x" if i == 0 else "") + ("X" if i == len(cut) - 2 else ""))
    for i in range(1, len(cut) - 1):
        z = R.uniform(Z0 + 4, Z1 - 4); put("trashcan", cut[i] + R.uniform(-.9, .9), z, R.uniform(0, 6), 1.25); put("trashbag", cut[i] + .8, z + 1.8, 1, 1.3, col=None); 
        if R.random() < .5: w.light((cut[i], 3.4, z), (1, .66, .34) if R.random() < .6 else (.5, .8, 1), 60, .15)
        w.mark("spawn", (cut[i], .1, (Z0 + Z1) / 2))
    for q in np.arange(x0 + 8, x1 - 6, 17): lamp(q, z1 - 1.0, 0, R.random() < .80); lamp(q + 8, z0 + 1.0, math.pi, R.random() < .72)
    for _ in range(3): n = ["hydrant", "bench", "trashcan", "utility", "planter"][R.integers(5)]; e = R.integers(4); q = R.uniform(.15, .85); put(n, *((x0 + (x1 - x0) * q, (z0 + .8 if e == 0 else z1 - .8)) if e < 2 else ((x0 + .8 if e == 2 else x1 - .8), z0 + (z1 - z0) * q)), HALF_LANE * R.integers(4), 1.05, .1)

for i, (x0, x1) in enumerate(XS):
    for j, (z0, z1) in enumerate(ZS):
        kind = SPECIAL.get((i, j))
        if kind is None: block(x0, z0, x1, z1, tall=(2, 5) if j == 0 else (3, 8))
        elif kind == "ruin":
            slab(x0, z0, x1, z1); building(x0 + 2.4, z0 + 2.4, x0 + 16, z1 - 3, 4, "brick", "zZx"); building(x1 - 15, z0 + 3, x1 - 2.4, z0 + 18, 3, "plaster", "zX"); mx = (x0 + x1) / 2
            for a, b, ww, dd, hh in ((mx + 1, z1 - 4, 9, .5, 3.6), (mx + 5.5, z1 - 9, .5, 10, 2.8), (mx - 1, z0 + 5, .5, 7, 4.4), (mx + 2, z0 + 3, 6, .5, 2.2)): w.box((a, .1, b), (ww, hh, dd), "brick2" if R.random() < .5 else "brick", (.9, .85, .8), 2.2)
            for _ in range(5): rubble(R.uniform(mx - 4, x1 - 5), R.uniform(z0 + 19, z1 - 6), R.uniform(1.8, 3.4), R.uniform(.7, 1.5))
            fire(mx + 2, (z0 + z1) / 2 + 3, False, 260); hive("pods", mx - 1, z1 - 12, 1.1); w.mark("spawn", (mx, .3, (z0 + z1) / 2))
        elif kind == "parking":                                            # two solid tiers you can drive up
            slab(x0, z0, x1, z1, "concrete"); mx, mz = (x0 + x1) / 2, (z0 + z1) / 2; w.box((mx, 0, mz + 2), (30, 3.2, 24), "concrete", (.78, .78, .78), 3, top="concrete"); w.box((mx - 5, 3.2, mz + 5), (18, 3.0, 16), "concrete", (.74, .74, .74), 3)
            for s in (-1, 1): w.box((mx + s * 14.8, 3.2, mz + 2), (.3, .9, 24), "concrete", (.7, .7, .7), 3); w.box((mx - 5 + s * 8.8, 6.2, mz + 5), (.3, .9, 16), "concrete", (.7, .7, .7), 3)
            for zz in (mz + 6, mz + 13.9): w.box((mx + 8.6, .6, zz), (8, 1.2, .3), "marks", (1, 1, 1), 2.2, collide=False, faces="")
            ramp(mx - 19 + 1.5, mz + 2, 5.2, 14, 3.2, math.pi, "concrete", 0, (.8, .8, .8)); w.box((mx - 17.5, 0, mz + 11), (5.2, 3.2, 4.2), "concrete", (.78, .78, .78), 3); ramp(mx + 8.3, mz + 1, 4.6, 11, 3.0, 0, "concrete", 3.2, (.8, .8, .8)); w.box((mx + 8.3, 3.2, mz - 6.5), (4.6, 3.0, 4.0), "concrete", (.74, .74, .74), 3); w.box((mx + 3.8, 3.2, mz - 6.5), (4.6, 3.0, 4.0), "concrete", (.74, .74, .74), 3); w.box((mx + 1.5, 3.2, mz - 4.5), (5, 3.0, 5), "concrete", (.74, .74, .74), 3)
            for a, b, y_ in ((-11, -6, 0), (-7.5, -6, .1), (11.6, 9, 0), (11.6, 5, 3.1)): put(CARS[R.integers(7)], mx + a, mz + b, y_, 1, 3.2, col=(1.8, 1.45, 4.4))
            put(CARS[1], mx - 8, mz + 6, 1.2, 1, 6.2, col=(1.8, 1.45, 4.4)); lamp(mx + 13, z1 - 1); w.light((mx - 5, 9.5, mz + 5), (1, .8, .55), 260, .3); w.mark("perch", (mx - 5, 6.3, mz + 5)); w.mark("spawn", (x1 - 2, .1, z0 + 2))
        elif kind == "site":                                               # half-built tower: relay 5
            rect(x0, z0, x1, z1, 2, 1.5, 2.0); mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
            for a in range(5):
                for b in range(3):
                    hh = 11.4 if 0 < a < 4 or b == 1 else 7.6; w.box((mx - 18 + a * 9, 0, mz - 11 + b * 11), (.7, hh, .7), "concrete", (.72, .71, .7), 3)
            for f in range(1, 4): w.box((mx + (1.5 if f > 2 else 0), f * 3.8 - .35, mz), (37 - (f > 2) * 9, .35, 23.4), "concrete", (.66, .65, .64), 3, collide=False, step=(5, 5)) if f > 1 else [w.box((mx + s * 13.5, 3.45, mz), (10, .35, 23.4), "concrete", (.66, .65, .64), 3, collide=False, step=(5, 5)) for s in (-1, 1)]
            fence(x0 + 1, z0 + 1, x0 + 1, z1 - 12); fence(x1 - 1, z0 + 1, x1 - 1, z1 - 1); [put(PAL, mx + a, mz + b, a, 1, col=(1.2, .8, 1.2)) for a, b in ((-20, 13), (17, -13), (20, 12))]; put(CONT[3], x0 + 6, z0 + 6, .3, col=(2.44, 2.6, 6.06)); put(CONT[1], x1 - 6, z1 - 7, 1.5, col=(2.44, 2.6, 6.06)); [w.box((mx - 9 + i * .5, .0, mz + 15.4), (.12, .12, 6), "rust", (.5, .4, .3), 1, collide=False, yaw=HALF_LANE) for i in range(4)]
            k = Kit(); k.box((0, 0, 0), (1.6, 34, 1.6), "rust", (.62, .46, .12), 3); k.box((6, 32, 0), (34, 1.0, 1.0), "rust", (.62, .46, .12), 3); k.box((-9, 30.6, 0), (3, 2.2, 2), "concrete", (.6, .6, .6), 3); k.box((0, 32, 0), (2.2, 2.4, 2.2), "container", (.6, .45, .12), 3); k.cyl((18, 32, 0), (18, 14, 0), .05, .05, "rust", (.2, .2, .2), 1, 4, False); k.box((18, 11.6, 0), (3.2, 2.2, 1.4), "concrete", (.62, .6, .58), 3); w.mesh(k.done(), (x1 - 9, 0, z0 + 8), .7); w.collide((x1 - 9, 0, z0 + 8), (1.8, 8, 1.8)); w.mark("relay", (mx + 4.5, 0, mz + 5.5)); fire(mx - 16, mz + 13); fire(mx + 15, mz - 14); w.light((mx, 7.2, mz), (1, .86, .62), 200, .3)
        elif kind == "lot":
            rect(x0, z0, x1, z1, 0, 1); [cars(x0 + 6 + a * 5.2, z0 + 7 + b * 11, (b % 2) * math.pi) for a in range(8) for b in range(3) if R.random() < .55]; lamp((x0 + x1) / 2, (z0 + z1) / 2); hive("spire", x0 + 12, z1 - 9, 1.0); w.mark("spawn", (x0 + 14, 0, z1 - 14)); building(x1 - 14, z1 - 13, x1 - 2, z1 - 2, 2, "brick", "zxZX")
# plaza with the relay tower
x0, x1, z0, z1 = -46, 46, -144, -110; slab(x0, z0, x1, z1, "pavers", .10, 3.4, (1.05, 1.0, .95)); mz = (z0 + z1) / 2; w.mark("relay", (0, .1, mz)); rect(x0, z0, x1, z1, 1)
for s in (-1, 1):
    building(s * 41 - 4.8, z0 + 2, s * 41 + 4.8, z1 - 2, 5, "office", "xXzZ"); [put("planter", s * 14, mz + q, 0, 1.7, .1) for q in (-9, 9)]; [put("bench", s * 20, mz + q, HALF_LANE * s, 1.15, .1) for q in (-6, 0, 6)]; jersey(s * 10, mz - 12.5, s * 17, mz - 9); jersey(s * 10, mz + 12.5, s * 17, mz + 9); bags(s * 9, mz + 3.5, HALF_LANE + s * .3); bags(s * 9, mz - 3.5, HALF_LANE - s * .3); fire(s * 25, mz - 13); lamp(s * 27, mz + 12, 0, True)
    k = Kit(); k.cyl((0, 0, 0), (0, 1.0, 0), 2.6, 2.6, "concrete", (.8, .78, .74), 3, 20); k.cyl((0, 1.0, 0), (0, 3.4, 0), .8, .55, "concrete", (.85, .83, .78), 2, 12); k.box((0, 3.4, 0), (1.3, 1.8, 1.0), "concrete", (.7, .72, .66), 2); k.cyl((0, 5.1, 0), (.2, 6.8, .1), .42, .22, "concrete", (.7, .72, .66), 2, 8); w.mesh(k.done(), (s * 28.5, .1, mz - 1)); w.collide((s * 28.5, .1, mz - 1), (4.4, 1.0, 4.4)); w.collide((s * 28.5, 1.1, mz - 1), (1.3, 5, 1.3))
put(BUS, 12, -103.6, HALF_LANE + .18, col=(2.6, 2.9, 11.3)); hive("arch", -30, -150, 1.5, True); w.mark("spawn", (-30, 0, -150)); rubble(6, -150, 3.2, 1.3)
# streets: wrecks, barricades, lights in the roadway
for z in (-104, -150, -196):
    for x in np.arange(-150, 155, 21): 
        if R.random() < .55 and abs(x) > 9: cars(x + R.uniform(-4, 4), z + R.choice([-3.2, 3.2]), HALF_LANE + (R.random() < .3) * R.uniform(-.9, .9))
    [mark(q, z, .3, 4.0, HALF_LANE) for q in range(-156, 160, 9) if abs(q) > 9]
for x in (-100, -52, 52, 100):
    for z in np.arange(-234, -62, 23):
        if R.random() < .5: cars(x + R.choice([-3.2, 3.2]), z + R.uniform(-4, 4), (R.random() < .3) * R.uniform(-.9, .9))
    [mark(x, q, .3, 4.0) for q in range(-236, -60, 9)]
for z, i in ((-66, 0), (-88, 3), (-118 + 0, None), (-164, 4), (-182, 1), (-214, 5), (-230, 2)):
    if i is not None: cars(R.choice([-3, 3]), z, R.uniform(-.7, .7), i)
put(VANS[1], 3.4, -76, .5, col=(2, 2.2, 5.5)); jersey(-5, -98, 1.5, -99.5); jersey(-1.5, -170, 5, -171.5); put(TRUCK, -3.6, -205, .3, col=(2.4, 2.8, 6.8))
for x, z, kd, s in ((-52, -128, "pods", 1.3), (-101, -160, "spire", 1.2), (52, -206, "spire", 1.3), (99, -100, "pods", 1.2), (0, -238, "spire", 1.7), (-140, -150, "pods", 1.4), (-76, -196, "egg", 1.4), (74, -150, "egg", 1.3)): hive(kd, x, z, s); w.mark("spawn", (x + 3.5, 0, z + 3.5))
for x, z in ((-52, -104), (52, -104), (100, -150), (-100, -196), (0, -196), (52, -150), (-52, -226), (100, -230), (152, -104), (-162, -104), (162, -196), (-162, -200)): w.mark("spawn", (x, 0, z))

# the ones who came to help
for x, z, y_ in ((-3.4, -94.5, 1.15), (3.6, -167, 2.0), (-56.5, -101.5, 2.4), (48, -148, .6), (96.5, -193, 1.1), (3.4, -63.5, .35)): vehicle("sedan", x, z, y_, (.92, .92, .96), extra=1)
for x, z, y_ in ((8.6, -107.4, 2.1), (-97, -147, .5)): vehicle("van", x, z, y_, (.96, .95, .92), extra=2)
for x, z, y_ in ((-48.6, -92, .1), (55, -193, 1.5), (-3.2, -133 + 0, .1), (103.4, -118, .05), (-103, -86, 3.1)): vehicle("sedan", x, z, y_, (1.0, .62, .06), extra=3) if not (abs(x) < 46 and -144 < z < -110) else None
vehicle("bus", -52 + 2.6, -176, .06, (.62, .10, .08)); vehicle("bus", 100 - 1.5, -168, 2.75, (.16, .34, .52))

# ==================================================================== EAST: industry
rect(62, -56, 250, 104, 0, 1); rect(150, -56, 250, 104, 2, 2, 5, .55); 
# foundry hall 64 x 32, open along its length
x0, x1, z0, z1 = 84, 148, -48, -16; HT = 11.5; it = (.85, .85, .85)
def wallrun(a, b, z=None, x=None, gaps=(), h=HT, lay="f_industrial"):
    cuts = sorted(gaps); s = a
    for g0, g1 in cuts + [(b, b)]:
        if g0 - s > .3:
            c = ((s + g0) / 2, 0, z) if x is None else (x, 0, (s + g0) / 2); sz = (g0 - s, h, .5) if x is None else (.5, h, g0 - s); w.box(c, (sz[0], 3.2, sz[2]), "concrete", (.72, .70, .68), 3, faces="xXzZ"); wallbox((c[0], 3.2, c[2]), (sz[0], h - 3.2, sz[2]), "industrial", (.95, .9, .86), storey=4.1); w.collide((c[0], 3.2, c[2]), (sz[0], h - 3.2, sz[2]), 0, False)
        if g1 > g0 and g1 - g0 < b - a: c = ((g0 + g1) / 2, 5.0, z) if x is None else (x, 5.0, (g0 + g1) / 2); sz = (g1 - g0, h - 5, .5) if x is None else (.5, h - 5, g1 - g0); wallbox(c, sz, "industrial", (.95, .9, .86), storey=3.2); w.collide(c, sz, 0, False)
        s = g1
wallrun(x0, x1, z=z0, gaps=((96, 103), (128, 135))); wallrun(x0, x1, z=z1, gaps=((92, 100), (112, 120), (134, 142))); wallrun(z0, z1, x=x0, gaps=((-37, -27),)); wallrun(z0, z1, x=x1, gaps=((-37, -27),))
for i in range(9): x = x0 + 4 + i * 7; [w.box((x, 0, z), (.5, HT, .5), "rust", (.42, .38, .36), 2) for z in (z0 + 1.0, z1 - 1.0)]; w.box((x, HT - .6, -32), (.4, .6, 31), "rust", (.42, .38, .36), 2, collide=False)
for s in (-1, 1): w.quad((x0 - .6, HT, -32 + s * 16.6), (x1 - x0 + 1.2, 0, 0), (0, 3.6, -s * 16.6), "rustiron", (.8, .8, .8), 3) if s > 0 else w.quad((x1 + .6, HT, -48.6), (x0 - x1 - 1.2, 0, 0), (0, 3.6, 16.6), "rustiron", (.8, .8, .8), 3); w.quad((x1 + .6, HT - .05, -32 + s * 16.6), (x0 - x1 - 1.2, 0, 0), (0, 3.6, -s * 16.6), "rustiron", (.45, .45, .45), 3) if s > 0 else w.quad((x0 - .6, HT - .05, -48.6), (x1 - x0 + 1.2, 0, 0), (0, 3.6, 16.6), "rustiron", (.45, .45, .45), 3)
for i, x in enumerate((98, 116, 134)):                                     # furnaces
    k = Kit(); k.cyl((0, 0, 0), (0, 4.2, 0), 2.3, 2.0, "rust", (.42, .36, .34), 3, 14); k.cyl((0, 4.2, 0), (0, 6.0, 0), 2.0, .9, "rust", (.42, .36, .34), 3, 14); k.cyl((0, 6.0, 0), (0, 15.5, 0), .8, .7, "rustiron", (.8, .8, .8), 2, 10); k.box((0, .7, 2.05), (1.7, 1.5, .5), "metal", (.4, .4, .4), 1.6); w.mesh(k.done(), (x, 0, -39)); w.collide((x, 0, -39), (4.0, 6, 4.0)); w.light((x, 1.5, -35.8), (1, .36, .08), 260, .4); w.fires.append([x, .75, -36.5, 1.0])
for x, z, r_ in ((90, -22, 0), (106, -24, .2), (124, -22, 1.5), (141, -42, .4), (110, -45, 0)): put(PAL, x, z, r_, 1.2, col=(1.4, .9, 1.4)); put("crate", x + 2, z + .4, r_ + .5, 1.4)
w.box((122, 0, -28), (10, 1.1, 3), "concrete", (.7, .7, .7), 3, top="metal", top_tint=(.6, .6, .6), top_size=1.6); [w.light((x, 9.4, -32), (1, .74, .42), 420, .3) for x in (92, 112, 132, 144)]; w.mark("spawn", (91, 0, -44)); w.mark("spawn", (144, 0, -20))
for x in (156, 162): 
    k = Kit(); [k.cyl((0, i * 5, 0), (0, i * 5 + 5, 0), 1.9 - i * .13, 1.9 - (i + 1) * .13, "brick2" if i % 2 else "brick", (.85, .8, .8), 3, 14, i == 7) for i in range(8)]; w.mesh(k.done(), (x, 0, -52)); w.collide((x, 0, -52), (3.4, 12, 3.4)); w.lamps.append([x, 40.5, -52, 1, .1, .05])
for i in range(4): x = 170 + i * 8.5; k = Kit(); k.cyl((0, 0, 0), (0, 13, 0), 3.6, 3.6, "paint", (.62, .63, .62), 3, 16, False); k.cyl((0, 13, 0), (0, 15.2, 0), 3.6, .4, "paint", (.55, .56, .56), 3, 16); w.mesh(k.done(), (x, 0, -44)); w.collide((x, 0, -44), (6.4, 13, 6.4)); w.box((x, 13.2, -44), (8.5, .1, 1.2), "metal", (.5, .5, .5), 1.6, collide=False)
# substation: relay 2, in a container maze
w.mark("relay", (130, 0, 40)); mark(130, 40, 13, 13, .3, "pad")
for x, z, y_, n in ((104, 22, 0, 2), (104, 30, 0, 1), (104, 50, 0, 2), (104, 58, 0, 2), (112, 66, HALF_LANE, 2), (121, 66, HALF_LANE, 1), (139, 66, HALF_LANE, 2), (148, 66, HALF_LANE, 2), (156, 22, 0, 2), (156, 30, 0, 2), (156, 48, 0, 1), (156, 56, 0, 2), (113, 14, HALF_LANE, 2), (122, 14, HALF_LANE, 1), (140, 14, HALF_LANE, 2), (149, 14, HALF_LANE, 1), (90, 26, .1, 2), (90, 40, 0, 1), (90, 48, 0, 2), (90, 62, 0, 1), (78, 32, 0, 1), (78, 56, .05, 2), (170, 30, HALF_LANE, 2), (170, 44, HALF_LANE + .1, 1), (170, 58, HALF_LANE, 2), (128, 78, .2, 1), (96, 78, HALF_LANE, 2), (150, 80, .5, 1)):
    for q in range(n): put(CONT[R.integers(6)], x, z, y_ + (R.uniform(-.05, .05) if q else 0), 1, q * 2.62, col=(2.44, 2.6, 6.06))
ramp(121, 60.6, 2.4, 5.6, 2.62, 0, "metal"); w.box((121, 2.62, 66), (6, .06, 2.4), "metal", (.7, .7, .7), 1.6, collide=False); w.mark("perch", (121, 2.7, 66))
for s in (-1, 1): jersey(130 + s * 13, 33, 130 + s * 11, 42); bags(130 + s * 8, 40 + 9, s * .5); bags(130 + s * 8, 40 - 9, -s * .5); lamp(130 + s * 17, 40, 0, True, (.85, .92, 1), 300)
for i in range(4): 
    x, z = 182 + (i % 2) * 9, 8 + (i // 2) * 10; w.box((x, 0, z), (4, .4, 4), "concrete", (.7, .7, .7), 3); w.box((x, .4, z), (2.4, 2.6, 2.2), "metal", (.45, .5, .45), 1.6); [w.box((x + a, 3.0, z), (.22, 1.3, .22), "stucco", (.45, .30, .24), 1, collide=False) for a in (-.7, 0, .7)]; w.box((x, 0, z + 1.6), (3.0, 2.2, .4), "container", (.5, .54, .5), 2, collide=False)
fence(177, 2, 197, 2); fence(177, 24, 197, 24); fence(177, 2, 177, 10); fence(197, 2, 197, 24); w.light((186, 6, 13), (.4, .7, 1), 300, .4); w.glows.append([186, 3.6, 13, .4, .7, 1])
# rail line with freight cars
rect(202, -240, 222, 240, 2, .8, 1.0); 
for x in (207, 217):
    for z in range(-240, 240, 24):
        for s in (-.72, .72): w.box((x + s, gy(x, z + 12) + .06, z + 12), (.09, .16, 24), "rust", (.5, .42, .38), 2, collide=False, faces="xXY", step=(9, 9))
    for z in np.arange(-238, 240, 1.7): w.box((x, gy(x, z) + .0, z), (2.5, .10, .26), "dirt", (1.0, .8, .65), 2, collide=False, faces="xXzZY", step=(9, 9))
for x, z, c in ((207, -60, 0), (207, -44, 1), (207, -28, 5), (217, -10, 3), (217, 6, 0), (207, 40, 4), (207, 56, 2), (217, 74, 5), (217, 90, 1), (207, -120, 3), (217, -150, 0), (217, -134, 2)):
    k = Kit(); t = np.array(hexc(["6d2c22", "2f5468", "3d5a3a", "8a6a2c", "77787a", "7c3c1c"][c])); k.box((0, .9, 0), (2.8, .3, 14), "rust", (.35, .32, .3), 2); k.box((0, 1.2, 0), (2.8, 2.7, 13.4), "container", t, 2.6); k.box((0, 3.9, 0), (2.4, .2, 13.4), "container", t * .8, 2.6); [k.box((s * 1.42, 1.3, 0), (.06, 2.4, 2.4), "container", t * .8, 2) for s in (-1, 1)]; [k.cyl((s * .6, .5, q), (s * .85, .5, q), .46, .46, "rust", (.35, .33, .32), 1.5, 10) for s in (-1, 1) for q in (-5.4, -3.9, 3.9, 5.4)]; w.mesh(k.done(), (x, gy(x, z), z), R.uniform(-.01, .01)); w.collide((x, gy(x, z), z), (2.8, 4.1, 14))
for x, z in ((74, -30), (66, 40), (84, 84), (160, 90), (190, -20), (176, 74), (236, 30), (232, -40), (150, 4), (118, 4)): lamp(x, z, 0, R.random() < .7)
for x, z, kd, s in ((236, 60, "spire", 1.4), (190, 92, "pods", 1.3), (72, 4 + 60, "egg", 1.3), (232, -20, "pods", 1.5)): hive(kd, x, z, s); w.mark("spawn", (x - 3, 0, z + 3))
for x, z in ((74, 88), (164, 4), (196, 60), (228, 96), (76, -46), (232, -56), (196, -30), (110, 94)): w.mark("spawn", (x, 0, z))
[cars(x, z, y_) for x, z, y_ in ((66, 22, .1), (71, 74, 1.2), (152, 2, 1.4), (166, 84, .7), (68, -20, 0))]; put(TRUCK, 160, 70, 1.0, col=(2.4, 2.8, 6.8)); put(TRUCK, 76, -10, .1, col=(2.4, 2.8, 6.8)); fire(142, 28); fire(117, 53); fire(100, 38); fire(168, -14)

# ==================================================================== SOUTH: park, Radio Hill, gas station, houses
rect(-60, 62, 56, 250, 2, 2, 5); disc(HL[0], HL[1], 50, 2, 3, 6); rect(-3.2, 60, 3.2, 118, 1, .4, .3); rect(-50, 88, 50, 92, 1, .4, .3); disc(0, 90, 9, 1)
k = Kit(); k.cyl((0, 0, 0), (0, .9, 0), 5.0, 5.0, "concrete", (.75, .74, .7), 3, 22); k.cyl((0, .9, 0), (0, 2.6, 0), .9, .6, "concrete", (.8, .79, .75), 2, 12); k.cyl((0, 2.6, 0), (0, 2.9, 0), 2.0, 2.2, "concrete", (.8, .79, .75), 2, 14); w.mesh(k.done(), (0, 0, 90)); w.collide((0, 0, 90), (8.6, .9, 8.6)); disc(0, 90, 4.6, 3, .4)
for _ in range(46):
    x, z = R.uniform(-56, 54), R.uniform(66, 236)
    if abs(x) < 6 or math.hypot(x, z - 90) < 12 or math.hypot(x - HL[0], z - HL[1]) < 24 or (20 < x < 56 and z < 92): continue
    put(TREES[R.integers(4)], x, z, R.uniform(0, 6), R.uniform(.8, 1.25), gy(x, z) - .1, col=(.5, 5, .5))
[put("bench", x, z, y_, 1.15) for x, z, y_ in ((5, 78, HALF_LANE), (-5, 78, -HALF_LANE), (12, 95, 0), (-12, 95, 0), (24, 94.5, 0), (-26, 85.4, math.pi))]; [put("picnic", x, z, y_) for x, z, y_ in ((-22, 74, .4), (-34, 80, 1.2), (-30, 104, .1))]; [lamp(x, z, 0, R.random() < .75) for x, z in ((4.2, 66), (-4.2, 82), (4.2, 104), (-24, 93), (26, 93), (-46, 93), (0, 122))]
# hill top: relay 3 and the mast
hy = gy(*HL); w.mark("relay", (0, hy, 168)); k = Kit(); A_ = 3.0
for i in range(7):
    y0, y1 = i * 5.0, i * 5 + 5.0; a0, a1 = A_ * (1 - i / 8), A_ * (1 - (i + 1) / 8)
    for q in range(4): c, s = [(1, 1), (1, -1), (-1, -1), (-1, 1)][q]; c2, s2 = [(1, -1), (-1, -1), (-1, 1), (1, 1)][q]; k.cyl((c * a0, y0, s * a0), (c * a1, y1, s * a1), .13, .11, "rust", (.72, .30, .22) if i % 2 else (.82, .80, .78), 2, 5, False); k.cyl((c * a0, y0, s * a0), (c2 * a1, y1, s2 * a1), .06, .06, "rust", (.6, .55, .5), 2, 4, False); k.cyl((c * a1, y1, s * a1), (c2 * a1, y1, s2 * a1), .06, .06, "rust", (.6, .55, .5), 2, 4, False)
k.cyl((0, 34, 0), (0, 42, 0), .12, .04, "rust", (.8, .3, .2), 2, 5); [k.cyl((q * 1.0, 26 + q * 2, .8), (q * 1.0, 26 + q * 2, 1.5), 1.2, 1.3, "container", (.8, .8, .78), 2, 12) for q in (-1, 1)]; w.mesh(k.done(), (0, hy, 182)); [w.collide((a * 3, hy, 182 + b * 3), (.4, 8, .4)) for a in (-1, 1) for b in (-1, 1)]; w.lamps.append([0, hy + 42, 182, 1, .08, .05]); w.box((11, hy, 178), (6.4, 3.2, 4.8), "brick2", (1, 1, 1), 2.4, top="concrete"); w.light((7, hy + 3, 175), (1, .8, .5), 160, .2)
for a in range(6): t = a * math.pi / 3 + .5; x, z = 12.5 * math.cos(t), 168 + 12.5 * math.sin(t); bags(x, z, -t + HALF_LANE)
fire(-10, 160); fire(9, 158); lamp(-8, 176, 0, True, (.85, .92, 1), 300)
# gas station
rect(20, 62, 56, 86, 0, .8, .6); GX, GZ = 38, 72; w.box((GX, 4.4, GZ), (15, .7, 9), "stucco", (.86, .84, .80), 3, collide=False, faces="xXzZYy"); w.box((GX, 4.5, GZ), (15.15, .34, 9.15), "container", (.62, .12, .08), 3, collide=False, faces="xXzZ"); [w.box((GX + a, 0, GZ + b), (.4, 4.4, .4), "concrete", (.8, .8, .8), 3) for a in (-5.6, 5.6) for b in (-2.8, 2.8)]; [w.box((GX + a, .15, GZ), (.8, 1.7, 1.0), "container", (.75, .74, .7), 2) for a in (-3.2, 0, 3.2)]; w.box((GX, 0, GZ), (9.4, .15, 2.0), "concrete", (.8, .8, .8), 3); building(27, 79, 43, 86, 0, "plaster", "zxX", (.8, .78, .72), False); [w.light((GX + a, 4.1, GZ), (.9, 1, .95), 240, .5) for a in (-4, 4)]; put(VANS[0], 45, 69.5, 1.4, col=(2, 2.2, 5.5)); cars(36, 76.4, HALF_LANE, 2); put("barrel_red", 47.6, 78, 0); put("barrel_red", 48.4, 78.5, 1); w.mark("spawn", (52, 0, 82))
# houses
rect(60, 108, 200, 250, 2, 2, 4); rect(60, 112, 196, 124, 0, .6, .5); rect(60, 176, 196, 188, 0, .6, .5); rect(62, 112, 72, 236, 0, .6, .5)
def house(x, z, yaw, seed):
    r = np.random.default_rng(seed); t = [(.86, .82, .70), (.62, .70, .74), (.80, .60, .50), (.68, .72, .60)][seed % 4]; W, D, HH = 9.6, 8.0, 3.2 * (1 + seed % 2); q = yaw
    Rm = rot_y(q); T = lambda a, b, c: np.array([x, 0, z]) + Rm @ np.array([a, b, c]); y0 = gy(x, z) - .05
    for o, a, ln in ((T(-W / 2, y0, D / 2), Rm @ np.array([1, 0, 0]), W), (T(W / 2, y0, D / 2), Rm @ np.array([0, 0, -1]), D), (T(W / 2, y0, -D / 2), Rm @ np.array([-1, 0, 0]), W), (T(-W / 2, y0, -D / 2), Rm @ np.array([0, 0, 1]), D)):
        w.facade(o, a, ln, HH, "plaster", "stucco", 3.0, t, 3.2, 3.2, (seed * .137) % 1, step=(1.6, 1.6))
    e = .7; rh = 2.8
    w.quad(T(-W / 2 - e, y0 + HH - .35, D / 2 + e), Rm @ np.array([W + 2 * e, 0, 0]), Rm @ np.array([0, rh + .35, -D / 2 - e]), "tile", (.92, .62, .50), 2.4); w.quad(T(W / 2 + e, y0 + HH - .35, -D / 2 - e), Rm @ np.array([-W - 2 * e, 0, 0]), Rm @ np.array([0, rh + .35, D / 2 + e]), "tile", (.92, .62, .50), 2.4)
    for s in (-1, 1): p = np.array([T(s * W / 2, y0 + HH, D / 2), T(s * W / 2, y0 + HH, -D / 2), T(s * W / 2, y0 + HH + rh, 0)]); f = np.array([(0, 1, 2)]) if s > 0 else np.array([(0, 2, 1)]); w.add(p, np.tile(Rm @ np.array([s, 0, 0]), (3, 1)), np.tile(np.append(Rm @ np.array([0, 0, -s]), 1), (3, 1)), np.array([[0, 0], [D / 2.4, 0], [D / 4.8, -rh / 2.4]]), f, "stucco", t)
    c = T(2.6, y0 + HH, -1.6); w.box((c[0], c[1], c[2]), (.9, 3.4, .9), "brick2", (1, 1, 1), 2, yaw=q, collide=False); c = T(-1.4, y0, D / 2 + 1.1); w.box((c[0], c[1], c[2]), (3.4, .35, 2.2), "concrete", (.75, .75, .72), 3, yaw=q); w.collide((x, y0, z), (W, HH + 1.5, D), q)
    if r.random() < .5: c = T(-3.4, 0, D / 2 + .6); w.light((c[0], y0 + 2.4, c[2]), (1, .66, .34), 70, .15)
i = 0
for x in range(86, 192, 18):
    for z, y_ in ((132, 0 + math.pi), (106, 0), (168, 0), (196, math.pi), (214, 0)):
        if R.random() < .86 and not (z == 106 and x < 100): house(x + R.uniform(-1, 1), z + R.uniform(-1, 1), y_ + R.uniform(-.04, .04), i); i += 1
        if R.random() < .5: tx, tz = x + 8, z + R.uniform(-3, 3); put(TREES[R.integers(4)], tx, tz, R.uniform(0, 6), R.uniform(.7, 1.0), gy(tx, tz) - .1, col=(.5, 5, .5))
[cars(x, z, y_) for x, z, y_ in ((90, 115, 1.5), (118, 121, 1.6), (150, 115, 1.3), (176, 120, 1.7), (100, 180, 1.5), (136, 185, 2.2), (170, 179, 1.6), (66, 140, .1), (69, 200, 0), (67, 224, .4))]; [lamp(x, z, 0, R.random() < .6) for x in range(84, 196, 28) for z in (125, 189)]
for x, z, kd, s in ((72, 158, "pods", 1.2), (128, 150, "spire", 1.5), (180, 150, "egg", 1.5), (110, 236, "spire", 1.4), (-40, 128, "pods", 1.2), (38, 206, "spire", 1.5), (-30, 222, "egg", 1.5)): hive(kd, x, z, s); w.mark("spawn", (x + 3.5, gy(x, z), z - 3.5))
for x, z in ((66, 110), (196, 130), (194, 184), (150, 226), (66, 232), (0, 236), (-52, 72), (50, 128), (-50, 176), (52, 172), (-14, 214), (20, 130)): w.mark("spawn", (x, gy(x, z), z))

# ==================================================================== SOUTH-WEST: church and cemetery (relay 6)
rect(-250, 96, -60, 250, 2, 2, 6); rect(-160, 118, -62, 124, 1, .5, 1.0); CX, CZ = -112, 134; slab(-126, 125, -98, 149, "pavers", .10, 3.2, (.9, .88, .85)); w.mark("relay", (CX, .1, CZ + 2))
x0, x1, z0, z1 = -124, -100, 158, 196                                      # nave, open at both ends
def cw(c, s): w.box(c, s, "precast", (.82, .80, .76), 3)
for s in (-1, 1):
    for i in range(5): cw((CX + s * 12, 0, z0 + 4 + i * 8), (1.2, 9, 4.2)); w.box((CX + s * 12, 0, z0 + 8 + i * 8), (.7, 1.3, 4.0), "precast", (.8, .78, .74), 3); w.box((CX + s * 12, 6.6, z0 + 8 + i * 8), (.7, 2.4, 4.0), "precast", (.8, .78, .74), 3, collide=False); w.box((CX + s * 13.2, 0, z0 + 4 + i * 8), (1.4, 6.0, 1.2), "precast", (.75, .73, .7), 3)
for s in (-1, 1): cw((CX + s * 8, 0, z0), (8.4, 9, 1.1)); cw((CX + s * 8, 0, z1), (8.4, 9, 1.1))
w.box((CX, 6, z0), (8, 3, 1.1), "precast", (.8, .78, .74), 3, collide=False); w.box((CX, 6, z1), (8, 3, 1.1), "precast", (.8, .78, .74), 3, collide=False)
w.quad((CX + 13, 9, z1 + 1), (0, 0, -40), (-13, 8.5, 0), "tile", (1.0, .95, 1.0), 3); w.quad((CX - 13, 9, z0 - 1), (0, 0, 26), (13, 8.5, 0), "tile", (1.0, .95, 1.0), 3); w.quad((CX + 13, 8.95, z0 - 1), (0, 0, 40), (-13, 8.5, 0), "tile", (.5, .48, .5), 3); w.quad((CX - 13, 8.95, z0 + 25), (0, 0, -26), (13, 8.5, 0), "tile", (.5, .48, .5), 3)
for z, s in ((z0, -1), (z1, 1)): p = np.array([[CX - 12.5, 9, z], [CX + 12.5, 9, z], [CX, 17.2, z]]); [w.add(p + [0, 0, q * .3], np.tile([0, 0, q], (3, 1)), np.tile([q, 0, 0, 1], (3, 1)), p[:, :2] / 3 * [q, -1], [(0, 1, 2)] if q > 0 else [(0, 2, 1)], "precast", (.8, .78, .74)) for q in (-1, 1)]
w.box((CX - 17, 0, z0 + 3), (7, 19, 7), "precast", (.8, .78, .74), 3); k = Kit(); k.cyl((0, 0, 0), (0, 13, 0), 4.6, .12, "tile", (1, .95, 1), 3, 4, False); w.mesh(k.done(), (CX - 17, 19, z0 + 3), math.pi / 4); [w.box((CX + s * 5, 0, z), (5.4, .85, .8), "dirt", (1.4, 1.0, .7), 2) for s in (-1, 1) for z in (166, 170.5, 175, 184)]; w.light((CX, 6, 177), (1, .7, .4), 220, .3); fire(CX, 190, False, 240, .1)
k1, k2, k3 = Kit(), Kit(), Kit(); k1.box((0, 0, 0), (.75, 1.1, .16), "concrete", (.72, .72, .7), 2); k1.cyl((0, 1.1, -.08), (0, 1.1, .08), .375, .375, "concrete", (.72, .72, .7), 2, 14); k2.box((0, 0, 0), (.22, 1.7, .22), "concrete", (.66, .66, .64), 2); k2.box((0, 1.05, 0), (.95, .22, .2), "concrete", (.66, .66, .64), 2); k2.box((0, 0, 0), (.8, .25, .6), "concrete", (.66, .66, .64), 2); k3.box((0, 0, 0), (1.3, .5, 2.4), "concrete", (.68, .68, .66), 2); k3.box((0, .5, 0), (1.5, .16, 2.6), "concrete", (.72, .72, .7), 2); ST = [k1.done(), k2.done(), k1.done(), k3.done()]
for gx_ in range(-160, -64, 5):
    for gz_ in list(range(100, 118, 6)) + list(range(204, 238, 6)):
        if R.random() < .72: s = R.integers(4); put(ST[s], gx_ + R.uniform(-.5, .5), gz_ + R.uniform(-.5, .5), R.uniform(-.12, .12), 1.1, tilt=rot_y(0) if R.random() < .7 else None, col=(.9, 1.1, .5) if s < 3 else (1.5, .7, 2.6))
for x, z in ((-150, 112), (-120, 104), (-86, 108), (-72, 116), (-140, 208), (-104, 226), (-80, 212), (-152, 232), (-160, 150), (-66, 160), (-140, 178), (-72, 190)): w.mark("spawn", (x, gy(x, z), z)); w.mark("grave", (x, gy(x, z), z))
for _ in range(30): 
    x, z = R.uniform(-240, -64), R.uniform(98, 240)
    if -130 < x < -92 and 116 < z < 204: continue
    put(TREES[R.integers(4)], x, z, R.uniform(0, 6), R.uniform(.8, 1.35), gy(x, z) - .1, col=(.5, 5, .5))
for a in range(6): t = a * math.pi / 3; bags(CX + 9.5 * math.cos(t), CZ + 2 + 9.5 * math.sin(t), -t + HALF_LANE) if a not in (1,) else None
lamp(-126, 127); lamp(-98, 127); lamp(-98, 150, 0, True, (.85, .92, 1), 300); fire(-124, 146); fire(-101, 128); [fence(x, 97, x + 12, 97, 1.8) for x in range(-162, -70, 14)]; hive("spire", -186, 172, 2.0); w.mark("spawn", (-180, gy(-180, 172), 172)); hive("pods", -206, 128, 1.5); w.mark("spawn", (-200, gy(-200, 128), 130))

# ==================================================================== SOUTH-EAST: scrapyard
for x in range(204, 244, 9): pass
for x, z in ((214, 128), (226, 134), (236, 146), (212, 150), (224, 160), (238, 168), (214, 176), (230, 186), (214, 200), (238, 206), (226, 218)):
    a = R.uniform(0, 3)
    for q in range(int(R.integers(2, 5))): vehicle(["burnt", "burnt", "sedan", "pickup"][R.integers(4)], x + R.uniform(-.3, .3), z + R.uniform(-.3, .3), a + R.uniform(-.2, .2), None, gy(x, z) + q * 1.24, C_.uniform(-.05, .05) * (q > 0), C_.uniform(-.05, .05) * (q > 0))
    [put("tyre", x + R.uniform(-3, 3), z + R.uniform(-3, 3), R.uniform(0, 6), 1.3, col=None) for _ in range(3)]
fire(220, 142); fire(232, 176); lamp(206, 160, 0, True); w.mark("spawn", (220, gy(220, 172), 172)); w.mark("spawn", (232, gy(232, 130), 128)); w.mark("spawn", (208, gy(208, 214), 214)); hive("spire", 242, 228, 1.6)

# ==================================================================== WEST: the crash site
rect(-250, -62, -62, 98, 2, 3, 8); disc(*CR, 66, 2, 4, 6); disc(*CR, 34, 3, 9, 16); rect(-64, -8, -58, 8, 0, 2, 1)
sh = K.ship(); yaw = .42; w.mesh(sh, (CR[0] - 4, gy(*CR) + 1.2, CR[1] + 2), yaw, 1.0, (1.5, 1.5, 1.6), None, tilt=np.array([[math.cos(-.16), -math.sin(-.16), 0], [math.sin(-.16), math.cos(-.16), 0], [0, 0, 1]]))
Rm = rot_y(yaw)
for a, b, ww, hh, dd in ((-30, -2, 16, 9, 7), (-14, -6.5, 16, 8, 3.2), (-14, 6.5, 16, 9, 3.2), (2, 8.0, 16, 9, 2.8), (17, 0, 14, 11, 9), (30, 0, 12, 10, 8), (-42, 0, 10, 6, 4)): c = np.array([CR[0] - 4, 0, CR[1] + 2]) + Rm @ np.array([a, 0, b]); w.collide((c[0], gy(c[0], c[2]) - 3, c[2]), (ww, hh + 3, dd), yaw)
w.mark("lair", (CR[0] + 6, gy(CR[0] + 6, CR[1] + 26), CR[1] + 26))
for x, z, e, c in ((-172, -10, 900, (.62, .20, 1)), (-190, -2, 700, (.12, .85, .95)), (-152, -22, 700, (.12, .85, .95)), (-160, 14, 600, (.62, .2, 1)), (-186, -28, 500, (.62, .2, 1))): glow(x, gy(x, z) + 2.4, z, c, e)
for i in range(17):
    t = i * 2 * math.pi / 17 + R.uniform(-.12, .12); q = R.uniform(30, 47); x, z = CR[0] + q * math.cos(t), CR[1] + q * math.sin(t) * .92
    if x > -128 and abs(z + 8) < 12: continue
    hive(["spire", "pods", "egg", "spire"][i % 4], x, z, R.uniform(1.0, 2.0), i % 2 == 0)
    if i % 2: w.mark("spawn", (x + 3, gy(x + 3, z + 3), z + 3))
hive("arch", -122, -34, 1.7); hive("arch", -126, 26, 1.8); hive("spire", -196, 46, 2.6); hive("spire", -214, -34, 2.8); hive("spire", -146, 44, 1.8)
# relay 4 on the crater's edge
w.mark("relay", (-108, gy(-108, 0), 0)); 
for s in (-1, 1): bags(-108 + 6, s * 8.5, s * .6); bags(-116, s * 6.5, HALF_LANE - s * .3); jersey(-100, s * 11, -92, s * 9); lamp(-98, s * 13, 0, True, (.85, .92, 1), 300)
put(TRUCK, -92, 14, .5, col=(2.4, 2.8, 6.8)); put(TRUCK, -88, -15, 2.4, col=(2.4, 2.8, 6.8)); put(CONT[2], -86, 24, .3, col=(2.44, 2.6, 6.06)); put(CONT[0], -80, -28, 1.2, col=(2.44, 2.6, 6.06)); fire(-101, 14); fire(-96, -12); fire(-74, 20); [rubble(x, z, r_, h_) for x, z, r_, h_ in ((-84, 36, 3, 1.2), (-72, -20, 2.4, .9), (-118, -52, 3.4, 1.4), (-90, 60, 3, 1.1))]
for x, z in ((-70, 44), (-76, -46), (-122, 60), (-124, -52), (-232, -10), (-226, 50), (-180, 74), (-210, -56), (-96, 84), (-150, 66)): w.mark("spawn", (x, gy(x, z), z))
for _ in range(22):
    x, z = R.uniform(-244, -66), R.uniform(-58, 94)
    if math.hypot(x - CR[0], z - CR[1]) < 62 or (abs(z) < 16 and x > -130): continue
    put(TREES[R.integers(4)], x, z, R.uniform(0, 6), R.uniform(.8, 1.3), gy(x, z) - .1, tint=(.6, .55, .55), col=(.5, 5, .5))
[cars(x, z, y_, 5) for x, z, y_ in ((-70, 3, 1.3), (-82, -4, 1.9), (-66, -12, .4))]; vehicle("van", -76, 9, 2.6, (.94, .93, .89), None, 0, math.pi / 2 * .98, 0) if False else None

# ==================================================================== NORTH-WEST: quarantine camp
rect(-250, -250, -166, -66, 2, 2, 5)
for a in range(3):
    for b in range(5): put(TENTW if (a + b) % 3 else TENT, -236 + a * 20, -230 + b * 26, 0, 1, col=(6, 2.6, 10)); 
    lamp(-226 + a * 20, -214 + a * 30, 0, True, (.9, .95, 1), 260)
fence(-168, -240, -168, -180); fence(-168, -168, -168, -108); fence(-246, -86, -200, -86); fence(-188, -86, -168, -86); [put(TRUCK, x, z, y_, col=(2.4, 2.8, 6.8)) for x, z, y_ in ((-176, -96, .4), (-182, -150, 1.6))]; [put("crate", -190 + R.uniform(-8, 8), z, R.uniform(0, 3), 1.3) for z in range(-226, -96, 9)]; [put(VANS[0], x, z, y_, col=(2, 2.2, 5.5)) for x, z, y_ in ((-172, -174, .2), (-206, -92, 1.7))]
for x, z, kd, s in ((-206, -176, "spire", 1.8), (-232, -120, "pods", 1.6), (-186, -122, "egg", 1.5), (-214, -236, "pods", 1.4)): hive(kd, x, z, s); w.mark("spawn", (x + 3, gy(x, z), z + 4))
for x, z in ((-172, -76), (-240, -100), (-196, -240), (-176, -206)): w.mark("spawn", (x, gy(x, z), z))
fire(-196, -104); fire(-212, -158); fire(-184, -196)

# ==================================================================== the wall round the sector, and the dead city beyond
B = 248
for s in (-1, 1):
    for i in range(31):
        q = -240 + i * 16
        for c, sz in (((q, -.4, s * B), (16, 8.4, 1.4)), ((s * B, -.4, q), (1.4, 8.4, 16))): w.box(c, sz, "precast", (.62, .63, .66), 4, step=(8, 4.2)); w.box((c[0], 8.0, c[2]), (sz[0] + .02 if sz[0] > 2 else 1.9, .4, sz[2] + .02 if sz[2] > 2 else 1.9), "concrete", (.5, .5, .52), 4, collide=False, step=(16, 9))
        if i % 3 == 1:
            for x, z in ((q, s * (B - 1.6)), (s * (B - 1.6), q)): w.box((x, 0, z), (1.0, 10.5, 1.0), "concrete", (.55, .55, .57), 4, collide=False, step=(9, 5)); w.lamps.append([x, 10.8, z, 1, .12, .08])
for i in range(150):
    t = i / 150 * 2 * math.pi + R.uniform(-.015, .015); r = R.uniform(275, 380); x, z = r * math.cos(t), r * math.sin(t); m = max(abs(x), abs(z))
    if m < 268: x, z = x * 268 / m, z * 268 / m
    hh = R.uniform(16, 62) * (1.15 if z < -100 else .8); ww, dd = R.uniform(14, 30), R.uniform(14, 30); st = ["office", "brick", "office", "plaster"][R.integers(4)]; far_tower(x, z, ww, hh, dd, R.uniform(-.2, .2), st, np.array([.62, .62, .70]) * R.uniform(.7, 1.1))
    if R.random() < .4: far_tower(x + R.uniform(-4, 4), z, ww * .5, hh + R.uniform(3, 10), dd * .5, 0, st, (.55, .55, .62))
w.quad((-560, -.6, 560), (1120, 0, 0), (0, 0, -1120), "dirt", (.8, .8, .85), 8, step=(160, 160), kind="far")

# ==================================================================== things lying about
D_ = np.random.default_rng(909); GRASS = []                                # x y z yaw size kind
def flat(x, z, wd, dp, yaw, r_, y=None, tint=(1, 1, 1)):
    """A decal on the ground"""
    Rm = rot_y(yaw); a, b = Rm @ np.array([1, 0, 0]), Rm @ np.array([0, 0, -1]); hy_ = (gy(x, z) if y is None else y) + .026 + D_.uniform(0, .012); w.quad(np.array([x, hy_, z]) - a * wd / 2 - b * dp / 2, a * wd, b * dp, "street", tint, step=(9, 9), kind="decal", **uvr(*r_))
open_ = lambda x, z, q=.12: abs(float(w.H[int(z + 256), int(x + 256)]) - gy(x, z)) < q
CRACK = [(i_ * 256, 0, 256, 256) for i_ in range(4)]; ROADS = []            # x0 z0 x1 z1 of every street
for x in (-100, -52, 0, 52, 100): ROADS.append((x - 5, -240, x + 5, -58))
for z in (-104, -150, -196): ROADS.append((-160, z - 5, 160, z + 5))
ROADS += [(-5, 58, 5, 64), (60, 113, 196, 123), (60, 177, 196, 187), (63, 112, 71, 236), (-58, -58, 58, -28), (-58, 28, 58, 58), (-58, -28, -28, 28), (28, -28, 58, 28)]
for x0, z0, x1, z1 in ROADS:
    A_ = (x1 - x0) * (z1 - z0)
    def spots(n, m=.6):
        for _ in range(int(n)):
            x, z = D_.uniform(x0 + m, x1 - m), D_.uniform(z0 + m, z1 - m)
            if open_(x, z): yield x, z
    for x, z in spots(A_ / 26): q = D_.uniform(2.4, 5.0); flat(x, z, q, q, D_.uniform(0, 6.28), CRACK[D_.integers(4)])
    for x, z in spots(A_ / 170): flat(x, z, D_.uniform(1.4, 3.0), D_.uniform(1.2, 2.4), D_.uniform(0, 6.28), (512, 256, 256, 256))
    for x, z in spots(A_ / 210): q = D_.uniform(1.4, 2.8); flat(x, z, q, q, D_.uniform(0, 6.28), (768, 256, 256, 256))
    for x, z in spots(A_ / 420): flat(x, z, D_.uniform(3.0, 5.0), D_.uniform(1.0, 1.6), D_.uniform(0, 6.28), (0, 512, 512, 256))
    for x, z in spots(A_ / 360): flat(x, z, D_.uniform(5, 9), 2.1, (0 if x1 - x0 > z1 - z0 else HALF_LANE) + D_.uniform(-.4, .4), (512, 512, 512, 256))
    for x, z in spots(A_ / 330): flat(x, z, .95, .95, 0, (0, 256, 256, 256))
    for x, z in spots(A_ / 60): q = D_.uniform(1.6, 3.2); flat(x, z, q, q, D_.uniform(0, 6.28), (int(D_.choice([0, 1, 1, 2, 3])) * 256, 768, 256, 256))
for (i_, (x0, x1)) in enumerate(XS):                                       # gutters and pavements of the downtown blocks
    for (j_, (z0, z1)) in enumerate(ZS):
        for a in np.arange(x0 + 4, x1 - 3, 13): [flat(a + D_.uniform(-2, 2), z + s_ * .42, 1.1, .55, 0, (256, 256, 256, 128)) for z, s_ in ((z0, -1), (z1, 1))]
        for _ in range(26):
            e = D_.integers(4); q = D_.uniform(.03, .97); x, z = (x0 + (x1 - x0) * q, z0 + D_.uniform(.4, 2.2) if e == 0 else z1 - D_.uniform(.4, 2.2)) if e < 2 else (x0 + D_.uniform(.4, 2.2) if e == 2 else x1 - D_.uniform(.4, 2.2), z0 + (z1 - z0) * q)
            if abs(float(w.H[int(z + 256), int(x + 256)]) - .10) < .05: k_ = D_.random(); (flat(x, z, *(D_.uniform(1.2, 2.4),) * 2, D_.uniform(0, 6.28), (int(D_.choice([0, 1, 1, 2, 3])) * 256, 768, 256, 256), .10) if k_ < .8 else flat(x, z, 1.6, 1.6, D_.uniform(0, 6.28), (768, 256, 256, 256), .10))
        for q in np.arange(0, 1, .7 / (x1 - x0)):                           # weeds along the kerb
            for z, s_ in ((z0, -1), (z1, 1)):
                if D_.random() < .16: x = x0 + (x1 - x0) * q; GRASS.append([x, 0, z + s_ * .10, D_.uniform(0, 6.28), D_.uniform(.22, .55), D_.integers(0, 6)])
        for q in np.arange(0, 1, .7 / (z1 - z0)):
            for x, s_ in ((x0, -1), (x1, 1)):
                if D_.random() < .16: z = z0 + (z1 - z0) * q; GRASS.append([x + s_ * .10, 0, z, D_.uniform(0, 6.28), D_.uniform(.22, .55), D_.integers(0, 6)])
# ---- street furniture: every piece is one small mesh used many times
def kit(f): k = Kit(); f(k); return k.done()
MET = (.42, .43, .45); DARK_ = (.13, .13, .14)
def _dump(k):
    c = (.13, .26, .19); k.extrude([(-.62, .22), (.62, .22), (.78, 1.12), (.60, 1.30), (-.70, 1.30), (-.70, .30)][::-1], 1.9, "container", c, 2.6); [k.box((s_ * .5, 1.29, -.05), (.92, .06, 1.25), "metal", (.06, .06, .07), 1.6, pitch=-.06 - .5 * (s_ > 0)) for s_ in (-1, 1)]; [k.box((s_ * .98, .62, .05), (.10, .16, 1.1), "metal", c, 1.6) for s_ in (-1, 1)]; [k.cyl((s_ * .7 - .04, .11, z_), (s_ * .7 + .04, .11, z_), .11, .11, "metal", DARK_, 1, 8) for s_ in (-1, 1) for z_ in (-.45, .45)]
DUMP = kit(_dump)
def _cone(k): k.box((0, 0, 0), (.42, .04, .42), "metal", (.06, .06, .06), 1); k.cyl((0, .04, 0), (0, .70, 0), .16, .035, "stucco", (1.0, .25, .05), 1, 9); k.cyl((0, .30, 0), (0, .42, 0), .115, .090, "stucco", (1.1, 1.1, 1.05), 1, 9, False)
CONE = kit(_cone)
def _saw(k):
    for y_ in (.55, .92): k.quad((-1.2, y_, .05), (2.4, 0, 0), (0, .24, 0), "marks", (.55, .55, .55), uv0=(.02, .98), uv1=(.48, .86)); k.quad((1.2, y_, -.05), (-2.4, 0, 0), (0, .24, 0), "marks", (.55, .55, .55), uv0=(.02, .98), uv1=(.48, .86)); k.box((0, y_, 0), (2.4, .24, .09), "wood", (.8, .8, .8), 1.4, faces="Yy")
    for s_ in (-1, 1): [k.box((s_ * 1.0, 0, z_ * .30), (.08, 1.22, .05), "wood", (.7, .7, .7), 1.4, pitch=-z_ * .24) for z_ in (-1, 1)]; k.box((s_ * 1.0, 1.18, 0), (.16, .16, .12), "container", (1.1, .62, .06), 1)
SAW = kit(_saw)
def _shelter(k):
    for x_ in (-2.0, 2.0): k.box((x_, 0, -.62), (.08, 2.45, .08), "metal", DARK_, 1.6); k.box((x_, 0, .62), (.08, 2.45, .08), "metal", DARK_, 1.6)
    k.box((0, 2.45, 0), (4.4, .12, 1.6), "metal", (.16, .17, .19), 1.6); k.box((0, .45, -.42), (2.6, .06, .40), "wood", (.7, .7, .7), 1.4); [k.box((x_, 0, -.42), (.06, .45, .3), "metal", DARK_, 1.6) for x_ in (-1.1, 1.1)]; [k.box((0, y_, -.62), (4.0, .05, .05), "metal", DARK_, 1.6) for y_ in (.25, 1.3, 2.1)]; k.box((2.02, .35, 0), (.16, 1.9, 1.16), "metal", DARK_, 1.6)
    for s_, u_ in ((1, 0), (-1, 512)): k.quad((2.02 + s_ * .085, .45, s_ * .5), (0, 0, -s_ * 1.0), (0, 1.7, 0), "signs1", (.8, 1, 1), uv0=((u_ + 150) / 1024, 1 - 1e-3), uv1=((u_ + 362) / 1024, .752))
SHELTER = kit(_shelter)
def _phone(k):
    k.box((0, 0, 0), (.92, .10, .92), "metal", DARK_, 1.6); k.box((0, 2.1, 0), (.96, .30, .96), "container", (.55, .07, .06), 2); [k.box((a_ * .42, .1, b_ * .42), (.09, 2.0, .09), "container", (.55, .07, .06), 2) for a_ in (-1, 1) for b_ in (-1, 1)]; [k.box((0, y_, -.42), (.8, .06, .04), "container", (.55, .07, .06), 2) for y_ in (.6, 1.1, 1.6)]; [k.box((a_ * .42, y_, 0), (.04, .06, .8), "container", (.55, .07, .06), 2) for a_ in (-1, 1) for y_ in (.6, 1.1, 1.6)]; k.box((0, 1.0, -.30), (.42, .62, .16), "metal", (.3, .3, .32), 1.6)
PHONE = kit(_phone)
def _mail(k): [k.box((a_ * .2, 0, b_ * .2), (.07, .25, .07), "metal", DARK_, 1) for a_ in (-1, 1) for b_ in (-1, 1)]; k.extrude([(-.28, .25), (.28, .25), (.28, 1.05), (.18, 1.22), (0, 1.28), (-.18, 1.22), (-.28, 1.05)][::-1], .56, "container", (.07, .15, .36), 2.0); k.box((0, 1.0, .285), (.40, .05, .03), "metal", DARK_, 1)
MAIL = kit(_mail)
def _pole(k):
    k.cyl((0, 0, 0), (0, 9.4, 0), .16, .11, "wood", (.42, .38, .34), 1.0, 7); k.box((0, 8.5, 0), (2.5, .14, .12), "wood", (.42, .38, .34), 1.4); k.box((0, 7.7, 0), (1.7, .12, .12), "wood", (.42, .38, .34), 1.4); [k.cyl((x_, 8.64, 0), (x_, 8.84, 0), .05, .03, "stucco", (.4, .5, .5), 1, 6) for x_ in (-1.1, -.4, .4, 1.1)]; k.cyl((.38, 6.6, 0), (.38, 7.5, 0), .25, .25, "metal", (.42, .43, .42), 1.6, 9)
POLE = kit(_pole)
def _light3(k):
    """A traffic light on its arm"""
    k.cyl((0, 0, 0), (0, 5.6, 0), .10, .08, "metal", DARK_, 1.6, 7); k.cyl((0, 5.45, 0), (3.6, 5.75, 0), .06, .045, "metal", DARK_, 1.6, 6); k.box((3.3, 4.75, .02), (.34, .98, .26), "metal", (.09, .09, .08), 1.6)
    for i_, c_ in enumerate(((1, .06, .03), (1, .50, .04), (.05, .9, .35))): k.cyl((3.3, 5.56 - i_ * .30, .15), (3.3, 5.56 - i_ * .30, .22), .115, .115, "metal", np.array(c_) * (.75 if i_ == 1 else .10), 1, 9)
LIGHT3 = kit(_light3)
def _rock(seed, d=1):
    import trimesh; m = trimesh.creation.icosphere(d, 1.0); r = np.random.default_rng(seed); q = m.vertices.copy(); n_ = fbm(q * 1.1 + seed * 7, 1, 3, seed); q = q * (1 + .55 * n_[:, None]) * r.uniform(.7, 1.3, 3) * [1, .62, 1]; f = np.asarray(m.faces); N = nrm_verts(q, f); return dict(pos=q.astype(np.float32), nrm=N.astype(np.float32), tan=np.tile(np.array([1, 0, 0, 1], np.float32), (len(q), 1)), uv=(q[:, [0, 1]] * .5 + q[:, [2, 2]] * .4).astype(np.float32), idx=f.astype(np.int32), layer=np.full(len(q), L["concrete"], np.int32), tint=np.tile(np.array([.62, .55, .48], np.float32), (len(q), 1)))
ROCKS = [_rock(i_) for i_ in range(4)]; PEBBLES = [_rock(i_ + 9, 0) for i_ in range(4)]
def cable(a, b, sag=.7, c=(.05, .05, .055)):
    a, b = np.array(a, float), np.array(b, float); n = 6; t = np.linspace(0, 1, n + 1); P_ = a + (b - a) * t[:, None]; P_[:, 1] -= sag * 4 * t * (1 - t); k = Kit(); [k.cyl(P_[i_], P_[i_ + 1], .018, .018, "metal", c, 1, 3, False) for i_ in range(n)]; w.mesh(k.done(), (0, 0, 0))
STEAM = []                                                                  # x y z size: warm air from the drains, smoke from wrecks
for (i_, (x0, x1)) in enumerate(XS):
    for (j_, (z0, z1)) in enumerate(ZS):
        for e in range(4):                                                  # along each pavement
            along = (x1 - x0) if e < 2 else (z1 - z0); P2 = lambda q, off: ((x0 + q, z0 + off) if e == 0 else (x0 + q, z1 - off) if e == 1 else (x0 + off, z0 + q) if e == 2 else (x1 - off, z0 + q)); face = [math.pi, 0, -HALF_LANE, HALF_LANE][e]
            for _ in range(2):
                k_ = D_.random(); q = D_.uniform(5, along - 5); x, z = P2(q, 1.15)
                if not (abs(float(w.H[int(z + 256), int(x + 256)]) - .10) < .06 and abs(x) < 190): continue
                if k_ < .15: put(SHELTER, x, z, face, 1, .1, col=(4.4, 2.5, 1.5)); q_ = rot_y(face) @ np.array([2.02, 0, 0]); w.light((x + q_[0] * 1.0, 1.4, z + q_[2] * 1.0), (.9, .85, .7), 40, .3); MIRROR.append([x + q_[0], 1.4, z + q_[2], .7, .66, .5])
                elif k_ < .27: put(PHONE, x, z, face + math.pi, 1, .1, col=(.95, 2.4, .95)); w.light((x, 1.9, z), (1, .9, .7), 14, .1)
                elif k_ < .42: put(MAIL, x, z, face, 1, .1, col=(.58, 1.28, .58))
                elif k_ < .60: put("trashcan", x, z, D_.uniform(0, 6), 1.2, .1); put("trashbag", x + .7, z + .2, D_.uniform(0, 6), 1.3, .1, col=None); put("trashbag", x - .5, z + .5, D_.uniform(0, 6), 1.1, .1, col=None)
                elif k_ < .72: put(DUMP, *P2(q, 2.0), face, 1, .1, col=(1.95, 1.3, 1.4))
        for x, z, y_ in ((x0 + .5, z0 + .5, math.pi), (x1 - .5, z1 - .5, 0), (x1 - .5, z0 + .5, HALF_LANE), (x0 + .5, z1 - .5, -HALF_LANE)):
            if D_.random() < .42 and abs(x) < 150: put(LIGHT3, x, z, y_, 1, .1, col=(.3, 5, .3)); q_ = rot_y(y_) @ np.array([3.3, 0, .3]); HALO.append([x + q_[0], 5.36, z + q_[2], .9, .42, .05, 1.5, 1.5]); MIRROR.append([x + q_[0], 5.3, z + q_[2], .9, .45, .05]); w.light((x + q_[0] * 1.02, 5.2, z + q_[2] * 2), (1, .5, .08), 16, .1)
for x0, z0, x1, z1 in ROADS[:8]:
    for _ in range(3):
        x, z = D_.uniform(x0 + 1, x1 - 1), D_.uniform(z0 + 1, z1 - 1)
        if open_(x, z): STEAM.append([x, .05, z, D_.uniform(1.0, 1.7), 0]); flat(x, z, .95, .95, 0, (0, 256, 256, 256))
for x, z, y_, n_ in ((0, -62, 0, 3), (-52, -107, HALF_LANE, 2), (52, -101, HALF_LANE + .3, 2), (-100, -152, 0, 2), (0, -192, .2, 3), (60, 0, HALF_LANE, 2), (0, 62, 0, 2), (66, 116, HALF_LANE, 2), (120, 118, HALF_LANE + .2, 2), (52, -238, 0, 2)):
    for i_ in range(n_): q_ = rot_y(y_) @ np.array([(i_ - (n_ - 1) / 2) * 2.9, 0, D_.uniform(-.3, .3)]); put(SAW, x + q_[0], z + q_[2], y_ + D_.uniform(-.25, .25), 1, col=(2.4, 1.15, .5)); [put(CONE, x + q_[0] + D_.uniform(-1.6, 1.6), z + q_[2] + D_.uniform(-2, 2), 0, 1, col=None, tilt=None if D_.random() < .7 else np.array([[0, -1, 0], [1, 0, 0], [0, 0, 1.0]]) @ np.eye(3)) for _ in range(2)]
    HALO.append([x + q_[0], 1.28, z + q_[2], .9, .45, .05, 1.1, 1.1])
# wires along the outer streets and through the suburb
for a_, b_, n_ in (((62, 111), (194, 111), 7), ((62, 126), (194, 126), 7), ((61, 130), (61, 234), 5), ((62, -57.4), (62, 62), 5), ((-104.6, -58.5), (-104.6, -198), 6), ((56.4, -58), (56.4, -200), 6)):
    pts_ = [np.array([a_[0] + (b_[0] - a_[0]) * t_, 0, a_[1] + (b_[1] - a_[1]) * t_]) for t_ in np.linspace(0, 1, n_)]; y_ = math.atan2(b_[0] - a_[0], b_[1] - a_[1])
    for i_, q in enumerate(pts_):
        q[1] = gy(q[0], q[2])
        put(POLE, q[0], q[2], y_, 1, q[1] - .1, col=(.34, 9, .34))
        if i_: [cable(pts_[i_ - 1] + rot_y(y_) @ np.array([o_, 8.75, 0]), q + rot_y(y_) @ np.array([o_, 8.75, 0]), .9) for o_ in (-1.1, .4, 1.1)]
for x0, z0, x1, z1 in ROADS[1:4]:                                          # and across the downtown streets
    for z in np.arange(-226, -64, 27):
        if all(abs(z - q) > 9 for q in (-104, -150, -196)) and D_.random() < .8: a_, b_ = 5.4 + D_.uniform(0, .6), 5.4 + D_.uniform(0, .6); cable((x0 - 3.6, a_ + D_.uniform(0, 2), z), (x1 + 3.6, b_ + D_.uniform(0, 2), z + D_.uniform(-3, 3)), .8)
for f_ in w.fires: STEAM.append([f_[0], f_[1] + 1.3 * f_[3], f_[2], 1.5 * f_[3], 1])
# stones and clods wherever nothing is paved
for _ in range(1500):
    x, z = D_.uniform(-246, 246, 2); i_, j_ = int(z + 256), int(x + 256)
    if SP[2 * i_ + 1, 2 * j_ + 1, 2] * (1 - SP[2 * i_ + 1, 2 * j_ + 1, 3]) < .5 or max(abs(x), abs(z)) < 34 or not open_(x, z, .2): continue
    s_ = .10 + .55 * D_.random() ** 5; w.mesh((ROCKS if s_ > .34 else PEBBLES)[D_.integers(4)], (x, gy(x, z) + s_ * .12, z), D_.uniform(0, 6.28), s_, np.array([1, 1, 1]) * D_.uniform(.6, 1.05), (s_ * 1.7, s_ * .9, s_ * 1.7) if s_ > .4 else None)
print("steam", len(STEAM))
# grass wherever the ground is earth, in clumps; reeds round the crater
clump = fbm(np.stack([cx.ravel() * .09, cz.ravel() * .09, np.zeros(cx.size)], 1), 1, 3, 77).reshape(512, 512); dirt_ = SP[1::2, 1::2, 2] * (1 - SP[1::2, 1::2, 3]); n_ = 0
for _ in range(60000):
    x, z = D_.uniform(-246, 246, 2); i_, j_ = int(z + 256), int(x + 256)
    if dirt_[i_, j_] < .55 or clump[i_, j_] < -.02 + D_.uniform(-.1, .25) or max(abs(x), abs(z)) < 30 or not open_(x, z, .25): continue
    far_ = math.hypot(x - CR[0], z - CR[1]); GRASS.append([x, gy(x, z), z, D_.uniform(0, 6.28), D_.uniform(.45, 1.05) * (1.25 if far_ < 70 else 1), D_.integers(8, 12) if far_ < 72 and D_.random() < .5 else D_.choice([0, 1, 2, 3, 0, 1, 2, 3, 4, 5])]); n_ += 1
    if n_ > 7200: break
print("grass", len(GRASS))
# the Yard's outer walls say which way is safe
for s_ in (-1, 1):
    for q in (-15.5, 15.5):
        for o_, a_ in (((q, 1.5, s_ * (Y + .42)), (s_, 0, 0)), ((s_ * (Y + .42), 1.5, q), (0, 0, -s_))): tag(o_, a_, 4.6 if (q > 0) == (s_ > 0) else 3.6, 1 if (q > 0) == (s_ > 0) else 0)

# -------------------------------------------------------------------- ground mesh
PG = []
for j in range(128):
    for i in range(128):
        PG.append((i, j))
gv = np.stack([lx.ravel(), G.ravel(), lz.ravel()], 1); gi = []
for j in range(128): i = np.arange(128); a = j * 129 + i; b, c, d_ = a + 1, a + 130, a + 129; gi.append(np.stack([np.stack([a, c, b], 1), np.stack([a, d_, c], 1)], 1).reshape(-1, 3))
gi = np.concatenate(gi); gn = nrm_verts(gv, gi); assert gn[:, 1].min() > 0
w.H[:2] = 30; w.H[-2:] = 30; w.H[:, :2] = 30; w.H[:, -2:] = 30

# -------------------------------------------------------------------- write out
SP /= SP.sum(-1, keepdims=True)
sz_ = {}
for p in w.parts: key = (p["kind"], len(p["idx"])); sz_[key] = sz_.get(key, 0) + len(p["idx"])
print("biggest groups (piece size: total):", sorted(((k_[1], v) for k_, v in sz_.items()), key=lambda q: -q[1])[:14])
kinds = ["solid", "floor", "decal", "card", "wire", "far", "proxy"]; out = {}
for kd in kinds:
    ps = [p for p in w.parts if p["kind"] == kd]
    if not ps: continue
    off = np.cumsum([0] + [len(p["pos"]) for p in ps[:-1]])
    for k_ in ("pos", "nrm", "tan", "uv", "layer", "tint"): out[f"{kd}_{k_}"] = np.concatenate([p[k_] for p in ps])
    out[f"{kd}_fac"] = np.concatenate([p["fac"] if "fac" in p else np.zeros((len(p["pos"]), 4), np.float32) for p in ps])
    out[f"{kd}_idx"] = np.concatenate([p["idx"] + o for p, o in zip(ps, off)]); out[f"{kd}_part"] = np.concatenate([np.full(len(p["idx"]), i, np.int32) for i, p in enumerate(ps)])
    print(kd, len(ps), "pieces", len(out[f"{kd}_idx"]), "tris", len(out[f"{kd}_pos"]), "verts")
np.savez(os.path.join(HERE, "..", "build", "world_raw.npz"), ground_pos=gv, ground_idx=gi, ground_nrm=gn, ground_h=G, splat=SP, H=w.H, boxes=np.array([np.concatenate([c, h, [y]]) for c, h, y in w.boxes]), ramps=np.array(RAMPS), heaps=np.array(HEAPS),
         lights=np.array([np.concatenate([p, c, [e, r]]) for p, c, e, r in w.lights]), fires=np.array(w.fires), glows=np.array(w.glows), lamps=np.array(w.lamps), mirror=np.array(MIRROR, np.float32).reshape(-1, 6), grass=np.array(GRASS, np.float32), halo=np.array(HALO, np.float32), veh=np.array(VEH, np.float32), steam=np.array(STEAM, np.float32), **out)
json.dump(w.points, open(os.path.join(HERE, "..", "build", "points.json"), "w"))
print(len(VEH), "vehicles", {k_: sum(1 for q in VEH if q[0] == i_) for i_, k_ in enumerate(KINDS_)}); print(len(w.boxes), "boxes", len(w.lights), "lights", {k_: len(v) for k_, v in w.points.items()})

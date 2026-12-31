"""Builds the two texture sheets the whole map is painted with (Godot slices them into texture arrays).

world_albedo.png  1024 px layers: colour, alpha = glow mask (lit windows, alien veins)
world_nre.png      512 px layers: normal xy, roughness, metal
Scanned surfaces and props: Poly Haven (CC0). Facades, dirt and alien tissue are painted here by code.
"""
import os, sys, json
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom, map_coordinates
from noise3 import fbm, perlin, ridged, worley, smooth, mix, warp
PH = os.environ.get("POLYHAVEN", os.path.join(HERE, "..", "..", "SourceAssets", "PolyHaven", "textures"))
CITY = os.path.join(HERE, "source", "textures"); os.makedirs(os.path.join(HERE, "..", "build", "preview"), exist_ok=True)
S = 1024


def lin(c): c = np.asarray(c, np.float32); return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
def srgb(c): c = np.clip(c, 0, 1); return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)

def load(name, kind):
    for p in (f"{PH}/{name}/{name}_{kind}_1k.jpg", f"{CITY}/{name}_{kind}_1k.jpg"):
        if os.path.exists(p):
            im = Image.open(p).convert("RGB")
            if im.size != (S, S): im = im.resize((S, S), Image.LANCZOS)
            return np.asarray(im, np.float32) / 255
    return None

def scan(name, metal=None, normal_from=None):
    a = lin(load(name, "diff")); n = load(name, "nor_gl"); r = load(name, "arm")
    if n is None: n = normal_of(-gaussian_filter(a.mean(-1), 1.0) * .02 * -1, 2.0)
    if r is None: r = np.stack([np.ones((S, S)), np.full((S, S), .8), np.zeros((S, S))], -1).astype(np.float32)
    ao = r[..., 0:1]
    return dict(col=a * (.55 + .45 * ao), nrm=n[..., :2], rough=r[..., 1], metal=r[..., 2] if metal is None else np.full((S, S), metal, np.float32), glow=np.zeros((S, S), np.float32))

def normal_of(h, metres):
    """h in metres over a tile `metres` wide -> normal xy 0..1 (OpenGL style)."""
    px = metres / h.shape[0]
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * px); gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * px)
    n = np.stack([-gx, gy, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return (n[..., :2] * .5 + .5).astype(np.float32)

def grid(freq_tile=1.0):
    u, v = np.meshgrid((np.arange(S) + .5) / S, (np.arange(S) + .5) / S)
    return u.astype(np.float32), v.astype(np.float32)

def tnoise(fn, scale, seed=0, **k):
    """Noise that tiles: sampled on a torus."""
    u, v = grid(); a, b = u * 2 * np.pi, v * 2 * np.pi; r = scale / (2 * np.pi)
    p = np.stack([np.cos(a) * r + np.cos(b) * r * .0 , np.sin(a) * r, np.cos(b) * r], -1).reshape(-1, 3)
    q = np.stack([np.sin(b) * r + 17.3, np.zeros(S * S, np.float32), np.zeros(S * S, np.float32)], -1)
    return tile4(fn, u, v, scale, seed, **k)

def tile4(fn, u, v, scale, seed, **k):
    """Blend four shifted copies so the edges meet."""
    def f(x, y): return fn(np.stack([x * scale, y * scale, np.full_like(x, seed * 3.7)], -1).reshape(-1, 3), 1.0, **k).reshape(S, S)
    wu, wv = u, v
    return ((1 - wu) * (1 - wv) * f(u, v) + wu * (1 - wv) * f(u - 1, v) + (1 - wu) * wv * f(u, v - 1) + wu * wv * f(u - 1, v - 1)) / np.sqrt((1 - wu) ** 2 + wu ** 2) / np.sqrt((1 - wv) ** 2 + wv ** 2)


class Relief:
    """Paints a flat wall panel as a height map with materials, then derives its normals and shading."""

    def __init__(self, metres, base, tint=(1, 1, 1), scale=1.0, height=0.0):
        self.m = metres; self.h = np.zeros((S, S), np.float32) + height
        self.col = np.zeros((S, S, 3), np.float32); self.rough = np.full((S, S), .85, np.float32); self.metal = np.zeros((S, S), np.float32); self.glow = np.zeros((S, S), np.float32)
        self.fill(np.ones((S, S), bool), base, tint, scale)

    def fill(self, mask, mat, tint=(1, 1, 1), scale=1.0, detail=1.0):
        """mat: (texture dict, texture width in metres) or a colour."""
        t = np.asarray(tint, np.float32)
        if isinstance(mat, tuple) and isinstance(mat[0], dict):
            tex, w = mat; k = self.m / w * scale
            yy, xx = np.nonzero(mask); sy, sx = (yy * k).astype(int) % S, (xx * k).astype(int) % S
            self.col[yy, xx] = tex["col"][sy, sx] * t; self.rough[yy, xx] = tex["rough"][sy, sx]; self.metal[yy, xx] = tex["metal"][sy, sx]
            g = tex["col"].mean(-1)[sy, sx]; self.h[yy, xx] += (g - g.mean()) * .012 * detail
        else:
            self.col[mask] = lin(np.asarray(mat, np.float32)) * t

    def rect(self, x0, y0, x1, y1, h=None, mat=None, tint=(1, 1, 1), bevel=.0, rough=None, metal=None, add=False, detail=1.0, scale=1.0):
        """Metres, origin bottom left. h: surface height (m) relative to the wall face."""
        p = S / self.m
        a, b, c, d = [int(round(q * p)) for q in (x0, x1, self.m - y1, self.m - y0)]
        a, b, c, d = max(a, 0), min(b, S), max(c, 0), min(d, S)
        if b <= a or d <= c: return
        m = np.zeros((S, S), bool); m[c:d, a:b] = True
        if h is not None:
            if add: self.h[m] += h
            else: self.h[m] = h
            if bevel > 0:
                bp = max(1, bevel * p); yy, xx = np.mgrid[c:d, a:b]; e = np.minimum.reduce([xx - a, b - 1 - xx, yy - c, d - 1 - yy]) / bp
                self.h[c:d, a:b] -= np.clip(1 - e, 0, 1) * bevel * .7
        if mat is not None: self.fill(m, mat, tint, scale, detail)
        if rough is not None: self.rough[m] = rough
        if metal is not None: self.metal[m] = metal
        return m

    def finish(self, grime=.6, streaks=True, seed=1):
        h = self.h
        # Occlusion: how far a point sits below its surroundings
        occ = np.zeros_like(h)
        for r, k in ((4, .9), (14, 1.0), (40, .7)): occ += k * np.clip(gaussian_filter(h, r, mode="wrap") - h, 0, .30) / .16
        ao = np.exp(-occ * 1.1)
        # Dirt washes down from ledges
        src = np.clip(h - np.roll(h, 6, 0), 0, .1) * 0 + np.clip(gaussian_filter(h, 2) - np.roll(gaussian_filter(h, 2), -8, 0), 0, .2) * 9
        run = np.zeros_like(h); acc = np.zeros(S, np.float32)
        nz = tile4(perlin, *grid(), 60, seed)[S // 2]; st = .55 + .9 * np.abs(nz)
        for y in range(S):
            acc = np.maximum(acc * (.9955 - .004 * np.abs(nz)), src[y] * st); run[y] = acc
        n = tile4(fbm, *grid(), 7, seed + 3, octaves=5)
        dirt = np.clip(run * grime * 1.1 + np.clip(n * .8, 0, 1) * grime * .5, 0, .85)[..., None]
        col = self.col * ao[..., None] * (1 - dirt) + lin((.115, .10, .085)) * dirt
        rough = np.clip(self.rough + dirt[..., 0] * .25, .05, 1)
        return dict(col=col, nrm=normal_of(h, self.m), rough=rough, metal=self.metal * (1 - dirt[..., 0]), glow=self.glow)


rng = np.random.default_rng(12)


def glass(R, x0, y0, x1, y1, depth, lit=1.0, broken=False, panes=(2, 3), frame=(.20, .19, .18), curtain=None, fr=.05):
    """A window set `depth` metres back with its frame, panes and (as glow) the light behind it."""
    R.rect(x0, y0, x1, y1, -depth, (.03, .035, .045), rough=.10, metal=0.0, detail=0)
    p = S / R.m; a, b, c, d = int(x0 * p), int(x1 * p), int((R.m - y1) * p), int((R.m - y0) * p)
    yy, xx = np.mgrid[c:d, a:b]; u = (xx - a) / (b - a); v = (yy - c) / (d - c)
    # Faint interior: darker top corners, a reflection gradient
    R.col[c:d, a:b] = (lin((.05, .06, .08))[None, None] * (1.5 - v[..., None]) + lin((.10, .12, .16)) * (np.abs((u + v * .4) % .7 - .3) < .06)[..., None] * .5)
    g = lit * (.55 + .45 * (1 - v)) * (1 - .35 * np.abs(u - .5) * 2)
    if curtain:
        m = (np.abs(u - .5) > .5 - curtain * (.6 + .4 * np.sin(v * 3))) ; fold = .6 + .4 * np.sin(u * 160)
        R.col[c:d, a:b][m] = (lin((.36, .30, .24)) * fold[..., None])[m]; g = np.where(m, g * .45 * fold, g); R.rough[c:d, a:b][m] = .9
    R.glow[c:d, a:b] = g
    if broken:
        w = worley(np.stack([u * 5, v * 7, np.full_like(u, 2.2)], -1).reshape(-1, 3), 1.0, 8, True); e = (w[1] - w[0]).reshape(u.shape); r = np.hypot(u - .45, (v - .5) * 1.3) + .2 * (e - .3)
        hole = r < .33; R.col[c:d, a:b][hole] = lin((.012, .012, .014)); R.glow[c:d, a:b][hole] *= .2; R.rough[c:d, a:b][hole] = .95; crack = (e < .05) & ~hole; R.col[c:d, a:b][crack] = lin((.42, .46, .5))
    nx, ny = panes; f = frame
    for i in range(nx + 1): x = x0 + (x1 - x0) * i / nx; w = fr if i in (0, nx) else fr * .6; R.rect(max(x - w / 2, x0), y0, min(x + w / 2, x1), y1, -depth + .035, f, bevel=.006, rough=.6, detail=0); 
    for j in range(ny + 1): y = y0 + (y1 - y0) * j / ny; w = fr if j in (0, ny) else fr * .6; R.rect(x0, max(y - w / 2, y0), x1, min(y + w / 2, y1), -depth + .035, f, bevel=.006, rough=.6, detail=0)
    for i in range(nx + 1): x = x0 + (x1 - x0) * i / nx; w = fr if i in (0, nx) else fr * .6; m = R.rect(max(x - w / 2, x0), y0, min(x + w / 2, x1), y1); R.glow[m] = 0
    for j in range(ny + 1): y = y0 + (y1 - y0) * j / ny; w = fr if j in (0, ny) else fr * .6; m = R.rect(x0, max(y - w / 2, y0), x1, min(y + w / 2, y1)); R.glow[m] = 0


def boards(R, x0, y0, x1, y1, z, seed):
    r = np.random.default_rng(seed); y = y0 + .05
    while y < y1 - .1:
        w = r.uniform(.16, .24); t = r.uniform(-.04, .04); c = r.uniform(.30, .46)
        R.rect(x0 - .08 + r.uniform(0, .08), y, x1 + .08 - r.uniform(0, .08), y + w, z + r.uniform(0, .02), (c, c * .78, c * .58), bevel=.006, rough=.9, detail=0)
        g = R.rect(x0 - .1, y, x1 + .1, y + w); R.glow[g] = 0; y += w + r.uniform(.01, .16)


def facade_brick(M):
    R = Relief(6.4, (M["brick"], 2.0), (.80, .74, .72)); stone = (M["stucco"], 2.5)
    for j in range(2):
        for i in range(2):
            x, y = i * 3.2 + .85, j * 3.2 + .85; w, h = 1.5, 1.75
            R.rect(x - .14, y - .02, x + w + .14, y + h + .02, .03, stone, (.62, .57, .50), .01); glass(R, x, y, x + w, y + h, .18, 1, (i, j) == (1, 0), (2, 2), (.24, .21, .18), .22 if (i, j) == (0, 1) else None, .07)
            R.rect(x - .24, y - .22, x + w + .24, y - .04, .14, stone, (.66, .61, .54), .02); R.rect(x - .22, y + h + .02, x + w + .22, y + h + .30, .07, stone, (.64, .59, .52), .02); R.rect(x + w / 2 - .14, y + h + .0, x + w / 2 + .14, y + h + .36, .11, stone, (.68, .62, .55), .02)
            if (i, j) == (0, 0): boards(R, x, y, x + w, y + h, -.02, 5)
        R.rect(0, j * 3.2 + .0, 6.4, j * 3.2 + .16, .06, stone, (.58, .53, .47), .02)
    R.rect(3.02, 0, 3.12, 6.4, .10, (.17, .16, .15), bevel=.04, rough=.5, metal=.6, detail=0)
    return R.finish(.75, seed=3)

def facade_plaster(M):
    st = (M["stucco"], 3.0); R = Relief(6.4, st, (.80, .77, .70))
    for j in range(2):
        for i in range(2):
            x, y = i * 3.2 + 1.0, j * 3.2 + .35; w, h = 1.2, 2.25
            R.rect(x - .18, y - .05, x + w + .18, y + h + .20, .05, st, (.95, .92, .86), .015); glass(R, x, y, x + w, y + h, .20, 1, (i, j) == (0, 0), (2, 4), (.70, .67, .60), .18 if i else None, .06)
            for s in (-1, 1):
                a = x - .62 if s < 0 else x + w + .06
                if not (i == 1 and j == 0 and s > 0):
                    R.rect(a, y, a + .56, y + h, .05, (.19, .27, .25), bevel=.01, rough=.7, detail=0)
                    for q in np.arange(y + .08, y + h - .06, .075): R.rect(a + .06, q, a + .50, q + .045, .035, (.22, .31, .28), bevel=.012, rough=.7, detail=0)
            R.rect(x - .30, y + h + .20, x + w + .30, y + h + .36, .16, st, (.98, .95, .9), .03)
            R.rect(x - .22, y - .14, x + w + .22, y - .02, .20, (.12, .12, .13), bevel=.02, rough=.5, metal=.7, detail=0)
        R.rect(0, j * 3.2 + .0, 6.4, j * 3.2 + .10, .08, st, (.9, .87, .8), .02)
    return R.finish(.8, seed=9)

def facade_office(M):
    c = (M["precast"], 3.0); R = Relief(6.4, c, (.72, .74, .78))
    for j in range(2):
        y = j * 3.2 + 1.05
        for i in range(4):
            x = i * 1.6 + .06; glass(R, x, y, x + 1.48, y + 1.85, .22, 1, (i, j) in ((2, 0), (0, 1)), (1, 1), (.14, .15, .17), .16 if (i + j) % 3 == 0 else None, .06)
            if (i, j) == (3, 0): 
                for q in np.arange(y + .5, y + 1.8, .06): m = R.rect(x + .05, q, x + 1.42, q + .042, -.16, (.42, .42, .40), bevel=.006, rough=.6, detail=0); R.glow[m] *= .25
            R.rect(i * 1.6 - .07, j * 3.2, i * 1.6 + .07, j * 3.2 + 3.2, .06, (M["metal"], 1.5), (.30, .31, .34), .02, detail=.3)
        R.rect(6.33, j * 3.2, 6.4, j * 3.2 + 3.2, .06, (M["metal"], 1.5), (.30, .31, .34), .02, detail=.3); R.rect(0, y - .14, 6.4, y - .02, .10, c, (.86, .87, .9), .03); R.rect(0, y + 1.86, 6.4, y + 2.02, .08, c, (.84, .85, .88), .03)
    return R.finish(.8, seed=17)

def facade_industrial(M):
    R = Relief(6.4, (M["rustiron"], 2.4), (.62, .60, .58), detail) if False else Relief(6.4, (M["rustiron"], 2.4), (.72, .70, .68))
    x = np.arange(S) / S * 6.4; R.h += (.022 * np.sin(x * 2 * np.pi / .16))[None]
    for i in range(2):
        x0 = i * 3.2 + .35; glass(R, x0, 3.7, x0 + 2.5, 5.7, .06, 1, i == 0, (5, 4), (.23, .20, .17), None, .05); R.rect(x0 - .10, 3.58, x0 + 2.6, 3.70, .09, (M["metal"], 1.5), (.4, .38, .36), .02)
        if i: m = R.rect(x0 + .5, 4.2, x0 + 1.0, 4.7, -.03, (.03, .03, .03), rough=.9, detail=0); R.glow[m] = .1
    for y in (.0, 3.0, 6.1): R.rect(0, y, 6.4, y + .22, .08, (M["rust"], 1.5), (.55, .5, .48), .03)
    for xx in (.0, 3.1, 6.22): R.rect(xx, 0, xx + .18, 6.4, .10, (M["rust"], 1.5), (.50, .46, .44), .03)
    return R.finish(.9, seed=23)

def shopfront(M):
    """Two ground floors stacked in one layer: lower half shop window, upper half shutters. 6.4 m x 3.2 m each."""
    st = (M["stucco"], 2.5); R = Relief(6.4, (M["dconc"], 3.0), (.62, .60, .58))
    # -- lower half: glazed shop
    R.rect(.25, .55, 6.15, 2.45, -.05, (.10, .11, .12), rough=.5, detail=0)
    for i, (a, b) in enumerate(((.3, 2.15), (2.2, 4.0), (4.95, 6.1))): glass(R, a, .60, b, 2.40, .12, 1, i == 1, (1, 1), (.16, .17, .18), None, .07)
    glass(R, 4.05, .06, 4.9, 2.40, .22, 1, False, (1, 2), (.20, .13, .09), None, .10); R.rect(4.76, 1.05, 4.80, 1.35, -.12, (.6, .5, .3), rough=.3, metal=1, detail=0)
    R.rect(.25, .06, 4.0, .56, .02, (M["pshut"], 1.5), (.35, .20, .17), .02, detail=.2); R.rect(4.95, .06, 6.15, .56, .02, (M["pshut"], 1.5), (.35, .20, .17), .02, detail=.2)
    R.rect(.1, 2.50, 6.3, 3.08, .12, (.36, .09, .07), bevel=.03, rough=.55, detail=0)
    for k, x in enumerate(np.linspace(.9, 5.2, 9)): 
        if k != 4: m = R.rect(x, 2.62, x + (.30 if k % 3 else .20), 2.96, .16, (.86, .80, .66), bevel=.02, rough=.5, detail=0); R.glow[m] = .55 if k in (0, 1, 3, 6) else .0
    boards(R, 2.2, .7, 4.0, 2.3, -.05, 8)
    # -- upper half: roller shutters and a steel door
    for a, b in ((.3, 2.9), (3.1, 4.9)):
        R.rect(a - .10, 3.2, b + .10, 6.12, .05, (.24, .24, .25), bevel=.02, rough=.5, metal=.7, detail=0); R.rect(a, 3.24, b, 5.95, -.06, (M["pshut"], 1.9), (.62, .64, .66), detail=.4)
        p = S / 6.4; ys = slice(int((6.4 - 5.95) * p), int((6.4 - 3.24) * p)); xs = slice(int(a * p), int(b * p)); yy = np.arange(ys.start, ys.stop) / p; R.h[ys, xs] += (.018 * np.abs(np.sin(yy * np.pi / .10)))[:, None]
    R.rect(5.2, 3.24, 6.1, 5.4, -.05, (M["metal"], 1.6), (.34, .30, .24), .02, detail=.4); R.rect(5.95, 4.2, 6.02, 4.45, .0, (.5, .5, .5), rough=.3, metal=1, detail=0)
    R.rect(5.15, 5.55, 6.15, 6.0, .06, (.18, .19, .2), bevel=.02, rough=.5, detail=0); m = R.rect(5.25, 5.65, 6.05, 5.9, .07, (.9, .85, .7), rough=.3, detail=0); R.glow[m] = .8
    # graffiti
    u, v = grid(); g = np.zeros((S, S, 3), np.float32); tag = (np.abs(np.sin(u * 26 + 2.2 * np.sin(v * 31))) * np.abs(np.cos(v * 24 + 1.5 * np.sin(u * 40))) > .60) & (u > .07) & (u < .42) & (v > .16) & (v < .36)
    R.col[tag] = R.col[tag] * .35 + lin((.75, .22, .12)) * .65
    return R.finish(.8, seed=31)


def car_paint():
    """Near-smooth and tintable, with grime in streaks and a few chips down to bare metal."""
    r = np.random.default_rng(12); u, v = grid(); g = tile4(fbm, u, v, 4, 3, octaves=5); f = tile4(fbm, u, v, 26, 5, octaves=3); st = gaussian_filter(r.normal(size=(S, S)), (70, 1.2), mode="wrap"); st /= st.std(); grime = smooth(.0, .9, g * 1.4 + .16 * st + .3 * f); chips = smooth(.42, .52, tile4(fbm, u, v, 44, 8, octaves=3) + .35 * g); scr = np.zeros((S, S))
    for _ in range(60):
        x, y, a, n = r.uniform(0, S), r.uniform(0, S), r.normal(0, .12), int(r.uniform(30, 220)); t = np.arange(n); scr[(y + np.sin(a) * t).astype(int) % S, (x + np.cos(a) * t).astype(int) % S] = 1
    scr = np.clip(gaussian_filter(scr, .7, mode="wrap") * 1.6, 0, 1); val = .62 - .26 * grime + .10 * scr + .03 * f; col = np.repeat(val[..., None], 3, -1) * (1 - .25 * grime[..., None] * np.array([0, .25, .5])); col = col * (1 - chips[..., None] * .85) + np.array([.30, .20, .14]) * chips[..., None] * .85
    return dict(col=np.clip(col, 0, 1), nrm=normal_of(-.004 * chips - .002 * scr, 3.0), rough=np.clip(.24 + .45 * grime + .4 * chips, 0, 1), metal=np.clip(.12 + .5 * chips, 0, 1), glow=np.zeros((S, S), np.float32))


def dirt(M):
    u, v = grid(); n1 = tile4(fbm, u, v, 6, 3, octaves=5); n2 = tile4(fbm, u, v, 26, 8, octaves=4); w = tile4(lambda p, f, **k: worley(p, 1.0, 5) - .5, u, v, 20, 1); c = tile4(lambda p, f, **k: ridged(p, 1.0, 2, 9) - .6, u, v, 9, 2)
    peb = smooth(-.12, -.34, w) * smooth(-.1, .25, n1 + .1); h = .03 * n1 + .012 * n2 + .018 * peb - .010 * smooth(.18, .32, c)
    col = mix(lin((.27, .215, .165)), lin((.155, .125, .10)), smooth(-.35, .4, n1 + .5 * n2).ravel()).reshape(S, S, 3); col = col * (1 - peb[..., None] * .75) + lin((.40, .37, .33)) * peb[..., None] * .75 * (1 + .5 * n2[..., None]); col *= (1 - .5 * smooth(.16, .32, c))[..., None] * (1 + .3 * n2[..., None])
    return dict(col=np.clip(col, 0, 1), nrm=normal_of(h, 3.0), rough=np.clip(.86 + .1 * n2, 0, 1), metal=np.zeros((S, S), np.float32), glow=np.zeros((S, S), np.float32))

def creep(M):
    """Alien growth: glossy ropes and pores with light in the cracks."""
    u, v = grid(); r1 = tile4(lambda p, f, **k: ridged(warp(p, .5, .5, 4), 1.0, 2, 4) - .6, u, v, 5, 5); r2 = tile4(lambda p, f, **k: ridged(warp(p, .5, .6, 14), 1.0, 2, 14) - .6, u, v, 11, 6); n = tile4(fbm, u, v, 14, 7, octaves=4)
    w = tile4(lambda p, f, **k: worley(p, 1.0, 15) - .5, u, v, 13, 8); rope = smooth(.0, .30, r1) * .7 + smooth(.05, .30, r2) * .4; pore = smooth(-.18, -.36, w)
    h = .09 * rope + .012 * n - .05 * pore; col = mix(lin((.11, .07, .13)), lin((.30, .15, .26)), np.clip(rope + n * .4, 0, 1).ravel()).reshape(S, S, 3); vein = smooth(.72, .98, 1 - np.abs(tile4(lambda p, f, **k: perlin(warp(p, .6, .6, 3), 1.0, 33), u, v, 7, 9)) * 2.4)
    glow = np.clip(pore * .9 + vein * .75 * smooth(-.1, .3, n + .15), 0, 1); col = col * (1 - glow[..., None]) + lin((.72, .22, .95)) * glow[..., None]
    return dict(col=col, nrm=normal_of(h, 3.0), rough=np.clip(.34 + .25 * n, .1, .8), metal=np.zeros((S, S), np.float32), glow=glow * .85)

def hull(M):
    """The wrecked ship's skin: dark interlocking plates, scorched, with thin light lines."""
    u, v = grid(); R = dict(); h = np.zeros((S, S), np.float32); col = np.zeros((S, S, 3), np.float32) + lin((.17, .17, .22)); glow = np.zeros((S, S), np.float32); r = np.random.default_rng(5)
    yy, xx = np.mgrid[0:S, 0:S]; rows = 6; H = S // rows + 1
    for j in range(rows):
        x = 0; off = int(r.integers(0, 200))
        while x < S:
            w = int(r.integers(130, 330)); w = S - x if S - x - w < 110 else w; z = r.uniform(0, .03); s = r.uniform(.75, 1.25); X = (xx - off) % S; m = (X >= x) & (X < x + w) & (yy >= j * H) & (yy < (j + 1) * H)
            e = np.minimum.reduce([X - x, x + w - 1 - X, yy - j * H, (j + 1) * H - 1 - yy]).astype(np.float32); h[m] = z + .02 * np.clip(e[m] / 9, 0, 1); col[m] *= s; g = m & (e < 2.2) & (r.random() < .38); glow[g] = .9; x += w
    n = tile4(fbm, u, v, 9, 3, octaves=5); n2 = tile4(fbm, u, v, 50, 4, octaves=3); scorch = smooth(.0, .45, n)[..., None]; col = col * (1 + .35 * n2[..., None]) * (1 - .72 * scorch); glow *= (1 - smooth(-.1, .25, n)); col = col * (1 - glow[..., None]) + lin((.16, .85, .95)) * glow[..., None]
    return dict(col=np.clip(col, 0, 1), nrm=normal_of(h + .002 * n2, 4.0), rough=np.clip(.36 + .35 * scorch[..., 0] + .15 * n2, .1, 1), metal=np.full((S, S), .7, np.float32) * (1 - .6 * scorch[..., 0]), glow=glow)

def concrete_lined(M):
    """Road paint, hazard stripes and signs live in one utility layer (quarters)."""
    a = M["asphalt"]; col = a["col"].copy(); rough = a["rough"].copy(); u, v = grid(); wear = tile4(fbm, u, v, 30, 6, octaves=4)
    def paint(m, c, k=.85): 
        q = m & (wear > -.18); col[q] = col[q] * (1 - k) + lin(c) * k * (1 + .3 * wear[q][:, None]); rough[q] = .6
    q = (u < .5) & (v < .5); paint(q & (np.abs(u - .25) < .06), (.80, .78, .72))                         # dashed / solid line
    q = (u >= .5) & (v < .5); paint(q & (((u * 8) % 1) < .5), (.80, .78, .72))                            # zebra crossing
    q = (u < .5) & (v >= .5); s = ((u + v) * 8 % 1) < .5; m = q; col[m & s] = lin((.80, .52, .06)); col[m & ~s] = lin((.05, .05, .05)); rough[m] = .55     # hazard
    q = (u >= .5) & (v >= .5); d = np.hypot(u - .75, v - .75); col[q] = lin((.36, .37, .35)); paint(q & (d < .22) & (d > .185), (.85, .80, .2)); H = q & (np.abs(v - .75) < .13) & (((np.abs(np.abs(u - .75) - .07) < .018)) | ((np.abs(v - .75) < .018) & (np.abs(u - .75) < .07))); paint(H, (.85, .80, .2))
    dirt_ = smooth(.05, .5, tile4(fbm, u, v, 8, 9, octaves=5))[..., None] * .6; col = col * (1 - dirt_) + lin((.10, .09, .08)) * dirt_
    return dict(col=col, nrm=a["nrm"], rough=rough, metal=np.zeros((S, S), np.float32), glow=np.zeros((S, S), np.float32))


PROPS = ["concrete_road_barrier", "concrete_road_barrier_02", "Barrel_01_explosive", "barrel_03", "wooden_military_crate", "plastic_crate_03", "metal_trash_can", "metal_trash_can_rust", "old_tyre", "trashbag", "utility_box_02", "street_lamp_01",
         "fire_hydrant", "painted_wooden_bench", "covered_car", "exterior_aircon_unit_01", "worn_metal_rack", "cardboard_box_01", "planter_box_02", "wooden_picnic_table_top", "wooden_picnic_table_bottom", "ammo_box", "metal_toolbox", "exterior_aircon_unit_02"]


def prop_layers():
    """Four 512 px prop textures share a layer. Returns layers and where each prop landed."""
    out, where = [], {}
    for k in range(0, len(PROPS), 4):
        L = dict(col=np.zeros((S, S, 3), np.float32), nrm=np.full((S, S, 2), .5, np.float32), rough=np.full((S, S), .8, np.float32), metal=np.zeros((S, S), np.float32), glow=np.zeros((S, S), np.float32))
        for q, name in enumerate(PROPS[k:k + 4]):
            y, x = (q // 2) * 512, (q % 2) * 512; sl = (slice(y, y + 512), slice(x, x + 512))
            def im(kind):
                n = {"exterior_aircon_unit_02": "exterior_aircon_unit_01"}.get(name, name) if kind == "diff" else name
                p = f"{CITY}/{n}_{kind}_1k.jpg"
                return np.asarray(Image.open(p).convert("RGB").resize((512, 512), Image.LANCZOS), np.float32) / 255 if os.path.exists(p) else None
            a, n, r = im("diff"), im("nor_gl"), im("arm"); L["col"][sl] = lin(a) * (.5 + .5 * r[..., 0:1]); L["nrm"][sl] = n[..., :2]; L["rough"][sl] = r[..., 1]; L["metal"][sl] = r[..., 2]; where[name] = [len(out), q % 2, q // 2]
        out.append(L)
    return out, where


def main():
    M = dict(asphalt=scan("worn_asphalt", 0), road=scan("road_damaged", 0), pavers=scan("concrete_pavers_02", 0), dconc=scan("dirty_concrete", 0), brick=scan("large_red_bricks", 0), brick2=scan("brick_wall_10", 0), stucco=scan("white_stucco", 0), tile=scan("concrete_tile_facade", 0),
             precast=scan("precast_concrete_wall", 0), container=scan("container_side", .35), rustiron=scan("rusty_corrugated_iron", .4), rust=scan("rusty_metal_02", .5), metal=scan("metal_plate", .8), pshut=scan("painted_metal_shutter", .3))
    # Paintable surfaces: keep the wear, drop the hue so the map can tint them
    for k, lift in (("container", 1.5), ("stucco", 1.0)):
        g = M[k]["col"].mean(-1, keepdims=True); sat = np.abs(M[k]["col"] - g).max(-1, keepdims=True); keep = smooth(.10, .22, sat) if k == "container" else 0; M[k]["col"] = np.repeat(np.clip(g * lift, 0, 1), 3, -1)
    order = [("asphalt", M["asphalt"]), ("pavers", M["pavers"]), ("dirt", dirt(M)), ("creep", creep(M)), ("road", M["road"]), ("concrete", M["dconc"]), ("brick", M["brick"]), ("brick2", M["brick2"]), ("stucco", M["stucco"]), ("tile", M["tile"]), ("precast", M["precast"]), ("container", M["container"]), ("rustiron", M["rustiron"]), ("rust", M["rust"]), ("metal", M["metal"]), ("shutter", M["pshut"]),
             ("f_brick", facade_brick(M)), ("f_plaster", facade_plaster(M)), ("f_office", facade_office(M)), ("f_industrial", facade_industrial(M)), ("f_shop", shopfront(M)), ("hull", hull(M)), ("marks", concrete_lined(M))]
    pl, where = prop_layers(); base = len(order); order += [(f"props{i}", l) for i, l in enumerate(pl)] + [("paint", car_paint())]
    cols = 5; rows = -(-len(order) // cols); A = np.zeros((rows * S, cols * S, 4), np.uint8); N = np.zeros((rows * S // 2, cols * S // 2, 4), np.uint8)
    for i, (k, t) in enumerate(order):
        y, x = i // cols, i % cols; A[y * S:(y + 1) * S, x * S:(x + 1) * S] = np.clip(np.concatenate([srgb(t["col"]), t["glow"][..., None]], -1) * 255 + .5, 0, 255); q = np.concatenate([t["nrm"], t["rough"][..., None], t["metal"][..., None]], -1); q = q.reshape(S // 2, 2, S // 2, 2, 4).mean((1, 3)); s = S // 2; N[y * s:(y + 1) * s, x * s:(x + 1) * s] = np.clip(q * 255 + .5, 0, 255)
    N[..., 2] = np.maximum(N[..., 2], 1); out = os.path.join(HERE, "..", "build", "world"); os.makedirs(out, exist_ok=True)
    # alpha 0 would let image tools drop the colour underneath
    A[..., 3] = np.maximum(A[..., 3], 1); N[..., 3] = np.maximum(N[..., 3], 1)
    Image.fromarray(A).save(out + "/world_albedo.png"); Image.fromarray(N).save(out + "/world_nre.png"); meta = dict(layers={k: i for i, (k, _) in enumerate(order)}, props={k: [base + v[0], v[1], v[2]] for k, v in where.items()}, cols=cols, rows=rows, count=len(order)); json.dump(meta, open(os.path.join(HERE, "..", "build", "layers.json"), "w"), indent=1)
    print(len(order), "layers", A.shape); Image.fromarray(A[..., :3]).resize((cols * 300, rows * 300), Image.LANCZOS).save(os.path.join(HERE, "..", "build", "preview", "layers.png"))
    Image.fromarray(A[S * 3:S * 4, 0:S * 3, :3] if rows > 3 else A[..., :3]).save(os.path.join(HERE, "..", "build", "preview", "facades.png"))

if __name__ == "__main__":
    main()

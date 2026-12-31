"""Particle and decal sheets, painted from noise."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from noise3 import fbm, ridged, perlin, smooth, worley
OUT = os.path.join(HERE, "..", "Godot", "assets", "fx"); os.makedirs(OUT, exist_ok=True)
S = 256; v, u = np.mgrid[0:S, 0:S]; x = (u + .5) / S * 2 - 1; y = (v + .5) / S * 2 - 1; r = np.hypot(x, y); th = np.arctan2(y, x); R = np.random.default_rng(4)
def P(s, seed, z=0.0): return np.stack([x.ravel() * s, y.ravel() * s, np.full(S * S, z + seed * 3.7)], 1)
def N(s, seed, o=5): return fbm(P(s, seed), 1.0, o, seed).reshape(S, S)
def G(s, seed, o=4): return ridged(P(s, seed), 1.0, o, seed).reshape(S, S)
def tile(rgb, a): rgb = np.broadcast_to(np.asarray(rgb, float), (S, S, 3)) if np.ndim(rgb) == 1 else rgb; edge = smooth(1.0, .92, np.maximum(abs(x), abs(y))); return np.concatenate([np.clip(rgb, 0, 1), np.clip(a * edge, 0, 1)[..., None]], -1)
def gray(g): return np.repeat(g[..., None], 3, -1)
def smoke(seed):
    n = N(1.7, seed); m = N(4.5, seed + 1); body = smooth(.95, .15, r + .55 * n + .18 * m); light = .55 + .45 * np.clip(.5 - y * .5 + .9 * n, 0, 1); return tile(gray(light), body * .9)
def splat(seed, n=46, core=.34):
    a = smooth(core + .10, core - .06, r + .22 * N(3, seed)); 
    for _ in range(n):
        t = R.uniform(0, 2 * np.pi); d = core + R.exponential(.20); q = R.uniform(.012, .055) * (1.2 - min(d, 1)); cx, cy = np.cos(t) * d, np.sin(t) * d; dx, dy = x - cx, y - cy; al = dx * np.cos(t) + dy * np.sin(t); pe = -dx * np.sin(t) + dy * np.cos(t); a = np.maximum(a, smooth(1.0, .6, np.hypot(al / (q * R.uniform(1.2, 3.5)), pe / q)))
    return a
def fire(seed):
    n = N(2.1, seed); m = G(3.0, seed); h = np.clip(1.25 - r * 1.35 - .75 * n - .30 * (m - .5), 0, 1); c = np.stack([smooth(.0, .35, h), smooth(.18, .75, h) * .92, smooth(.55, 1.0, h) * .8], -1); return tile(c * (0.55 + .6 * h[..., None]), smooth(.02, .30, h))
def star(seed, k):
    n = fbm(np.stack([np.cos(th).ravel() * k, np.sin(th).ravel() * k, np.full(S * S, seed * 2.)], 1), 1.0, 3, seed).reshape(S, S); a = np.clip(1.0 - r / (.30 + .85 * np.clip(n + .28, 0, 1)), 0, 1) ** 1.3; core = np.exp(-(r / .16) ** 2); g = np.clip(a + core, 0, 1); return tile(np.stack([np.ones_like(g), .55 + .45 * g, .18 + .8 * g ** 2], -1), g)
glow = np.clip(1 - r, 0, 1) ** 2
T = [tile([1, 1, 1], glow + .6 * np.exp(-(r / .18) ** 2)), tile([1, 1, 1], np.exp(-(y / .10) ** 2) * smooth(1, .2, abs(x)) * (.4 + .6 * np.exp(-(y / .035) ** 2))), smoke(3), smoke(8),
     tile(gray(.55 + .45 * N(5, 2)), splat(1)), tile(gray(.6 + .3 * N(4, 6)), np.clip(smooth(1.0, .1, r + .5 * N(3.5, 5)) * (.55 + .5 * N(9, 7)), 0, 1)), fire(11), fire(17),
     tile([1, 1, 1], np.exp(-((r - .80) / .055) ** 2) + .22 * smooth(.85, .5, r) * smooth(.2, .8, r)), star(2, 2.6), star(5, 3.4), tile(gray(.35 + .35 * N(3, 9) + .25 * (x - y > 0)), smooth(.62, .56, np.maximum(abs(x * .9 + y * .3), abs(y - x * .2)) + .25 * N(2.2, 12))),
     tile(gray(.7 + .3 * N(3, 21)), np.clip(smooth(1.0, .0, r + .35 * N(2.4, 22)), 0, 1) * .6), tile([1, 1, 1], np.clip(np.exp(-(np.abs(y - .28 * N(2.6, 31)) / .035) ** 2) + .35 * np.exp(-(np.abs(y - .28 * N(2.6, 31)) / .13) ** 2), 0, 1) * smooth(1, .7, abs(x))), tile(gray(.6 + .4 * np.clip(.5 - y + .3 * N(4, 41), 0, 1)), splat(9, 26, .24)), tile(np.stack([np.full((S, S), .95), .72 + .15 * (y < 0), .30 + .1 * (y < 0)], -1) * (.6 + .5 * smooth(.35, 0, abs(y)))[..., None], smooth(.62, .58, abs(x)) * smooth(.24, .20, abs(y)))]
A = np.zeros((S * 4, S * 4, 4))
for i, t in enumerate(T): A[i // 4 * S:(i // 4 + 1) * S, i % 4 * S:(i % 4 + 1) * S] = t
def rim(q, px=6):
    """Packing for the web drops the colour wherever alpha is 0, which leaves dark fringes: keep a hair of alpha just outside the shape."""
    from scipy.ndimage import maximum_filter
    q = (q * 255 + .5).astype(np.uint8); q[..., 3] = np.where((q[..., 3] == 0) & (maximum_filter(q[..., 3], 2 * px + 1) > 2), 1, q[..., 3]); return Image.fromarray(q)
rim(A).save(OUT + "/particles.png")
# decals: two blood pools, a scorch mark, alien slime
D = [tile(gray(.62 + .38 * N(3, 51)), splat(12, 70, .46)), tile(gray(.62 + .38 * N(3, 55)), splat(17, 60, .30) * (1 - .3 * smooth(.2, .5, N(4, 57)))), tile(gray(.10 + .10 * N(4, 61)), np.clip(smooth(1.0, .1, r + .35 * N(3, 62) + .25 * (fbm(np.stack([np.cos(th).ravel() * 4, np.sin(th).ravel() * 4, r.ravel()], 1), 1.0, 3, 63).reshape(S, S))), 0, 1) * .92), tile(gray(.6 + .4 * np.clip(G(3, 71), 0, 1)), splat(23, 40, .50))]
B = np.zeros((S * 2, S * 2, 4))
for i, t in enumerate(D): B[i // 2 * S:(i // 2 + 1) * S, i % 2 * S:(i % 2 + 1) * S] = t
rim(B).save(OUT + "/decals.png")
bg = Image.new("RGBA", (1536, 1024), (60, 60, 70, 255)); a = Image.open(OUT + "/particles.png"); bg.alpha_composite(a); b = Image.open(OUT + "/decals.png"); bg.alpha_composite(b, (1024, 0)); bg.convert("RGB").resize((1152, 768)).save(os.path.join(HERE, "..", "build", "preview", "fx.png"))


def powers():
    """powers.png: five icons side by side (skull, coins, bullets, shockwave, heart rate), white on black."""
    from PIL import Image, ImageDraw, ImageFilter
    S = 512; im = Image.new("L", (S * 5, S), 0); d = ImageDraw.Draw(im); c = S // 2
    def at(i, *p): return [(i * S + c + x * S * .5, c + y * S * .5) for x, y in p]
    def ball(i, x, y, r, v=255): d.ellipse([i * S + c + (x - r) * S * .5, c + (y - r) * S * .5, i * S + c + (x + r) * S * .5, c + (y + r) * S * .5], fill=v)
    ball(0, 0, -.10, .40); d.rounded_rectangle([at(0, (-.24, .16))[0], at(0, (.24, .50))[0]], 14, fill=255); [ball(0, s * .165, -.08, .115, 0) for s in (-1, 1)]; d.polygon(at(0, (0, .10), (-.05, .20), (.05, .20)), fill=0); [d.line(at(0, (x, .32), (x, .52)), fill=0, width=12) for x in (-.12, 0, .12)]
    for x, y in ((-.16, .22), (.16, .02), (-.10, -.22)): ball(1, x, y, .33, 0); ball(1, x, y, .295); ball(1, x, y, .215, 0); ball(1, x, y, .175)
    for k in range(3): x = -.30 + .30 * k; d.rounded_rectangle([at(2, (x - .095, -.12))[0], at(2, (x + .095, .46))[0]], 10, fill=255); d.polygon(at(2, (x - .095, -.17), (x - .070, -.38), (x, -.50), (x + .070, -.38), (x + .095, -.17)), fill=255); d.line(at(2, (x - .1, .35), (x + .1, .35)), fill=0, width=9)
    for r, w in ((.50, 20), (.34, 26)): x0, y0 = at(3, (-r, -r))[0]; x1, y1 = at(3, (r, r))[0]; d.ellipse([x0, y0, x1, y1], outline=255, width=w)
    ball(3, 0, 0, .15)
    d.line(at(4, (-.55, .04), (-.28, .04), (-.16, -.24), (.02, .42), (.18, -.46), (.30, .04), (.55, .04)), fill=255, width=34, joint="curve")
    im = im.resize((S * 5 // 2, S // 2), Image.LANCZOS); im.save(os.path.join(HERE, "..", "Godot", "assets", "fx", "powers.png"), optimize=True)


if "powers" in sys.argv: powers()

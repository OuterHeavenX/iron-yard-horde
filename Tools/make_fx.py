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
def star(seed, lobes, turn):
    """Powder burning in front of a muzzle: a white heart, tongues of flame out of the slots of the brake, ragged at the edges"""
    w = r + .13 * N(3.2, seed) + .07 * N(8, seed + 1); q = th + .22 * N(2.4, seed + 2); reach = np.full((S, S), .20)
    for t0, l, wide in lobes: reach = np.maximum(reach, l * np.exp(-(np.arctan2(np.sin(q - t0 - turn), np.cos(q - t0 - turn)) / wide) ** 2))
    h = np.clip(1.0 - w / reach, 0, 1) ** .85; h = np.clip(h * (.80 + .45 * N(7, seed + 3)) + np.exp(-(r / .15) ** 2) * .9, 0, 1); veil = np.exp(-(r / .42) ** 2) * .22
    c = np.stack([np.clip(h * 2.6 + veil, 0, 1), np.clip(h * 1.9 - .22, 0, 1) ** 1.15 + veil * .45, np.clip(h * 1.7 - .62, 0, 1) ** 1.2 + veil * .16], -1); return tile(c, np.clip(smooth(.0, .22, h) + veil, 0, 1))
def chunk(seed):
    """A broken-off lump with flat faces"""
    Q = np.random.default_rng(seed); k = np.stack([(x - a_) * np.cos(t) + (y - b_) * np.sin(t) for a_, b_, t in zip(Q.uniform(-.25, .25, 7), Q.uniform(-.25, .25, 7), np.arange(7) * .9 + Q.uniform(-.2, .2, 7))], 0); d = k.max(0); f = k.argmax(0); face = np.array([.95, .55, .35, .25, .30, .60, .85])[f]; inside = smooth(.44, .40, d + .05 * N(5, seed)); top_ = smooth(.17, .15, d); return tile(gray(np.clip((face * (1 - top_) + .78 * top_) * (.82 + .3 * N(6, seed + 2)), 0, 1)), inside)
glow = np.clip(1 - r, 0, 1) ** 2
T = [tile([1, 1, 1], glow + .6 * np.exp(-(r / .18) ** 2)), tile([1, 1, 1], np.exp(-(y / .10) ** 2) * smooth(1, .2, abs(x)) * (.4 + .6 * np.exp(-(y / .035) ** 2))), smoke(3), smoke(8),
     tile(gray(.55 + .45 * N(5, 2)), splat(1)), tile(gray(.6 + .3 * N(4, 6)), np.clip(smooth(1.0, .1, r + .5 * N(3.5, 5)) * (.55 + .5 * N(9, 7)), 0, 1)), fire(11), fire(17),
     tile([1, 1, 1], np.exp(-((r - .80) / .055) ** 2) + .22 * smooth(.85, .5, r) * smooth(.2, .8, r)), star(102, [(0, .95, .30), (np.pi, .90, .30), (np.pi / 2, .62, .34), (-np.pi / 2, .50, .30), (.8, .45, .2)], .15), star(117, [(.45, .92, .26), (np.pi - .45, .95, .26), (-np.pi / 2, .74, .30), (np.pi / 2, .42, .3)], -.1), chunk(5),
     tile(gray(.7 + .3 * N(3, 21)), np.clip(smooth(1.0, .0, r + .35 * N(2.4, 22)), 0, 1) * .6), tile([1, 1, 1], np.clip(np.exp(-(np.abs(y - .28 * N(2.6, 31)) / .035) ** 2) + .35 * np.exp(-(np.abs(y - .28 * N(2.6, 31)) / .13) ** 2), 0, 1) * smooth(1, .7, abs(x))), tile(gray(.6 + .4 * np.clip(.5 - y + .3 * N(4, 41), 0, 1)), splat(9, 26, .24)), tile(np.stack([np.full((S, S), .95), .72 + .15 * (y < 0), .30 + .1 * (y < 0)], -1) * (.6 + .5 * smooth(.35, 0, abs(y)))[..., None], smooth(.62, .58, abs(x)) * smooth(.24, .20, abs(y)))]
A = np.zeros((S * 4, S * 4, 4))
for i, t in enumerate(T): A[i // 4 * S:(i // 4 + 1) * S, i % 4 * S:(i % 4 + 1) * S] = t
def rim(q, px=6):
    """Packing for the web drops the colour wherever alpha is 0, which leaves dark fringes: keep a hair of alpha just outside the shape."""
    from scipy.ndimage import maximum_filter
    q = (q * 255 + .5).astype(np.uint8); q[..., 3] = np.where((q[..., 3] == 0) & (maximum_filter(q[..., 3], 2 * px + 1) > 2), 1, q[..., 3]); return Image.fromarray(q)
rim(A).save(OUT + "/particles.png")
# decals: two blood pools, a scorch mark, alien slime / a fan of blood flying to the right, a burnt patch, a bullet hole, cracks
def streaks(seed, n=150):
    """Blood thrown from the left edge to the right: the further, the thinner"""
    Q = np.random.default_rng(seed); a = smooth(.26, .12, np.hypot((x + .74) / 1.25, y) + .10 * N(4, seed))
    for _ in range(n):
        d = Q.uniform(.10, 1.0) ** .8 * 1.72; t = Q.normal(0, .30) * (1.1 - .25 * d); cx, cy = -.80 + np.cos(t) * d, np.sin(t) * d; q = Q.uniform(.010, .040) * (1.25 - .55 * d); l = Q.uniform(1.5, 6.5); al = (x - cx) * np.cos(t) + (y - cy) * np.sin(t); pe = -(x - cx) * np.sin(t) + (y - cy) * np.cos(t); a = np.maximum(a, smooth(1.0, .55, np.hypot(al / (q * l), pe / (q * (1 + .35 * np.clip(al / (q * l), -1, 1))))))
    return a
def hole():
    """Plaster or brick knocked out round a small black hole"""
    chip = .34 + .10 * fbm(np.stack([np.cos(th).ravel() * 2.2, np.sin(th).ravel() * 2.2, np.full(S * S, 3.)], 1), 1.0, 3, 81).reshape(S, S) * 2; c = smooth(chip + .03, chip - .03, r); core = smooth(.13, .09, r + .03 * N(5, 82)); k = G(1, 83) * 0
    for i in range(7):
        t0 = i * .9 + .35 * np.sin(i * 7.1); w = np.abs(np.arctan2(np.sin(th - t0), np.cos(th - t0))) * r; k = np.maximum(k, smooth(.016, .004, w + .012 * N(6, 84)) * smooth(.45 + .35 * ((i * 37) % 10) / 10, .2, r) * smooth(.1, .25, r))
    shade_ = .62 + .25 * N(6, 85) + .35 * np.clip((x + y) * 1.1, -.6, .6); col = gray(np.clip(shade_, .1, 1)) * (1 - core[..., None]) * (1 - .9 * k[..., None] * (1 - c[..., None])) ; dust = smooth(.95, .3, r + .2 * N(3, 86)) * .28
    return tile(col, np.maximum(np.maximum(c * .96, k * .85), dust * (1 - c)))
def cracks():
    k = np.zeros((S, S))
    for i in range(11):
        t0 = i * 2 * np.pi / 11 + .4 * np.sin(i * 5.3); w = np.abs(np.arctan2(np.sin(th - t0), np.cos(th - t0))) * r + .05 * N(3.5, 90 + i % 4); k = np.maximum(k, smooth(.020 * (1.15 - r), .002, w) * smooth(.95 - .3 * ((i * 7) % 5) / 5, .5, r))
    for q in (.30, .58): k = np.maximum(k, smooth(.018, .003, np.abs(r - q - .10 * N(2.6, 95))) * smooth(.1, .5, N(2.2, 96) + .45))
    return tile(gray(.10 + .08 * N(6, 97)), np.clip(k * .95 + .35 * smooth(.5, .05, r + .2 * N(4, 98)), 0, 1))
D = [tile(gray(.62 + .38 * N(3, 51)), splat(12, 70, .46)), tile(gray(.62 + .38 * N(3, 55)), splat(17, 60, .30) * (1 - .3 * smooth(.2, .5, N(4, 57)))), tile(gray(.10 + .10 * N(4, 61)), np.clip(smooth(1.0, .1, r + .35 * N(3, 62) + .25 * (fbm(np.stack([np.cos(th).ravel() * 4, np.sin(th).ravel() * 4, r.ravel()], 1), 1.0, 3, 63).reshape(S, S))), 0, 1) * .92), tile(gray(.6 + .4 * np.clip(G(3, 71), 0, 1)), splat(23, 40, .50)),
     tile(gray(.66 + .34 * N(4, 75)), streaks(31)), tile(gray(.14 + .12 * N(7, 76)), np.clip(smooth(.98, .25, r + .30 * N(2.6, 77)) * (.75 + .4 * N(8, 78)), 0, 1)), hole(), cracks()]
B = np.zeros((S * 2, S * 4, 4))
for i, t in enumerate(D): B[i // 4 * S:(i // 4 + 1) * S, i % 4 * S:(i % 4 + 1) * S] = t
rim(B).save(OUT + "/decals.png")
bg = Image.new("RGBA", (2048, 1024), (120, 112, 110, 255)); a = Image.open(OUT + "/particles.png"); bg.alpha_composite(a); b = Image.open(OUT + "/decals.png"); bg.alpha_composite(b, (1024, 0)); bg.convert("RGB").resize((1536, 768)).save(os.path.join(HERE, "..", "build", "preview", "fx.png"))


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

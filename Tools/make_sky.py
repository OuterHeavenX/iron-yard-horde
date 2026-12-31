"""Paints the evening sky: a low sun in the west, storm cloud, and the rift the ship came through.
Upper half of the sky only, with extra pixels near the horizon (row = sqrt of elevation)."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from noise3 import fbm, ridged, smooth, mix, perlin, warp
from bake_world import SUN
W, H = (1600, 400) if 'draft' in sys.argv else (4096, 1024)
u, v = np.meshgrid((np.arange(W) + .5) / W, (np.arange(H) + .5) / H)
el = (v[::-1] ** 2) * np.pi / 2; az = (u - .5) * 2 * np.pi
D = np.stack([np.sin(az) * np.cos(el), np.sin(el), -np.cos(az) * np.cos(el)], -1).astype(np.float32).reshape(-1, 3)
e = el.reshape(-1); sd = D @ SUN; hs = np.array([SUN[0], 0, SUN[2]]); hs /= np.linalg.norm(hs); hz = (D[:, 0] * hs[0] + D[:, 2] * hs[2]) / np.maximum(np.cos(e), 1e-4)       # -1 .. 1 towards the sunset
low = np.exp(-e * 5.0); west = smooth(-.55, 1.0, hz)
c = mix(np.array([.040, .050, .095]), np.array([.018, .022, .055]), smooth(.2, 1.4, e)); c = c + (np.array([.115, .075, .10]) * np.exp(-e * 3.2)[:, None]) * (.40 + .9 * west[:, None]); c += np.array([.95, .30, .07]) * (np.exp(-e * 7.5) * west ** 2.6)[:, None] * .62; c += np.array([1.0, .50, .14]) * (np.exp(-e * 20) * west ** 6)[:, None] * .75
c += np.array([1.0, .45, .14]) * (np.exp((sd - 1) * 26))[:, None] * .55 + np.array([1, .8, .5]) * (np.exp((sd - 1) * 420))[:, None] * 2.4
# stars in the east
st = perlin(D, 210, 3); c += (np.clip(st - .93, 0, 1) * 5.5 * smooth(.35, .9, e) * (1 - west))[:, None]
# cloud sheet: project the view rays onto a layer overhead
def layer(h, scale, seed, oct_=6, stretch=(1, 1)):
    k = h / np.maximum(D[:, 1] + .06, .06); p = np.stack([D[:, 0] * k * stretch[0], D[:, 2] * k * stretch[1], np.full(len(D), seed * 3.1)], 1) * scale; return p, k
def shade(p, seed, cover, thick, oct_=6):
    q = warp(p, .7, .45, seed); n = fbm(q, 1.0, oct_, seed) + .28 * (ridged(q, 1.7, 3, seed + 7) - .62); off = np.array([hs[0], hs[2], 0]) * .16; n2 = fbm(warp(p + off, .7, .45, seed), 1.0, 4, seed); dens = smooth(cover, cover + thick, n); light = np.clip((n - n2) * 2.6 + .42, 0, 1); return dens, light
# rift: a spiral torn open above the wreck
ax = np.array([-.80, .52, -.10]); ax /= np.linalg.norm(ax); t1 = np.cross([0, 1, 0], ax); t1 /= np.linalg.norm(t1); t2 = np.cross(ax, t1); dx, dy, dz_ = D @ t1, D @ t2, D @ ax; rr = np.hypot(dx, dy * 1.7) / np.maximum(dz_, .05); th = np.arctan2(dy * 1.7, dx); inr = dz_ > .2
sp = .5 + .5 * np.sin(th * 3 - np.log(rr + .02) * 6.5 + 1.2 * fbm(D, 4, 3, 8)); rift = inr * np.exp(-(rr / .34) ** 2) * (.35 + .65 * sp ** 2); core = inr * np.exp(-(rr / .055) ** 2)
c += rift[:, None] * np.array([.42, .10, .72]) * .85 + core[:, None] * np.array([.85, .60, 1.0]) * 1.6 + (inr * np.exp(-((rr - .15) / .025) ** 2) * sp)[:, None] * np.array([.12, .55, .75]) * .7
for h, scale, seed, cover, thick, op, str_ in ((1.0, .9, 3, -.10, .45, .60, (1, .35)), (1.0, .78, 11, -.20, .34, .985, (1, 1))):
    p, k = layer(h, scale, seed, 6, str_); dens, lt = shade(p, seed, cover - .10 * west * (seed == 11), thick); fade = smooth(.015, .10, e); dens = dens * fade * op * (1 - .92 * np.clip(rift * 1.8 + core, 0, 1))
    base = mix(np.array([.020, .023, .038]), np.array([.052, .038, .050]), west); rimc = np.array([1.0, .38, .12]) * (west ** 1.6)[:, None] * (np.exp(-e * 2.3))[:, None] * .95 + np.array([.055, .056, .085]); cl = base + rimc * (lt ** 2.0)[:, None] * .9 + np.array([.36, .10, .62]) * (inr * np.exp(-(rr / .62) ** 2) * lt)[:, None] * .7; cl += np.array([1, .55, .2]) * (np.exp((sd - 1) * 40) * (1 - dens * .7))[:, None] * .6
    c = c * (1 - dens[:, None]) + cl * dens[:, None]
# smoke columns over the dead city
for a, wd, tall, k in ((.55, .020, .55, .75), (-1.35, .030, .75, .8), (2.4, .022, .5, .7), (1.25, .016, .42, .6), (-2.75, .026, .62, .7)):
    da = np.angle(np.exp(1j * (az.reshape(-1) - a - .22 * e ** 1.4))); w = wd * (1 + 5 * e); n = fbm(np.stack([np.cos(az.reshape(-1)) * 14, e * 9, np.sin(az.reshape(-1)) * 14 + a], 1), 1.0, 5, 21); m = smooth(1.0, .25, np.abs(da) / w + .55 * n) * smooth(tall, tall * .35, e) * k; c = c * (1 - m[:, None]) + (np.array([.045, .038, .045]) + np.array([.30, .10, .03]) * (np.exp(-e * 22))[:, None]) * m[:, None]
c = c + np.array([.13, .075, .07]) * (np.exp(-e * 24) * (.35 + .65 * west))[:, None]
img = c.reshape(H, W, 3); img = img / (1 + img * .18); s = np.clip(img, 0, 1); s = np.where(s <= .0031308, s * 12.92, 1.055 * s ** (1 / 2.4) - .055); s += np.random.default_rng(1).normal(size=s.shape) * .004
out = os.path.join(HERE, "..", "Godot", "assets", "world", "sky.jpg") if W == 4096 else os.path.join(HERE, "..", "build", "sky_small.jpg"); Image.fromarray((np.clip(s, 0, 1) * 255 + .5).astype(np.uint8)).save(out, quality=90); print("sky", os.path.getsize(out) // 1024, "KB"); Image.open(out).resize((1600, 400)).save(os.path.join(HERE, "..", "build", "sky.png"))

"""Bakes what the air over the city needs to know, so that light can hang in it (scripts/air.gd, shaders/air.gdshader):

air_map.png    r: how high you have to be to see the sun (48 m), g: how much mist lies here, b: height of the ground, a: open sky
air_light.png  rgb: light from every lamp, sign and fire at head height (square root), a: how high the lamps hang (14 m)
lamp_cells.png for every 4 m square: which way its strongest lamp is (rg: metres / 64 + .5, b: height / 16), a: how much of the light there is its alone
noise.png      r, g: two soft clouds that repeat without a seam, b: blue noise, for hiding steps between shades

python3 Tools/bake_air.py        needs build/world_raw.npz (Tools/world_gen.py)"""
import os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); BUILD = os.path.join(HERE, "..", "build"); ART = os.path.join(HERE, "..", "Godot", "assets", "world")
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates, zoom
SUN = np.array([-.835, .335, -.436]); SUN /= np.linalg.norm(SUN); N = 512
save = lambda a, f: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(ART, f), optimize=True)
d = np.load(os.path.join(BUILD, "world_raw.npz")); H = d["H"].copy(); t0 = time.time()
# The wall round the map is only there to stop you. It casts no shadow
H[:5] = H[-5:] = 0; H[:, :5] = H[:, -5:] = 0
gx, gz = np.meshgrid(np.arange(N, dtype=np.float32), np.arange(N, dtype=np.float32)); flat = np.hypot(SUN[0], SUN[2]); sx, sz = SUN[0] / flat, SUN[2] / flat; rise = SUN[1] / flat
S = np.full((N, N), -20., np.float32)
for t in np.arange(.5, 100, .5): S = np.maximum(S, map_coordinates(H, [gz + sz * t, gx + sx * t], order=1, mode="constant", cval=-20) - t * rise)
print("sun", round(time.time() - t0, 1), "s, in the shade at head height:", round(float((S > 1.7).mean()), 3))
ground = map_coordinates(d["ground_h"].reshape(129, 129), [(gz + .5) / 4, (gx + .5) / 4], order=1, mode="nearest")
sp = zoom(d["splat"], (.5, .5, 1), order=1)                                 # asphalt, pavers, earth, alien growth
mist = .34 + .46 * sp[..., 2] + .66 * sp[..., 3]
for x, y, z, s, k in d["steam"]: mist += .30 * np.exp(-((gx - x - 256) ** 2 + (gz - z - 256) ** 2) / (2 * 5. ** 2))
yard = np.maximum(np.abs(gx - 255.5), np.abs(gz - 255.5)); mist *= np.where(yard < 27, .45, 1.)
mist = gaussian_filter(mist.astype(np.float32), 3.0)
sky = np.asarray(Image.open(os.path.join(ART, "ground_light.png")).resize((N, N), Image.BOX), np.float32)[..., 3] / 255
save(np.stack([np.clip(S, 0, 48) / 48, np.clip(mist, 0, 1), (ground + 10) / 24, sky], -1), "air_map.png")

# Every light, as far as it reaches, and only where no wall stands between
L = d["lights"].astype(np.float32); K = 1 / (4 * np.pi) * 1.15; one = np.zeros((128, 128, 2), np.float32); who = np.zeros((128, 128, 3), np.float32); light = np.zeros((N, N, 3), np.float32); hang = np.zeros((N, N), np.float32); wsum = np.zeros((N, N), np.float32) + 1e-5
for x, y, z, r, g, b, e, rad in L:
    R = min(34, int(np.sqrt(e * K / .03)) + 1); cx, cz = x + 256, z + 256; x0, x1, z0, z1 = max(0, int(cx) - R), min(N, int(cx) + R + 1), max(0, int(cz) - R), min(N, int(cz) + R + 1)
    if x1 <= x0 or z1 <= z0: continue
    qx, qz = np.meshgrid(np.arange(x0, x1) + .5, np.arange(z0, z1) + .5); dx, dz = qx - cx, qz - cz; r2 = dx * dx + dz * dz; g0 = H[z0:z1, x0:x1]; eye = np.maximum(ground[z0:z1, x0:x1], np.minimum(g0, 30)) + 2.2
    see = np.ones(qx.shape, np.float32); steps = max(4, R)
    for k in range(1, steps):
        f = k / steps
        if f * R < 1.2: continue                                            # the wall it hangs on does not count
        px, pz = cx + dx * f, cz + dz * f; h = H[np.clip(pz.astype(int), 0, N - 1), np.clip(px.astype(int), 0, N - 1)]; see *= h < y + (eye - y) * f + .4
    near = np.sqrt(r2) < 1.3; see = np.maximum(see, near)
    flux = e * K / (r2 + (y - eye) ** 2 * .35 + 1.6) * see * np.clip(1 - (r2 / (R * R)) ** 2, 0, 1)
    # the strongest and the second strongest lamp of every square
    fl = np.zeros((N, N), np.float32); fl[z0:z1, x0:x1] = flux * (r * .3 + g * .5 + b * .2); c0, c1, d0, d1 = x0 // 4, (x1 - 1) // 4 + 1, z0 // 4, (z1 - 1) // 4 + 1; fq = fl[d0 * 4:d1 * 4, c0 * 4:c1 * 4].reshape(d1 - d0, 4, c1 - c0, 4).mean((1, 3)); o_ = one[d0:d1, c0:c1]; up_ = (fq > o_[..., 0]) & (y - 1.2 > ground[d0 * 4:d1 * 4:4, c0 * 4:c1 * 4:4])
    o_[..., 1] = np.where(up_, o_[..., 0], np.maximum(o_[..., 1], np.where(up_, 0, fq))); o_[..., 0] = np.where(up_, fq, o_[..., 0]); who[d0:d1, c0:c1][up_] = (x, y, z)
    light[z0:z1, x0:x1] += flux[..., None] * np.array([r, g, b], np.float32); hang[z0:z1, x0:x1] += flux * (y - ground[z0:z1, x0:x1]); wsum[z0:z1, x0:x1] += flux
all_ = (light * [.3, .5, .2]).sum(-1).reshape(128, 4, 128, 4).mean((1, 3)); cq = (np.arange(128) + .5) * 4 - 256; cx_, cz_ = np.meshgrid(cq, cq); share = np.clip((one[..., 0] - one[..., 1]) / (all_ + .10), 0, 1) * np.clip(one[..., 0] * 3, 0, 1)
save(np.stack([(who[..., 0] - cx_) / 64 + .5, (who[..., 2] - cz_) / 64 + .5, np.clip(who[..., 1] + 0, 0, 16) / 16, share], -1), "lamp_cells.png"); print("squares with a lamp of their own", round(float((share > .15).mean()), 2))
print("lamps", round(time.time() - t0, 1), "s, brightest", light.max(), "99%", np.percentile(light, 99), "mean", light.mean())
light = np.stack([gaussian_filter(light[..., k], .8) for k in range(3)], -1); hang = np.where(wsum > .02, hang / wsum, 0); m = gaussian_filter((wsum > .02).astype(np.float32), 6) + 1e-4; hang = np.where(wsum > .02, hang, gaussian_filter(hang, 6) / m)
TOP = 6.0; save(np.concatenate([np.sqrt(np.clip(light / TOP, 0, 1)), np.clip(gaussian_filter(hang, 1.0) / 14, 0, 1)[..., None]], -1), "air_light.png")

# Clouds that tile, and blue noise (each new point goes where there is most room)
rng = np.random.default_rng(5); M = 256; fx = np.fft.fftfreq(M)[:, None]; fy = np.fft.fftfreq(M)[None]; fr = np.hypot(fx, fy) * M
def cloud(lo, hi, slope):
    f = np.fft.fft2(rng.normal(size=(M, M))) * np.where((fr >= lo) & (fr <= hi), 1 / np.maximum(fr, 1) ** slope, 0); c = np.real(np.fft.ifft2(f)); c = (c - c.mean()) / c.std(); return np.clip(.5 + c * .2, 0, 1)
B = 64; n = B * B; order = np.zeros((B, B)); yy, xx = np.meshgrid(np.arange(B), np.arange(B), indexing="ij"); dy, dx = np.minimum(yy, B - yy), np.minimum(xx, B - xx); ker = np.exp(-(dx ** 2 + dy ** 2) / (2 * 1.9 ** 2)); field = rng.random((B, B)) * 1e-3; taken = np.zeros((B, B), bool)
for k in range(n): f = np.where(taken, 1e9, field); i, j = np.unravel_index(np.argmin(f), f.shape); taken[i, j] = True; order[i, j] = k / n; field += np.roll(np.roll(ker, i, 0), j, 1)
save(np.stack([cloud(2, 48, 2.0), cloud(4, 64, 1.75), np.tile(order, (4, 4))], -1), "noise.png"); print("done", round(time.time() - t0, 1), "s", {f: os.path.getsize(os.path.join(ART, f)) // 1024 for f in ("air_map.png", "air_light.png", "noise.png")})
im = [Image.open(os.path.join(ART, f)).convert("RGB").resize((640, 640)) for f in ("air_map.png", "air_light.png", "noise.png")]; s = Image.new("RGB", (1920, 640)); [s.paste(i, (k * 640, 0)) for k, i in enumerate(im)]; s.save(os.path.join(BUILD, "preview", "air.png"))

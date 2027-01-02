"""Fire and explosions, worked out as moving gas and laid out as film strips:   python3 simulate_fire.py boom fire

A small solver for hot gas (advection, buoyancy, swirl, pressure) on a grid of two to seven million cells, seen from the side.
The explosion is twice as fine as the barrel fire: it fills the screen. It has 56 pictures of 290 x 254, the fire 36 of 170 x 170.
Godot/assets/fx/<name>.png   r: heat   g: smoke lit from above and the left   b: smoke in open shade   a: how solid
The game picks the colours itself, so the same strip serves for petrol, plasma and every night's light."""
import os, sys, math, time
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
from numba import njit, prange
from scipy.fft import dctn, idctn
from scipy.ndimage import gaussian_filter, map_coordinates
from PIL import Image
from noise3 import fbm, smooth
OUT = os.environ.get("OUT", os.path.join(HERE, "..", "Godot", "assets", "fx")); SHARP = float(os.environ.get("SHARP", 1.5))


@njit(parallel=True, fastmath=True, cache=True)
def back(q, u, v, w, k):
    """Where did each cell's gas come from? k: seconds per cell size"""
    X, Y, Z = q.shape; o = np.empty_like(q)
    for i in prange(X):
        for j in range(Y):
            for l in range(Z):
                x = min(max(i - u[i, j, l] * k, 0.0), X - 1.001); y = min(max(j - v[i, j, l] * k, 0.0), Y - 1.001); z = min(max(l - w[i, j, l] * k, 0.0), Z - 1.001); a, b, c = int(x), int(y), int(z); fx, fy, fz = x - a, y - b, z - c
                o[i, j, l] = ((q[a, b, c] * (1 - fx) + q[a + 1, b, c] * fx) * (1 - fy) + (q[a, b + 1, c] * (1 - fx) + q[a + 1, b + 1, c] * fx) * fy) * (1 - fz) + ((q[a, b, c + 1] * (1 - fx) + q[a + 1, b, c + 1] * fx) * (1 - fy) + (q[a, b + 1, c + 1] * (1 - fx) + q[a + 1, b + 1, c + 1] * fx) * fy) * fz
    return o


@njit(parallel=True, fastmath=True, cache=True)
def clampto(n, q, u, v, w, k):
    """Keep the sharpened value between its neighbours', or it starts to ring"""
    X, Y, Z = q.shape; o = np.empty_like(q)
    for i in prange(X):
        for j in range(Y):
            for l in range(Z):
                a = int(min(max(i - u[i, j, l] * k, 0.0), X - 1.001)); b = int(min(max(j - v[i, j, l] * k, 0.0), Y - 1.001)); c = int(min(max(l - w[i, j, l] * k, 0.0), Z - 1.001)); lo = 1e9; hi = -1e9
                for d in range(8): t = q[a + (d & 1), b + ((d >> 1) & 1), c + (d >> 2)]; lo = min(lo, t); hi = max(hi, t)
                o[i, j, l] = min(max(n[i, j, l], lo), hi)
    return o


def move(q, u, v, w, k): f = back(q, u, v, w, k); b = back(f, u, v, w, -k); return clampto(f + .5 * (q - b), q, u, v, w, k)
def grad(p, a): return np.gradient(p, axis=a).astype(np.float32)


class Gas:
    def __init__(s, n, size):
        s.n = n; s.h = size / n[0]; s.u, s.v, s.w, s.T, s.S = [np.zeros(n, np.float32) for _ in range(5)]
        l = [2 * np.cos(np.pi * np.arange(m) / m) - 2 for m in n]; s.L = (l[0][:, None, None] + l[1][None, :, None] + l[2][None, None, :]).astype(np.float32); s.L[0, 0, 0] = 1
        s.x, s.y, s.z = [q.astype(np.float32) for q in np.meshgrid((np.arange(n[0]) + .5) * s.h - size / 2, (np.arange(n[1]) + .5) * s.h - n[1] * s.h / 2, (np.arange(n[2]) + .5) * s.h, indexing="ij")]
    def step(s, dt, lift, swirl, cool, thin, grow=0.0, drag=0.0):
        k = dt / s.h; u, v, w = s.u, s.v, s.w; s.T, s.S = move(s.T, u, v, w, k), move(s.S, u, v, w, k); s.u, s.v, s.w = move(u, u, v, w, k), move(v, u, v, w, k), move(w, u, v, w, k)
        s.w += dt * (lift * s.T - .55 * s.S)
        cx, cy, cz = grad(s.w, 1) - grad(s.v, 2), grad(s.u, 2) - grad(s.w, 0), grad(s.v, 0) - grad(s.u, 1); m = np.sqrt(cx * cx + cy * cy + cz * cz); gx, gy, gz = grad(m, 0), grad(m, 1), grad(m, 2); l = np.sqrt(gx * gx + gy * gy + gz * gz) + 1e-4; gx, gy, gz = gx / l, gy / l, gz / l; e = swirl * dt * (.35 + np.clip(s.T + s.S, 0, 1)); s.u += e * (gy * cz - gz * cy); s.v += e * (gz * cx - gx * cz); s.w += e * (gx * cy - gy * cx)
        for q in (s.u, s.v, s.w): q *= 1 - drag * dt
        top_ = 14.0; s.u, s.v, s.w = [np.clip(np.nan_to_num(q), -top_, top_) for q in (s.u, s.v, s.w)]; s.w[:, :, 0] = np.maximum(s.w[:, :, 0], 0); div = np.gradient(s.u, axis=0) + np.gradient(s.v, axis=1) + np.gradient(s.w, axis=2) - grow * np.clip(s.T, 0, 1.5) * s.h; p = idctn(dctn(div.astype(np.float32), type=2, workers=2) / s.L, type=2, workers=2); s.u -= grad(p, 0); s.v -= grad(p, 1); s.w -= grad(p, 2)
        s.T = np.maximum(0, s.T - dt * cool * (.25 + s.T) ** 2.2 * (s.T > 0)); s.S *= 1 - thin * dt; edge = np.minimum.reduce([s.x + s.n[0] * s.h / 2, s.n[0] * s.h / 2 - s.x, s.y + s.n[1] * s.h / 2, s.n[1] * s.h / 2 - s.y, s.n[2] * s.h - s.z]) / .5; f = np.clip(edge, 0, 1); s.S *= f; s.T *= f
    def look(s, dense=5.5):
        """Side view: heat, two kinds of smoke light and solidity"""
        S_ = np.clip(s.S, 0, 3); h = s.h; top = np.exp(-dense * .8 * np.cumsum(S_[:, :, ::-1], 2)[:, :, ::-1] * h); left = np.exp(-dense * .9 * np.cumsum(S_, 0) * h); sky = gaussian_filter(top, 2.0) * .6 + .4 * np.exp(-dense * .5 * np.cumsum(S_, 1) * h); lit = .55 * top + .65 * left; tau = dense * S_ * h; a = 1 - np.exp(-tau); T_ = np.cumprod(np.concatenate([np.ones_like(a[:, :1]), 1 - a[:, :-1]], 1), 1); heat = np.clip(s.T - .10, 0, 2.2) ** 2.3
        glow = (heat * T_ * h * 2.6).sum(1); solid = (a * T_).sum(1); g = (a * T_ * lit).sum(1); b = (a * T_ * sky).sum(1); return [np.rot90(q) for q in (glow, g, b, solid)]


def boom_wide(i): x = min(i / 26, 1); return .54 + .46 * x * x * (3 - 2 * x)          # the picture steps back as the cloud grows; shaders/boom.gdshaderinc undoes it


def boom():
    n = tuple(int(q * SHARP) // 2 * 2 for q in (144, 112, 132)); g = Gas(n, 7.8); p = np.stack([g.x.ravel(), g.y.ravel(), g.z.ravel()], 1); nz = fbm(p * 1.5, 1, 4, 3).reshape(n); nz2 = fbm(p * 3.4 + 9, 1, 3, 5).reshape(n); nz3 = fbm(p * 2.2 + 30, 1, 3, 8).reshape(n); r = np.sqrt(g.x ** 2 + g.y ** 2 + (g.z - .15) ** 2); ball = smooth(.10, -.14, r - .74 - nz * .70 - nz2 * .25).astype(np.float32); g.T = (ball * np.clip(1.95 + 2.2 * nz3 + 1.3 * nz2, .8, 2.9)).astype(np.float32); g.S = ball * (.50 + .8 * nz2.astype(np.float32)); k = 17.0 * (1 + 1.9 * nz) * ball
    g.u, g.v, g.w = [(q * k / np.maximum(r, .15) * np.minimum(r / .5, 1)).astype(np.float32) for q in (g.x, g.y, g.z * 1.25 + .15)]; F = []; dt = 1 / 60; steps = 116
    for i in range(steps):
        t = i * dt; g.step(dt, 15.0 if t < .6 else 9.0, 8.5, 1.02 if t < .55 else 1.9, .22 if t < .8 else 1.25, 30 * math.exp(-t / .05), 3.0 * math.exp(-t / .5) + .5); g.S += np.clip(.62 - np.abs(g.T - .50) * 1.35, 0, 1) * dt * 5.0 * (t < .8); F.append(g.look(6.5)) if i % 2 == 1 else None
    pick = np.round((len(F) - 1) * np.linspace(0, 1, 56) ** 1.25).astype(int); film([F[i] for i in pick], "boom", fade=14, cell=(290, 254), across=7, wide=[boom_wide(i) for i in range(56)], side=2048)


def fire():
    n = (80, 64, 128); g = Gas(n, 2.6); p = np.stack([g.x.ravel(), g.y.ravel(), g.z.ravel()], 1); F = []; dt = 1 / 60; r = np.sqrt(g.x ** 2 + g.y ** 2)
    for i in range(330):
        t = i * dt; q = fbm(np.stack([g.x[:, :, 0].ravel() * 3, g.y[:, :, 0].ravel() * 3, np.full(n[0] * n[1], t * 4)], 1), 1, 3, 2).reshape(n[0], n[1]); src = (smooth(.12, -.10, r[:, :, 0] - .40 - q * .5) * np.clip(.65 + 1.4 * q, 0, 1.5))[:, :, None] * smooth(.16, .02, g.z[:1, :1, :]); src = src.astype(np.float32); g.T = np.maximum(g.T, src * 1.5); g.S = np.maximum(g.S, src * .16); g.w += src * dt * 14; g.u += (dt * .30 * smooth(.4, 2, g.z)).astype(np.float32); g.step(dt, 8.5, 2.6, 1.15, 1.2, 1.0, .5); g.S += np.clip(.55 - np.abs(g.T - .32) * 2.0, 0, 1) * dt * .8
        if i >= 110 and i % 4 == 0: F.append(g.look(4.0))
    N = 36; L = len(F) - N; film([[a * (1 - k) + b * k for a, b in zip(F[i], F[i + N])] if (k := max(0, 1 - i / L) if L > 0 else 0) > 0 else F[i] for i in range(N)], "fire")


def film(F, name, fade=0, cell=(170, 170), across=6, wide=1.0, side=1024):
    """Lay the pictures out in rows. cell: pixels of one, wide: how much of the width each one shows, standing on the ground"""
    H, W = F[0][0].shape; cw, ch = cell; sheet = np.zeros((side, side, 4)); hot = np.percentile(np.stack([f[0] for f in F[:12]]), 99.6); hot = max(hot, .25)
    for i, f in enumerate(F):
        m = max(H, W) * (wide[i] if isinstance(wide, list) else wide); kx = cw / m; X, Y = np.meshgrid((np.arange(cw) + .5) / kx + (W - m) / 2 - .5, H - (ch - np.arange(ch) - .5) / kx - .5)
        q = np.stack([map_coordinates(gaussian_filter(np.pad(c, 2), .35 if kx > 1 else .30 / kx), [Y + 2, X + 2], order=1, mode="constant") for c in (f[0] / hot, f[1], f[2], f[3])], -1)
        if fade and i >= len(F) - fade: q *= (len(F) - i) / (fade + 1)
        ex, ey = np.minimum(np.arange(cw), cw - 1 - np.arange(cw)), np.arange(ch); q *= np.clip((np.minimum(ex[None, :], ey[:, None]) - 1) / 7, 0, 1)[..., None]; q[-12:] *= np.linspace(1, .0, 12)[:, None, None] ** .7
        y, x = (i // across) * ch + 2, (i % across) * cw + 2; p = sheet[y:y + ch, x:x + cw]; p[:] = q[:p.shape[0], :p.shape[1]]
    sheet[..., 0] = np.sqrt(np.clip(sheet[..., 0], 0, 1)); Image.fromarray((np.clip(sheet, 0, 1) * 255 + .5).astype(np.uint8)).save(f"{OUT}/{name}.png"); print(name, sheet.shape, "hot %.2f" % hot, flush=True)


if __name__ == "__main__":
    for q in sys.argv[1:] or ["boom", "fire"]: t = time.time(); globals()[q](); print(q, "%.0f s" % (time.time() - t), flush=True)

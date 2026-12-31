"""Small vectorised 3D noise helpers (numpy)."""
import numpy as np

def _hash(ix, iy, iz, seed):
    h = (ix.astype(np.uint32) * np.uint32(374761393) + iy.astype(np.uint32) * np.uint32(668265263)
         + iz.astype(np.uint32) * np.uint32(2147483647) + np.uint32(seed) * np.uint32(1274126177))
    h = (h ^ (h >> np.uint32(13))) * np.uint32(1274126177)
    h = h ^ (h >> np.uint32(16))
    return h

_G = np.array([[1,1,0],[-1,1,0],[1,-1,0],[-1,-1,0],[1,0,1],[-1,0,1],[1,0,-1],[-1,0,-1],
               [0,1,1],[0,-1,1],[0,1,-1],[0,-1,-1],[1,1,0],[-1,1,0],[0,-1,1],[0,-1,-1]], np.float32)

def perlin(p, freq=1.0, seed=0):
    """Gradient noise, about -1..1."""
    p = np.asarray(p, np.float32) * freq
    i = np.floor(p).astype(np.int64)
    f = p - i
    u = f * f * f * (f * (f * 6 - 15) + 10)
    out = np.zeros(len(p), np.float32)
    with np.errstate(over="ignore"):
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    g = _G[_hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed) & np.uint32(15)]
                    d = f - np.array([dx, dy, dz], np.float32)
                    w = (u[:, 0] if dx else 1 - u[:, 0]) * (u[:, 1] if dy else 1 - u[:, 1]) * (u[:, 2] if dz else 1 - u[:, 2])
                    out += w * (g * d).sum(1)
    return out * 1.5

def fbm(p, freq=1.0, octaves=4, seed=0, gain=0.5, lac=2.03):
    a, s, out = 1.0, 0.0, 0.0
    for o in range(octaves):
        out = out + a * perlin(p, freq, seed + o * 17)
        s += a
        a *= gain
        freq *= lac
    return out / s

def ridged(p, freq=1.0, octaves=3, seed=0, gain=0.5):
    """0..1, bright thin ridges."""
    a, s, out = 1.0, 0.0, 0.0
    for o in range(octaves):
        out = out + a * (1 - np.abs(perlin(p, freq, seed + o * 31)))
        s += a
        a *= gain
        freq *= 2.1
    return out / s

def worley(p, freq=1.0, seed=0, second=False):
    """Distance to the nearest (and second nearest) random cell point."""
    p = np.asarray(p, np.float32) * freq
    i = np.floor(p).astype(np.int64)
    d1 = np.full(len(p), 9.0, np.float32)
    d2 = d1.copy()
    with np.errstate(over="ignore"):
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    c = i + np.array([dx, dy, dz])
                    h = _hash(c[:, 0], c[:, 1], c[:, 2], seed)
                    q = np.stack([(h & np.uint32(1023)) / 1023.0, ((h >> np.uint32(10)) & np.uint32(1023)) / 1023.0,
                                  ((h >> np.uint32(20)) & np.uint32(1023)) / 1023.0], 1).astype(np.float32)
                    d = np.sqrt(((c + q - p) ** 2).sum(1)).astype(np.float32)
                    d2 = np.where(d < d1, d1, np.minimum(d2, d))
                    d1 = np.minimum(d1, d)
    return (d1, d2) if second else d1

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def mix(a, b, t):
    t = np.asarray(t)
    if np.ndim(a) > 1 or np.ndim(b) > 1 or (np.ndim(a) == 1 and len(np.shape(a)) == 1 and np.shape(a)[0] == 3 and t.ndim == 1):
        t = t[:, None]
    return np.asarray(a) * (1 - t) + np.asarray(b) * t

def warp(p, freq, amount, seed=0):
    p = np.asarray(p, np.float32)
    return p + amount * np.stack([perlin(p, freq, seed + 101), perlin(p, freq, seed + 202), perlin(p, freq, seed + 303)], 1)

"""Four patterns in one tile, for painting guns: R blotches, G blocks, B stripes, A honeycomb (distance from the edge of a cell).
Each of the first three is spread evenly over 0..1, so that equal thresholds give equal areas.   -> Godot/assets/guns/camo.png"""
import tempfile, os
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter
N = 512
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Godot", "assets", "guns", "camo.png")
rng = np.random.default_rng(11)
Y, X = np.mgrid[0:N, 0:N].astype(np.float32)

def noise(cells, seed, cy=None):
    """Smooth noise that repeats after N pixels."""
    r = np.random.default_rng(seed); cy = cy or cells; g = r.random((cy, cells)).astype(np.float32)
    return map_coordinates(g, [Y / N * cy, X / N * cells], order=3, mode="grid-wrap")

def fbm(cells, seed, octaves=4, cy=None):
    return sum(noise(cells * 2 ** i, seed + i, (cy or cells) * 2 ** i) * .5 ** i for i in range(octaves))

def even(a):
    r = np.empty(a.size, np.float32); r[np.argsort(a, axis=None)] = np.linspace(0, 1, a.size); return r.reshape(a.shape)

def warp(a, dx, dy): return map_coordinates(a, [(Y + dy) % N, (X + dx) % N], order=1, mode="grid-wrap")

w1, w2 = (fbm(5, 20, 3) - 1) * 60, (fbm(5, 40, 3) - 1) * 60
blotch = even(warp(fbm(5, 3, 4, 7), w1, w2))
# blocks: two sizes of square, as on uniforms made with a computer
def blocks(px, seed): a = warp(fbm(6, seed, 3, 9), w1, w2); q = N // px; return np.kron(a[px // 2::px, px // 2::px][:q, :q], np.ones((px, px), np.float32))
digital = even(blocks(16, 60) * 1.0 + blocks(8, 80) * .55 + rng.random((N, N)) * 1e-4)
digital = np.kron(digital[4::8, 4::8], np.ones((8, 8), np.float32))
stripes = np.sin((X * 4 / N + (warp(fbm(3, 100, 4), w1 * .6, w2) - 1) * 1.7 + Y * 1 / N) * 2 * np.pi) + (fbm(12, 130, 2) - .75) * .8
stripes = even(gaussian_filter(stripes, 1.0, mode="wrap"))
# honeycomb: 8 cells across, stretched a hair so that it repeats
C = 8; R = 9; s = N / C; h = N / (R // 1 + 0 if R % 2 == 0 else R + 1)
best = np.full((N, N), 1e9, np.float32); second = best.copy(); rows = int(round(N / h))
for j in range(-1, rows + 1):
    for i in range(-1, C + 1):
        cx, cy = (i + .5 * (j % 2) + .25) * s, (j + .5) * h; dx = X - cx; dy = (Y - cy) * (s * .866 / h); d = np.sqrt(dx * dx + dy * dy)
        second = np.where(d < best, best, np.minimum(second, d)); best = np.minimum(best, d)
hexa = np.clip((second - best) / (s * .55), 0, 1)
S = np.stack([blotch, digital, stripes, hexa], -1)
Image.fromarray((np.clip(S, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(OUT); print("camo", S.shape)
if __name__ == "__main__":
    P = np.concatenate([np.concatenate([S[..., 0], S[..., 1]], 1), np.concatenate([S[..., 2], S[..., 3]], 1)], 0); Image.fromarray((P * 255).astype(np.uint8)).save(os.path.join(tempfile.gettempdir(), "camo_preview.png"))

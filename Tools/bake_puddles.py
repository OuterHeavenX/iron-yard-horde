"""Where the puddles are, for the game's own use: electricity runs through them. The same sum as shaders/street_wet.gdshaderinc,
once for every 2 m:   python3 bake_puddles.py   ->  assets/world/puddles.bin (256 x 256 bytes, how low the street lies here)"""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates
HERE = os.path.dirname(os.path.abspath(__file__)); W = os.path.join(HERE, "..", "Godot", "assets", "world"); L = os.path.join(HERE, "..", "build", "layers")
lin = lambda c: np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
con = lin(np.asarray(Image.open(f"{L}/concrete_a.png").convert("RGB")).astype(float)[..., 1] / 255); tar = lin(np.asarray(Image.open(f"{L}/asphalt_a.png").convert("RGB")).astype(float) / 255).mean((0, 1))
def tex(u, v): n = con.shape[0]; return map_coordinates(con, [(v * n - .5) % n, (u * n - .5) % n], order=1, mode="grid-wrap")
g = np.arange(1024) * .5 - 256 + .25; X, Z = np.meshgrid(g, g)
low = ss(.12, .31, tex(Z * .047 + .3, X * .047 + .3)) * .62 + ss(.13, .30, tex(X * .0127, Z * .0127)) * .38 - tar.sum() * .20
s = np.asarray(Image.open(f"{W}/ground_splat.png").convert("RGBA").resize((1024, 1024))).astype(float) / 255; low = np.where((s[..., 1] > .4) | (s[..., 2] > .4), 0, low)          # earth and growth drink it
q = low.reshape(256, 4, 256, 4); q = np.sort(q.transpose(0, 2, 1, 3).reshape(256, 256, 16), -1)[..., 9]
np.clip(q * 255, 0, 255).astype(np.uint8).tofile(f"{W}/puddles.bin")
for w in (.5, .8, 1.0, 1.7): print("wet", w, "puddles on %.1f %% of the ground" % (100 * (q > .73 - .125 * w).mean()))
Image.fromarray(np.clip(q * 255, 0, 255).astype(np.uint8)).resize((768, 768)).save(os.path.join(HERE, "..", "build", "preview", "puddles.png"))

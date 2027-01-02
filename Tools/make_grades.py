"""The colour of each night, as a film lab would grade it: assets/world/grades.png, one 32 x 32 x 32 table per night
(a strip of 32 squares; red runs right, green runs down, blue from square to square).   python3 Tools/make_grades.py"""
import os, numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); N = 32
g = np.linspace(0, 1, N); B, G, R = np.meshgrid(g, g, g, indexing="ij"); C = np.stack([R, G, B], -1)
lum = lambda c: (c * [.30, .56, .14]).sum(-1, keepdims=True)
def curve(x, k, pivot): return np.where(x < pivot, pivot * (np.maximum(x, 0) / pivot) ** k, 1 - (1 - pivot) * (np.maximum(1 - x, 0) / (1 - pivot)) ** (1 + (k - 1) * .55))
def grade(contrast, pivot, sat, shadow, light, amount, black=0.0, gain=1.0):
    """shadow / light: what colour the dark and the bright parts lean towards (1 = neutral)"""
    c = np.clip(C * gain, 0, 1); l = lum(c); c = l + (c - l) * (1 + (sat - 1) * (1 - np.abs(2 * l - .9).clip(0, 1) ** 2 * .6)); c = curve(np.clip(c, 0, 1), contrast, pivot)
    l = lum(c); w = np.clip(l * 1.7, 0, 1); w = w * w * (3 - 2 * w); tint = np.array(shadow) * (1 - w) + np.array(light) * w; tint = tint / lum(tint[None] if tint.ndim == 1 else tint)
    c = c * (1 + (tint - 1) * amount); return np.clip(black * np.array(shadow) / lum(np.array(shadow)[None])[0] * (1 - c) + c, 0, 1)
NIGHTS = [  # last light, blood moon, the storm, the bloom, ash dawn
    grade(1.13, .32, 1.10, (.80, .96, 1.24), (1.09, 1.00, .88), .50, .010, 1.03),
    grade(1.17, .30, 1.10, (.92, .88, 1.16), (1.12, .97, .87), .45, .010, 1.05),
    grade(1.15, .31, 1.00, (.76, .99, 1.24), (.97, 1.02, 1.05), .55, .012, 1.06),
    grade(1.14, .31, 1.12, (.78, 1.06, 1.11), (1.03, 1.03, .93), .50, .011, 1.04),
    grade(1.14, .36, 1.03, (.88, .97, 1.15), (1.07, 1.01, .90), .50, .012, 1.00)]
out = np.concatenate([np.concatenate(list(n), 1) for n in NIGHTS], 0); Image.fromarray((out * 255 + .5).astype(np.uint8)).save(os.path.join(HERE, "..", "Godot", "assets", "world", "grades.png"), optimize=True); print(out.shape, "mid grey becomes", [n[12, 12, 12].round(3).tolist() for n in NIGHTS])

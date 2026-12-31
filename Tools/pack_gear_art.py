"""Turns the soldier's layers (build_soldier.py) into the pictures of the gear page: one picture per piece and make, all
the same size so they stack, and a small one of each piece alone.   python3 pack_gear_art.py"""
import os, numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); SRC = os.path.join(HERE, "..", "build", "soldier"); OUT = os.path.join(HERE, "..", "Godot", "assets", "ui", "gear"); os.makedirs(OUT, exist_ok=True)
PIECES = ("helmet", "vest", "gloves", "boots", "pack"); names = ["base"] + [f"{p}_{m}" for p in PIECES for m in (1, 2, 3)]
pics = {n: Image.open(os.path.join(SRC, n + ".png")).convert("RGBA") for n in names}
def box(im, level=10): a = np.asarray(im)[:, :, 3] > level; y, x = np.where(a); return x.min(), y.min(), x.max() + 1, y.max() + 1
b = np.array([box(p) for p in pics.values()]); w, h = pics["base"].size
x0, y0, x1, y1 = max(0, b[:, 0].min() - 6), max(0, b[:, 1].min() - 6), min(w, b[:, 2].max() + 6), min(h, b[:, 3].max() + 6); print("all pictures", x1 - x0, "x", y1 - y0)
for n, p in pics.items(): p.crop((x0, y0, x1, y1)).save(os.path.join(OUT, n + ".png"), optimize=True)
for p in PIECES:
    for m in (1, 2, 3):
        im = Image.open(os.path.join(SRC, f"{p}_{m}_icon.png")).convert("RGBA")
        if p == "gloves": im.paste((0, 0, 0, 0), (0, 0, 70, im.height))                 # a bit of the other arm
        im.resize((240, 148), Image.LANCZOS).save(os.path.join(OUT, f"{p}_{m}_icon.png"), optimize=True)

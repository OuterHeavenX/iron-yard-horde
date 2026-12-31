"""Pictures of the golden statues (taken by the test driver, command trophypics) on one sheet. -> Godot/assets/ui/trophies.png"""
import os, re, sys
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); G = os.path.join(HERE, "..", "Godot"); SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "build", "trophies")
s = open(os.path.join(G, "scripts", "trophies.gd")).read(); s = s[s.index("const LIST"):s.index("const CELL")]; ids = re.findall(r'\n\t"(\w+)": \[', s); C = 160; W = 8
RAMP = np.array([[0, 44, 20, 5], [.22, 116, 62, 12], [.50, 214, 142, 34], [.78, 255, 208, 92], [1, 255, 246, 214]], float)

def gild(im):
    """Every statue in the same gold: only light and dark are kept"""
    a = np.asarray(im).astype(float); l = a[..., :3] @ [.45, .45, .10]; m = a[..., 3] > 128; lo, hi = np.percentile(l[m], [2, 98]); t = np.clip((l - lo) / max(hi - lo, 1), 0, 1) ** .82
    for i in range(3): a[..., i] = np.interp(t, RAMP[:, 0], RAMP[:, i + 1])
    return Image.fromarray(a.astype(np.uint8), "RGBA")

S = Image.new("RGBA", (W * C, -(-len(ids) // W) * C))
for i, n in enumerate(ids):
    im = Image.open(f"{SRC}/{n}.png").convert("RGBA"); b = im.getbbox(); im = gild(im.crop(b)); k = min(292 / im.width, 292 / im.height, 1.5); im = im.resize((max(1, int(im.width * k)), max(1, int(im.height * k))), Image.LANCZOS)
    c = Image.new("RGBA", (320, 320)); c.paste(im, ((320 - im.width) // 2, 306 - im.height if im.height > 180 else (320 - im.height) // 2)); S.paste(c.resize((C, C), Image.LANCZOS), (i % W * C, i // W * C))
S.save(os.path.join(G, "assets", "ui", "trophies.png")); print(S.size, len(ids))

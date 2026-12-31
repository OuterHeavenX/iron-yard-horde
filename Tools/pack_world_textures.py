"""World texture sheets -> one file of WebP layers that the game can load at whatever size suits the phone."""
import io, json, os, struct
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); A = os.path.join(HERE, "..", "build", "world"); OUT = os.path.join(HERE, "..", "Godot", "assets", "world", "layers.bin"); m = json.load(open(os.path.join(HERE, "..", "build", "layers.json"))); n = len(m["layers"]); blobs = []
for f, s, q in (("world_albedo.png", 1024, 80), ("world_nre.png", 512, 88)):
    im = Image.open(os.path.join(A, f))
    for i in range(n):
        x, y = i % m["cols"] * s, i // m["cols"] * s; b = io.BytesIO(); im.crop((x, y, x + s, y + s)).save(b, "WEBP", quality=q, method=6, exact=True); blobs.append(b.getvalue())
head = json.dumps(dict(layers=n, sizes=[len(b) for b in blobs])).encode()
with open(OUT, "wb") as f: f.write(struct.pack("<I", len(head))); f.write(head); [f.write(b) for b in blobs]
print(n, "layers,", sum(map(len, blobs[:n])) // 1024, "KB colour,", sum(map(len, blobs[n:])) // 1024, "KB surface")

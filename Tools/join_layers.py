"""Joins the single layers in build/layers into the two sheets the map is painted with, and writes the list of what is where."""
import json, os
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); B = os.path.join(HERE, "..", "build"); D = os.path.join(B, "layers"); Image.MAX_IMAGE_PIXELS = None
ORDER = ["asphalt", "pavers", "dirt", "creep", "road", "concrete", "brick", "brick2", "stucco", "tile", "precast", "container", "rustiron", "rust", "metal", "shutter", "signs0", "signs1", "tags", "street", "plants", "wood", "hull", "marks", "props0", "props1", "props2", "props3", "props4", "props5", "paint"]
ORDER += sorted({f[:-6] for f in os.listdir(D) if f.startswith("car") and f.endswith("_a.png")}) + ["canvas"]; old = json.load(open(os.path.join(B, "layers.json"))); base = old["layers"]["props0"]; cols = 6; rows = -(-len(ORDER) // cols); A, N = Image.new("RGBA", (cols * 1024, rows * 1024)), Image.new("RGBA", (cols * 512, rows * 512))
for i, k in enumerate(ORDER): x, y = i % cols, i // cols; A.paste(Image.open(f"{D}/{k}_a.png"), (x * 1024, y * 1024)); N.paste(Image.open(f"{D}/{k}_n.png"), (x * 512, y * 512))
os.makedirs(os.path.join(B, "world"), exist_ok=True); A.save(os.path.join(B, "world", "world_albedo.png"), compress_level=1); N.save(os.path.join(B, "world", "world_nre.png"), compress_level=1); p0 = ORDER.index("props0")
json.dump(dict(layers={k: i for i, k in enumerate(ORDER)}, props={k: [v[0] - base + p0, v[1], v[2]] for k, v in old["props"].items()}, cols=cols, rows=rows, count=len(ORDER)), open(os.path.join(B, "layers.json"), "w"), indent=1); print(len(ORDER), "layers", {k: i for i, k in enumerate(ORDER)})

"""npz -> flat binaries that Tools/make_resources.gd turns into Godot meshes and animation textures."""
import sys, os, json, base64
import numpy as np
from PIL import Image
def fit(im, most=1536):
    """The Matriarch is painted at 2048; 1536 is plenty on screen. Channels are resized one by one: alpha is data here, not
    transparency. It is never quite 0 either: packing the picture for the web throws the colour away wherever it is."""
    c = [q if im.width <= most else q.resize((most, most), Image.LANCZOS) for q in im.convert("RGBA").split()]; c[3] = c[3].point(lambda v: max(v, 1)); return Image.merge("RGBA", c)
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "build", "creatures"); DST = os.path.join(HERE, "..", "build", "import"); ART = os.path.join(HERE, "..", "Godot", "assets", "horde")
os.makedirs(DST, exist_ok=True); os.makedirs(ART, exist_ok=True)
C = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], np.float32)       # Blender (Z up, faces -Y) -> Godot (Y up, faces +Z)
SCALE = dict(matriarch=3.1, skitter=1.0, harbinger=5.2)
KINDS = ["walker", "runner", "bloater", "brute", "skitter", "stalker", "drifter", "matriarch", "survivor", "screamer", "burrower", "harbinger"]
index = {}
for k in KINDS:
    d = np.load(f"{SRC}/{k}.npz"); a = np.load(f"{SRC}/{k}_anim.npz"); s = SCALE.get(k, 1.0)
    blob, parts = bytearray(), {}
    def put(name, arr):
        parts[name] = [len(blob), arr.nbytes]; blob.extend(arr.tobytes())
    lods = []
    for i in range(3):
        n = len(d[f"lod{i}_pos"]); idx = d[f"lod{i}_idx"]
        put(f"pos{i}", (d[f"lod{i}_pos"] @ C.T * s).astype("<f4")); put(f"nrm{i}", (d[f"lod{i}_nrm"] @ C.T).astype("<f4"))
        t = d[f"lod{i}_tan"]; put(f"tan{i}", np.concatenate([t[:, :3] @ C.T, t[:, 3:]], 1).astype("<f4"))
        put(f"uv{i}", np.stack([d[f"lod{i}_uv"][:, 0], 1 - d[f"lod{i}_uv"][:, 1]], 1).astype("<f4"))
        b = np.zeros((n, 4), np.uint8); w = np.zeros((n, 4), np.float32); m = d[f"lod{i}_bone"].shape[1]
        b[:, :m] = d[f"lod{i}_bone"]; w[:, :m] = d[f"lod{i}_weight"]
        q = np.floor(w * 255 + .5).astype(int); q[:, 0] += 255 - q.sum(1); put(f"bone{i}", b.astype("<f4")); put(f"wgt{i}", (np.clip(q, 0, 255) / 255).astype("<f4"))
        put(f"idx{i}", idx[:, ::-1].astype("<i4")); lods.append([n, len(idx)])
    M = a["M"]; R = np.einsum("ij,fbjk,lk->fbil", C, M[..., :3], C); T = np.einsum("ij,fbj->fbi", C, M[..., 3]) * s
    tex = np.concatenate([R, T[..., None]], -1).astype("<f2")               # frames, bones, 3, 4
    F, B = tex.shape[:2]; put("anim", tex.reshape(F, B * 3, 4))
    # Where the head (and body centre) is in every frame, for hit tests
    names = [str(n) for n in d["names"]]; rest = d["heads"] @ C.T * s
    hb = names.index("head") if "head" in names else 0; cb = {"human": "spine_02"}.get("human") if "spine_02" in names else {"skitter": "thorax", "stalker": "chest", "drifter": "bell", "matriarch": "chest", "burrower": "s3", "harbinger": "body"}[k]
    top = d["lod0_pos"] @ C.T * s; bw = d["lod0_bone"][:, 0] == hb
    head_c = (top[bw].min(0) + top[bw].max(0)) / 2; head_r = float(np.linalg.norm(top[bw].max(0) - top[bw].min(0)) / 2 * .72)
    if k == "drifter": head_c = np.array([0, 1.90, .62]); head_r = .24
    if k == "matriarch": hb = names.index("chest"); head_c = np.array([0, 1.30, .50]) * s; head_r = .24 * s      # the glowing heart
    if k == "harbinger": hb = names.index("body"); head_c = np.array([0, .615, .16]) * s; head_r = .20 * s      # the furnace in its belly
    cbi = names.index(cb); bb = d["lod0_bone"][:, 0] == cbi; body_c = top[bb].mean(0)
    pt = lambda bi, p: (np.einsum("fij,j->fi", R[:, bi], p) + T[:, bi]).astype("<f4")
    put("head", pt(hb, head_c)); put("body", pt(cbi, body_c))
    clips = {str(n): dict(row=int(i[0]), n=int(i[1]), dur=float(i[2]), loop=int(i[3]), speed=float(i[4]) * (1 if k == "harbinger" else s)) for n, i in zip(a["names"], a["info"])}
    limbs = ""
    if "lowerarm_l" in names and k != "survivor":          # where both ends of every forearm and shin are in each frame, in millimetres
        ends = [(names.index(b), rest[names.index(q)]) for b in ("lowerarm_l", "lowerarm_r", "calf_l", "calf_r") for q in (b, b.replace("lowerarm", "hand").replace("calf", "foot"))]
        limbs = base64.b64encode(np.stack([np.round(pt(bi, p_) * 1000).astype("<i2") for bi, p_ in ends], 1).tobytes()).decode()
    open(f"{DST}/{k}.bin", "wb").write(blob)
    index[k] = dict(parts=parts, lods=lods, bones=B, frames=F, clips=clips, height=float(top[:, 1].max()), head_radius=head_r, head_bone=names.index("head") if "head" in names else -1, bone_names=names,
                    limbs=limbs, head_rest=[float(x) for x in rest[names.index("neck")]] if "neck" in names else [0, 0, 0],
                    joints=[[*np.round(rest[names.index(b)], 3).tolist(), names.index(b)] for b in ("lowerarm_l", "lowerarm_r", "calf_l", "calf_r")] if "lowerarm_l" in names and k != "survivor" else [])      # where limbs come off
    for t in ("albedo", "nre"): fit(Image.open(f"{SRC}/{k}_{t}.png")).save(f"{ART}/{k}_{t}.png", optimize=True)
    print(k, lods, "bones", B, "frames", F, "height %.2f" % index[k]["height"], "head r %.2f" % head_r, len(blob) // 1024, "KB")
json.dump(index, open(f"{DST}/creatures.json", "w"), indent=1)

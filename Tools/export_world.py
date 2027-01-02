"""Baked map -> chunk files for Tools/make_world.gd, plus collision, the walk grid, and routes for the horde."""
import os, sys, json, time, struct
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
from collections import deque
BUILD = os.path.join(HERE, "..", "build"); DST = os.path.join(BUILD, "import"); ART = os.path.join(HERE, "..", "Godot", "assets", "world"); os.makedirs(DST, exist_ok=True)
CH = 64
d = np.load(os.path.join(BUILD, "world_raw.npz")); b = np.load(os.path.join(BUILD, "world_bake.npz")); pts = json.load(open(os.path.join(BUILD, "points.json"))); meta = json.load(open(os.path.join(BUILD, "layers.json")))
q = lambda a, s: (np.round(a * s) / s).astype("<f4")
def pack(kind, tri, col=None, sun=None, origin=(0, 0, 0), walls=False):
    idx = d[f"{kind}_idx"][tri]; u, inv = np.unique(idx, return_inverse=True); pos = d[f"{kind}_pos"][u] - origin; lay = d[f"{kind}_layer"][u]; t = np.clip(d[f"{kind}_tint"][u] / 2.0, 0, .999); code = (np.floor(t[:, 0] * 256) * 65536 + np.floor(t[:, 1] * 256) * 256 + np.floor(t[:, 2] * 256)).astype("<f4")
    s = np.zeros(len(u)) if sun is None else sun[u]; uv = d[f"{kind}_uv"][u]
    # keep repeating textures near zero so the numbers stay short
    out = dict(pos=q(pos, 512), nrm=q(d[f"{kind}_nrm"][u], 127), tan=q(d[f"{kind}_tan"][u], 127), uv=q(uv, 2048), uv2=np.stack([lay + np.round(s * 7) / 8, code], 1).astype("<f4"), col=(np.clip(col[u], 0, 1) * 255 + .5).astype(np.uint8) if col is not None else np.tile(np.array([0, 0, 0, 255], np.uint8), (len(u), 1)), idx=inv.reshape(-1, 3)[:, ::-1].astype("<i4"))
    if walls: out["fac"] = d[f"{kind}_fac"][u].astype("<f4")
    return out
FAST = "fast" in sys.argv                                                 # keep the old routes: only the looks changed
def join(ps):
    off = np.cumsum([0] + [len(p["pos"]) for p in ps[:-1]]); o = {k: np.concatenate([p[k] for p in ps]) for k in ps[0] if k != "idx"}; o["idx"] = np.concatenate([p["idx"] + a for p, a in zip(ps, off)]).astype("<i4"); return o
def write(name, m, index):
    blob = bytearray(); parts = {}
    for k in ("pos", "nrm", "tan", "uv", "uv2", "col", "fac", "idx"):
        if k not in m: continue
        parts[k] = [len(blob), m[k].nbytes]; blob.extend(m[k].tobytes())
    open(f"{DST}/{name}.bin", "wb").write(blob); index[name] = dict(parts=parts, verts=len(m["pos"]), tris=len(m["idx"]))
index = {}; chunk_of = lambda p: (np.clip(((p[:, 0] + 256) // CH).astype(int), 0, 7), np.clip(((p[:, 2] + 256) // CH).astype(int), 0, 7))
def per_piece(kind):
    tri = d[f"{kind}_idx"]; part = d[f"{kind}_part"]; c = d[f"{kind}_pos"][tri].mean(1); n = part.max() + 1; cnt = np.bincount(part, minlength=n); cen = np.stack([np.bincount(part, c[:, k], n) / np.maximum(cnt, 1) for k in range(3)], 1)[part]; ln = d[f"{kind}_pos"][tri[:, 0]]; return chunk_of(cen)
def small(kind, size, but):
    """Triangles of pieces less than `size` metres long: bins, crates, bags, rails. Nobody can see those from far away. Signs count as big: they shine."""
    tri = d[f"{kind}_idx"]; part = d[f"{kind}_part"]; n = part.max() + 1; lo = np.full((n, 3), 1e9); hi = -lo
    for k in range(3): np.minimum.at(lo, part, d[f"{kind}_pos"][tri[:, k]]); np.maximum.at(hi, part, d[f"{kind}_pos"][tri[:, k]])
    lay = d[f"{kind}_layer"][tri[:, 0]]; cloth = lay == meta["layers"]["canvas"]; sz = (hi - lo).max(1)[part]; return ((sz < size) | (cloth & (sz < 5.0))) & ~np.isin(lay, [meta["layers"][k] for k in but])
bit = small("solid", 3.6, ("signs0", "signs1")); print("small pieces:", int(bit.sum()), "of", len(bit), "triangles")
wall = d["solid_fac"][d["solid_idx"][:, 0], 0] > 0; far_wall = d["far_fac"][d["far_idx"][:, 0], 0] > 0; sx, sz = per_piece("solid"); fx, fz = per_piece("floor"); wx, wz = per_piece("wire"); extra_ = {k: per_piece(k) for k in ("decal", "card")}; chunks = []
for j in range(8):
    for i in range(8):
        o = np.array([-256 + i * CH + 32, 0, -256 + j * CH + 32]); n = f"c{i}{j}"; m = (sx == i) & (sz == j)
        if (m & ~wall & ~bit).any(): write(n + "_solid", pack("solid", m & ~wall & ~bit, b["col"], b["sun"], o), index)
        if (m & ~wall & bit).any(): write(n + "d_solid", pack("solid", m & ~wall & bit, b["col"], b["sun"], o), index)
        if (m & wall).any(): write(n + "_facade", pack("solid", m & wall, b["col"], b["sun"], o, True), index)
        # ground tiles of this chunk + pavements and markings, lit from the ground image
        g = [k for k in range(128) for k in [k]]; gi = d["ground_idx"].reshape(128, 128, 2, 3)[j * 16:(j + 1) * 16, i * 16:(i + 1) * 16].reshape(-1, 3); u, inv = np.unique(gi, return_inverse=True); p = d["ground_pos"][u]; N = len(u)
        gm = dict(pos=q(p - o, 512), nrm=q(d["ground_nrm"][u], 127), tan=np.tile(np.array([1, 0, 0, 1], "<f4"), (N, 1)), uv=q(p[:, [0, 2]] / 3, 2048), uv2=np.tile(np.array([0, 8421504], "<f4"), (N, 1)), col=np.tile(np.array([0, 0, 0, 255], np.uint8), (N, 1)), idx=inv.reshape(-1, 3)[:, ::-1].astype("<i4")); write(n + "g_ground", gm, index)
        m = (fx == i) & (fz == j)
        if m.any(): write(n + "g_floor", pack("floor", m, None, None, o), index)
        for k_, (ex, ez) in extra_.items():
            m = (ex == i) & (ez == j)
            if m.any(): write(n + "g_" + k_, pack(k_, m, None, None, o), index)
        m = (wx == i) & (wz == j)
        if m.any(): write(n + "g_wire", pack("wire", m, None, None, o), index)
        chunks.append([n, *o.tolist()])
write("far", pack("far", ~far_wall), index); write("far_facade", pack("far", far_wall, None, None, (0, 0, 0), True), index); json.dump(index, open(f"{DST}/world.json", "w"))
print("tris per chunk", sorted([v["tris"] for k, v in index.items() if k.endswith("solid")], reverse=True)[:10], "total", sum(v["tris"] for v in index.values()))

# ------------------------------------------------------------------ what wet streets mirror: lamps and roofs from above
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter
for c in d["veh"]:          # a burnt-out shell that stands inside another car is put away under the ground
    if c[0] == 1 and any(o is not c and abs(o[2] - c[2]) < .5 and np.hypot(o[1] - c[1], o[3] - c[3]) < 1.6 and abs(c[1]) < 205 for o in d["veh"]): c[2] = -60
d["grass"].astype("<f4").tofile(os.path.join(ART, "grass.bin")); np.concatenate([d["veh"], np.fromfile(os.path.join(BUILD, "car_sun.bin"), "<f4").reshape(-1, 2)], 1).astype("<f4").tofile(os.path.join(ART, "cars.bin")); d["steam"].astype("<f4").tofile(os.path.join(ART, "steam.bin")); d["halo"].astype("<f4").tofile(os.path.join(ART, "signs.bin")); MN = 1024; lm = np.zeros((MN, MN, 3), np.float32); hg = np.zeros((MN, MN), np.float32)
for arr, k_, dy in ((d["lamps"], 1.0, 0), (d["glows"], .8, 0), (d["fires"], .9, .7)):
    for r_ in arr:
        x_, y_, z_ = r_[:3]; c_ = np.array(r_[3:6]) if len(r_) > 4 else np.array([1, .45, .14]); i_, j_ = int((x_ + 256) * 2), int((z_ + 256) * 2)
        if 0 < i_ < MN - 1 and 0 < j_ < MN - 1: lm[j_, i_] += c_ * k_ * 5.0; hg[j_, i_] = max(.4, y_ + dy)
for q_ in d["mirror"]:                                                      # signs and shop windows: x y z r g b
    i_, j_ = int((q_[0] + 256) * 2), int((q_[2] + 256) * 2)
    if 0 < i_ < MN - 1 and 0 < j_ < MN - 1: lm[j_, i_] += q_[3:6] * 5.0; hg[j_, i_] = max(.4, q_[1])
near_ = distance_transform_edt(hg <= 0, return_distances=False, return_indices=True); hg = hg[near_[0], near_[1]]; lm = np.stack([gaussian_filter(lm[..., k], .75) for k in range(3)], -1)
Image.fromarray((np.clip(np.concatenate([np.sqrt(np.clip(lm, 0, 1)), np.clip(gaussian_filter(hg, 1.5) / 12, 0, 1)[..., None]], -1), 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(ART, "lamp_map.png"))
tall = np.where(d["H"] > 2.4, d["H"], 0); tall[:3] = tall[-3:] = 9; tall[:, :3] = tall[:, -3:] = 9; Image.fromarray((np.clip(tall / 40, 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(ART, "tall_map.png"))
if FAST: sys.exit()
# ------------------------------------------------------------------ walk grid and routes
H = d["H"].copy(); n = 512; UP = 2.7                                       # the horde can climb this much, and drop any distance
# Interior of solid blocks: far too high to reach, so they never enter the search
reach = np.zeros((n, n), bool); start = (int(256), int(256 + 40)); dq = deque([(start[1], start[0])]); reach[start[1], start[0]] = True
# breadth-first flood with the same step rule the game uses
hh = H.tolist(); R = reach.tolist()
while dq:
    y, x = dq.popleft(); h0 = hh[y][x]
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        a, c = y + dy, x + dx
        if 0 <= a < n and 0 <= c < n and not R[a][c] and hh[a][c] - h0 <= UP: R[a][c] = True; dq.append((a, c))
reach = np.array(R); print("reachable cells", reach.sum(), "of", n * n)
YARD = 25.0; cc = np.arange(n) + .5 - 256; X, Z = np.meshgrid(cc, cc); yard = (np.abs(X) < YARD + 1.5) & (np.abs(Z) < YARD + 1.5)
def field(tx, tz, avoid_yard=True):
    """Distance to a target over the grid, then a direction 0..7 (255 none) for every 2 m cell."""
    import heapq
    D = np.full((n, n), 1e9, np.float32); wall = np.zeros((n, n), np.float32)
    y, x = int(tz + 256), int(tx + 256); D[y, x] = 0; pq = [(0.0, y, x)]; Dl = D.tolist(); blocked = (yard if avoid_yard else np.zeros_like(yard)).tolist(); nb = [(1, 0, 1.0), (-1, 0, 1.0), (0, 1, 1.0), (0, -1, 1.0), (1, 1, 1.42), (1, -1, 1.42), (-1, 1, 1.42), (-1, -1, 1.42)]
    while pq:
        g, y, x = heapq.heappop(pq)
        if g > Dl[y][x] + 1e-6: continue
        h0 = hh[y][x]
        for dy, dx, c in nb:
            a, e = y + dy, x + dx
            if not (0 <= a < n and 0 <= e < n) or blocked[a][e]: continue
            up = h0 - hh[a][e]                                              # travelling from neighbour to here
            if up > UP: continue
            if dy and dx and (h0 - 0 > 0 and (abs(hh[y][e] - h0) > 1.2 or abs(hh[a][x] - h0) > 1.2)): continue
            t = g + c + (max(0, up) * 3.0 if up > .6 else 0) + near[y][x]
            if t < Dl[a][e]: Dl[a][e] = t; heapq.heappush(pq, (t, a, e))
    D = np.array(Dl, np.float32); return D
# prefer to keep a metre away from walls
hm = np.pad(H, 1, mode="edge"); st = np.zeros((n, n), np.float32)
for dy in (-1, 0, 1):
    for dx in (-1, 0, 1): st = np.maximum(st, hm[1 + dy:n + 1 + dy, 1 + dx:n + 1 + dx] - H)
near = np.where(st > .8, .8, 0).tolist()
def dirs(D):
    C = D.reshape(256, 2, 256, 2).min((1, 3)); P = np.pad(C, 1, constant_values=1e9); out = np.full((256, 256), 255, np.uint8); best = np.full((256, 256), 1e9, np.float32); o8 = [(0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1)]
    # look two metres further along for a smoother heading
    for k, (dy, dx) in enumerate(o8): v = P[1 + dy:257 + dy, 1 + dx:257 + dx] + (0 if dy == 0 or dx == 0 else .0); m = v < best - 1e-4; best[m] = v[m]; out[m] = k
    out[(C >= 1e8) | (best >= C)] = 255; return out
t0 = time.time(); anchors = [("relay", p) for p in pts["relay"]] + [("gate", [g[0] * 1.35, 0, g[2] * 1.35]) for g in pts["gate"]]
extra = [(-52, 0, -104), (52, 0, -104), (100, 0, -196), (-100, 0, -196), (0, 0, -196), (-52, 0, -150), (74, 0, -8), (170, 0, 4), (228, 0, 40), (0, 0, 92), (72, 0, 118), (150, 0, 182), (-60, 0, 62), (-190, 0, 150), (-172, 0, 24), (-200, 0, -90), (-190, 0, -170), (66, 0, 200), (-30, 0, 220), (212, 0, -110), (220, 0, 170), (-72, 0, -52)]
def snap(p):
    y, x = int(p[2] + 256), int(p[0] + 256); r = reach & (H - 0 < 9); 
    if r[y, x]: return p
    yy, xx = np.nonzero(r); k = np.argmin((yy - y) ** 2 + (xx - x) ** 2); return [float(xx[k] + .5 - 256), 0, float(yy[k] + .5 - 256)]
anchors += [("way", list(p)) for p in extra]; anchors = [(k, snap(p)) for k, p in anchors]; F = []
for k, p in anchors: D = field(p[0], p[2]); F.append(dirs(D))
print(len(F), "routes %.0f s" % (time.time() - t0)); 
spawn = [p for p in pts["spawn"] if reach[int(p[2] + 256), int(p[0] + 256)] and max(abs(p[0]), abs(p[2])) > 60]; print("spawns", len(pts["spawn"]), "->", len(spawn))
hc = np.clip(np.round(H * 100), -3000, 6000).astype("<i2")
# Which of the eight ways out of each cell can be walked, climbed or dropped (one bit each)
step_mask = np.zeros((n, n), np.uint8); PH = np.pad(H, 1, constant_values=1e6); PY = np.pad(yard, 1, constant_values=True)
for k, (dy, dx) in enumerate([(0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1)]):
    to = PH[1 + dy:n + 1 + dy, 1 + dx:n + 1 + dx]; ok = (to - H <= UP) & ~PY[1 + dy:n + 1 + dy, 1 + dx:n + 1 + dx]
    if dy and dx: ok &= (PH[1 + dy:n + 1 + dy, 1:n + 1] - np.maximum(H, to) <= 1.2) & (PH[1:n + 1, 1 + dx:n + 1 + dx] - np.maximum(H, to) <= 1.2)
    step_mask |= (ok.astype(np.uint8) << k)
# what you walk on, every two metres: 0 hard, 1 earth, 2 wet alien growth (for footsteps)
sp = d["splat"].reshape(256, 4, 256, 4, 4).mean((1, 3)); soil = np.where(sp[..., 3] > .42, 2, np.where(sp[..., 2] > .5, 1, 0)).astype(np.uint8); print("soil", np.bincount(soil.ravel()))
# where a robot on tracks can drive: every two metres, how many half metres of room there is (0: none)
from scipy.ndimage import distance_transform_edt, map_coordinates
gx_, gz_ = np.meshgrid((np.arange(n) + .5) / 4, (np.arange(n) + .5) / 4); bare = map_coordinates(d["ground_h"].reshape(129, 129), [gz_, gx_], order=1, mode="nearest"); flat = (np.abs(H - bare) < .32) & reach.astype(bool) & ~yard
room = distance_transform_edt(flat) * 2; room = np.clip(room.reshape(256, 2, 256, 2).min((1, 3)), 0, 12).astype(np.uint8); from scipy.ndimage import label
lab, _ = label(room >= 3); home = lab[int((256 - 40) / 2), 128]; room[lab != home] = 0; print("room to drive", round(float((room >= 3).mean()), 3), "all of it connected to the Yard")
with open(os.path.join(ART, "world.bin"), "wb") as f: f.write(hc.tobytes()); f.write(reach.astype(np.uint8).tobytes()); f.write(np.array(F, np.uint8).tobytes()); f.write((d["ground_h"] * 100).round().astype("<i2").tobytes()); f.write(step_mask.tobytes()); f.write(soil.tobytes()); f.write(room.tobytes())
hts = lambda p: [round(p[0], 2), round(float(H[int(p[2] + 256), int(p[0] + 256)]), 2), round(p[2], 2)]
out = dict(size=n, chunks=chunks, anchors=[[k, *hts(p)] for k, p in anchors], spawns=[hts(p) for p in spawn], graves=[hts(p) for p in pts["grave"]], relays=[hts(p) for p in pts["relay"]], relay_names=["", "", "", "", "", ""], stations={k: hts(pts[k][0]) for k in ("armory", "gear", "skills", "console", "start")}, core=pts["core"][0], gates=pts["gate"], lair=hts(pts["lair"][0]), perches=pts["perch"],
           boxes=np.round(d["boxes"], 3).tolist(), ramps=np.round(d["ramps"], 3).tolist(), heaps=np.round(d["heaps"], 2).tolist(), fires=np.round(d["fires"], 2).tolist(), glows=np.round(d["glows"], 2).tolist(), lamps=np.round(d["lamps"], 2).tolist(), layers=meta["layers"], cols=meta["cols"], rows=meta["rows"])
nm = {(0, -127): "PLAZA RELAY", (130, 40): "SUBSTATION", (0, 168): "RADIO HILL", (-112, 136): "ST. MERCY CHURCH", (-108, 0): "CRATER EDGE", (132, -127): "SKELETON TOWER"}
out["relay_names"] = [min(nm.items(), key=lambda kv: (kv[0][0] - p[0]) ** 2 + (kv[0][1] - p[2]) ** 2)[1] for p in out["relays"]]; print(list(zip(out["relay_names"], out["relays"])))
json.dump(out, open(os.path.join(ART, "world.json"), "w"), separators=(",", ":"))

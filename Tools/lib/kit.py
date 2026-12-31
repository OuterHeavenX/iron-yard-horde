"""Reusable set pieces: scanned props lifted from the existing city model, vehicles, trees, tents, hive growths."""
import json, struct, os, math
import numpy as np
from geo import Kit, META, L, nrm, rot_y, hexc
GLB = os.environ.get("CITY_GLB", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "Godot", "stages", "city", "city.glb"))
CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}; NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

WANT = {  # mesh in the city model -> name here
    "concrete_road_barrier": "barrier", "concrete_road_barrier_02": "barrier2", "Barrel_01": "barrel_red", "barrel_03": "barrel", "wooden_military_crate": "crate", "plastic_crate_03": "pcrate", "metal_trash_can": "trashcan", "old_tyre": "tyre", "trashbag": "trashbag", "utility_box_02": "utility",
    "street_lamp_01": "lamp", "fire_hydrant": "hydrant", "Cylinder.002": "hydrant", "painted_wooden_bench": "bench", "covered_car": "covered_car", "exterior_aircon_unit.001": "aircon", "worn_metal_rack": "rack", "cardboard_box_01.001": "cardboard", "planter_box_02": "planter", "wooden_picnic_table": "picnic", "ammo_box": "ammo", "metal_toolbox": "toolbox"}


def scanned():
    b = open(GLB, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20 + n]); bin_ = b[20 + n + 8:]
    def acc(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; o = v.get("byteOffset", 0) + a.get("byteOffset", 0); t = CT[a["componentType"]]; c = NC[a["type"]]; st = v.get("byteStride")
        if st and st != c * np.dtype(t).itemsize: d = np.stack([np.frombuffer(bin_, t, c, o + k * st) for k in range(a["count"])])
        else: d = np.frombuffer(bin_, t, a["count"] * c, o).reshape(-1, c)
        d = d.astype(np.float32) / (np.iinfo(t).max if a.get("normalized") else 1) if t != np.float32 else d
        return d
    out = {}
    for m in j["meshes"]:
        if m["name"] not in WANT: continue
        parts = []
        for p in m["primitives"]:
            mat = j["materials"][p["material"]]; tx = mat["pbrMetallicRoughness"].get("baseColorTexture")
            if tx is None: continue
            img = j["images"][j["textures"][tx["index"]].get("source", j["textures"][tx["index"]].get("extensions", {}).get("EXT_texture_webp", {}).get("source"))]["name"].replace("_diff_1k", "").replace("_1k", "")
            if img not in META["props"]: img = min(META["props"], key=lambda k: -len(os.path.commonprefix([k, img])))
            lay, qx, qy = META["props"][img]; at = p["attributes"]; pos = acc(at["POSITION"]); N = acc(at["NORMAL"]); uv = acc(at["TEXCOORD_0"]).copy(); idx = acc(p["indices"]).astype(np.int32).reshape(-1, 3)
            ext = tx.get("extensions", {}).get("KHR_texture_transform")
            if ext: uv = uv * np.array(ext.get("scale", [1, 1])) + np.array(ext.get("offset", [0, 0]))
            uv = uv - np.floor(uv.min(0) + 1e-3); uv = np.clip(uv, .004, .996); uv = np.stack([(uv[:, 0] + qx) / 2, (uv[:, 1] + qy) / 2], 1)
            parts.append((pos, N, tangents(pos, N, uv, idx), uv, idx, lay))
        if not parts: continue
        off = np.cumsum([0] + [len(p[0]) for p in parts[:-1]]); g = dict(pos=np.concatenate([p[0] for p in parts]), nrm=np.concatenate([p[1] for p in parts]), tan=np.concatenate([p[2] for p in parts]), uv=np.concatenate([p[3] for p in parts]).astype(np.float32),
                 idx=np.concatenate([p[4] + o for p, o in zip(parts, off)]), layer=np.concatenate([np.full(len(p[0]), p[5], np.int32) for p in parts])); g["tint"] = np.ones((len(g["pos"]), 3), np.float32)
        lo, hi = g["pos"].min(0), g["pos"].max(0); g["pos"] = g["pos"] - np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2], np.float32); out[WANT[m["name"]]] = slim(WANT[m["name"]], g)
    return out


BUDGET = dict(lamp=210, barrier=96, barrier2=96, bench=230, planter=200, aircon=240, pcrate=130, trashcan=170, hydrant=170, picnic=240, rack=240, covered_car=420, crate=140, barrel=150, barrel_red=150, tyre=110, trashbag=90, utility=130)


def slim(name, m):
    """Fewer triangles for a scanned prop, keeping its texture mapping."""
    import bpy, bl
    if name not in BUDGET or len(m["idx"]) <= BUDGET[name]: return m
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(map(float, p)) for p in m["pos"]], [], [tuple(map(int, f)) for f in m["idx"]]); ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    uv = me.uv_layers.new(name="UVMap"); vi = m["idx"].reshape(-1); uv.data.foreach_set("uv", m["uv"][vi].astype(np.float32).ravel()); lay = me.attributes.new("lay", "FLOAT", "FACE"); lay.data.foreach_set("value", m["layer"][m["idx"][:, 0]].astype(np.float32))
    import bmesh; bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4); bm.to_mesh(me); bm.free(); me.shade_smooth()
    if hasattr(me, "set_sharp_from_angle"): me.set_sharp_from_angle(angle=math.radians(50))
    bl.apply_mod(ob, "DECIMATE", decimate_type="COLLAPSE", ratio=BUDGET[name] / len(me.polygons), use_collapse_triangulate=True); me = ob.data; nl = len(me.loops); me.calc_loop_triangles()
    vi = np.empty(nl, np.int32); me.loops.foreach_get("vertex_index", vi); u = np.empty(nl * 2, np.float32); me.uv_layers[0].data.foreach_get("uv", u); u = u.reshape(-1, 2); n = np.empty(nl * 3, np.float32); me.loops.foreach_get("normal", n); n = n.reshape(-1, 3); lt = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("loops", lt)
    lv = np.empty(len(me.polygons), np.float32); me.attributes["lay"].data.foreach_get("value", lv); pl = np.empty(nl, np.int32); 
    for p in me.polygons: pl[p.loop_start:p.loop_start + p.loop_total] = int(round(lv[p.index]))
    key = np.concatenate([vi[:, None], np.round(u * 4096), np.round(n * 20), pl[:, None]], 1); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); pos = bl.co(ob)[vi[first]]; idx = inv.reshape(-1)[lt].reshape(-1, 3); out = dict(pos=pos, nrm=n[first], uv=u[first], idx=idx.astype(np.int32), layer=pl[first], tint=np.ones((len(first), 3), np.float32)); out["tan"] = tangents(out["pos"], out["nrm"], out["uv"], out["idx"]); bpy.data.objects.remove(ob); return out


def tangents(pos, N, uv, idx):
    a, b, c = pos[idx[:, 0]], pos[idx[:, 1]], pos[idx[:, 2]]; ua, ub, uc = uv[idx[:, 0]], uv[idx[:, 1]], uv[idx[:, 2]]; e1, e2 = b - a, c - a; d1, d2 = ub - ua, uc - ua; r = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]; r = np.where(np.abs(r) < 1e-10, 1e-10, r)
    t = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / r[:, None]; bt = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / r[:, None]; T = np.zeros_like(pos); B = np.zeros_like(pos)
    for k in range(3): np.add.at(T, idx[:, k], t); np.add.at(B, idx[:, k], bt)
    T -= N * (T * N).sum(1, keepdims=True); T /= np.linalg.norm(T, axis=1, keepdims=True) + 1e-9; w = np.where((np.cross(N, T) * B).sum(1) > 0, -1.0, 1.0)      # v runs down the image
    return np.concatenate([T, w[:, None]], 1).astype(np.float32)


GLASS = (.10, .12, .14); BLACK = (.09, .09, .10); PAINTS = [hexc(h) for h in ("7d2f26", "3c5666", "8a8478", "4a5a3e", "9a7a3a", "6b6f74", "2f3b4a", "8d8f8f", "5b2b2b")]


def car(paint, wreck=0, seed=0):
    k = Kit(); r = np.random.default_rng(seed); lay = "rust" if wreck > .6 else "paint"; tint = np.asarray(paint) * (1.0 if lay == "paint" else .55); sz = 3.0
    body = [(-2.15, .34), (2.12, .34), (2.18, .62), (2.08, .84), (1.30, .93), (-1.35, .96), (-2.05, .90), (-2.20, .64)]; k.extrude(body[::-1], 1.76, lay, tint, sz, taper=.93)
    cab = [(-1.55, .94), (1.18, .92), (.52, 1.40), (-.98, 1.44)]; k.extrude(cab[::-1], 1.60, "paint", GLASS, sz, taper=.80)
    k.extrude([(-1.02, 1.41), (.56, 1.38), (.46, 1.47), (-.92, 1.50)][::-1], 1.34, lay, tint, sz, taper=.9)
    for z0, y0, z1, y1 in ((1.16, .93, .50, 1.41), (-1.50, .95, -.96, 1.45), (-.18, .94, -.20, 1.45)):
        for s in (-1, 1): k.cyl((s * .775, y0, z0), (s * .650, y1, z1), .035, .035, lay, tint, 2, 4, False)
    for z in (-1.32, 1.34):
        for s in (-1, 1):
            flat = wreck > .3 and r.random() < .5
            if r.random() < wreck * .25: continue
            k.cyl((s * .66, .30 - .08 * flat, z), (s * .90, .30 - .08 * flat, z), .32, .32, "paint", (.06, .06, .065), 1.5, 10); k.cyl((s * .895, .30 - .08 * flat, z), (s * .915, .30 - .08 * flat, z), .18, .16, "rust", (.45, .44, .43), 1.0, 8)
    for z in (2.17, -2.18): k.box((0, .36, z), (1.70, .16, .12), "paint", (.16, .16, .17), 2)
    for s in (-1, 1): k.box((s * .62, .62, 2.13), (.34, .14, .05), "paint", (.55, .55, .5), 1); k.box((s * .66, .66, -2.17), (.28, .13, .05), "paint", (.45, .06, .05), 1)
    return k.done()


def van(paint, seed=0):
    k = Kit(); t = np.asarray(paint); k.extrude([(-2.7, .42), (2.6, .42), (2.7, .80), (2.45, 1.10), (1.75, 1.28), (1.25, 2.10), (-2.65, 2.18), (-2.72, .9)][::-1], 1.95, "paint", t, 3.0, taper=.94)
    k.extrude([(1.30, 1.34), (1.82, 1.32), (1.36, 2.0), (1.18, 2.0)][::-1], 1.86, "paint", GLASS, 3, taper=.95); 
    for s in (-1, 1): k.box((s * .965, 1.32, .72), (.03, .55, .85), "paint", GLASS, 3); k.box((s * .97, .55, -.9), (.03, 1.45, 1.5), "paint", t * .85, 3)
    for z in (-1.75, 1.72):
        for s in (-1, 1): k.cyl((s * .74, .36, z), (s * .99, .36, z), .37, .37, "paint", (.06, .06, .065), 1.5, 10); k.cyl((s * .985, .36, z), (s * 1.0, .36, z), .2, .18, "rust", (.45, .44, .43), 1, 8)
    k.box((0, .42, 2.68), (1.9, .2, .14), "paint", (.15, .15, .16), 2); k.box((0, .42, -2.74), (1.9, .2, .14), "paint", (.15, .15, .16), 2)
    return k.done()


def bus(paint):
    k = Kit(); t = np.asarray(paint); k.box((0, .45, 0), (2.5, 1.0, 11.2), "paint", t, 3); k.box((0, 1.45, 0), (2.42, .95, 11.0), "paint", GLASS, 3); k.box((0, 2.40, 0), (2.5, .45, 11.2), "paint", (.72, .70, .66), 3)
    for i in range(9):
        for s in (-1, 1): k.box((s * 1.225, 1.42, -5.0 + i * 1.25), (.05, 1.0, .10), "paint", t, 3)
    for z in (-3.4, 3.3):
        for s in (-1, 1): k.cyl((s * .95, .48, z), (s * 1.28, .48, z), .48, .48, "paint", (.06, .06, .065), 1.5, 12); k.cyl((s * 1.275, .48, z), (s * 1.30, .48, z), .26, .24, "rust", (.45, .44, .43), 1, 8)
    k.box((0, 1.5, 5.57), (2.1, .9, .06), "paint", GLASS, 3); k.box((0, .5, 5.62), (2.5, .22, .12), "paint", (.15, .15, .16), 2); k.box((0, 2.45, 5.6), (1.6, .3, .06), "paint", (.75, .45, .12), 2)
    return k.done()


def truck(paint):
    """Military cargo truck with a canvas back."""
    k = Kit(); t = np.asarray(paint); k.box((0, .75, 0), (1.1, .3, 6.6), "metal", (.35, .35, .33), 2); k.extrude([(1.6, .8), (3.4, .8), (3.45, 1.55), (2.7, 1.75), (2.35, 2.55), (1.6, 2.6)][::-1], 2.2, "paint", t, 3, taper=.96); k.box((0, 1.80, 2.5), (2.0, .62, .62), "paint", GLASS, 3, pitch=-.35)
    k.box((0, 1.0, -.95), (2.35, .75, 4.6), "paint", t, 3); k.extrude([(-3.2, 1.75), (1.3, 1.75), (1.3, 2.85), (-3.2, 2.85)][::-1], 2.3, "canvas", (.52, .56, .36), 1.6, taper=.72)
    for z in (-2.5, -1.3, 2.55):
        for s in (-1, 1): k.cyl((s * .80, .55, z), (s * 1.15, .55, z), .55, .55, "paint", (.07, .07, .075), 1.5, 12); k.cyl((s * 1.145, .55, z), (s * 1.17, .55, z), .28, .25, "rust", (.35, .36, .30), 1, 8)
    return k.done()


def container(paint, open_end=False):
    k = Kit(); t = np.asarray(paint); w, h, d = 2.44, 2.6, 6.06; f = "xXzY" if open_end else "xXzZY"; k.box((0, 0, 0), (w, h, d), "container", t, 2.44, faces=f, step=(3.1, 2.6))
    for x in (-1, 1):
        for z in (-1, 1): k.box((x * (w / 2 - .06), 0, z * (d / 2 - .06)), (.16, h + .02, .16), "container", t * .72, 2, faces="xXzZY")
    for y in (0, h - .14):
        for x in (-1, 1): k.box((x * (w / 2), y, 0), (.10, .16, d), "container", t * .72, 2, faces="xXY")
        k.box((0, y, -d / 2), (w, .16, .10), "container", t * .72, 2); k.box((0, y, d / 2), (w, .16, .10), "container", t * .72, 2)
    if not open_end:
        for x in (-.75, -.28, .28, .75): k.cyl((x, .15, d / 2 + .05), (x, h - .15, d / 2 + .05), .025, .025, "rust", (.6, .6, .6), 1, 5, False)
    else:
        k.box((0, .04, 0), (w - .1, .05, d - .1), "metal", (.5, .5, .5), 2, faces="Y"); k.quad((w / 2 - .06, 0, -d / 2 + .06), np.array([0, 0, d - .1]) * 1.0, np.array([0, h - .1, 0]), "container", t * .6, 2.44); k.quad((-w / 2 + .06, 0, d / 2 - .06), np.array([0, 0, -d + .1]), np.array([0, h - .1, 0]), "container", t * .6, 2.44); k.quad((-w / 2 + .06, 0, -d / 2 + .06), np.array([w - .12, 0, 0]), np.array([0, h - .1, 0]), "container", t * .6, 2.44)
        k.quad((-w / 2, h - .08, -d / 2), np.array([w, 0, 0]), np.array([0, 0, d]), "container", t * .5, 2.44)
        for s in (-1, 1): k.box((s * (w / 2 + .58), 0.06, d / 2 + .10), (1.2, h - .1, .07), "container", t * .9, 2.44, yaw=s * -.35)
    return k.done()


def dead_tree(seed, h=7.0):
    k = Kit(); r = np.random.default_rng(seed); bark = (.34, .28, .24)
    def limb(p, d, l, rad, lvl):
        n = 3 if lvl < 2 else 2; q = p
        for i in range(n):
            d = nrm(d + r.normal(size=3) * (.16 + .06 * lvl) + np.array([0, .08, 0])); e = q + d * l / n; r1 = rad * (1 - .26 * (i + 1) / n * 2 if lvl == 0 else 1 - .4 * (i + 1) / n * 1.6); r1 = max(r1, .008); k.cyl(q, e, rad if i == 0 else r0, r1, "dirt", bark, 1.2, 6 if lvl == 0 else 4 if lvl == 1 else 3, False); r0 = r1; q = e
            if lvl < 3 and (i > 0 or lvl > 0) and not (lvl == 2 and i == 0):
                for _ in range(2 if lvl < 1 else 1):
                    a = r.uniform(0, 2 * np.pi); s = nrm(np.array([np.cos(a), r.uniform(.15, .7), np.sin(a)])); limb(q - d * l / n * r.uniform(0, .5), nrm(s + d * .5), l * r.uniform(.42, .62), r0 * .62, lvl + 1)
    limb(np.array([0., -.2, 0.]), np.array([0, 1., 0]), h, h * .038, 0); return k.done()


def tent(color, w=5.0, d=8.0, h=3.1):
    k = Kit(); t = np.asarray(color) * 1.30; e = 1.7
    k.box((0, 0, 0), (w, e, d), "canvas", t, 1.6, faces="xX"); 
    for s in (-1, 1): k.quad((s * w / 2, e, s * d / 2), np.array([0, 0, -s * d]), np.array([-s * w / 2, h - e, 0]), "canvas", t * 1.1, 1.6)
    for z, s in ((d / 2, 1), (-d / 2, -1)):
        for q in (-1, 1): a = np.array([[q * w / 2, 0, z], [q * .8, 0, z], [q * .25, h * .82, z], [0, h, z], [q * w / 2, e, z]]); k.w.add(a, np.tile([0, 0, s], (5, 1)), np.tile([s, 0, 0, 1], (5, 1)), np.stack([a[:, 0] * s, -a[:, 1]], 1) / 1.6, np.array([(0, 1, 2), (0, 2, 3), (0, 3, 4)]) if q * s < 0 else np.array([(1, 0, 2), (2, 0, 3), (3, 0, 4)]), "canvas", t * .92)
    for z in (-d / 2, 0, d / 2): k.cyl((0, 0, z), (0, h, z), .04, .04, "rust", (.3, .3, .3), 1, 5, False)
    return k.done()


def pallet_stack(n):
    k = Kit()
    for i in range(n):
        y = i * .145
        for x in (-.5, 0, .5): k.box((x, y, 0), (.10, .09, 1.2), "dirt", (1.5, 1.2, .9), 1)
        for z in np.linspace(-.54, .54, 5): k.box((0, y + .09, z), (1.2, .025, .13), "dirt", (1.7, 1.4, 1.05), 1)
    return k.done()


def sandbags(n=5, rows=4):
    """Filled bags laid like bricks: fat in the middle, pinched at the sewn ends, sagging into the row below."""
    k = Kit(); r = np.random.default_rng(n * 7 + rows); R, Q = 6, 9; L_, D_, H_ = .60, .50, .150
    for j in range(rows):
        for i in range(n - (j % 2)):
            ln, dp, hh = L_ * r.uniform(.96, 1.05), D_ * r.uniform(.94, 1.04), H_ * r.uniform(1.08, 1.22); u = np.array([-1, -.90, -.45, .45, .90, 1.0]); a = np.linspace(0, 2 * np.pi, Q); lump = r.uniform(-.10, .10, (R, Q)); lump[:, -1] = lump[:, 0]
            P = np.zeros((R, Q, 3))
            for q in range(R):
                e = abs(u[q]); fat = np.sqrt(max(0.0, 1 - max(0, (e - .45) / .62) ** 2)); hq, dq = hh * (.16 + .84 * fat), dp * (.80 + .20 * fat); ca, sa = np.cos(a), np.sin(a); z = np.sign(ca) * np.abs(ca) ** .62 * dq / 2; y = np.sign(sa) * np.abs(sa) ** .80 * hq / 2; y = np.where(y < 0, y * .75, y)
                P[q] = np.stack([np.full(Q, u[q] * ln / 2), y * (1 + lump[q]) + hh * .42 - .010 * (1 - fat), z * (1 + lump[q] * .3)], 1)
            P[..., 1] -= .012 * np.cos(P[..., 0] / ln * 2 * np.pi) * (j > 0); du = np.gradient(P, axis=0); dv = np.zeros_like(P); dv[:, 1:-1] = P[:, 2:] - P[:, :-2]; dv[:, 0] = dv[:, -1] = P[:, 1] - P[:, -2]; N = np.cross(du, dv); N /= np.linalg.norm(N, axis=-1, keepdims=True) + 1e-9
            if (N[2, 2, 1] < 0): N = -N
            T = du / (np.linalg.norm(du, axis=-1, keepdims=True) + 1e-9); T = T - N * (T * N).sum(-1, keepdims=True); T /= np.linalg.norm(T, axis=-1, keepdims=True) + 1e-9; arc = np.concatenate([np.zeros((R, 1)), np.cumsum(np.linalg.norm(np.diff(P, axis=1), axis=-1), 1)], 1).mean(0); o = r.uniform(0, 1, 2); uv = np.stack([P[..., 0] / .80 + o[0], np.tile(arc / .80 + o[1], (R, 1))], -1)
            idx = []
            for q in range(R - 1):
                for s in range(Q - 1): m0 = q * Q + s; idx += [(m0, m0 + 1, m0 + Q + 1), (m0, m0 + Q + 1, m0 + Q)]
            idx = np.array(idx); f = P.reshape(-1, 3)[idx[0:200]]; g = np.cross(f[:, 1] - f[:, 0], f[:, 2] - f[:, 0]); idx = idx if (g * N.reshape(-1, 3)[idx[:, 0]]).sum() > 0 else idx[:, ::-1]
            Y = rot_y(r.uniform(-.07, .07)); c = np.array([.66, .58, .42]) * r.uniform(.62, 1.0) * (1.0 if r.random() > .18 else np.array([.80, .95, .80])); t = np.array([(i - (n - 1) / 2 + .5 * (j % 2)) * .575, j * (H_ + .004), r.uniform(-.03, .03)])
            k.w.add(P.reshape(-1, 3) @ Y.T + t, N.reshape(-1, 3) @ Y.T, np.concatenate([T.reshape(-1, 3) @ Y.T, np.ones((R * Q, 1))], 1), uv.reshape(-1, 2), idx, "canvas", c)
    return k.done()


def from_sdf(sc, layer, tris, size=3.0, tint=(1, 1, 1), scale=1.0, blender=True):
    """Distance-field sculpt -> decimated mesh with box-mapped UVs (blender=True: sculpt is Z up)."""
    import bpy, bl, lowpoly
    v, f, part = sc.mesh(); ob = bl.make_mesh("s", v, f); lowpoly.decimate(ob, tris); me = ob.data; p = bl.co(ob); t = bl.tris(ob); n = bl.normals(ob); part2 = part
    if blender: C = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], np.float32); p, n = p @ C.T, n @ C.T
    fn = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]); ax = np.abs(fn).argmax(1); vi = t.reshape(-1); fa = np.repeat(ax, 3); key = vi.astype(np.int64) * 3 + fa; u, first, inv = np.unique(key, return_index=True, return_inverse=True); vv, aa = u // 3, u % 3; P, N = p[vv] * scale, n[vv]
    uv = np.where((aa == 0)[:, None], P[:, [2, 1]], np.where((aa == 1)[:, None], P[:, [0, 2]], P[:, [0, 1]])) / size; uv = uv * [1, -1]; T = np.where((aa == 0)[:, None], [0, 0, 1.], [1., 0, 0]); T = T - N * (T * N).sum(1, keepdims=True); T /= np.linalg.norm(T, axis=1, keepdims=True) + 1e-9
    up = np.where((aa == 1)[:, None], [0, 0, -1.], [0, 1., 0]); w = np.where((np.cross(N, T) * up).sum(1) > 0, 1.0, -1.0); bpy.data.objects.remove(ob)
    return dict(pos=P.astype(np.float32), nrm=N.astype(np.float32), tan=np.concatenate([T, w[:, None]], 1).astype(np.float32), uv=uv.astype(np.float32), idx=inv.reshape(-1, 3).astype(np.int32), layer=np.full(len(P), L[layer], np.int32), tint=np.broadcast_to(np.asarray(tint, np.float32), (len(P), 3)).copy())


def hives():
    """Alien growths: spire, pod cluster, tendril arch, egg sac."""
    from sdf import Sculpt; from noise3 import fbm, ridged, warp; out = {}; r = np.random.default_rng(3)
    def rough(a, f): return lambda p, part: a * fbm(p, f, 3, 5) + a * .8 * (ridged(warp(p, f * .4, .2, 4), f * .8, 2, 6) - .6)
    s = Sculpt((-2.3, -2.3, -.4), (2.3, 2.3, 7.4), .075); pts = [(0, 0, -.3), (.15, .1, 1.6), (-.1, .3, 3.4), (.2, .1, 5.2), (.55, -.2, 6.9)]; s.tube(pts, [1.25, .85, .62, .38, .04], .4)
    for i in range(7): a = i * 2 * np.pi / 7 + r.uniform(-.2, .2); d = np.array([np.cos(a), np.sin(a), 0]); s.tube([tuple(d * 2.1 + [0, 0, -.25]), tuple(d * 1.3 + [0, 0, .25]), tuple(d * .55 + [0, 0, 1.7])], [.16, .28, .20], .22); s.cone(tuple(d * .5 + [0, 0, 2.2 + i * .45]), tuple(d * 1.15 + [0, 0, 3.0 + i * .5]), .16, .02, .15)
    s.displace(rough(.10, 1.6), .5); out["spire"] = from_sdf(s, "creep", 1500, 2.6)
    s = Sculpt((-1.9, -1.9, -.3), (1.9, 1.9, 2.4), .055)
    for i in range(9): a = r.uniform(0, 6.28); q = r.uniform(.1, 1.15); z = r.uniform(.28, .62) * (1.5 - q * .6); s.ell((np.cos(a) * q, np.sin(a) * q, z * .8), (z * .75, z * .75, z * 1.25), .14); 
    s.ell((0, 0, 0), (1.7, 1.7, .22), .2); s.displace(rough(.05, 2.6), .3); out["pods"] = from_sdf(s, "creep", 1100, 1.6)
    s = Sculpt((-4.6, -1.3, -.4), (4.6, 1.3, 4.2), .085); s.tube([(-4.0, 0, -.3), (-3.5, .15, 1.6), (-1.9, .1, 3.2), (.2, -.15, 3.6), (2.2, .1, 3.0), (3.6, 0, 1.4), (4.0, 0, -.3)], [.75, .52, .42, .38, .42, .5, .72], .3)
    for x in (-2.6, -1.0, .6, 1.9): s.cone((x, 0, 3.2), (x + .1, .05, 1.9 + .3 * np.sin(x)), .14, .03, .15)
    s.displace(rough(.09, 1.8), .4); out["arch"] = from_sdf(s, "creep", 1200, 2.4)
    s = Sculpt((-1.2, -1.2, -.2), (1.2, 1.2, 2.5), .05); s.ell((0, 0, 1.1), (.75, .75, 1.05), .1); s.ell((0, 0, 0), (1.1, 1.1, .2), .3)
    for i in range(5): a = i * 1.2566; s.tube([(np.cos(a) * 1.05, np.sin(a) * 1.05, -.1), (np.cos(a) * .8, np.sin(a) * .8, .9), (np.cos(a) * .42, np.sin(a) * .42, 1.95), (np.cos(a) * .1, np.sin(a) * .1, 2.3)], [.12, .10, .08, .03], .06)
    s.displace(rough(.03, 3.5), .2); out["egg"] = from_sdf(s, "creep", 900, 1.3)
    return out


def ship():
    """The wreck: a hundred-metre curved hull, broken open, ribs showing."""
    from sdf import Sculpt; from noise3 import fbm; r = np.random.default_rng(9); s = Sculpt((-52, -19, -9), (52, 19, 17), .62)
    prof = [(-49, .6, 1.5), (-40, 4.2, 5.0), (-26, 7.6, 7.4), (-8, 9.0, 8.6), (10, 8.6, 8.2), (26, 6.4, 6.6), (38, 3.8, 4.6), (47, 1.0, 1.6)]
    for (x0, w0, h0), (x1, w1, h1) in zip(prof, prof[1:]): s.cone((x0, 0, 0), (x1, 0, .06 * (x1 - 0)), w0, w1, 2.0)
    s.cone((-20, 0, 6), (24, 0, 9.5), 2.6, 1.6, 1.8)
    for sx in (-1, 1):
        s.cone((-14, sx * 6, 0), (-34, sx * 17, 2.5), 3.0, .7, 1.8); s.cone((8, sx * 7, 0), (22, sx * 16.5, -1), 2.6, .5, 1.6); s.cone((-30, sx * 5, 3), (-46, sx * 8, 9), 1.5, .3, 1.0)
    # hollow it and tear holes
    for (x0, w0, h0), (x1, w1, h1) in zip(prof[1:], prof[2:-1]): s.cone((x0, 0, 0), (x1, 0, .06 * x1), w0 - 1.1, w1 - 1.1, 0, sub=True)
    for c, q in (((2, -9, 3), (9, 6, 6)), ((-24, 8, 4), (7, 6, 5)), ((30, -5, 4), (8, 5, 5)), ((14, 9, 5), (5, 5, 4)), ((-6, 2, 11), (8, 5, 4)), ((44, 0, 2), (6, 6, 6))): s.ell(c, q, .5, sub=True)
    for x in np.arange(-36, 36, 4.0): w = np.interp(x, [p[0] for p in prof], [p[1] for p in prof]) - .5; [s.cone((x, np.cos(a) * w, .06 * x + np.sin(a) * w), (x, np.cos(a + .35) * w, .06 * x + np.sin(a + .35) * w), .45, .45, .3) for a in np.arange(0, 6.28, .35)]
    s.displace(lambda p, part: .28 * fbm(p, .22, 4, 3), 1.6); return from_sdf(s, "hull", 13000, 9.0)

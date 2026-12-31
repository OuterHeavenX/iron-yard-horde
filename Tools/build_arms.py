"""First-person arms: MakeHuman base mesh (CC0) -> tactical glove and sleeve, posed on the weapons.
   python3 build_arms.py            sculpt, unwrap, bake (slow, cached in build/weapons/arm.npz)
   python3 build_arms.py pose       only re-pose and export"""
import os, sys, math, json
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np, bpy
import bl, lowpoly
from human import Human, DATA, SCALE
from noise3 import fbm, ridged, perlin, smooth, mix
from rig import Rx, Ry, Rz, unit
OUT = os.path.join(HERE, "..", "Godot", "assets", "guns"); CACHE = os.path.join(HERE, "..", "build", "weapons", "arm.npz"); os.makedirs(os.path.dirname(CACHE), exist_ok=True)
FINGERS = [f"finger{i}-{j}" for i in range(1, 6) for j in range(1, 4)]
BONES = ["lowerarm", "wrist"] + FINGERS


def rest():
    """Right arm in hand space: wrist at the origin, fingers along +Y, back of the hand +Z, thumb towards -X."""
    h = Human().macro(muscle=.72, weight=.52); W = json.load(open(DATA + "/rigs/standard/weights.default.json"))["weights"]; V = h.world(); ground = h.v[h._group_verts("joint-ground")].mean(0) * SCALE
    def joint(n): return V[h._group_verts(n)].mean(0)
    J = {}
    for i in range(1, 6):
        for j in range(1, 5): J[f"{i}-{j}"] = joint(f"joint-r-finger-{i}-{j}")
    wr, el = joint("joint-r-hand"), joint("joint-r-elbow"); fwd = unit((J["2-1"] + J["3-1"] + J["4-1"]) / 3 - wr); side = J["2-1"] - J["5-1"]; side = unit(side - fwd * side.dot(fwd)); up = np.cross(side, fwd); up *= np.sign(up[2] - up[1] * .2) or 1       # back of hand faces out/up in the base pose
    X = -side; Z = np.cross(X, fwd); R = np.stack([X, fwd, Z]); loc = lambda p: (p - wr) @ R.T
    n = len(V); w = np.zeros((n, len(BONES)))
    def add(src, dst, k=1.0):
        for vi, q in W.get(src, []): w[int(vi), BONES.index(dst)] += q * k
    for b in ("lowerarm01.R", "lowerarm02.R", "upperarm02.R"): add(b, "lowerarm")
    for b in ("wrist.R", "metacarpal1.R", "metacarpal2.R", "metacarpal3.R", "metacarpal4.R"): add(b, "wrist")
    for f in FINGERS: add(f + ".R", f)
    s = w.sum(1); body = [h.faces[i] for i in h.groups["body"]]; L = loc(V); keep = [f for f in body if all(s[v] > .5 and L[v, 1] > -.225 for v in f)]; used = np.unique(np.concatenate([np.array(f) for f in keep])); m = -np.ones(n, int); m[used] = np.arange(len(used)); w = w[used] / s[used][:, None]
    k_ = .92; return L[used] * k_, [[m[v] for v in f] for f in keep], w, {k: loc(p) * k_ for k, p in J.items()}, loc(el) * k_


def sculpt():
    P, F, w, J, el = rest(); print("arm", len(P), "verts; knuckles", {k: np.round(v, 3).tolist() for k, v in J.items() if k.endswith("-1")}, "elbow", np.round(el, 3)); bl.reset()
    # a longer sleeve, so its open end stays off screen: extrude the cut edge three times up the forearm
    from collections import Counter
    ed = Counter(frozenset((f[i], f[(i + 1) % len(f)])) for f in F for i in range(len(f))); rim = [(f[i], f[(i + 1) % len(f)]) for f in F for i in range(len(f)) if ed[frozenset((f[i], f[(i + 1) % len(f)]))] == 1]; rim = [e for e in rim if P[e[0], 1] < -.12]; P, F, w = list(P), list(F), list(w); ring = {a: a for e in rim for a in e}; u = el / np.linalg.norm(el)
    c = np.mean([P[a] for a in ring], 0)
    for k in range(3):
        new = {}
        for a, b in ring.items(): q = P[b] - c; new[a] = len(P); P.append(c + (q - u * (q @ u)) * .985 + u * ((q @ u) * .3 + .080)); w.append(w[b])
        for a, b in rim: F.append([ring[b], ring[a], new[a], new[b]])
        c = c + u * .080; ring = new
    P, w = np.array(P), np.array(w); ob = bl.make_mesh("arm", P, F)
    for i, b in enumerate(BONES):
        g = ob.vertex_groups.new(name=b)
        for v in np.nonzero(w[:, i] > .002)[0]: g.add([int(v)], float(w[v, i]), "REPLACE")
    bl.apply_mod(ob, "SUBSURF", levels=3, render_levels=3); p = bl.co(ob).astype(float); N = bl.normals(ob).astype(float); y, z, x = p[:, 1], p[:, 2], p[:, 0]; W = weights(ob); hand = 1 - W[:, 0]; ax = el / np.linalg.norm(el); along = p @ ax       # metres up the forearm
    # glove: soften the skin detail, thicken, seams, joint folds
    d = np.full(len(p), .0016); fold = np.zeros(len(p)); seam = np.zeros(len(p)); pad = np.zeros(len(p)); plate = np.zeros(len(p))
    for i in range(1, 6):
        for j in range(1, 5):
            c = J[f"{i}-{j}"]; a = J[f"{i}-{max(j - 1, 1)}"]; b = J[f"{i}-{min(j + 1, 4)}"]; t = unit(b - a); r = np.linalg.norm(p - c, axis=1); s = (p - c) @ t; near = np.exp(-(r / .012) ** 2)
            if j in (2, 3): fold += near * (np.cos(s * 2 * np.pi / .0052) * .5 + .5) * np.exp(-(s / .0065) ** 2)
            if 1 < i and j < 4:      # armour on the back of each finger bone
                q = J[f"{i}-{j + 1}"] - c; L = np.linalg.norm(q); q = q / L; s = (p - c) @ q; rad = p - c - s[:, None] * q; dors = (rad @ np.array([0, 0, 1.0])) / (np.linalg.norm(rad, axis=1) + 1e-9); mine = W[:, BONES.index(f"finger{i}-{j}")] > .4; pad = np.maximum(pad, mine * smooth(.45, .72, dors) * smooth(.12, .24, s / L) * smooth(.90, .78, s / L))
    kn = np.stack([J[f"{i}-1"] for i in range(2, 6)]); kd = np.min([np.linalg.norm((p - (k + np.array([0, -.004, .012]))) * [1, .72, 1], axis=1) for k in kn], 0); plate = smooth(.0145, .0120, kd) * (N[:, 2] > .15); d += .0016 * pad + .0042 * plate - .0007 * fold * (1 - plate)
    palm = smooth(.35, .7, -N[:, 2]) * hand; d += .0004 * palm; seam = np.exp(-((np.abs(x + .004) - .036) / .0011) ** 2) * hand * (y < .07) * (np.abs(N[:, 2]) < .75); d -= .0010 * seam
    strap = smooth(.008, .012, along) * smooth(.044, .040, along); d += .0022 * strap + .0010 * smooth(.050, .046, along) * smooth(.040, .044, along)
    # sleeve
    sl = smooth(.046, .052, along); an = np.arctan2(z, x); q = np.stack([np.cos(an) * .9, np.sin(an) * .9, along * 9], 1); wr1 = ridged(q + .35 * fbm(q, 1.3, 3, 4)[:, None], 1.0, 3, 3); wr2 = fbm(np.stack([p[:, 0] * 30, along * 70, p[:, 2] * 30], 1), 1.0, 4, 5); cuff = np.exp(-((along - .056) / .0055) ** 2); d = d * (1 - sl) + sl * (.0115 + .0070 * (wr1 - .55) + .0032 * wr2 + .0022 * cuff + .006 * smooth(.08, .24, along)); fine = fbm(p * 900, 1.0, 2, 6)
    bl.set_co(ob, p + N * (d + .00012 * fine)[:, None]); ob.data.update()
    # colour
    n1 = fbm(p * 60, 1.0, 4, 1); n2 = fbm(p * 26 + 3, 1.0, 3, 2); blk = np.array([.020, .021, .023]); tan = np.array([.052, .042, .031]); col = np.repeat(blk[None], len(p), 0) * (1 + .35 * n1[:, None]); col = mix(col, tan * (1 + .25 * n1[:, None]), np.clip(palm, 0, 1)); col = mix(col, np.array([.034, .035, .038]), pad); col = mix(col, np.array([.048, .050, .054]) * (1 + .5 * n1[:, None]), plate); col = mix(col, np.array([.030, .030, .031]), strap); lab = strap * (np.abs(an - 1.75) < .30) * smooth(.013, .015, along) * smooth(.038, .036, along); col = mix(col, tan * 1.1, lab)
    a, b, c_, e = np.array([.105, .108, .066]), np.array([.052, .060, .034]), np.array([.135, .110, .072]), np.array([.022, .023, .017]); q = np.stack([p[:, 0] * 22, along * 16, p[:, 2] * 22], 1); f1, f2, f3 = fbm(q, 1.0, 3, 31), fbm(q + 9, 1.3, 3, 32), fbm(q + 19, 1.9, 3, 33); camo = np.where((f1 > .02)[:, None], a, b); camo = np.where((f2 > .16)[:, None], c_, camo); camo = np.where((f3 > .22)[:, None], e, camo); weave = 1 + .10 * np.sign(np.sin(along * 9000) * np.sin(an * 260)); camo = camo * (weave * (1 + .25 * (wr1 - .55)))[:, None]; col = mix(col, camo, sl); dirt = smooth(.05, .5, n2) * .35; col = mix(col, np.array([.055, .040, .026]), dirt * (1 - plate * .5)); blood = smooth(.34, .44, fbm(p * 38 + 40, 1.0, 4, 77)) * hand * .65; col = mix(col, np.array([.060, .004, .003]), blood)
    rough = .80 + .06 * n1
    for v, k in ((.52, pad), (.36, plate), (.94, sl), (.42, blood)): rough = rough * (1 - k) + v * k
    bl.set_color(ob, "Col", np.clip(col, 0, 1)); bl.set_color(ob, "Orm", np.stack([np.clip(rough, 0, 1), np.zeros(len(p)), np.zeros(len(p))], 1)); bl.set_color(ob, "Emi", np.zeros((len(p), 3)))
    low = ob.copy(); low.data = ob.data.copy(); bpy.context.scene.collection.objects.link(low); infl = 1 + 1.1 * hand; lowpoly.decimate(low, 3700, (np.array([0, .06, 0]), infl)); print("low", len(low.data.polygons)); lowpoly.unwrap(low, 1024); m = lowpoly.bake_maps(low, [ob], 1024, .001, 48, .012); lowpoly.pack_textures(dict(m, orm=np.concatenate([m["orm"][..., :1], np.zeros_like(m["orm"][..., :2])], -1)), os.path.join(OUT, "arms"), ao_strength=.6)
    lw = weights(low); g = lowpoly.game_arrays(low, lambda c, k: (np.zeros((len(c), 1), int), np.zeros((len(c), 1))), 1); lp = bl.co(low); from scipy.spatial import cKDTree; near = cKDTree(lp).query(g["pos"])[1]; np.savez(CACHE, pos=g["pos"], nrm=g["nrm"], tan=g["tan"], uv=g["uv"], idx=g["idx"], w=lw[near], el=el, **{"J" + k: v for k, v in J.items()})


def weights(ob):
    w = np.zeros((len(ob.data.vertices), len(BONES))); ix = {g.index: BONES.index(g.name) for g in ob.vertex_groups}
    for v in ob.data.vertices:
        for g in v.groups: w[v.index, ix[g.group]] = g.weight
    return w / (w.sum(1, keepdims=True) + 1e-9)


# ---- posing ---------------------------------------------------------------------------------------------
def axis_rot(a, t): a = unit(a); K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]]); return np.eye(3) + math.sin(t) * K + (1 - math.cos(t)) * K @ K


def between(a, b): a, b = unit(a), unit(b); c = np.cross(a, b); s = np.linalg.norm(c); return np.eye(3) if s < 1e-6 else axis_rot(c, math.atan2(s, a.dot(b)))


def pose(d, flex, thumb, forearm, spread=(0, 0, 0, 0), roll=0.0):
    """flex: {finger: (knuckle, middle, tip)} degrees. thumb: three (x, y, z) degree triples. forearm: direction from the wrist to the elbow in hand space."""
    J = {k[1:]: d[k] for k in d.files if k.startswith("J")}; T = {"wrist": (np.eye(3), np.zeros(3))}; el = d["el"]; R = between(el, np.array(forearm, float)) ; R = axis_rot(np.array(forearm, float), math.radians(roll)) @ R; T["lowerarm"] = (R, np.zeros(3))
    for i in range(1, 6):
        Rp, tp = np.eye(3), np.zeros(3)
        for j in range(1, 4):
            c = J[f"{i}-{j}"]
            if i == 1: q = np.radians(thumb[j - 1]); L = Rz(q[2]) @ Ry(q[1]) @ Rx(q[0])
            else:
                t = unit(J[f"{i}-{j + 1}"] - c); up = np.array([0, 0, 1.0]); a = unit(np.cross(t, up)); L = axis_rot(a, -math.radians(flex[i][j - 1]))
                if j == 1: L = Rz(math.radians(spread[i - 2])) @ L
            # rotate about the joint, inside the parent's frame
            R_ = Rp @ L; t_ = Rp @ (c - L @ c) + tp; T[f"finger{i}-{j}"] = (R_, t_); Rp, tp = R_, t_
    P, N, Tn, w = d["pos"], d["nrm"], d["tan"], d["w"]; o, n, t = np.zeros_like(P), np.zeros_like(P), np.zeros_like(P)
    for k, b in enumerate(BONES): R, tr = T[b]; q = w[:, k:k + 1]; o += q * (P @ R.T + tr); n += q * (N @ R.T); t += q * (Tn[:, :3] @ R.T)
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9; t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9; return o, n, np.concatenate([t, Tn[:, 3:]], 1), T, J


def place(o, n, t, X, Y, Z, at): M = np.stack([unit(X), unit(Y), unit(Z)], 1); return o @ M.T + np.array(at), n @ M.T, np.concatenate([t[:, :3] @ M.T, t[:, 3:]], 1)


def frame(Y, Z): Y = unit(Y); Z = np.asarray(Z, float); Z = unit(Z - Y * Z.dot(Y)); return np.cross(Y, Z), Y, Z


# hand space for the left hand is the mirror image (thumb towards +X), so mirror first and then place
POSES = json.load(open(os.path.join(HERE, "hand_poses.json"))) if os.path.exists(os.path.join(HERE, "hand_poses.json")) else {}


def build(name, d):
    s = POSES[name]; left = name.startswith("L"); fl = {int(k): v for k, v in s["flex"].items()}; X, Y, Z = frame(s["fingers"], s["back"]); fa = np.stack([X, Y, Z]) @ unit(np.array(s["elbow"], float)); fa = fa * ([-1, 1, 1] if left else 1); o, n, t, T, J = pose(d, fl, s["thumb"], fa, s.get("spread", (0, 0, 0, 0)), s.get("roll", 0)); idx = d["idx"]
    if left: S = np.array([-1.0, 1, 1]); o, n = o * S, n * S; t = np.concatenate([t[:, :3] * S, -t[:, 3:]], 1); idx = idx[:, ::-1]
    o, n, t = place(o, n, t, X, Y, Z, s["at"]); return o, n, t, d["uv"], idx


def export(d):
    """One .glb with a node for every pose."""
    bl.reset(); root = bpy.data.objects.new("arms", None); bpy.context.scene.collection.objects.link(root); outs = [root]; mat = bpy.data.materials.new("arms"); mat.use_nodes = True
    for k in POSES:
        o, n, t, uv, idx = build(k, d); ob = bl.make_mesh(k, o, idx); ob.data.materials.append(mat); lay = ob.data.uv_layers.new(name="UVMap"); vi = np.empty(len(ob.data.loops), np.int32); ob.data.loops.foreach_get("vertex_index", vi); lay.data.foreach_set("uv", uv[vi].astype(np.float32).ravel()); ob.data.normals_split_custom_set_from_vertices(n.tolist()); ob.parent = root; outs.append(ob)
    bl.activate(root, outs); bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "arms.glb"), use_selection=True, export_format="GLB", export_yup=True, export_normals=True, export_tangents=True, export_materials="PLACEHOLDER", export_animations=False)


if __name__ == "__main__":
    if "pose" not in sys.argv: sculpt()
    if POSES: export(np.load(CACHE))

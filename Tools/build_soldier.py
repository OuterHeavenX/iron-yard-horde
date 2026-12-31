"""The soldier on the gear page, wearing whatever you have upgraded: python3 build_soldier.py [quick] [layer ...]

A CC0 MakeHuman body, posed, then dressed by code: cloth is the body pushed outwards and folded, armour is built on top of it.
Every piece comes in three makes (Mk 1-2, 3-4, 5) and is rendered as its own see-through layer from one camera, so the game
only has to stack pictures."""
import os, sys, math
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np, bpy, bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
import bl
from human import Human
from noise3 import fbm, ridged, smooth, mix
from rig import Rig, unit, between
from build_creatures import human_rig, HUMAN_BONES
OUT = os.path.join(HERE, "..", "Godot", "assets", "ui"); TMP = os.path.join(HERE, "..", "build", "soldier"); os.makedirs(TMP, exist_ok=True)
QUICK = "quick" in sys.argv; W, H, SMP = (310, 500, 14) if QUICK else (620, 1000, 56)
CYAN, AMBER = (.10, .75, 1.0), (1.0, .50, .12)

# ---------------------------------------------------------------- the body
h = Human().macro(muscle=.72, weight=.56, height=.60); V = h.world(); heads, parent, fn = human_rig(h, V); I = {b: i for i, b in enumerate(HUMAN_BONES)}; bi, bw = fn(V); D = np.zeros((len(V), len(HUMAN_BONES))); np.put_along_axis(D, bi.astype(int), bw, 1)
def J(n): return h.joint(n, V)
# curl the fingers a little first
fw = h.weights("default")["weights"]; P0 = V.copy()
for s, S in (("l", "L"), ("r", "R")):
    wr = J(f"joint-{s}-hand"); f = unit(J(f"joint-{s}-finger-3-1") - wr); side = unit(J(f"joint-{s}-finger-2-1") - J(f"joint-{s}-finger-5-1")); back = unit(np.cross(side, f)); back = back * np.sign(back[2] if abs(back[2]) > .2 else 1)
    BACK = globals().setdefault('BACK', {}); BACK[s] = back
    for i in range(1, 6):
        M = [np.eye(4)]; acc = np.zeros_like(V); tot = np.zeros(len(V))
        for j in range(1, 4):
            c = J(f"joint-{s}-finger-{i}-{j}"); ax = unit(np.cross(unit(J(f"joint-{s}-finger-{i}-{j + 1}") - c), back)); a = math.radians((-10 if i == 1 else -(20, 34, 26)[j - 1]) * (1 + .14 * (i - 3)))
            R = np.array(Matrix.Rotation(a, 3, Vector(ax))); T = np.eye(4); T[:3, :3] = R; T[:3, 3] = c - R @ c; M.append(M[-1] @ T); w = np.zeros(len(V))
            for vi, q in fw.get(f"finger{i}-{j}.{S}", []): w[int(vi)] += q
            acc += w[:, None] * (V @ M[-1][:3, :3].T + M[-1][:3, 3]); tot += w
        P0 += acc - tot[:, None] * V
rig = Rig(heads, parent, HUMAN_BONES); po = rig.pose(); po.turn("spine_02", z=5).turn("spine_03", z=4).turn("neck", x=3, z=-9).turn("head", x=5, z=-12)
for s, k in (("l", 1), ("r", -1)):
    po.aim(f"upperarm_{s}", rig.rest[I[f"lowerarm_{s}"]] - rig.rest[I[f"upperarm_{s}"]], unit((.34 * k, .05, -.94))); po.aim(f"lowerarm_{s}", rig.rest[I[f"hand_{s}"]] - rig.rest[I[f"lowerarm_{s}"]], unit((.10 * k, -.30, -.94)))
    po.aim(f"thigh_{s}", rig.rest[I[f"calf_{s}"]] - rig.rest[I[f"thigh_{s}"]], unit((.15 * k, -.07 if k > 0 else .05, -.98))); po.aim(f"calf_{s}", rig.rest[I[f"foot_{s}"]] - rig.rest[I[f"calf_{s}"]], unit((.09 * k, .07 if k > 0 else .10, -.99))); po.orient(f"foot_{s}", np.array(Matrix.Rotation(math.radians(14 * k), 3, "Z")))
# the backs of the hands face out and a little forward, thumbs in front: half the turn in the forearm, half in the wrist
for s, k in (("l", 1), ("r", -1)):
    la, ha = I[f"lowerarm_{s}"], I[f"hand_{s}"]; po.update(); ax = unit(po.P[ha] - po.P[la]); flat = lambda v: unit(v - ax * (v @ ax)); now, want = flat(po.G[ha] @ BACK[s]), flat(np.array([.90 * k, -.42, .05])); t = math.atan2(ax @ np.cross(now, want), now @ want); print("turn the", s, "hand by %.0f degrees" % math.degrees(t))
    for b, part in ((la, .5), (ha, .5)):
        q = po.G[po.rig.parent[b]]; po.R[b] = q.T @ np.array(Matrix.Rotation(t * part, 3, Vector(ax))) @ q @ po.R[b]; po.update()
M = po.matrices(); P = np.einsum("vb,bij,vj->vi", D, M[:, :, :3], P0) + D @ M[:, :, 3]; low = P[h._group_verts("body"), 2].min(); P[:, 2] -= low
def jp(b): p = po.P[I[b]].copy(); p[2] -= low; return p
def W_(*n): return sum(D[:, I[b]] for b in n)
R = dict(head=W_("head"), neck=W_("neck"), torso=W_("pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"), uarm=W_("upperarm_l", "upperarm_r"), larm=W_("lowerarm_l", "lowerarm_r"), hand=W_("hand_l", "hand_r"), thigh=W_("thigh_l", "thigh_r"), calf=W_("calf_l", "calf_r"), foot=W_("foot_l", "foot_r"))
BODY = [h.faces[i] for i in h.groups["body"]]; FM = {k: np.array([v[f].mean() for f in BODY]) for k, v in R.items()}; FZ = np.array([V[f, 2].mean() for f in BODY]); sc = bl.reset(); LAYER = {}; cur = ["base"]

# ---------------------------------------------------------------- materials
def material(name, col=None, rough=.8, metal=0.0, bump=.0, scale=300, glow=0.0, sheen=0.0, wear=0.0):
    m = bpy.data.materials.get(name)
    if m: return m
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    tc = nt.nodes.new("ShaderNodeTexCoord"); no = nt.nodes.new("ShaderNodeTexNoise"); no.inputs["Scale"].default_value = scale; no.inputs["Detail"].default_value = 4; nt.links.new(tc.outputs["Object"], no.inputs["Vector"])
    if glow: b.inputs["Emission Color"].default_value = (*col, 1); b.inputs["Emission Strength"].default_value = glow; b.inputs["Base Color"].default_value = (*col, 1); return m
    if col is None: a = nt.nodes.new("ShaderNodeAttribute"); a.attribute_name = "Col"; src = a.outputs["Color"]
    else:
        big = nt.nodes.new("ShaderNodeTexNoise"); big.inputs["Scale"].default_value = 26; big.inputs["Detail"].default_value = 5; nt.links.new(tc.outputs["Object"], big.inputs["Vector"]); mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"; nt.links.new(big.outputs[0], mx.inputs[0]); mx.inputs[6].default_value = (*[c * .62 for c in col], 1); mx.inputs[7].default_value = (*[c * 1.38 for c in col], 1); src = mx.outputs[2]
        if wear:
            bv = nt.nodes.new("ShaderNodeBevel"); bv.inputs["Radius"].default_value = .004; ge = nt.nodes.new("ShaderNodeNewGeometry"); dt = nt.nodes.new("ShaderNodeVectorMath"); dt.operation = "DOT_PRODUCT"; nt.links.new(bv.outputs[0], dt.inputs[0]); nt.links.new(ge.outputs["Normal"], dt.inputs[1]); mr = nt.nodes.new("ShaderNodeMapRange"); nt.links.new(dt.outputs["Value"], mr.inputs[0]); mr.inputs[1].default_value = .995; mr.inputs[2].default_value = .93; mu = nt.nodes.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; nt.links.new(mr.outputs[0], mu.inputs[0]); mu.inputs[1].default_value = wear
            m2 = nt.nodes.new("ShaderNodeMix"); m2.data_type = "RGBA"; nt.links.new(mu.outputs[0], m2.inputs[0]); nt.links.new(src, m2.inputs[6]); m2.inputs[7].default_value = (.34, .33, .31, 1); src = m2.outputs[2]
    nt.links.new(src, b.inputs["Base Color"])
    if bump: bu = nt.nodes.new("ShaderNodeBump"); bu.inputs["Strength"].default_value = bump; bu.inputs["Distance"].default_value = .002; nt.links.new(no.outputs[0], bu.inputs["Height"]); nt.links.new(bu.outputs[0], b.inputs["Normal"])
    if sheen: b.inputs["Sheen Weight"].default_value = sheen
    return m
CLOTH = lambda: material("cloth", None, .92, 0, .5, 520, sheen=.15)
MAT = {"skin": lambda: material("skin", (.30, .165, .115), .55, 0, .25, 160), "knit": lambda: material("knit", (.018, .019, .022), .95, 0, .9, 420, sheen=.2), "olive": lambda: material("olive", (.075, .082, .040), .88, 0, .6, 420, wear=.12), "tan": lambda: material("tan", (.235, .165, .092), .82, 0, .6, 420, wear=.15), "web": lambda: material("web", (.030, .031, .026), .9, 0, .7, 700),
       "black": lambda: material("black", (.016, .017, .020), .46, .1, .2, 300, wear=.45), "plate": lambda: material("plate", (.026, .030, .038), .36, .35, .12, 240, wear=.55), "brown": lambda: material("brown", (.085, .048, .024), .62, 0, .5, 260, wear=.25), "rubber": lambda: material("rubber", (.013, .013, .014), .85, 0, .4, 300), "steel": lambda: material("steel", (.24, .245, .26), .32, 1, .1, 200, wear=.4), "lens": lambda: material("lens", (.010, .012, .016), .05, .2),
       "cyan": lambda: material("cyan", CYAN, glow=5.5), "amber": lambda: material("amber", AMBER, glow=4.0), "green": lambda: material("green", (.055, .068, .036), .7, .1, .4, 300, wear=.3), "roll": lambda: material("roll", (.11, .085, .055), .95, 0, .8, 200)}
def own(ob, mat):
    ob.data.materials.clear(); ob.data.materials.append(MAT[mat]() if isinstance(mat, str) else mat); LAYER.setdefault(cur[0], []).append(ob); return ob

# ---------------------------------------------------------------- cloth: the body pushed outwards
def skin_of(mask, level=2, extra=None):
    """Those faces of the posed body, subdivided. -> object, positions, normals, positions in the resting body"""
    fs = [f for f, m in zip(BODY, mask) if m]; used = np.unique(np.concatenate(fs)); mp = -np.ones(len(P), int); mp[used] = np.arange(len(used)); ob = bl.make_mesh("p", P[used], [[mp[i] for i in f] for f in fs]); bl.set_color(ob, "Rest", V[used]); bl.apply_mod(ob, "SUBSURF", levels=level, render_levels=level)
    a = np.empty(len(ob.data.vertices) * 4, np.float32); ob.data.attributes["Rest"].data.foreach_get("color", a); return ob, bl.co(ob).astype(float), bl.normals(ob).astype(float), a.reshape(-1, 4)[:, :3].astype(float)
def camo(r, dark=1.0):
    q = r * np.array([15, 15, 11.0]); f1, f2, f3 = fbm(q, 1.0, 3, 31), fbm(q + 9, 1.3, 3, 32), fbm(q * 1.5 + 4, 1.2, 3, 33); c = np.repeat(np.array([[.105, .108, .066]]), len(r), 0); edge = lambda f, t: smooth(t - .015, t + .015, f)
    c = mix(c, np.array([.050, .058, .033]), edge(f1, .05)); c = mix(c, np.array([.140, .112, .072]), edge(f2, .13)); c = mix(c, np.array([.022, .023, .017]), edge(f3, .20)); return c * dark * (1 + .25 * fbm(r * 60, 1.0, 3, 5)[:, None])
def folds(r, seed, s=1.0): q = r * np.array([9, 9, 15.0]) * s; q = q + .5 * np.stack([fbm(r * 6, 1.0, 3, seed + k) for k in range(3)], 1); return ridged(q, 1.0, 3, seed) - .5, fbm(r * 30 * s, 1.0, 4, seed + 7)

cur[0] = "base"
ob, p, n, r = skin_of(FM["head"] + FM["neck"] > .45, 2); d = .0035 + .0012 * fbm(r * 40, 1, 3, 2); bl.set_co(ob, p + n * d[:, None]); own(ob, "knit")
ob, p, n, r = skin_of(FM["torso"] + FM["uarm"] + FM["larm"] > .5, 3); f, g = folds(r, 11); arm = smooth(.17, .21, np.abs(r[:, 0])); d = .009 + (.006 + .007 * arm) * f + .002 * g + .004 * arm; bl.set_co(ob, p + n * d[:, None]); c = mix(np.array([.042, .046, .038]) * (1 + .3 * g[:, None]), camo(r), arm); bl.set_color(ob, "Col", np.clip(c * (1 + .5 * np.minimum(f, 0)[:, None]), 0, 1)); own(ob, CLOTH())
waist = heads[I["pelvis"]][2] + .07
ob, p, n, r = skin_of(((FM["thigh"] + FM["calf"] > .5) | ((FM["torso"] > .5) & (FZ < waist + .02))) & (FM["foot"] < .55), 3); f, g = folds(r, 21, .9); z = r[:, 2]; knee = heads[I["calf_l"]][2]; loose = np.exp(-((z - .20) / .07) ** 2) * .020 + np.exp(-((z - knee) / .09) ** 2) * .006; d = .013 + .011 * f + .002 * g + loose * (1 + .9 * f); d *= smooth(waist + .03, waist - .02, z) * .75 + .25; bl.set_co(ob, p + n * d[:, None]); bl.set_color(ob, "Col", np.clip(camo(r, 1.05) * (1 + .5 * np.minimum(f, 0)[:, None]), 0, 1)); own(ob, CLOTH())
for s in (1, -1):      # cargo pockets are part of the trousers
    pass
cur[0] = "bare"
ob, p, n, r = skin_of(FM["hand"] > .4, 2); own(ob, "skin")
SHOES = True

# ---------------------------------------------------------------- finding places on the body
def tree(mask, off=0.0): fs = [f for f, m in zip(BODY, mask) if m]; return BVHTree.FromPolygons([tuple(v) for v in P], [list(map(int, f)) for f in fs])
TORSO = tree(FM["torso"] > .6); HEADT = tree(FM["head"] > .3); chest = jp("spine_03"); belly = jp("spine_01"); pelvis = jp("pelvis"); neck = jp("neck"); yaw = math.radians(8)
def cast(t, o, d): q = t.ray_cast(Vector(o), Vector(d).normalized()); return (np.array(q[0]), np.array(q[1])) if q[0] else (None, None)
def grid(rows, mat, thick=0.0, bev=.004, close_u=False, subsurf=0):
    """A sheet through rows of points, given a thickness."""
    A = np.array(rows, float); m, k = A.shape[:2]; fs = []
    for i in range(m - 1):
        for j in range(k if close_u else k - 1): a, b = i * k + j, i * k + (j + 1) % k; fs.append((a, b, b + k, a + k))
    ob = bl.make_mesh("g", A.reshape(-1, 3), fs)
    if subsurf: bl.apply_mod(ob, "SUBSURF", levels=subsurf, render_levels=subsurf)
    if thick: bl.apply_mod(ob, "SOLIDIFY", thickness=thick, offset=0.0, use_even_offset=True)
    if bev and thick: bl.apply_mod(ob, "BEVEL", width=bev, segments=2, limit_method="ANGLE", angle_limit=math.radians(50))
    return own(ob, mat)
def block(M4, size, mat, bev=.004, seg=3, taper=1.0):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        if v.co.z > 0: v.co.x *= taper; v.co.y *= taper
    bmesh.ops.transform(bm, matrix=M4 @ Matrix.Diagonal((*size, 1)), verts=bm.verts); me = bpy.data.meshes.new("b"); bm.to_mesh(me); bm.free(); ob = bpy.data.objects.new("b", me); sc.collection.objects.link(ob); bl.apply_mod(ob, "BEVEL", width=bev, segments=seg, limit_method="NONE"); ob.data.shade_smooth(); ob.data.set_sharp_from_angle(angle=math.radians(40)); return own(ob, mat)
def tube(pts, r, mat, n=10, flat=None):
    """A cord, or with flat=(direction, width) a strap."""
    pts = [Vector(p) for p in pts]; bm = bmesh.new(); rings = []
    for i, q in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized(); u = Vector(flat[0]) if flat else (Vector((0, 0, 1)) if abs(t.z) < .9 else Vector((1, 0, 0))); u = (u - t * u.dot(t)).normalized(); v = t.cross(u); wu = flat[1] / 2 if flat else r; ring = []
        for k in range(n): a = 2 * math.pi * k / n; ca, sa = math.cos(a), math.sin(a); e = .35 if flat else 1; ring.append(bm.verts.new(q + u * math.copysign(abs(ca) ** e, ca) * wu + v * math.copysign(abs(sa) ** e, sa) * r))
        rings.append(ring)
    for A, B in zip(rings, rings[1:]):
        for k in range(n): bm.faces.new((A[k], A[(k + 1) % n], B[(k + 1) % n], B[k]))
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1]); me = bpy.data.meshes.new("t"); bm.to_mesh(me); bm.free(); me.shade_smooth(); ob = bpy.data.objects.new("t", me); sc.collection.objects.link(ob); return own(ob, mat)
def frame(p, nrm, up=(0, 0, 1)): z = Vector(up); y = -Vector(nrm).normalized(); x = y.cross(z).normalized() * 1; z = x.cross(y).normalized(); M4 = Matrix((x, y, z)).transposed().to_4x4(); M4.translation = Vector(p); return M4      # +y into the body, so -y faces out
CTR = lambda z: np.array([0, (chest[1] + belly[1]) / 2 + .01, z])
def around(z, a, off=.0, t=TORSO):
    """The point of the torso seen from angle a (0 = straight ahead) at height z."""
    c = CTR(z); d = np.array([math.sin(a), -math.cos(a), 0.0]); q, nn = cast(t, c + d * .6, -d); return (q + d * off, d) if q is not None else (c + d * (.15 + off), d)
def band(z0, z1, off, mat, thick=.008, a0=-math.pi, a1=math.pi, n=72, rows=6, bev=.003):
    rad = []; full = a1 - a0 > 6.2; A = np.linspace(a0, a1, n, endpoint=not full)
    for z in np.linspace(z0, z1, rows): rad.append([np.linalg.norm(around(z, a, off)[0] - CTR(z)) for a in A])
    rad = np.array(rad); k = 5; pad = np.concatenate([rad[:, -k:], rad, rad[:, :k]], 1) if full else np.pad(rad, ((0, 0), (k, k)), "edge"); rad = np.stack([pad[:, i:i + n] for i in range(2 * k + 1)]).mean(0); rad = (rad + rad.mean(0)) / 2
    return grid([[CTR(z) + np.array([math.sin(a), -math.cos(a), 0]) * q for a, q in zip(A, rr)] for z, rr in zip(np.linspace(z0, z1, rows), rad)], mat, thick, bev, full)
def panel(z0, z1, w0, w1, off, mat, back=False, thick=.02, cut=.05, nx=17, nz=15, bev=.006, bulge=.0):
    """A plate that follows the chest (or the back): w0 wide at the bottom, w1 at the top, top corners cut."""
    rows = []; s = 1 if back else -1
    for v in np.linspace(0, 1, nz):
        z = z0 + (z1 - z0) * v; wv = (w0 + (w1 - w0) * smooth(.45, 1, np.array(v))) / 2 - cut * float(smooth(.80, 1.0, np.array(v))) ; row = []
        for u in np.linspace(-1, 1, nx): x = float(u * wv); q, _ = cast(TORSO, (x, s * .6, z), (0, -s, 0)); row.append([x, q[1] if q is not None else s * .1, z])
        rows.append(row)
    A = np.array(rows); y = A[..., 1]; y = y.min(0).min() if False else y
    for _ in range(10): y = np.pad(y, 1, "edge"); y = (y[1:-1, 1:-1] * 2 + y[:-2, 1:-1] + y[2:, 1:-1] + y[1:-1, :-2] + y[1:-1, 2:]) / 6
    lead = (y.min() if not back else y.max()); y = y * .55 + lead * .45; A[..., 1] = y + s * (off + bulge); return grid(A, mat, thick, bev)
def front(x, z, off=0.0): q, nn = cast(TORSO, (x, -.6, z), (0, 1, 0)); nn = unit(nn * np.array([1, 1, .3])); return q + np.array([0, -1, 0]) * off, nn
def over(x, lift, y0, y1, n=14, end0=None, end1=None):
    """A line over the shoulder from the front to the back at x."""
    pts = []
    for y in np.linspace(y0, y1, n): q, _ = cast(TORSO, (x, y, 2.4), (0, 0, -1)); pts.append(q + np.array([0, 0, lift]) if q is not None else None)
    pts = [q for q in pts if q is not None]; pts = ([np.array(end0)] if end0 is not None else []) + pts + ([np.array(end1)] if end1 is not None else []); q = np.array(pts)
    for _ in range(3): q[1:-1] = (q[:-2] + q[1:-1] * 2 + q[2:]) / 4
    return q
Z0, Z1 = belly[2] + .035, neck[2] - .075      # bottom and top of the armour

# ---------------------------------------------------------------- goggles, worn always
cur[0] = "base"; hv = P[(R["head"] > .9)]; top = hv[:, 2].max(); eye = (P[h._group_verts("joint-l-eye")].mean(0) + P[h._group_verts("joint-r-eye")].mean(0)) / 2; eyeL = P[h._group_verts("joint-l-eye")].mean(0); eyeR = P[h._group_verts("joint-r-eye")].mean(0); HX = unit((eyeL - eyeR) * [1, 1, .0]); HY = unit(np.cross([0, 0, 1.0], HX)); HY = HY if HY[1] > 0 else -HY; HZ = np.array([0, 0, 1.0]); HC = eye + HY * .088; HC[2] = eye[2]
def on_head(a, z, rx, ry, dz=0): return HC + HX * math.sin(a) * rx - HY * math.cos(a) * ry + HZ * (z + dz)
def visor(rx, ry, hh, amax, mat, thick, nose=.4, dz=0.0, rows=9, n=41, bev=.002, inner=1.0):
    return grid([[on_head(a, (v * hh * (1 - .30 * (a / amax) ** 2) + (hh * nose * math.exp(-(a / .16) ** 2) if v < 0 else 0) * abs(v)) * inner, rx, ry, dz) for a in np.linspace(-amax, amax, n) * (1 if inner == 1 else .985)] for v in np.linspace(-1, 1, rows)], mat, thick, bev)
visor(.0900, .1195, .0350, 1.10, "black", .016); visor(.0905, .1290, .0270, 1.00, "lens", .003); tube([on_head(a, 0, .0905, .108, 0) for a in np.linspace(1.05, 2 * math.pi - 1.05, 40)], .002, "web", flat=((0, 0, 1), .026))
band(pelvis[2] + .065, pelvis[2] + .105, .020, "web", .010)      # belt
block(frame(*front(0, pelvis[2] + .085, .028)), (.05, .012, .042), "steel", .003)

# ---------------------------------------------------------------- helmet
def shell(rx, ry, rz, brow, sides, back, mat, thick, cz=.012, n=72, m=22, cy=.0):
    rows = []; c = HC + HZ * cz + HY * (.012 + cy); 
    for t in np.linspace(0.02, 1, m):
        row = []
        for a in np.linspace(0, 2 * math.pi, n, endpoint=False):
            f = math.cos(a); k = max(f, 0) ** 1.6; b = max(-f, 0) ** 1.4; rim = (brow * k + back * b + sides * (1 - k - b if k + b < 1 else 0)) - cz; el = math.asin(np.clip(rim / rz, -1, 1)); e = math.pi / 2 + (el - math.pi / 2) * t; row.append(c + HX * math.sin(a) * math.cos(e) * rx - HY * math.cos(a) * math.cos(e) * ry + HZ * math.sin(e) * rz)
        rows.append(row)
    return grid(rows, mat, thick, .003, True)
hz = top - eye[2] + .020
def cups(mat, ring):
    for s in (1, -1): e = HC + HX * s * .090 + HY * .012 - HZ * .012; Mx = Matrix((Vector(HY), Vector(HZ), Vector(HX * s))).transposed().to_4x4(); Mx.translation = Vector(e); block(Mx, (.066, .084, .040), mat, .016, 4, .86); Mx = Mx.copy(); Mx.translation = Vector(e + HX * s * .020); block(Mx, (.040, .052, .010), ring, .004)
def chin(mat): 
    for s in (1, -1): tube([on_head(s * 1.35, .02, .097, .116), on_head(s * 1.25, -.045, .086, .100), on_head(s * .8, -.095, .066, .088), on_head(s * .0, -.118, .06, .078)], .0022, mat, flat=(HY, .016))
cur[0] = "helmet_1"; shell(.1000, .1235, hz, .046, .010, -.050, "olive", .010); band_ = [on_head(a, .030, .1045, .127, .012) for a in np.linspace(0, 2 * math.pi, 60)]; tube(band_, .0025, "web", flat=((0, 0, 1), .020)); chin("web")
cur[0] = "helmet_2"; shell(.1030, .1265, hz + .003, .050, .040, -.045, "tan", .012); cups("black", "web"); chin("web"); block(frame(on_head(0, .078, .1, .126), -HY), (.040, .014, .046), "black", .003); block(frame(on_head(0, .082, .1, .142), -HY), (.022, .022, .022), "steel", .003)
for s in (1, -1): tube([on_head(s * a, .052 - .010 * (a - .9), .108, .131) for a in np.linspace(.75, 2.2, 14)], .005, "black", flat=((0, 0, 1), .020)); tube([on_head(s * a, .105, .076, .096) for a in np.linspace(.3, 2.6, 14)], .0022, "web", flat=((0, 0, 1), .030))
cur[0] = "helmet_3"; shell(.1060, .1290, hz + .006, .038, -.045, -.075, "plate", .013); visor(.1000, .1220, .0360, 1.30, "black", .010, nose=0); visor(.1010, .1290, .0085, 1.16, "cyan", .004, nose=0, dz=.004)
grid([[on_head(a, z, .098 - .10 * max(0, -.03 - z) * 1.6, .122 - .02 * max(0, -.05 - z) * 6, 0) for a in np.linspace(-1.25, 1.25, 33)] for z in np.linspace(-.128, -.026, 9)], "plate", .010, .004)
for s in (1, -1): block(frame(on_head(s * .34, -.082, .10, .124), unit(on_head(s * .34, 0, .1, .12) - HC)), (.036, .016, .034), "black", .006); block(frame(on_head(s * 1.45, .060, .111, .134), HX * s), (.050, .012, .020), "black", .003); block(frame(on_head(s * 1.45, .060, .118, .134), HX * s), (.034, .006, .007), "cyan", .002)
tube([on_head(0, z, .1, y) for z, y in ((.062, .128), (.095, .118), (.130, .085), (.142, .045), (.140, .0), (.125, -.045))], .006, "black", flat=(HX, .034))

# ---------------------------------------------------------------- vest
def pouches(mat, z, xs, size=(.070, .036, .128), off=.040, mags="black"):
    for x in xs:
        q, nn = front(x, z, off); M4 = frame(q, unit(nn * [1, 1, 0])); block(M4, size, mat, .007); f = M4 @ Matrix.Translation((0, -size[1] * .54, size[2] * .22)); block(f, (size[0] * .94, .006, size[2] * .46), mat, .003); block(M4 @ Matrix.Translation((0, -size[1] * .60, -size[2] * .02)), (size[0] * .30, .006, .016), "web", .002)
        if mags: block(M4 @ Matrix.Translation((0, 0, size[2] * .56)), (size[0] * .72, size[1] * .56, .040), mags, .004)
def straps(x, mat, w, lift, z=Z1, off=.03, y=.03):
    for s in (1, -1):
        off = max(off, .040); up = [front(s * x, q, off * .6)[0] for q in np.linspace(z, Z1 + .035, 6)]; dn = [cast(TORSO, (s * x, .6, q), (0, -1, 0))[0] + np.array([0, off * .6, 0]) for q in np.linspace(Z1 + .035, z, 6)]; pts = np.vstack([up, over(s * x * .98, lift, up[-1][1] + y, dn[0][1] - y, 10), dn])
        for _ in range(4): pts[1:-1] = (pts[:-2] + pts[1:-1] * 2 + pts[2:]) / 4
        tube(pts, .006, mat, 12, ((1, 0, 0), w))
cur[0] = "vest_1"; band(Z0 + .02, Z0 + .150, .018, "olive", .010); pouches("olive", Z0 + .085, (-.115, -.039, .039, .115), (.068, .034, .118), .036); straps(.092, "web", .040, .012, Z0 + .15, .022); q, nn = front(.0, Z0 + .20, .020); block(frame(q, nn), (.120, .016, .060), "olive", .005)
cur[0] = "vest_2"; band(Z0 + .03, Z0 + .175, .022, "tan", .014); panel(Z0 - .005, Z1 + .045, .300, .245, .030, "tan", False, .034); panel(Z0 + .02, Z1 + .03, .300, .250, .030, "tan", True, .034); straps(.100, "tan", .062, .016, Z1 + .02, .030); pouches("tan", Z0 + .075, (-.085, .0, .085), (.078, .042, .136), .072); q, nn = front(-.002, Z1 - .055, .052); block(frame(q, (0, -1, .1)), (.170, .022, .078), "tan", .006); block(frame(q + np.array([-.02, -.014, .004]), (0, -1, .1)), (.080, .006, .040), "web", .002)
for z in np.arange(Z0 + .165, Z1 - .10, .026): block(frame(front(0, z, .050)[0], (0, -1, .05)), (.250, .005, .012), "web", .0015)
q, d = around(Z0 + .13, 1.05, .055); block(frame(q, d), (.070, .046, .150), "black", .008); tube([q + np.array([.01, 0, .07]), q + np.array([.012, 0, .20]), q + np.array([.03, .01, .33])], .0035, "rubber"); q, d = around(Z0 + .10, -1.15, .050); block(frame(q, d), (.095, .052, .130), "tan", .010)
cur[0] = "vest_3"; band(Z0 - .01, Z0 + .175, .026, "plate", .020); panel(Z0 + .115, Z1 + .055, .330, .270, .040, "plate", False, .044, bulge=.004); panel(Z0 - .02, Z1 + .05, .330, .270, .038, "plate", True, .044); straps(.108, "black", .076, .020, Z1 + .02, .036)
for i in range(3): panel(Z0 - .035 + i * .052, Z0 + .012 + i * .052, .235 + .02 * i, .250 + .02 * i, .044 - .004 * i, "plate", False, .024, cut=.0, nz=5)
q = front(0, Z1 - .085, .078)[0]
for rr, mm, dy in ((.040, "black", 0), (.030, "cyan", -.006), (.019, "black", -.010)):
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=40, radius1=rr, radius2=rr * .92, depth=.018); bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(q + np.array([0, dy, 0]))) @ Matrix.Rotation(math.pi / 2, 4, "X"), verts=bm.verts); me = bpy.data.meshes.new("c"); bm.to_mesh(me); bm.free(); ob = bpy.data.objects.new("c", me); sc.collection.objects.link(ob); bl.apply_mod(ob, "BEVEL", width=.0025, segments=2); ob.data.shade_smooth(); ob.data.set_sharp_from_angle(angle=.7); own(ob, mm)
for s in (1, -1):
    tube([front(s * x, z, .070)[0] for x, z in ((.045, Z1 - .085), (.085, Z1 - .070), (.105, Z1 - .02))], .0032, "cyan"); pouches("black", Z0 + .055, (s * .125,), (.060, .040, .120), .072)
    c, e = jp("upperarm_l" if s > 0 else "upperarm_r"), jp("lowerarm_l" if s > 0 else "lowerarm_r"); ax = unit(e - c); outw = unit(np.array([s, -.10, .35]) - ax * (np.array([s, -.10, .35]) @ ax)); side = unit(np.cross(ax, outw))
    for k, (t0, rr, ln) in enumerate(((-.030, .098, .080), (.040, .090, .075), (.105, .082, .070))):
        o = c + ax * t0; grid([[o + ax * ln * v + (outw * math.cos(a) + side * math.sin(a)) * (rr * (1 - .10 * (1 - v)) * (math.sin(math.pi / 2 * min(1, .55 + v * .6)) if k == 0 else 1)) for a in np.linspace(-1.35, 1.35, 17)] for v in np.linspace(0, 1, 7)], "plate", .009, .003)
    tube([c + ax * .012 + (outw * math.cos(a) + side * math.sin(a)) * .101 for a in np.linspace(-.8, .8, 12)], .0028, "cyan")
NC = jp("neck") + np.array([0, -.004, 0]); grid([[NC + np.array([math.sin(a) * rr * 1.02, -math.cos(a) * rr * 1.10, zz + .016 * -math.cos(a) * -1 * .6]) for a in np.linspace(0, 2 * math.pi, 48, endpoint=False)] for zz, rr in ((-.020, .108), (.005, .096), (.030, .090), (.052, .093))], "black", .012, .004, True)

# ---------------------------------------------------------------- gloves
def gloves(tag, mat, off, cuff, plate, arm=None):
    cur[0] = tag; ob, p, n, r = skin_of((FM["hand"] > .4) | ((FM["larm"] > .5) & (np.array([min(np.linalg.norm(V[f].mean(0) - heads[I["hand_l"]]), np.linalg.norm(V[f].mean(0) - heads[I["hand_r"]])) for f in BODY]) < cuff)), 3)
    dist = np.minimum(np.linalg.norm(r - heads[I["hand_l"]], axis=1), np.linalg.norm(r - heads[I["hand_r"]], axis=1)); wl, el_ = heads[I["hand_l"]], heads[I["lowerarm_l"]]; m1 = np.stack([np.abs(r[:, 0]), r[:, 1], r[:, 2]], 1); along = (m1 - wl) @ unit(el_ - wl); cf = smooth(-.004, .016, along); d = off + .0012 * fbm(r * 90, 1, 3, 8) + (.015 + .003 * np.cos(along * 330)) * cf; bl.set_co(ob, p + n * d[:, None]); own(ob, mat)
    for s in "lr":
        ps = lambda q: (np.einsum("ij,j->i", M[I[f"hand_{s}"]][:, :3], q) + M[I[f"hand_{s}"]][:, 3]) - np.array([0, 0, low]); kn = [ps(J(f"joint-{s}-finger-{i}-1")) for i in range(2, 6)]; wr = jp(f"hand_{s}"); f = unit(np.mean(kn, 0) - wr); side = unit(kn[0] - kn[-1]); back = unit(np.cross(side, f)); back = back if back @ np.array([1 if s == "l" else -1, -.2, .2]) > 0 else -back
        if plate:
            for k in kn: block(frame(k + back * (off + .013), back, f), (.019, .010, .026), plate, .004)
            block(frame(wr + f * .045 + back * (off + .020), back, f), (.056, .009, .046), plate, .004)
        if arm:
            el = jp(f"lowerarm_{s}"); ax = unit(el - wr); o = unit(np.array([1 if s == "l" else -1, -.55, .1]) - ax * (np.array([1 if s == "l" else -1, -.55, .1]) @ ax)); sd = unit(np.cross(ax, o))
            for a0, a1, rr in ((.035, .105, .052), (.112, .185, .060)): grid([[wr + ax * (a0 + (a1 - a0) * v) + (o * math.cos(a) + sd * math.sin(a)) * (rr + .004 * v) for a in np.linspace(-1.25, 1.25, 15)] for v in np.linspace(0, 1, 5)], arm, .009, .003)
            tube([wr + ax * q + o * (.0585 + .05 * (q - .05)) for q in np.linspace(.05, .175, 8)], .0030, "cyan"); block(frame(wr + f * .045 + back * (off + .027), back, f), (.018, .006, .018), "cyan", .002)
gloves("gloves_1", "brown", .0028, .045, None); gloves("gloves_2", "tan", .0032, .060, "black"); gloves("gloves_3", "black", .0036, .045, "plate", "plate")

# ---------------------------------------------------------------- boots
def shoe(tall, off, shaft, rolls=30):
    """A foot with the toes closed up and rounded off: the body's foot, swollen, melted together and smoothed."""
    ob, p, n, r = skin_of((FM["foot"] > .25) | ((FM["calf"] > .3) & (FZ < tall)), 2); z = r[:, 2]; ank = np.where((r[:, 0] > 0)[:, None], heads[I["foot_l"]], heads[I["foot_r"]]); toe = smooth(.045, .13, -(r[:, 1] - ank[:, 1])); q = p + n * (off + .004 + (shaft + .004 * np.exp(-((z - tall + .02) / .014) ** 2)) * smooth(.085, .135, z))[:, None]; q[:, 2] += .020 * toe * smooth(.010, .035, z); bl.set_co(ob, q); bm = bmesh.new(); bm.from_mesh(ob.data); bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(ob.data); bm.free()
    for mod, kw in (("REMESH", dict(mode="VOXEL", voxel_size=.0055)), ("SMOOTH", dict(factor=.6, iterations=rolls))): bl.apply_mod(ob, mod, **kw)
    p = bl.co(ob).astype(float); n = bl.normals(ob).astype(float); p = p + n * .0035; p[:, 2] = np.maximum(p[:, 2], .004); bl.set_co(ob, p); ob.data.shade_smooth(); return ob, p
def boots(tag, mat, tall, off, sole, laces, shin=None):
    cur[0] = tag; ob, bp = shoe(tall, off, .017); own(ob, mat); bm = bmesh.new(); bm.from_mesh(ob.data); cut = tall - .004; bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, cut), plane_no=(0, 0, 1), clear_outer=True); rim = np.array([v.co[:] for v in bm.verts if v.is_boundary]); bm.to_mesh(ob.data); bm.free()
    for q in (1, -1):
        rr = rim[rim[:, 0] * q > 0]; m0 = rr.mean(0); g = np.arctan2(rr[:, 1] - m0[1], rr[:, 0] - m0[0]); bins = [rr[np.argmin(np.abs((g - t + math.pi) % (2 * math.pi) - math.pi))] for t in np.linspace(0, 2 * math.pi, 29)]; tube(np.array(bins), .0052, "web" if laces else "rubber", 8)
    BT = BVHTree.FromPolygons([tuple(v) for v in bp], [list(f.vertices) for f in ob.data.polygons]); mid = (jp("foot_l") + jp("foot_r")) / 2
    for s, k in (("l", 1), ("r", -1)):
        fv = bp[(np.linalg.norm(bp[:, :2] - jp(f"foot_{s}")[:2], axis=1) < np.linalg.norm(bp[:, :2] - jp("foot_r" if s == "l" else "foot_l")[:2], axis=1)) & (bp[:, 2] < .030)][:, :2]; from_ = fv.mean(0); from scipy.spatial import ConvexHull; hl = fv[ConvexHull(fv).vertices]; ring = []; m = len(hl)
        L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(np.vstack([hl, hl[:1]]), axis=0), axis=1))]; t = np.linspace(0, L[-1], 48, endpoint=False); hh = np.stack([np.interp(t, L, np.r_[hl[:, c], hl[0, c]]) for c in (0, 1)], 1); hh = from_ + (hh - from_) * (1 + .003 / np.linalg.norm(hh - from_, axis=1)[:, None])
        for _ in range(2): hh = (np.roll(hh, 1, 0) + hh * 2 + np.roll(hh, -1, 0)) / 4
        bm = bmesh.new(); A = [bm.verts.new((*c, -.014)) for c in hh]; B = [bm.verts.new((*c, .014)) for c in hh]; bm.faces.new(A[::-1]); bm.faces.new(B)
        for i in range(48): bm.faces.new((A[i], A[(i + 1) % 48], B[(i + 1) % 48], B[i]))
        me = bpy.data.meshes.new("s"); bm.to_mesh(me); bm.free(); ob = bpy.data.objects.new("s", me); sc.collection.objects.link(ob); bl.apply_mod(ob, "BEVEL", width=.004, segments=2, limit_method="ANGLE", angle_limit=1.0); ob.data.shade_smooth(); ob.data.set_sharp_from_angle(angle=.8); own(ob, sole)
        LEG = tree(np.array([D[f, I[f"foot_{s}"]].mean() + D[f, I[f"calf_{s}"]].mean() for f in BODY]) > .5); an, kn = jp(f"foot_{s}"), jp(f"calf_{s}"); fwd = np.array([math.sin(math.radians(14 * k)), -math.cos(math.radians(14 * k)), 0]); sd = np.array([-fwd[1], fwd[0], 0])
        def shinp(z_, x_, o_): c = an + (kn - an) * np.clip((z_ - an[2]) / (kn[2] - an[2]), -.4, 1.2); c[2] = z_; q, _ = cast(BT if z_ < tall - .012 else LEG, c + fwd * .30 + sd * x_, -fwd); q = q + fwd * (0 if z_ < tall - .012 else off + .017) if q is not None else None; return q + fwd * o_ if q is not None else c + fwd * (.05 + o_)
        if laces:
            for i, zz in enumerate(np.linspace(.105, tall - .035, 6)): tube([shinp(zz + .006 * (1 if j % 2 else -1) * 0, x_, (.004 - 5 * x_ * x_)) for j, x_ in enumerate(np.linspace(-.024, .024, 7))], .0028, laces)
        if shin:
            rows = [[shinp(zz, x_, .012 - 9 * x_ * x_) for x_ in np.linspace(-.046, .046, 11)] for zz in np.linspace(tall - .10, kn[2] - .055, 9)]; A = np.array(rows)
            for _ in range(4): A[1:-1] = (A[:-2] + A[1:-1] * 2 + A[2:]) / 4
            grid(A, shin, .010, .004); tube([A[i, 5] + fwd * .008 for i in range(1, 8)], .0030, "cyan"); kc = shinp(kn[2] + .012, 0, .036)
            grid([[kc + sd * math.sin(a) * .064 * math.cos(e) + HZ * math.sin(e) * .070 - fwd * (1 - math.cos(a) * math.cos(e)) * .055 for a in np.linspace(-1.05, 1.05, 13)] for e in np.linspace(-1.0, 1.0, 11)], shin, .010, .004)
cur[0] = "bare"; own(shoe(.10, .004, .002)[0], "web")
boots("boots_1", "brown", .165, .0085, "rubber", "web"); boots("boots_2", "tan", .215, .0095, "black", "web"); boots("boots_3", "black", .235, .0105, "rubber", None, "plate")

# ---------------------------------------------------------------- pack
yb = max(cast(TORSO, (x, .6, chest[2]), (0, -1, 0))[0][1] for x in (-.06, 0, .06))
def pack(tag, mat, size, zc, strap, extra):
    cur[0] = tag; w, d_, hgt = size; c = np.array([0, yb + .020 + d_ / 2, zc]); I4 = Matrix.Translation(Vector(c)); block(I4, size, mat, .034, 5, .92); block(I4 @ Matrix.Translation((0, d_ * .02, hgt * .50)), (w * .94, d_ * 1.04, .070), mat, .024, 4); block(I4 @ Matrix.Translation((0, d_ * .52, -hgt * .14)), (w * .74, .060, hgt * .46), mat, .018, 4)
    for s in (1, -1): block(I4 @ Matrix.Translation((s * w * .53, 0, -hgt * .20)), (.062, d_ * .72, hgt * .42), mat, .016, 4)
    cur[0] = tag + "_worn"
    for s in (1, -1): f = front(s * .125, Z0 + .13, .012)[0]; b = np.array([s * .10, yb + .02, Z1 + .02]); m_ = front(s * .115, Z1 - .01, .014)[0]; tube(np.vstack([[f], [m_ * .5 + f * .5 + np.array([s * .004, -.006, 0])], over(s * .112, .016, m_[1] + .02, yb - .02, 12, m_, b)]), .0065, strap, 12, ((1, 0, 0), .050))
    cur[0] = tag
    extra(c, w, d_, hgt)
def roll(c, w, d_, hgt, mat="roll", r=.062):
    o = c + np.array([0, -.005, hgt * .5 + .035 + r]); tube([o + np.array([x, 0, 0]) for x in np.linspace(-w * .62, w * .62, 9)], r, mat, 24)
    for x in (-w * .34, w * .34): tube([o + np.array([x, math.cos(a) * (r + .003), math.sin(a) * (r + .003)]) for a in np.linspace(0, 2 * math.pi, 25)], .003, "web", flat=((1, 0, 0), .024))
def tech(c, w, d_, hgt):
    for s in (1, -1):
        o = c + np.array([s * w * .36, -.01, hgt * .5 + .02]); tube([o, o + np.array([0, 0, .14])], .036, "plate", 24); tube([o + np.array([0, 0, .030]), o + np.array([0, 0, .105])], .0375, "cyan", 24); tube([o + np.array([0, 0, .14]), o + np.array([0, 0, .158])], .028, "black", 20)
        for a in np.linspace(0, math.pi * 2, 5)[:-1]: q = np.array([math.cos(a), math.sin(a), 0]) * .040; tube([o + q + np.array([0, 0, .01]), o + q + np.array([0, 0, .13])], .0045, "black", 8)
        block(Matrix.Translation(Vector(c + np.array([s * (w * .5 + .036), -d_ * .10, .02]))), (.012, d_ * .34, .10), "cyan", .003)
    tube([c + np.array([w * .30, .06, hgt * .5]), c + np.array([w * .31, .07, hgt * .5 + .30]), c + np.array([w * .36, .09, hgt * .5 + .46])], .0035, "rubber")
pack("pack_1", "olive", (.250, .120, .330), chest[2] - .06, "olive", lambda *a: None)
pack("pack_2", "tan", (.330, .175, .440), chest[2] - .05, "tan", lambda c, w, d_, hh: (roll(c, w, d_, hh), tube([c + np.array([-w * .44, .02, hh * .3]), c + np.array([-w * .45, .02, hh * .5 + .22]), c + np.array([-w * .50, .04, hh * .5 + .40])], .0035, "rubber")))
pack("pack_3", "plate", (.330, .180, .430), chest[2] - .04, "black", tech)

# ---------------------------------------------------------------- light, camera, pictures
bl.world_color((.10, .115, .17), 1.0); T = (0, 0, 1.0)
bl.light("AREA", (-2.2, -3.0, 2.9), (0, 0, 1.15), 420, (1, .86, .70), 1.5); bl.light("AREA", (2.6, 1.9, 2.4), (0, 0, 1.2), 520, (.36, .72, 1), 1.0); bl.light("AREA", (-2.4, 1.7, 1.6), (0, 0, 1.1), 420, (1, .44, .20), 1.0); bl.light("AREA", (1.9, -2.8, .5), (0, 0, .8), 110, (.55, .68, 1), 1.8)
az = math.radians(31); cam = bl.camera((math.sin(az) * 6.2, -math.cos(az) * 6.2, 1.24), (.015, .02, top * .507), 104); cam.data.sensor_fit = "VERTICAL"; cam.data.sensor_height = 36; sc.render.film_transparent = True; sc.render.image_settings.color_mode = "RGBA"; sc.cycles.max_bounces = 4
ALL = {k: v for k, v in LAYER.items()}; only = [a for a in sys.argv[1:] if a != "quick"]
def shoot(name, show, hold, path):
    for k, obs in ALL.items():
        k = k.removesuffix("_worn")
        for o in obs: o.hide_render = k not in show and k not in hold; o.is_holdout = k in hold
    bl.render(path, W, H, SMP)
def stage(piece, path):
    """One piece alone, seen from its best side."""
    for k, obs in ALL.items():
        for o in obs: o.hide_render = k != piece; o.is_holdout = False
    pts = np.vstack([np.array([o.matrix_world @ v.co for v in o.data.vertices]) for o in ALL[piece]]); kind = piece[:-2]
    if kind == "gloves": pts = pts[pts[:, 0] > 0]                                   # the near hand
    if kind == "pack": pts = pts[pts[:, 2] < np.percentile(pts[:, 2], 99.2) + .02]
    lo, hi = pts.min(0), pts.max(0); mid = (lo + hi) / 2; a, up = {"helmet": (34, .16), "vest": (30, .10), "gloves": (62, .10), "boots": (38, .30), "pack": (180 - 38, .22)}[kind]; a = math.radians(a)
    eye = np.array([math.sin(a) * math.cos(up), -math.cos(a) * math.cos(up), math.sin(up)]); rt = np.array([math.cos(a), math.sin(a), 0]); u = np.cross(rt, -eye); u = u if u[2] > 0 else -u
    q = pts - mid; sx, sy = (q @ rt), (q @ u); mid = mid + rt * (sx.max() + sx.min()) / 2 + u * (sy.max() + sy.min()) / 2; need = max((sy.max() - sy.min()) * 1.06, (sx.max() - sx.min()) * 1.06 / (240 / 148))
    c = bl.camera(tuple(mid + eye * 4), tuple(mid), 100); c.data.type = "ORTHO"; c.data.ortho_scale = need * (240 / 148); c.data.sensor_fit = "HORIZONTAL"; sc.camera = c
    L = [bl.light("AREA", tuple(mid + eye * 2.0 - rt * 1.5 + u * 1.5), tuple(mid), 130, (1, .90, .78), 1.2), bl.light("AREA", tuple(mid + eye * 1.6 + rt * 1.7), tuple(mid), 45, (.60, .76, 1), 1.2)]
    bl.render(path, 480, 296, SMP)
    for o in L + [c]: o = getattr(o, "name", o); bpy.data.objects.remove(bpy.data.objects[o])
    sc.camera = cam
if "blend" in only:                                  # everything in one file, a collection per layer
    for k, obs in ALL.items():
        c = bpy.data.collections.new(k); sc.collection.children.link(c)
        for o in obs:
            for q in list(o.users_collection): q.objects.unlink(o)
            c.objects.link(o)
        c.hide_viewport = c.hide_render = k.removesuffix("_worn")[-1] in "12"
    for o in bpy.data.objects:
        o.hide_render = False; o.is_holdout = False
        if o.type == "MESH" and len(o.data.polygons) > 40000: bl.apply_mod(o, "DECIMATE", ratio=40000 / len(o.data.polygons))
    os.makedirs(os.path.join(HERE, "..", "Blender"), exist_ok=True); sc.camera = cam; bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(HERE, "..", "Blender", "soldier.blend")), compress=True)
elif "icons" in only:
    for k in [k for k in ALL if k[-1] in "123"]: stage(k, f"{TMP}/{k}_icon.png")
elif "all" in only:
    for t in (1, 2, 3): shoot("t", ["base"] + [f"{q}_{t}" for q in ("helmet", "vest", "gloves", "boots", "pack")], [], f"{TMP}/look_{t}.png")
else:
    for k in ["base"] + [k for k in ALL if k[-1] in "123"]:
        if not only or k in only: shoot(k, ["base", "bare"] if k == "base" else [k], [] if k == "base" else ["base"], f"{TMP}/{k}.png")

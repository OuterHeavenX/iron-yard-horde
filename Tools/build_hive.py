"""The nest the aliens grow in the streets: ribs of chitin round a glowing sac, eggs all over, roots across the road.
   python3 build_hive.py   ->  Godot/assets/gadgets/hive.glb + textures   (same colours and detail as the aliens)"""
import os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np, bpy, bl, lowpoly
from sdf import Sculpt
from alien_sculpt import CH, FL, GL, CL, detail, colour, rx, ry, rz
OUT = os.path.join(HERE, "..", "Godot", "assets", "gadgets", "hive"); S, C, PI = np.sin, np.cos, np.pi
PAL = dict(chitin=(.12, .09, .15), chitin2=(.25, .18, .32), stripe=(.36, .12, .40), edge=(.60, .50, .66), flesh=(.42, .13, .27), flesh2=(.20, .06, .16), glow=(.92, .26, 1.0), eye=(1.0, .8, 1.0))
def sculpt():
    r = np.random.default_rng(5); s = Sculpt((-2.35, -2.35, -.10), (2.35, 2.35, 2.75), .0145)
    s.ell((0, 0, .10), (1.18, 1.10, .46), .14, FL); s.ell((.10, -.05, .62), (.80, .76, .66), .16, FL); s.ell((-.05, .06, 1.22), (.58, .56, .58), .14, FL)
    s.ell((0, 0, 1.62), (.42, .42, .54), .05, GL)                                                    # the sac at its heart
    for i in range(7):                                                                                # ribs, closing over it like a claw
        a = i * 2 * PI / 7 + .25; b = a + .22; k = 1 + .10 * S(i * 2.4); f = lambda ang, rad, z: (C(ang) * rad, S(ang) * rad, z)
        s.tube([f(a, 1.30 * k, .02), f(a, 1.12 * k, .50), f(a + .06, .92 * k, 1.05), f(b, .74, 1.62 * k), f(b + .10, .46, 2.10 * k), f(b + .16, .17, 2.36 * k)], [.20, .165, .135, .105, .068, .014], .05, CH)
        s.tube([f(a, 1.36 * k, .10), f(a, 1.24 * k, .46), f(a + .05, 1.06 * k, .92), f(b, .86, 1.45 * k)], [.05, .075, .066, .012], .02, CL)
        for t in (.25, .5, .75): z = .3 + 1.35 * t; q = 1.22 * k - .50 * t; s.cone(f(a + .05, q, z), f(a + .05, q + .20 - .05 * t, z + .10), .055, .006, .02, CL)
    for i in range(26):                                                                               # eggs
        a = r.uniform(0, 2 * PI); z = .16 + 1.25 * r.random() ** 1.3; rad = 1.12 - .50 * z; q = r.uniform(.085, .20) * (1.15 - .35 * z)
        s.ell((C(a) * rad, S(a) * rad, z), (q, q, q * 1.22), .035, GL, rz(a) @ ry(-.5)); s.ell((C(a) * rad * .97, S(a) * rad * .97, z - q * .55), (q * 1.12, q * 1.12, q * .62), .05, FL)
    for i in range(11):                                                                               # roots
        a = i * 2 * PI / 11 + r.uniform(-.2, .2); l = r.uniform(1.65, 2.25); w = r.uniform(-.35, .35); p = [(C(a + w * t * t) * (.75 + (l - .75) * t), S(a + w * t * t) * (.75 + (l - .75) * t), .17 * (1 - t) ** 1.4 + .015 + .05 * S(t * 7 + i) * (1 - t)) for t in np.linspace(0, 1, 6)]
        s.tube(p, [.17, .135, .105, .075, .046, .012], .05, FL if i % 3 else CH)
    s.displace(lambda p, part: detail(31, 2.1)(p, part)); return s
bl.reset(); t = time.time(); s = sculpt(); v, f, part = s.mesh(); ob = bl.make_mesh("hive", v, f); n = bl.normals(ob); col, rough, em = colour(s, v, n, part, PAL, 31, 2.1); one = np.ones((len(v), 1), np.float32)
bl.set_color(ob, "Col", np.concatenate([col, one], 1)); bl.set_color(ob, "Orm", np.concatenate([rough[:, None], np.zeros((len(v), 2)), one], 1)); bl.set_color(ob, "Emi", np.concatenate([em, one], 1)); print("sculpt %.0f s" % (time.time() - t), len(v), "verts", flush=True)
import bmesh, fast_simplification as fs, trimesh
q = max(trimesh.Trimesh(v, f, process=True).split(only_watertight=False), key=lambda m: len(m.faces)); lv, lf = fs.simplify(q.vertices.astype(np.float32), q.faces.astype(np.int32), target_count=4400, agg=5); low = bl.make_mesh("low", lv, lf); low.data.shade_smooth(); bm = bmesh.new(); bm.from_mesh(low.data); bmesh.ops.delete(bm, geom=[q for q in bm.faces if q.calc_center_median().z < -.02 and q.normal.z < -.5], context="FACES"); bm.to_mesh(low.data); bm.free()
lowpoly.unwrap(low, 1024); maps = lowpoly.bake_maps(low, [ob], 1024, .014, ray=.09); lowpoly.pack_textures(maps, OUT); print("tris", len(low.data.polygons))
bpy.data.batch_remove([o for o in bpy.data.objects if o != low]); low.name = "body"; m = bpy.data.materials.new("hive"); low.data.materials.clear(); low.data.materials.append(m); low.select_set(True); bpy.context.view_layer.objects.active = low; bpy.ops.export_scene.gltf(filepath=OUT + ".glb", use_selection=True, export_tangents=True, export_materials="NONE", export_yup=True)
print("%.0f s" % (time.time() - t), os.path.getsize(OUT + ".glb") // 1024, "KB")

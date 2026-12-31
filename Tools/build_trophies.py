"""Golden pieces for the trophy shelf that are not a creature or a machine of the game: cups, skull, crown, medal, shield, plinth.
python3 build_trophies.py -> Godot/assets/gadgets/cups.glb   Every piece stands on y = 0 and is about 0.5 high. No textures: the shader does the gold."""
import math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
import bpy, bmesh, bl
from mathutils import Matrix, Vector
from gunkit import Gun
from sdf import Sculpt
OUT = os.path.join(HERE, "..", "Godot", "assets", "gadgets", "cups.glb")


def cup(g, k, handles=True, tall=1.0):
    """k: how grand"""
    s = .5 * tall
    p = [(0, .0), (0, .105 * k), (.022, .110 * k), (.040, .070 * k), (.060, .040 * k), (.120, .026 * k), (.150, .034 * k), (.158, .048 * k), (.170, .036 * k), (.200, .062 * k), (.250, .108 * k), (.330, .142 * k), (.430, .158 * k), (.470, .166 * k), (.480, .160 * k), (.470, .148 * k), (.340, .128 * k), (.240, .0)]
    g.lathe([(a * tall, r) for a, r in p], "brass", 0, 0, 30, axis="Z", close=False)
    if handles:
        for q in (-1, 1):
            g.bend([(q * .140 * k, 0, .430 * tall), (q * .205 * k, 0, .452 * tall), (q * .240 * k, 0, .400 * tall), (q * .215 * k, 0, .310 * tall), (q * .150 * k, 0, .255 * tall), (q * .100 * k, 0, .250 * tall)], .013 * k, "brass", 9)


def star(r0, r1, n=5, turn=math.pi / 2): return [((r0 if i % 2 == 0 else r1) * math.cos(turn + i * math.pi / n), (r0 if i % 2 == 0 else r1) * math.sin(turn + i * math.pi / n)) for i in range(2 * n)]


def upright(g, pts, y0, y1, z, mat="brass", bev=.004):
    """A flat outline (x, z) standing up, thick along y"""
    return g.sect([(x, zz + z) for x, zz in pts], y0, y1, mat, bev=bev, seg=2)


def skull():
    s = Sculpt((-.24, -.26, -.02), (.24, .26, .52), .0075)
    s.ell((0, .02, .315), (.160, .185, .158), k=.02); s.ell((0, -.085, .275), (.128, .100, .105), k=.05)          # cranium, brow and face (looking along -y)
    s.ell((0, -.105, .190), (.085, .075, .075), k=.045)
    for x in (-1, 1): s.ell((x * .098, -.095, .215), (.040, .060, .032), k=.035); s.cone((x * .098, -.09, .215), (x * .128, .05, .245), .020, .016, .02)
    s.ell((0, -.110, .075), (.078, .062, .034), k=.02); [s.cone((x * .074, -.075, .075), (x * .098, .02, .185), .022, .018, .025) for x in (-1, 1)]       # jaw
    for x in (-1, 1): s.ell((x * .062, -.190, .268), (.046, .070, .042), k=.018, sub=True)
    s.cone((-.014, -.21, .196), (0, -.20, .232), .013, .009, .008, sub=True); s.cone((.014, -.21, .196), (0, -.20, .232), .013, .009, .008, sub=True)
    for i in range(7): s.cone(((i - 3) * .0205, -.21, .118), ((i - 3) * .0205, -.10, .118), .0032, .0032, .004, sub=True)
    s.cone((-.075, -.21, .118), (.075, -.21, .118), .0085, .0085, .006, sub=True)
    v, f = s.mesh()[:2]
    return v, f


def finish(ob, name, budget):
    n = len(ob.data.polygons)
    if n > budget: bl.apply_mod(ob, "DECIMATE", ratio=budget / n)
    ob.data.shade_smooth(); ob.name = name; return ob


def pieces():
    g = Gun("cups"); out = []
    def grab(name, budget=2600):
        for o in g.parts:
            if o["bev"] > 0: bl.apply_mod(o, "BEVEL", width=o["bev"], segments=o["seg"], limit_method="ANGLE", angle_limit=math.radians(o["ang"]), use_clamp_overlap=True)
            bl.apply_mod(o, "TRIANGULATE"); o.data.materials.clear()
        ob = bl.join(g.parts, name); g.parts = []; ob.data.set_sharp_from_angle(angle=math.radians(40)); ob.data.shade_smooth(); ob.data.set_sharp_from_angle(angle=math.radians(40)); out.append(ob); print(name, len(ob.data.polygons))
    cup(g, .74, False, .86); grab("cup1")
    cup(g, .92, True, 1.0); upright(g, star(.052, .022), -.158, -.140, .385); grab("cup2")
    cup(g, 1.10, True, 1.12); [upright(g, [(x * k + .0, z * k) for x, z in star(.060, .025)], -.184, -.164, .425) for k in (1,)]
    g.lathe([(.535, .018), (.560, .030), (.590, .018), (.604, .0)], "brass", 0, 0, 14, axis="Z", close=False); grab("cup3")
    # crown
    n = 40; g.lathe([(.10, .165), (.10, .180), (.165, .184), (.165, .166)], "brass", 0, 0, n, axis="Z", close="ring"); g.lathe([(.096, .186), (.112, .190), (.128, .186)], "brass", 0, 0, n, axis="Z", close=False)
    for i in range(8):
        a = i / 8 * math.tau; c, q = math.cos(a), math.sin(a); big = i % 2 == 0; h = .40 if big else .33
        bm = bmesh.new(); w = .062
        v = [bm.verts.new(((r * math.cos(a + t)), (r * math.sin(a + t)), z)) for r, t, z in ((.184, -.36, .16), (.184, .36, .16), (.205, 0, h), (.168, -.36, .16), (.168, .36, .16), (.192, 0, h))]
        for f in ((0, 1, 2), (4, 3, 5), (0, 2, 5, 3), (1, 4, 5, 2), (0, 3, 4, 1)): bm.faces.new([v[j] for j in f])
        g._new(bm, "brass", .003, 1); g.lathe([(-.022, .0), (-.016, .015), (0, .022), (.016, .015), (.022, 0)], "brass", c * .199, 0, 10, axis="Z", o=(0, q * .199, h + .012), close=False)
        g.lathe([(-.014, .0), (-.008, .012), (.008, .012), (.014, 0)], "brass", c * .184, 0, 8, axis="Z", o=(0, q * .184, .135), close=False)
    g.lathe([(0, .0), (0, .13), (.02, .135), (.035, .11), (.095, .09), (.10, .165)], "brass", 0, 0, 30, axis="Z", close=False); grab("crown", 3000)
    # medal on a stand
    g.lathe([(-.018, .0), (-.018, .125), (-.010, .140), (.010, .140), (.018, .125), (.018, .0)], "brass", 0, .215, 34, close=False); g.lathe([(-.024, .104), (-.020, .116), (-.014, .118)], "brass", 0, .215, 34, close=False)
    upright(g, star(.090, .040), -.034, -.012, .215, bev=.006); upright(g, [(-.075, .36), (-.030, .345), (.0, .44), (-.040, .52), (-.115, .52)], -.012, .008, 0); upright(g, [(.075, .36), (.115, .52), (.040, .52), (.0, .44), (.030, .345)][::1], -.012, .008, 0); upright(g, [(-.115, .515), (.115, .515), (.115, .545), (-.115, .545)], -.018, .014, 0)
    g.sect([(-.075, 0), (.075, 0), (.040, .09), (-.040, .09)], -.05, .05, "brass", bev=.006); grab("medal")
    # shield with a bolt across it
    sh = [(0, .50), (.12, .465), (.185, .455), (.190, .30), (.150, .16), (.075, .06), (0, .012), (-.075, .06), (-.150, .16), (-.190, .30), (-.185, .455), (-.12, .465)]
    g.sect(sh, -.018, .022, "brass", bev=.008); g.sect([(x * .82, .26 + (z - .26) * .82) for x, z in sh], -.032, -.010, "brass", bev=.006); g.sect([(.035, .415), (-.075, .245), (-.012, .245), (-.040, .105), (.075, .285), (.012, .285)], -.050, -.025, "brass", bev=.005); g.sect([(-.085, 0), (.085, 0), (.055, .035), (-.055, .035)], -.045, .055, "brass", bev=.005); grab("shield")
    v, f = skull(); ob = bl.make_mesh("skull", [tuple(p) for p in v], [tuple(t[::-1]) for t in f]); out.append(finish(ob, "skull", 3400)); print("skull", len(ob.data.polygons))
    # what they stand on: a dark block with a plate (shown with an ordinary dark material)
    g.box((0, 0, .030), (.44, .36, .060), "black", bev=.008, seg=2); g.box((0, 0, .070), (.38, .30, .022), "black", bev=.006, seg=2); grab("plinth")
    g.box((0, -.1835, .031), (.26, .006, .030), "brass", bev=.002, seg=1); grab("plate")
    return out


if __name__ == "__main__":
    bl.reset(); all_ = pieces()
    for o in bpy.context.scene.objects: o.select_set(o in all_)
    for o in all_: o.data.materials.clear()
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True, export_apply=True, export_materials="NONE", export_texcoords=False, export_animations=False)
    print("size", os.path.getsize(OUT))

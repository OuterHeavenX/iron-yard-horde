"""Beauty shot of every enemy, using the real game meshes and animations."""
import sys, os
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np, bpy, bl
from preview_creature import material, OUT
from preview_anim import skin
def add(kind, clip, t, x, y, yaw=0, scale=1.0, lod=0):
    d = np.load(os.path.join(OUT, kind + ".npz")); a = np.load(os.path.join(OUT, kind + "_anim.npz")); i = a["info"][list(a["names"]).index(clip)]
    p = skin(d, a["M"][int(i[0] + t * i[1])], lod) * scale
    ob = bl.make_mesh(kind, p, d[f"lod{lod}_idx"]); vi = np.empty(len(ob.data.loops), np.int32); ob.data.loops.foreach_get("vertex_index", vi)
    ob.data.uv_layers.new(name="UVMap").data.foreach_set("uv", d[f"lod{lod}_uv"][vi].astype(np.float32).ravel()); ob.data.materials.append(material(kind))
    ob.location = (x, y, 0); ob.rotation_euler[2] = np.radians(yaw); return ob
if __name__ == "__main__":
    bl.reset()
    add("matriarch", "roar", .5, .9, 13.5, 12, 3.1); add("brute", "roar", .5, -3.4, 1.6, 14, 1.12); add("bloater", "walk", .3, -1.75, .2, 10); add("walker", "walk", .05, -.45, -.9, 6); add("runner", "run", .45, .75, -1.3, -8)
    add("skitter", "attack", .30, 2.15, -1.1, -24, 1.05); add("stalker", "shoot", .5, 3.6, .7, -18, 1.08); add("drifter", "idle", .3, 5.4, 2.6, -20)
    for i, (x, y, k) in enumerate([(-6.5, 5, "walker"), (-5.2, 6.5, "runner"), (-7.6, 7.5, "bloater"), (6.6, 6.0, "walker"), (7.8, 7.6, "runner"), (-4.2, 9, "walker"), (8.8, 5.2, "skitter"), (-8.6, 4.6, "runner")]): add(k, "walk", (i * .37) % 1, x, y, 0, 1, 1)
    fl = bl.make_mesh("floor", [(-60, -30, 0), (60, -30, 0), (60, 60, 0), (-60, 60, 0)], [(0, 1, 2, 3)]); m = bpy.data.materials.new("f"); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (.035, .035, .042, 1); b.inputs["Roughness"].default_value = .32; fl.data.materials.append(m)
    bl.world_color((.10, .09, .15), .55)
    bl.light("AREA", (-6, -5, 6), (0, 1, 1), 900, (1, .62, .34), 3); bl.light("AREA", (9, 14, 10), (1, 6, 3), 5200, (.35, .55, 1), 4); bl.light("AREA", (-10, 15, 9), (-1, 6, 3), 4200, (.9, .35, .8), 4); bl.light("AREA", (2, -8, 3), (1, 1, 1.4), 260, (.8, .85, 1), 3)
    bl.camera((.9, -9.6, 1.35), (.9, 1.5, 2.45), 34); bl.render(sys.argv[1], 1600, 900, 32)

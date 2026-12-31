"""Render a weapon held by the posed arms: python3 preview_hold.py rifle R_grip,L_guard [dy_of_left]"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np, bpy, bl, build_arms as A
from PIL import Image
OUT = A.OUT; gun, poses = sys.argv[1], sys.argv[2].split(","); dl = [float(v) for v in sys.argv[3].split(",")] if len(sys.argv) > 3 else [0, 0, 0]; draft = "fast" in sys.argv
bl.reset(); bl.world_color((.42, .46, .62), .9); bl.light("AREA", (-1.2, .2, 1.0), (0, .1, 0), 26, (1, .72, .48), .5); bl.light("AREA", (.8, -.8, 1.2), (0, .1, 0), 12, (.7, .8, 1), .8)
def tex(name, sfx, data):
    n = bpy.data.images.load(os.path.join(OUT, name + sfx)); n.colorspace_settings.name = "Non-Color" if data else "sRGB"; n.alpha_mode = "CHANNEL_PACKED"; return n
def material(name):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    if not os.path.exists(os.path.join(OUT, name + "_albedo.png")): b.inputs["Base Color"].default_value = (.1, .1, .11, 1); b.inputs["Roughness"].default_value = .5; return m
    a = nt.nodes.new("ShaderNodeTexImage"); a.image = tex(name, "_albedo.png", 0); n = nt.nodes.new("ShaderNodeTexImage"); n.image = tex(name, "_nre.png", 1); sp = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(n.outputs[0], sp.inputs[0]); cb = nt.nodes.new("ShaderNodeCombineColor"); nt.links.new(sp.outputs[0], cb.inputs[0]); nt.links.new(sp.outputs[1], cb.inputs[1]); cb.inputs[2].default_value = 1.0; nm = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(cb.outputs[0], nm.inputs["Color"]); nt.links.new(nm.outputs[0], b.inputs["Normal"]); nt.links.new(a.outputs[0], b.inputs["Base Color"]); nt.links.new(sp.outputs[2], b.inputs["Roughness"])
    if name != "arms": nt.links.new(n.outputs[1], b.inputs["Metallic"]); nt.links.new(a.outputs[0], b.inputs["Emission Color"]); nt.links.new(a.outputs[1], b.inputs["Emission Strength"])
    return m
bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, gun + ".glb")); mg = material(gun)
for o in list(bpy.context.scene.objects):
    if o.type == "MESH" and o.parent: o.data.materials.clear(); o.data.materials.append(mg)
d = np.load(A.CACHE); ma = material("arms")
for p in poses:
    o, n, t, uv, idx = A.build(p, d); o = o + (np.array(dl) if p[0] == "L" else 0); ob = bl.make_mesh(p, o, idx); lay = ob.data.uv_layers.new(name="UVMap"); vi = np.empty(len(ob.data.loops), np.int32); ob.data.loops.foreach_get("vertex_index", vi); lay.data.foreach_set("uv", uv[vi].astype(np.float32).ravel()); ob.data.normals_split_custom_set_from_vertices(n.tolist()); ob.data.materials.append(ma)
V = [((-.19, -.40, .225), (-.19, 1.0, .225 - .10), 30), ((-.75, .12, .12), (0, .10, -.02), 40), ((.55, .45, .10), (0, .08, -.03), 40), ((-.10, .10, -.75), (0, .10, 0), 40)]
W, H = (640, 400) if draft else (960, 600); S = Image.new("RGB", (W * 2, H * 2))
for i, (p, t, l) in enumerate(V): bl.camera(p, t, l); bpy.context.scene.camera.data.clip_start = .01; bl.render("/tmp/h%d.png" % i, W, H, 10 if draft else 24); S.paste(Image.open("/tmp/h%d.png" % i).convert("RGB"), ((i % 2) * W, i // 2 * H))
os.makedirs(os.path.join(HERE, "..", "build", "preview"), exist_ok=True); S.save(os.path.join(HERE, "..", "build", "preview", "hold.jpg"), quality=88)

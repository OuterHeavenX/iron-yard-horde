"""Shop pictures of every weapon, rendered from the same models and textures the game uses."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import bpy, bl, math
from mathutils import Vector
from PIL import Image
G = os.path.join(HERE, "..", "Godot", "assets", "guns"); OUT = os.path.join(HERE, "..", "Godot", "assets", "ui")
def tex(p, data): i = bpy.data.images.load(p); i.colorspace_settings.name = "Non-Color" if data else "sRGB"; i.alpha_mode = "CHANNEL_PACKED"; return i
for n in sys.argv[1:] or ["pistol", "rifle", "smg", "shotgun", "sniper", "lmg", "launcher", "arc"]:
    sc = bl.reset(); bpy.ops.import_scene.gltf(filepath=f"{G}/{n}.glb"); m = bpy.data.materials.new("m"); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; a = nt.nodes.new("ShaderNodeTexImage"); a.image = tex(f"{G}/{n}_albedo.png", 0); q = nt.nodes.new("ShaderNodeTexImage"); q.image = tex(f"{G}/{n}_nre.png", 1); sp = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(q.outputs[0], sp.inputs[0]); cb = nt.nodes.new("ShaderNodeCombineColor"); nt.links.new(sp.outputs[0], cb.inputs[0]); nt.links.new(sp.outputs[1], cb.inputs[1]); cb.inputs[2].default_value = 1; nm = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(cb.outputs[0], nm.inputs["Color"]); nt.links.new(nm.outputs[0], b.inputs["Normal"]); nt.links.new(a.outputs[0], b.inputs["Base Color"]); nt.links.new(sp.outputs[2], b.inputs["Roughness"]); nt.links.new(q.outputs[1], b.inputs["Metallic"]); nt.links.new(a.outputs[0], b.inputs["Emission Color"]); mu = nt.nodes.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; mu.inputs[1].default_value = 2.2; nt.links.new(a.outputs[1], mu.inputs[0]); nt.links.new(mu.outputs[0], b.inputs["Emission Strength"])
    ms = [o for o in sc.objects if o.type == "MESH" and o.parent]; lo = Vector((9, 9, 9)); hi = -lo
    for o in list(sc.objects):
        if o.type == "MESH" and not o.parent: bpy.data.objects.remove(o)
    for o in ms:
        o.data.materials.clear(); o.data.materials.append(m)
        for c in o.bound_box: w = o.matrix_world @ Vector(c); lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
    c = (lo + hi) / 2; L = hi.y - lo.y; bl.world_color((.30, .34, .50), .9); bl.light("AREA", c + Vector((-1.2, -.2, 1.3)), c, 34, (1, .80, .58), .7); bl.light("AREA", c + Vector((-.5, 1.4, .3)), c, 16, (.55, .75, 1), .4); bl.light("AREA", c + Vector((-1.0, -1.0, -.5)), c, 5, (1, .5, .3), .5)
    sc.render.film_transparent = True; sc.render.image_settings.color_mode = "RGBA"; cam = bl.camera(c + Vector((-2.4, -.55, .42)), c, 85); cam.data.type = "ORTHO"; cam.data.ortho_scale = max(L * 1.06, (hi.z - lo.z) * 2.1); bl.render(f"/tmp/i_{n}.png", 768, 384, 40); im = Image.open(f"/tmp/i_{n}.png"); im.save(f"{OUT}/{n}.png"); print(n, im.getbbox())

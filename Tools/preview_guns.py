import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import bpy, bl
from gunkit import MATS
from PIL import Image
ns = sys.argv[1:]; ims = []
for n in ns:
    bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, "..", "build", "weapons", n + ".blend")); sc = bpy.context.scene; ob = bpy.data.objects[n]
    for m in ob.data.materials:
        c, r, mt, *_, gl = MATS[m.name[2:]]; q = bpy.data.materials.new("v"); q.use_nodes = True; b = q.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = r; b.inputs["Metallic"].default_value = mt
        if gl: b.inputs["Emission Color"].default_value = (*c, 1); b.inputs["Emission Strength"].default_value = 3
        ob.data.materials[ob.data.materials.find(m.name)] = q
    bl.world_color((.55, .6, .7), 1.0); bl.light("AREA", (-1, -.5, 1.4), (0, .1, 0), 30, size=.8); bl.light("AREA", (-.6, 1.2, .5), (0, .1, 0), 14, (1, .75, .5), size=.4); sc.cycles.use_denoising = True
    k = {"pistol": .3, "knife": .3, "frag": .3, "relay": .45, "turret": .22, "heli": 1.7, "gunship": 2.6, "crate": .17}.get(n, 1.0)
    for i, (p, t, l) in enumerate((((-1.15 * k, .16 * k, .10 * k), (0, .16 * k, -.01) if n not in ("relay", "turret", "crate", "heli", "gunship") else (0, 0, {"relay": .16, "turret": .06, "crate": .03}.get(n, 0)), 46), ((-.42 * k, -.62 * k, .36 * k), (0, .10 * k, 0) if n not in ("relay", "turret", "crate", "heli", "gunship") else (0, 0, {"relay": .16, "turret": .06, "crate": .03}.get(n, 0)), 42))):
        bl.camera(p, t, l); f = "/tmp/g_%s_%d.png" % (n, i); bl.render(f, 960, 480, 20); ims.append(Image.open(f).convert("RGB"))
S = Image.new("RGB", (1920, 480 * len(ns)))
for i, m in enumerate(ims): S.paste(m, ((i % 2) * 960, i // 2 * 480))
os.makedirs(os.path.join(HERE, "..", "build", "preview"), exist_ok=True); S.save(os.path.join(HERE, "..", "build", "preview", "guns.jpg"), quality=88)

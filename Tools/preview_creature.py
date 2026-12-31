"""python preview_creature.py out.png kind[,kind...] [lod] - render game meshes with their baked textures."""
import sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np, bpy, bl
OUT = os.path.join(HERE, "..", "build", "creatures")

def material(kind):
    m = bpy.data.materials.new(kind); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    a = nt.nodes.new("ShaderNodeTexImage"); a.image = bpy.data.images.load(os.path.join(OUT, kind + "_albedo.png")); a.image.alpha_mode = "CHANNEL_PACKED"
    n = nt.nodes.new("ShaderNodeTexImage"); n.image = bpy.data.images.load(os.path.join(OUT, kind + "_nre.png")); n.image.colorspace_settings.name = "Non-Color"; n.image.alpha_mode = "CHANNEL_PACKED"
    s = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(n.outputs[0], s.inputs[0])
    c = nt.nodes.new("ShaderNodeCombineColor"); nt.links.new(s.outputs[0], c.inputs[0]); nt.links.new(s.outputs[1], c.inputs[1]); c.inputs[2].default_value = 1
    # rebuild z
    nm = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(c.outputs[0], nm.inputs["Color"]); nt.links.new(nm.outputs[0], b.inputs["Normal"])
    nt.links.new(a.outputs[0], b.inputs["Base Color"]); nt.links.new(s.outputs[2], b.inputs["Roughness"])
    nt.links.new(a.outputs[0], b.inputs["Emission Color"])
    mm = nt.nodes.new("ShaderNodeMath"); mm.operation = "MULTIPLY"; mm.inputs[1].default_value = 4; nt.links.new(n.outputs[1], mm.inputs[0]); nt.links.new(mm.outputs[0], b.inputs["Emission Strength"])
    return m

def load(kind, lod=0, pos=None):
    d = np.load(os.path.join(OUT, kind + ".npz"))
    p = d[f"lod{lod}_pos"] if pos is None else pos
    ob = bl.make_mesh(kind, p, d[f"lod{lod}_idx"])
    uv = d[f"lod{lod}_uv"]
    lay = ob.data.uv_layers.new(name="UVMap")
    vi = np.empty(len(ob.data.loops), np.int32); ob.data.loops.foreach_get("vertex_index", vi)
    lay.data.foreach_set("uv", uv[vi].astype(np.float32).ravel())
    ob.data.normals_split_custom_set_from_vertices([tuple(x) for x in d[f"lod{lod}_nrm"]])
    ob.data.materials.append(material(kind))
    return ob, d

if __name__ == "__main__":
    kinds = sys.argv[2].split(","); lods = [int(x) for x in (sys.argv[3] if len(sys.argv) > 3 else "0").split(",")]
    gap = float(sys.argv[4]) if len(sys.argv) > 4 else 1.45
    zoom = float(sys.argv[5]) if len(sys.argv) > 5 else 1.0
    bl.reset(); n = 0
    for k in kinds:
        for l in lods:
            ob, d = load(k, l); ob.location.x = n * gap; n += 1
    mid = (n - 1) * gap / 2
    bl.world_color((.42, .47, .55), .6)
    bl.light("AREA", (mid + 3, -4, 4), (mid, 0, 1), 380, (1, .82, .62), 2)
    bl.light("AREA", (mid - 4, 3, 3), (mid, 0, 1.2), 420, (.45, .65, 1), 2)
    bl.camera((mid, -(3.2 + n * 1.25) * zoom, 1.35), (mid, 0, .98 * zoom), 50)
    bl.render(sys.argv[1], min(1800, 380 * n + 120), 760, 20)

"""Turns the finished models into Blender files to look at or build on, textures packed inside:   python3 make_blends.py [walker ... cars machines]
Creatures come with three levels of detail, a skeleton, and every animation as its own action. Vehicles come near and far."""
import os, sys, math, shutil
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np, bpy, bl
from mathutils import Matrix, Vector
SRC = os.path.join(HERE, "..", "build", "creatures"); OUT = os.path.join(HERE, "..", "Blender", "creatures"); os.makedirs(OUT, exist_ok=True); BIG = dict(matriarch=3.1); FPS = 30


def paint(kind):
    m = bpy.data.materials.new(kind); m.use_nodes = True; t = m.node_tree; b = t.nodes["Principled BSDF"]; N = t.nodes; L = t.links
    def img(n, data):
        i = bpy.data.images.load(os.path.join(SRC, f"{kind}_{n}.png")); i.pack(); i.colorspace_settings.name = "Non-Color" if data else "sRGB"; i.alpha_mode = "CHANNEL_PACKED"; x = N.new("ShaderNodeTexImage"); x.image = i; return x
    a, d = img("albedo", False), img("nre", True); a.location = (-900, 300); d.location = (-900, -100); s = N.new("ShaderNodeSeparateColor"); s.location = (-600, -100); c = N.new("ShaderNodeCombineColor"); c.location = (-420, -260); c.inputs["Blue"].default_value = 1.0; n = N.new("ShaderNodeNormalMap"); n.location = (-240, -260)
    L.new(a.outputs["Color"], b.inputs["Base Color"]); L.new(d.outputs["Color"], s.inputs["Color"]); L.new(s.outputs["Red"], c.inputs["Red"]); L.new(s.outputs["Green"], c.inputs["Green"]); L.new(c.outputs["Color"], n.inputs["Color"]); L.new(n.outputs["Normal"], b.inputs["Normal"]); L.new(s.outputs["Blue"], b.inputs["Roughness"])
    L.new(a.outputs["Color"], b.inputs["Emission Color"]); g = N.new("ShaderNodeMath"); g.operation = "MULTIPLY"; g.inputs[1].default_value = 4.0; L.new(d.outputs["Alpha"], g.inputs[0]); L.new(g.outputs[0], b.inputs["Emission Strength"]); return m


def build(kind):
    bl.reset(); sc = bpy.context.scene; sc.render.fps = FPS; d = np.load(f"{SRC}/{kind}.npz"); a = np.load(f"{SRC}/{kind}_anim.npz"); H = d["heads"].astype(float); par = d["parent"].astype(int); names = [str(n) for n in d["names"]]; mat = paint(kind)
    # skeleton
    ad = bpy.data.armatures.new(kind + "_rig"); rig = bpy.data.objects.new(kind + "_rig", ad); sc.collection.objects.link(rig); bpy.context.view_layer.objects.active = rig; bpy.ops.object.mode_set(mode="EDIT"); eb = []
    for i, n in enumerate(names):
        kids = [H[j] for j in range(len(names)) if par[j] == i and np.linalg.norm(H[j] - H[i]) > .01]; up = H[i] - H[par[i]] if par[i] >= 0 and par[i] != i else np.array([0, 0, .1]); up = up / max(np.linalg.norm(up), 1e-6) * .09 if np.linalg.norm(up) > 1e-4 else np.array([0, 0, .09])
        e = ad.edit_bones.new(n); e.head = H[i]; e.tail = np.mean(kids, 0) if len(kids) and np.linalg.norm(np.mean(kids, 0) - H[i]) > .012 else H[i] + up; eb.append(e)
    for i in range(len(names)):
        if par[i] >= 0 and par[i] != i: eb[i].parent = eb[par[i]]
    bpy.ops.object.mode_set(mode="OBJECT"); ad.display_type = "STICK"; rig.show_in_front = True; rest = [ad.bones[n].matrix_local.copy() for n in names]
    # mesh, three levels
    for l in range(3):
        p, uv, f, bi, bw = (d[f"lod{l}_{k}"] for k in ("pos", "uv", "idx", "bone", "weight")); me = bpy.data.meshes.new(f"{kind}_lod{l}"); me.from_pydata(p.tolist(), [], f.tolist()); me.materials.append(mat); u = me.uv_layers.new(name="UVMap"); lv = np.zeros(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", lv); u.data.foreach_set("uv", uv[lv].astype(np.float32).ravel()); me.shade_smooth(); me.normals_split_custom_set_from_vertices([tuple(x) for x in d[f"lod{l}_nrm"]])
        ob = bpy.data.objects.new(me.name, me); sc.collection.objects.link(ob); ob.parent = rig; ob.modifiers.new("rig", "ARMATURE").object = rig; ob.hide_set(l > 0); ob.hide_render = l > 0
        for b, n in enumerate(names):
            g = ob.vertex_groups.new(name=n)
            for k in range(bi.shape[1]):
                w = bw[:, k]; ii = np.where((bi[:, k] == b) & (w > .004))[0]
                for v in np.unique(np.round(w[ii], 2)): g.add(ii[np.round(w[ii], 2) == v].tolist(), float(v), "ADD")
    # every clip an action, stored as its own track so nothing gets lost
    rig.animation_data_create()
    for cn, inf in zip(a["names"], a["info"]):
        row, n, dur = int(inf[0]), int(inf[1]), float(inf[2]); act = bpy.data.actions.new(f"{kind}_{cn}"); act.use_fake_user = True; rig.animation_data.action = act; prev = {}
        for k in range(n):
            t = 1 + k * dur * FPS / max(1, (n if int(inf[3]) else n - 1)); pose = [Matrix(np.vstack([a["M"][row + k, b], [0, 0, 0, 1]]).tolist()) @ rest[b] for b in range(len(names))]
            for b, nm in enumerate(names):
                q = par[b]; pb = rig.pose.bones[nm]; m = (rest[b].inverted() @ pose[b]) if q < 0 or q == b else ((rest[q].inverted() @ rest[b]).inverted() @ (pose[q].inverted() @ pose[b])); lo, ro, sc_ = m.decompose()
                if nm in prev and prev[nm].dot(ro) < 0: ro.negate()
                prev[nm] = ro.copy(); pb.rotation_mode = "QUATERNION"; pb.location, pb.rotation_quaternion = lo, ro; pb.keyframe_insert("rotation_quaternion", frame=t)
                if lo.length > 1e-4 or q < 0: pb.keyframe_insert("location", frame=t)
                if max(abs(x - 1) for x in sc_) > .004: pb.scale = sc_; pb.keyframe_insert("scale", frame=t)
        s = rig.animation_data.nla_tracks.new(); s.name = str(cn); s.strips.new(str(cn), 1, act).name = str(cn); s.mute = True; rig.animation_data.action = None
        for pb in rig.pose.bones: pb.matrix_basis = Matrix()
    rig.animation_data.action = bpy.data.actions[f"{kind}_walk" if f"{kind}_walk" in bpy.data.actions else f"{kind}_{a['names'][0]}"]; rig.scale = (BIG.get(kind, 1.0),) * 3; h = float(d["lod0_pos"][:, 2].max()) * BIG.get(kind, 1.0); sc.frame_end = int(max(float(i[2]) for i in a["info"]) * FPS) + 1
    bl.light("SUN", (-4, -5, 6), (0, 0, h * .5), 3.0, (1, .84, .7)); bl.light("AREA", (3, 3, h * 1.4), (0, 0, h * .6), 260 * max(1, h), (.4, .7, 1), 1.5); bl.camera((h * 1.1, -h * 2.4, h * .75), (0, 0, h * .5), 50); bl.world_color((.10, .11, .15), 1.0)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(f"{OUT}/{kind}.blend"), compress=True); print("saved", kind, len(names), "bones", len(a["names"]), "actions", os.path.getsize(f"{OUT}/{kind}.blend") // 1024, "KB", flush=True)


CARS = ["sedan", "pickup", "van", "burnt", "bus", "truck"]; HOME = os.path.join(HERE, "..")
MACHINES = ["ammo", "arc", "barrel", "dog", "army_truck", "ironclad", "ironclad_cockpit",  "cell", "core", "crate", "frag", "gunship", "heli", "knife", "launcher", "lmg", "medkit", "mule", "pistol", "pod", "pylon", "relay", "rifle", "shotgun", "smg", "sniper", "turret"]


def skin(name, colour, data, metal=False, lacquer=None):
    """Colour picture and data picture (red, green: bumps; blue: roughness; alpha: metal, or glow) as one material."""
    m = bpy.data.materials.new(name); m.use_nodes = True; N, L = m.node_tree.nodes, m.node_tree.links; b = N["Principled BSDF"]
    def img(path, raw):
        i = bpy.data.images.load(os.path.abspath(path)); i.pack(); i.colorspace_settings.name = "Non-Color" if raw else "sRGB"; i.alpha_mode = "CHANNEL_PACKED"; x = N.new("ShaderNodeTexImage"); x.image = i; return x
    a, d = img(colour, False), img(data, True); a.location = (-1000, 300); d.location = (-1000, -100); s = N.new("ShaderNodeSeparateColor"); s.location = (-700, -100); c = N.new("ShaderNodeCombineColor"); c.location = (-520, -260); c.inputs["Blue"].default_value = 1.0; n = N.new("ShaderNodeNormalMap"); n.location = (-340, -260)
    L.new(d.outputs["Color"], s.inputs["Color"]); L.new(s.outputs["Red"], c.inputs["Red"]); L.new(s.outputs["Green"], c.inputs["Green"]); L.new(c.outputs["Color"], n.inputs["Color"]); L.new(n.outputs["Normal"], b.inputs["Normal"]); L.new(s.outputs["Blue"], b.inputs["Roughness"])
    if lacquer:                                          # alpha of the colour picture: where the paint is. Change this colour to respray it
        x = N.new("ShaderNodeMix"); x.data_type = "RGBA"; x.blend_type = "MULTIPLY"; x.location = (-600, 300); x.inputs[7].default_value = (*lacquer, 1); x.label = "Paint"; L.new(a.outputs["Alpha"], x.inputs[0]); L.new(a.outputs["Color"], x.inputs[6]); L.new(x.outputs[2], b.inputs["Base Color"])
    else: L.new(a.outputs["Color"], b.inputs["Base Color"])
    if metal: L.new(d.outputs["Alpha"], b.inputs["Metallic"])
    else:
        L.new(a.outputs["Color"], b.inputs["Emission Color"]); g = N.new("ShaderNodeMath"); g.operation = "MULTIPLY"; g.inputs[1].default_value = 4.0; g.location = (-520, -480); L.new(d.outputs["Alpha"], g.inputs[0]); L.new(g.outputs[0], b.inputs["Emission Strength"])
    return m


def stage(h, w, path):
    bl.light("SUN", (-4, -5, 6), (0, 0, h * .5), 3.0, (1, .84, .7)); bl.light("AREA", (w, w, h * 2), (0, 0, h * .5), 90 * w, (.5, .7, 1), 2.0); bl.camera((w * 1.25, w * 1.35, h * 1.3), (0, 0, h * .42), 45); bl.world_color((.16, .17, .20), 1.0)
    os.makedirs(os.path.dirname(path), exist_ok=True); bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(path), compress=True); print("saved", os.path.basename(path), os.path.getsize(path) // 1024, "KB", flush=True)


def vehicle(name):
    bl.reset(); d = np.load(os.path.join(HOME, "build", "cars", name + ".npz")); lay = os.path.join(HOME, "build", "layers", "car_" + name)
    m = skin(name, lay + "_a.png", lay + "_n.png", True, dict(sedan=(.62, .10, .08), pickup=(.16, .30, .20), van=(.80, .82, .84), bus=(.95, .56, .05), truck=(.36, .37, .22)).get(name, (1, 1, 1)))
    for l, what in enumerate(("near", "far")):
        p, n, uv, f = (d[f"lod{l}_{k}"].copy() for k in ("pos", "nrm", "uv", "idx")); p, n = (np.stack([q[:, 0], -q[:, 2], q[:, 1]], 1) for q in (p, n)); uv[:, 1] = 1 - uv[:, 1]
        me = bpy.data.meshes.new(f"{name}_{what}"); me.from_pydata(p.tolist(), [], f.tolist()); me.materials.append(m); u = me.uv_layers.new(name="UVMap"); lv = np.zeros(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", lv); u.data.foreach_set("uv", uv[lv].astype(np.float32).ravel()); me.shade_smooth(); me.normals_split_custom_set_from_vertices([tuple(x) for x in n])
        ob = bpy.data.objects.new(me.name, me); bpy.context.scene.collection.objects.link(ob); ob.hide_set(l > 0); ob.hide_render = l > 0
    stage(float(p[:, 2].max()), float(np.ptp(p[:, 1])) * .8, os.path.join(HOME, "Blender", "vehicles", name + ".blend"))


def machines():
    out = os.path.join(HOME, "Blender", "weapons_and_machines"); os.makedirs(out, exist_ok=True)
    for n in MACHINES: shutil.copy(os.path.join(HOME, "build", "weapons", {"army_truck": "truck", "ironclad": "s9", "ironclad_cockpit": "s9_in"}.get(n, n) + ".blend"), os.path.join(out, n + ".blend"))
    bl.reset(); src = os.path.join(HOME, "Godot", "assets", "gadgets", "hive"); bpy.ops.import_scene.gltf(filepath=src + ".glb"); m = skin("hive", src + "_albedo.png", src + "_nre.png")
    for o in [o for o in bpy.data.objects if o.type == "MESH"]: o.name = "nest"; o.data.materials.clear(); o.data.materials.append(m)
    stage(2.4, 3.4, os.path.join(out, "nest.blend"))


if __name__ == "__main__":
    for k in sys.argv[1:] or ["walker", "runner", "bloater", "brute", "skitter", "stalker", "drifter", "matriarch", "screamer", "burrower", "harbinger", "survivor", "cars", "machines"]:
        if k == "cars": [vehicle(c) for c in CARS]
        elif k in CARS: vehicle(k)
        elif k == "machines": machines()
        else: build(k)

"""Blender helpers shared by the build scripts (run with the bpy module or blender --python)."""
import math, os, time
import bpy, bmesh
import numpy as np


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 16
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = "Standard"
    return sc


def make_mesh(name, verts, faces, collection=None, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(map(float, v)) for v in verts], [], [tuple(map(int, f)) for f in faces])
    me.update()
    if smooth:
        me.shade_smooth()
    ob = bpy.data.objects.new(name, me)
    (collection or bpy.context.scene.collection).objects.link(ob)
    return ob


def activate(ob, others=()):
    for o in bpy.context.view_layer.objects:
        if o: o.select_set(False)
    for o in others:
        o.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def apply_mod(ob, kind, **kw):
    m = ob.modifiers.new("m", kind)
    for k, v in kw.items():
        setattr(m, k, v)
    activate(ob)
    bpy.ops.object.modifier_apply(modifier=m.name)
    return ob


def co(ob):
    a = np.empty(len(ob.data.vertices) * 3, np.float32)
    ob.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def set_co(ob, a):
    ob.data.vertices.foreach_set("co", np.asarray(a, np.float32).ravel())
    ob.data.update()


def normals(ob):
    a = np.empty(len(ob.data.vertices) * 3, np.float32)
    ob.data.vertex_normals.foreach_get("vector", a)
    return a.reshape(-1, 3)


def set_color(ob, name, rgba):
    """Per-vertex colour attribute, float precision, used as raw (non-colour) data."""
    at = ob.data.attributes.get(name) or ob.data.attributes.new(name, "FLOAT_COLOR", "POINT")
    c = np.ones((len(ob.data.vertices), 4), np.float32)
    rgba = np.asarray(rgba, np.float32)
    c[:, :rgba.shape[1]] = rgba
    at.data.foreach_set("color", c.ravel())


def delete_verts(ob, mask):
    """Remove vertices where mask is true (and the faces using them)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.nonzero(mask)[0]], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def join(objs, name):
    activate(objs[0], objs[1:])
    bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


def tris(ob):
    ob.data.calc_loop_triangles()
    t = np.empty(len(ob.data.loop_triangles) * 3, np.int32)
    ob.data.loop_triangles.foreach_get("vertices", t)
    return t.reshape(-1, 3)


def emit_material(attr, name=None):
    m = bpy.data.materials.new(name or ("emit_" + attr))
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    a = nt.nodes.new("ShaderNodeAttribute")
    a.attribute_name = attr
    e = nt.nodes.new("ShaderNodeEmission")
    o = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(a.outputs["Color"], e.inputs["Color"])
    nt.links.new(e.outputs[0], o.inputs[0])
    return m


def bake(low, highs, size, kind="EMIT", samples=1, extrude=0.03, max_ray=0.08, margin=8, colorspace="Non-Color", attr=None):
    """Bake from the high-detail objects to `low`'s UVs. Returns an (h, w, 4) float array, row 0 at the top."""
    sc = bpy.context.scene
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    img = bpy.data.images.new("bake", size, size, alpha=False, float_buffer=True)
    img.colorspace_settings.name = colorspace
    mat = bpy.data.materials.new("bake_target")
    mat.use_nodes = True
    n = mat.node_tree.nodes.new("ShaderNodeTexImage")
    n.image = img
    mat.node_tree.nodes.active = n
    low.data.materials.clear()
    low.data.materials.append(mat)
    if attr:
        em = emit_material(attr)
        for h in highs:
            h.data.materials.clear()
            h.data.materials.append(em)
            for p in h.data.polygons:
                p.material_index = 0
    activate(low, highs)
    kw = {}
    if kind == "NORMAL":
        kw = dict(normal_space="TANGENT", normal_r="POS_X", normal_g="POS_Y", normal_b="POS_Z")
    bpy.ops.object.bake(type=kind, use_selected_to_active=bool(highs), cage_extrusion=extrude, max_ray_distance=max_ray,
                        margin=margin, margin_type="EXTEND", use_clear=True, **kw)
    px = np.empty(size * size * 4, np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(size, size, 4)[::-1].copy()


def save_png(path, arr):
    from PIL import Image
    a = np.clip(arr, 0, 1)
    Image.fromarray((a * 255 + 0.5).astype(np.uint8)).save(path)


def look_at(ob, target):
    from mathutils import Vector
    d = Vector(target) - ob.location
    ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def camera(loc, target, lens=50):
    c = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    bpy.context.scene.collection.objects.link(c)
    c.data.lens = lens
    c.location = loc
    look_at(c, target)
    bpy.context.scene.camera = c
    return c


def light(kind, loc, target, energy, color=(1, 1, 1), size=1.0):
    l = bpy.data.lights.new("l", kind)
    l.energy = energy
    l.color = color
    if kind == "AREA":
        l.size = size
    ob = bpy.data.objects.new("l", l)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = loc
    look_at(ob, target)
    return ob


def world_color(c, strength=1.0):
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (*c, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = strength
    bpy.context.scene.world = w


def render(path, w=640, h=640, samples=24):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = w, h, 100
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.filepath = path
    sc.render.image_settings.file_format = "PNG"
    t = time.time()
    bpy.ops.render.render(write_still=True)
    print("rendered", path, round(time.time() - t, 1), "s", flush=True)

"""High-detail sculpt -> game mesh: merge, decimate, unwrap, bake, write levels of detail."""
import numpy as np
import bpy, bmesh, time
import bl
from noise3 import smooth


def solid_shell(ob, thickness):
    """A closed copy of an open cloth surface, thickened inwards."""
    c = ob.copy()
    c.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(c)
    bl.apply_mod(c, "SOLIDIFY", thickness=thickness, offset=-1.0)
    return c


def merge_solid(objs, shells, voxel):
    """One watertight skin over everything. shells: {object name: thickness}."""
    parts = []
    for o in objs:
        if o.name.split(".")[0] in shells:
            parts.append(solid_shell(o, shells[o.name.split(".")[0]]))
        else:
            c = o.copy()
            c.data = o.data.copy()
            bpy.context.scene.collection.objects.link(c)
            parts.append(c)
    j = bl.join(parts, "solid")
    j.data.remesh_voxel_size = voxel
    j.data.remesh_voxel_adaptivity = 0
    bl.activate(j)
    bpy.ops.object.voxel_remesh()
    keep_largest(j)
    return j


def keep_largest(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen, comps = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, comp = [v], []
        seen.add(v)
        while stack:
            q = stack.pop()
            comp.append(q)
            for e in q.link_edges:
                w = e.other_vert(q)
                if w not in seen:
                    seen.add(w)
                    stack.append(w)
        comps.append(comp)
    comps.sort(key=len, reverse=True)
    kill = [v for c in comps[1:] if len(c) < len(comps[0]) * .02 for v in c]
    bmesh.ops.delete(bm, geom=kill, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def decimate(ob, target_tris, inflate=None):
    """inflate: per-vertex (centre xyz, scale). Parts scaled up while decimating keep more
    triangles; their true positions travel along as an attribute and are put back afterwards."""
    bl.apply_mod(ob, "TRIANGULATE")
    if inflate is not None:
        c, s = inflate
        p = bl.co(ob)
        at = ob.data.attributes.new("true_co", "FLOAT_VECTOR", "POINT")
        at.data.foreach_set("vector", p.ravel())
        bl.set_co(ob, c + (p - c) * s[:, None])
    bl.apply_mod(ob, "DECIMATE", decimate_type="COLLAPSE", ratio=target_tris / len(ob.data.polygons), use_collapse_triangulate=True)
    if inflate is not None:
        at = ob.data.attributes["true_co"]
        p = np.empty(len(ob.data.vertices) * 3, np.float32)
        at.data.foreach_get("vector", p)
        bl.set_co(ob, p.reshape(-1, 3))
        ob.data.attributes.remove(ob.data.attributes["true_co"])
    ob.data.shade_smooth()
    return ob


def unwrap(ob, size=1024, pad=6):
    import xatlas
    v = bl.co(ob)
    t = bl.tris(ob)
    n = bl.normals(ob)
    at = xatlas.Atlas()
    at.add_mesh(v, t.astype(np.uint32), n)
    co, po = xatlas.ChartOptions(), xatlas.PackOptions()
    co.max_iterations = 4
    co.max_cost = 4.0
    co.normal_seam_weight = 2.0
    po.resolution = size
    po.padding = pad
    po.bilinear = True
    po.create_image = False
    at.generate(co, po)
    vmap, idx, uv = at[0]
    print("  charts", at.chart_count, "utilisation %.2f" % at.utilization, "atlas", at.width, at.height, flush=True)
    # Rebuild the mesh with those UVs on its loops (vertices stay shared)
    me = ob.data
    lay = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    me.calc_loop_triangles()
    loops = np.empty(len(me.loop_triangles) * 3, np.int32)
    me.loop_triangles.foreach_get("loops", loops)
    out = np.zeros((len(me.loops), 2), np.float32)
    out[loops] = uv[idx.reshape(-1)]
    out[:, 1] = out[:, 1]
    lay.data.foreach_set("uv", out.ravel())
    return ob


def game_arrays(ob, weights_fn, max_bones=4):
    """Split vertices at UV seams. -> dict of arrays, triangle indices."""
    me = ob.data
    me.calc_loop_triangles()
    try:
        me.calc_tangents(uvmap="UVMap")
    except Exception as e:
        print("tangents", e)
    nl = len(me.loops)
    vi = np.empty(nl, np.int32); me.loops.foreach_get("vertex_index", vi)
    uv = np.empty(nl * 2, np.float32); me.uv_layers["UVMap"].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    nr = np.empty(nl * 3, np.float32); me.loops.foreach_get("normal", nr); nr = nr.reshape(-1, 3)
    tg = np.empty(nl * 3, np.float32); me.loops.foreach_get("tangent", tg); tg = tg.reshape(-1, 3)
    bs = np.empty(nl, np.float32); me.loops.foreach_get("bitangent_sign", bs)
    lt = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("loops", lt)
    key = np.concatenate([vi[:, None].astype(np.float64), np.round(uv * 8192), bs[:, None]], 1)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    # average the tangents of merged loops
    T = np.zeros((len(first), 3)); np.add.at(T, inv, tg)
    N = np.zeros((len(first), 3)); np.add.at(N, inv, nr)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    T -= N * (T * N).sum(1, keepdims=True)
    T /= np.linalg.norm(T, axis=1, keepdims=True) + 1e-9
    co = bl.co(ob)[vi[first]]
    bi, bw = weights_fn(co, max_bones)
    return dict(pos=co, nrm=N, tan=np.concatenate([T, bs[first][:, None]], 1), uv=uv[first], bone=bi, weight=bw,
                idx=inv[lt].reshape(-1, 3))


def bake_maps(low, highs, size, voxel, ao_samples=48, ray=0.06):
    t = time.time()
    kw = dict(extrude=ray * .5, max_ray=ray, margin=10)
    nrm = bl.bake(low, highs, size, "NORMAL", 1, **kw)[..., :3]
    col = bl.bake(low, highs, size, "EMIT", 1, attr="Col", **kw)[..., :3]
    orm = bl.bake(low, highs, size, "EMIT", 1, attr="Orm", **kw)[..., :3]
    emi = bl.bake(low, highs, size, "EMIT", 1, attr="Emi", **kw)[..., :3]
    for w in bpy.data.worlds:
        w.light_settings.distance = .35
    ao = bl.bake(low, highs, size, "AO", ao_samples, **kw)[..., 0]
    print("  baked in %.0f s" % (time.time() - t), flush=True)
    return dict(nrm=nrm, col=col, orm=orm, emi=emi, ao=ao)


def pack_textures(maps, path, emission_scale=1.0, ao_strength=.75):
    """albedo.png = colour with contact shadows, alpha = tint mask.  nre.png = normal xy, roughness, emission."""
    def to_srgb(c):
        c = np.clip(c, 0, 1)
        return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)
    from scipy.ndimage import gaussian_filter
    ao = gaussian_filter(maps["ao"], .8)
    ao = 1 - ao_strength * (1 - np.clip(ao * 1.15, 0, 1))
    emi = maps["emi"].max(-1)
    col = maps["col"] * ao[..., None]
    # Emissive parts keep their glow colour in the albedo map
    e = np.clip(emi, 0, 1)[..., None]
    glow = maps["emi"] / np.maximum(maps["emi"].max(-1, keepdims=True), 1e-4)
    col = np.where(e > .04, col * (1 - e) + glow * e, col)
    alb = np.concatenate([to_srgb(col), np.clip(maps["orm"][..., 1:2], .005, 1)], -1)      # never fully clear: lossy WebP throws away colour under zero alpha
    nre = np.concatenate([maps["nrm"][..., :2], maps["orm"][..., :1], np.clip(emi * emission_scale, .005, 1)[..., None]], -1)
    bl.save_png(path + "_albedo.png", alb)
    bl.save_png(path + "_nre.png", nre)

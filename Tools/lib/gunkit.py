"""Hard-surface kit for weapons and gadgets: profiles, bevels, slots, worn-metal materials, one-texture bake.

Blender axes: barrel along +Y, Z up, X right (so -Z forward once in Godot). Metres.
"""
import math
import numpy as np
import bpy, bmesh
from mathutils import Matrix, Vector
import bl

#        colour (linear)         rough metal  worn colour         wear  bump   glow
MATS = {
    "black":  ((.022, .023, .026), .44, .55, (.42, .42, .44), .55, .10, 0),
    "steel":  ((.085, .088, .095), .34, .95, (.50, .50, .52), .60, .08, 0),
    "bright": ((.42, .42, .43),    .26, 1.0, (.62, .62, .62), .30, .05, 0),
    "tan":    ((.225, .158, .092), .62, .0,  (.42, .33, .22), .42, .22, 0),
    "poly":   ((.017, .018, .020), .58, .0,  (.075, .075, .08), .35, .26, 0),
    "grip":   ((.015, .016, .017), .72, .0,  (.06, .06, .06), .30, 1.0, 0),
    "rubber": ((.011, .011, .012), .88, .0,  (.03, .03, .03), .20, .3, 0),
    "green":  ((.060, .075, .034), .55, .15, (.30, .30, .28), .60, .16, 0),
    "brass":  ((.62, .36, .10),    .24, 1.0, (.80, .55, .22), .30, .04, 0),
    "copper": ((.50, .19, .08),    .28, 1.0, (.75, .40, .20), .30, .04, 0),
    "red":    ((.36, .022, .014),  .45, .0,  (.60, .20, .16), .30, .08, 0),
    "yellow": ((.55, .32, .02),    .50, .1,  (.35, .33, .28), .50, .10, 0),
    "white":  ((.55, .55, .52),    .50, .0,  (.70, .70, .68), .10, .02, 0),
    "glass":  ((.010, .016, .022), .06, .2,  (.02, .03, .04), .0, .0, 0),
    "hide":   ((.050, .030, .075), .38, .15, (.20, .13, .30), .55, .9, 0),
    "bone":   ((.34, .29, .25),    .48, .0,  (.55, .50, .44), .40, .5, 0),
    "dot":    ((1.0, .05, .02),    .5, .0,   (1, .05, .02),   .0, .0, 1.0),
    "cyan":   ((.08, .75, 1.0),    .4, .0,   (.08, .75, 1.0), .0, .0, 1.0),
    "violet": ((.62, .16, 1.0),    .4, .0,   (.62, .16, 1.0), .0, .0, 1.0),
    "amber":  ((1.0, .42, .06),    .4, .0,   (1.0, .42, .06), .0, .0, 1.0),
    "lamp":   ((1.0, .84, .58),    .4, .0,   (1.0, .84, .58), .0, .0, 1.0),
    "sand":   ((.135, .092, .044), .62, .10, (.26, .25, .23), .85, .14, 0),
    "rust":   ((.150, .062, .028), .82, .25, (.32, .30, .28), .55, .55, 0),
    "iron":   ((.105, .118, .128), .50, .40, (.46, .46, .46), .95, .14, 0),
    "orange": ((.56, .125, .014),  .50, .05, (.30, .29, .28), .85, .10, 0),
    "lime":   ((.25, 1.0, .18),    .4, .0,   (.25, 1.0, .18), .0, .0, 1.0),
}


def rounded(pts, r, n=3):
    """Round the corners of a closed polygon. A point may carry its own radius as a third number."""
    out = []; m = len(pts)
    for i in range(m):
        p = np.array(pts[i][:2], float); rr = pts[i][2] if len(pts[i]) > 2 else r
        a = np.array(pts[i - 1][:2], float) - p; b = np.array(pts[(i + 1) % m][:2], float) - p; la, lb = np.linalg.norm(a), np.linalg.norm(b)
        k = min(rr, la * .48, lb * .48)
        if k < 1e-5: out.append(tuple(p)); continue
        p0, p1 = p + a / la * k, p + b / lb * k
        for t in np.linspace(0, 1, n + 1): out.append(tuple((1 - t) ** 2 * p0 + 2 * t * (1 - t) * p + t * t * p1))
    return out


class Gun:
    def __init__(self, name):
        self.name = name; self.parts = []; self.marks = {}; self.grp = "body"; self.col = bpy.context.scene.collection

    def _new(self, bm, mat, bev=0.0, seg=2, ang=32, M=None):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces); me = bpy.data.meshes.new("p"); bm.to_mesh(me); bm.free(); ob = bpy.data.objects.new("p", me); self.col.objects.link(ob)
        if M is not None: me.transform(M)
        ob["mat"] = mat; ob["grp"] = self.grp; ob["bev"] = bev; ob["seg"] = seg; ob["ang"] = ang; self.parts.append(ob); return ob

    def prof(self, pts, w, mat, x=0.0, bev=.0016, seg=2, r=0.0, n=3, taper=None):
        """Side view polygon (y, z), extruded across the gun."""
        P = rounded(pts, r, n) if r or any(len(p) > 2 for p in pts) else [p[:2] for p in pts]; bm = bmesh.new()
        A = [bm.verts.new((x - w / 2, y, z)) for y, z in P]; B = [bm.verts.new((x + w / 2, y, z)) for y, z in P]
        bm.faces.new(A); bm.faces.new(B[::-1])
        for i in range(len(P)): j = (i + 1) % len(P); bm.faces.new((A[i], A[j], B[j], B[i]))
        if taper:      # narrower towards the top: (z0, z1, factor)
            for v in bm.verts: k = np.clip((v.co.z - taper[0]) / (taper[1] - taper[0]), 0, 1); v.co.x = x + (v.co.x - x) * (1 + (taper[2] - 1) * k)
        return self._new(bm, mat, bev, seg)

    def plan(self, pts, z0, z1, mat, bev=.0014, seg=2, r=0.0, n=3):
        """Top view polygon (x, y), extruded upwards."""
        P = rounded(pts, r, n) if r else pts; bm = bmesh.new(); A = [bm.verts.new((a, b, z0)) for a, b in P]; B = [bm.verts.new((a, b, z1)) for a, b in P]; bm.faces.new(A); bm.faces.new(B[::-1])
        for i in range(len(P)): j = (i + 1) % len(P); bm.faces.new((A[i], A[j], B[j], B[i]))
        return self._new(bm, mat, bev, seg)

    def sect(self, pts, y0, y1, mat, bev=.0014, seg=2, r=0.0, n=3, s1=1.0, c=(0, 0)):
        """Front view polygon (x, z), extruded along the barrel. s1 scales the far end about c."""
        P = rounded(pts, r, n) if r else pts; bm = bmesh.new(); A = [bm.verts.new((a, y0, b)) for a, b in P]; B = [bm.verts.new((c[0] + (a - c[0]) * s1, y1, c[1] + (b - c[1]) * s1)) for a, b in P]; bm.faces.new(A); bm.faces.new(B[::-1])
        for i in range(len(P)): j = (i + 1) % len(P); bm.faces.new((A[i], A[j], B[j], B[i]))
        return self._new(bm, mat, bev, seg)

    def box(self, c, s, mat, bev=.0012, seg=2, rx=0, ry=0, rz=0):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); M = Matrix.Translation(Vector(c)) @ Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X") @ Matrix.Diagonal((*s, 1.0)); bmesh.ops.transform(bm, matrix=M, verts=bm.verts); return self._new(bm, mat, bev, seg)

    def lathe(self, prof, mat, x=0.0, z=0.0, n=20, bev=0.0, axis="Y", close=True, o=(0, 0, 0), roll=0.0):
        """prof: [(along, radius)]. Turned about the barrel axis (or X / Z). close="ring": a hoop with a hole, like a tyre."""
        bm = bmesh.new(); rings = []
        for a, r in prof:
            if r < 1e-6: rings.append([bm.verts.new((0, a, 0))])
            else: rings.append([bm.verts.new((math.cos(roll + 2 * math.pi * i / n) * r, a, math.sin(roll + 2 * math.pi * i / n) * r)) for i in range(n)])
        for A, B in zip(rings, rings[1:] + rings[:1] if close == "ring" else rings[1:]):
            for i in range(n):
                j = (i + 1) % n
                if len(A) == 1 and len(B) == 1: continue
                if len(A) == 1: bm.faces.new((A[0], B[i], B[j]))
                elif len(B) == 1: bm.faces.new((A[i], A[j], B[0]))
                else: bm.faces.new((A[i], A[j], B[j], B[i]))
        if close and close != "ring":
            if len(rings[0]) > 1: bm.faces.new(rings[0])
            if len(rings[-1]) > 1: bm.faces.new(rings[-1])
        M = Matrix.Translation(Vector((x + o[0], o[1], z + o[2])))
        if axis == "X": M = M @ Matrix.Rotation(-math.pi / 2, 4, "Z")
        if axis == "Z": M = M @ Matrix.Rotation(math.pi / 2, 4, "X")
        bmesh.ops.transform(bm, matrix=M, verts=bm.verts); return self._new(bm, mat, bev, 1, 40)

    def cyl(self, a, b, r0, mat, r1=None, n=18, bev=.0008):
        a, b = Vector(a), Vector(b); L = (b - a).length; r1 = r0 if r1 is None else r1; e = min(bev, L * .3, r0 * .4); bm = bmesh.new(); pr = [(0, r0 - e), (e, r0), (L - e, r1), (L, r1 - e)] if bev else [(0, r0), (L, r1)]; rings = [[bm.verts.new((math.cos(2 * math.pi * i / n) * r, h, math.sin(2 * math.pi * i / n) * r)) for i in range(n)] for h, r in pr]
        for A, B in zip(rings, rings[1:]):
            for i in range(n): j = (i + 1) % n; bm.faces.new((A[i], A[j], B[j], B[i]))
        bm.faces.new(rings[0]); bm.faces.new(rings[-1]); q = Vector((0, 1, 0)).rotation_difference((b - a).normalized()); bmesh.ops.transform(bm, matrix=Matrix.Translation(a) @ q.to_matrix().to_4x4(), verts=bm.verts); return self._new(bm, mat, 0, 1, 40)

    def bend(self, pts, r, mat, n=8, flat=1.0):
        """A rod through a list of points."""
        P = [Vector(p) for p in pts]; bm = bmesh.new(); rings = []; up = Vector((1, 0, 0))
        for i, p in enumerate(P):
            t = ((P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)])).normalized(); u = (up - t * up.dot(t)); u = u.normalized() if u.length > .1 else Vector((0, 0, 1)); v = t.cross(u); rr = r[i] if hasattr(r, "__len__") else r; rings.append([bm.verts.new(p + u * math.cos(2 * math.pi * k / n) * rr * flat + v * math.sin(2 * math.pi * k / n) * rr) for k in range(n)])
        for A, B in zip(rings, rings[1:]):
            for i in range(n): j = (i + 1) % n; bm.faces.new((A[i], A[j], B[j], B[i]))
        bm.faces.new(rings[0]); bm.faces.new(rings[-1]); return self._new(bm, mat, 0, 1, 60)

    def loft(self, secs, mat, n=18, power=2.6, cap=True):
        """Skin over cross-sections: (y, half width, z low, z high[, power])."""
        bm = bmesh.new(); rings = []
        for q in secs:
            y, w, a, b = q[:4]; pw = q[4] if len(q) > 4 else power; cz, h = (a + b) / 2, (b - a) / 2; ring = []
            for i in range(n):
                t = 2 * math.pi * i / n; c, s_ = math.cos(t), math.sin(t); ring.append(bm.verts.new((math.copysign(abs(c) ** (2 / pw), c) * w, y, cz + math.copysign(abs(s_) ** (2 / pw), s_) * h)))
            rings.append(ring)
        for A, B in zip(rings, rings[1:]):
            for i in range(n): j = (i + 1) % n; bm.faces.new((A[i], A[j], B[j], B[i]))
        if cap: bm.faces.new(rings[0]); bm.faces.new(rings[-1])
        return self._new(bm, mat, 0, 1, 40)

    def beam(self, a, b, w, h, mat, bev=.0014, seg=2, up=(0, 0, 1)):
        """A square bar from a to b, w wide and h high."""
        a, b, up = Vector(a), Vector(b), Vector(up); d = (b - a).normalized(); x = d.cross(up).normalized(); z = x.cross(d); bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
        M = Matrix.Translation((a + b) / 2) @ Matrix((x, d, z)).transposed().to_4x4() @ Matrix.Diagonal((w, (b - a).length, h, 1.0)); bmesh.ops.transform(bm, matrix=M, verts=bm.verts); return self._new(bm, mat, bev, seg)

    def rail(self, y0, y1, z, x=0.0, mat="black", w=.0212, up=1):
        """Picatinny rail."""
        self.sect([(x - w * .37, z), (x + w * .37, z), (x + w * .5, z + .0035 * up), (x + w * .37, z + .0058 * up), (x - w * .37, z + .0058 * up), (x - w * .5, z + .0035 * up)][:: up], y0, y1, mat, bev=0)
        k = int((y1 - y0) / .0100)
        for i in range(k): self.box((x, y0 + .005 + i * .0100, z + .0072 * up), (w * .76, .0052, .0036), mat, bev=.0005, seg=1)

    def cut(self, ob, boxes):
        """Subtract boxes [(centre, size)] from a part."""
        bm = bmesh.new()
        for b in boxes: c, s = b[:2]; ge = bmesh.ops.create_cube(bm, size=1.0); bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ (Matrix.Rotation(b[2], 4, "X") if len(b) > 2 else Matrix.Identity(4)) @ Matrix.Diagonal((*s, 1.0)), verts=ge["verts"])
        me = bpy.data.meshes.new("cut"); bm.to_mesh(me); bm.free(); cu = bpy.data.objects.new("cut", me); self.col.objects.link(cu); bl.apply_mod(ob, "BOOLEAN", operation="DIFFERENCE", object=cu, solver="EXACT"); bpy.data.objects.remove(cu); return ob

    def screws(self, pts, x, mat="steel", r=.0022):
        for y, z in pts: self.cyl((x, y, z), (x + math.copysign(.0009, x), y, z), r, mat, n=8, bev=.0003)

    def mark(self, name, p): self.marks[name] = tuple(p)

    # ---- finishing ------------------------------------------------------
    def finish(self, size=1024, budget=9000, rough_samples=6):
        import xatlas
        groups = sorted({o["grp"] for o in self.parts}); names = sorted({o["mat"] for o in self.parts})
        for o in self.parts:
            if o["bev"] > 0: bl.apply_mod(o, "BEVEL", width=o["bev"], segments=1 if o["bev"] < getattr(self, "plain", 0) else o["seg"], limit_method="ANGLE", angle_limit=math.radians(o["ang"]), harden_normals=False, use_clamp_overlap=True)
            bl.apply_mod(o, "TRIANGULATE"); g = o.data.attributes.new("grp", "INT", "FACE"); g.data.foreach_set("value", np.full(len(o.data.polygons), groups.index(o["grp"]), np.int32)); o.data.materials.clear()
            for n in names: o.data.materials.append(self._mat(n))
            o.data.polygons.foreach_set("material_index", np.full(len(o.data.polygons), names.index(o["mat"]), np.int32)); o.data.shade_smooth()
        ob = bl.join(self.parts, self.name); ob.data.set_sharp_from_angle(angle=math.radians(38)); bl.apply_mod(ob, "WEIGHTED_NORMAL", keep_sharp=True, weight=60); print(self.name, "tris", len(ob.data.polygons), flush=True)
        # unwrap
        me = ob.data; me.calc_loop_triangles(); lt = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("loops", lt); nl = len(me.loops); vi = np.empty(nl, np.int32); me.loops.foreach_get("vertex_index", vi); P = bl.co(ob); at = xatlas.Atlas(); at.add_mesh(P, vi[lt].reshape(-1, 3).astype(np.uint32)); co, po = xatlas.ChartOptions(), xatlas.PackOptions(); co.max_iterations = 3; co.normal_deviation_weight = 1.2; co.normal_seam_weight = 1.0; co.max_cost = 3.0; po.resolution = size; po.padding = 3; po.bilinear = True; at.generate(co, po); _, idx, uv = at[0]; print("  charts", at.chart_count, "use %.2f" % at.utilization, at.width, at.height, flush=True)
        lay = me.uv_layers.new(name="UVMap"); out = np.zeros((nl, 2), np.float32); out[lt] = uv[idx.reshape(-1)]; lay.data.foreach_set("uv", out.ravel()); self.ob = ob; self.groups = groups; return ob

    def _mat(self, name):
        m = bpy.data.materials.get("G_" + name)
        if m: return m
        col, rough, metal, wcol, wear, bump, glow = MATS[name]; m = bpy.data.materials.new("G_" + name); m.use_nodes = True; nt = m.node_tree; N = nt.nodes; L = nt.links; N.clear()
        def node(t, **kw):
            n = N.new(t)
            for k, v in kw.items(): setattr(n, k, v)
            return n
        def math_(op, a, b=None, c=None, clamp=False):
            n = node("ShaderNodeMath", operation=op, use_clamp=clamp)
            for i, v in enumerate((a, b, c)):
                if v is None: continue
                if isinstance(v, (int, float)): n.inputs[i].default_value = v
                else: L.new(v, n.inputs[i])
            return n.outputs[0]
        def ramp(v, a, b): n = node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP"); L.new(v, n.inputs[0]); n.inputs[1].default_value = a; n.inputs[2].default_value = b; return n.outputs[0]
        def mixc(f, a, b):
            n = node("ShaderNodeMix", data_type="RGBA"); L.new(f, n.inputs[0])
            for i, v in ((6, a), (7, b)):
                if isinstance(v, tuple): n.inputs[i].default_value = (*v, 1)
                else: L.new(v, n.inputs[i])
            return n.outputs[2]
        tc = node("ShaderNodeTexCoord"); geo = node("ShaderNodeNewGeometry"); bv = node("ShaderNodeBevel", samples=6); bv.inputs["Radius"].default_value = .0016; dp = node("ShaderNodeVectorMath", operation="DOT_PRODUCT"); L.new(geo.outputs["Normal"], dp.inputs[0]); L.new(bv.outputs[0], dp.inputs[1]); edge = math_("SUBTRACT", 1.0, dp.outputs["Value"]); ao = node("ShaderNodeAmbientOcclusion", samples=12); ao.inputs["Distance"].default_value = .010; cav = math_("SUBTRACT", 1.0, ao.outputs["AO"])
        def noise(scale, detail=4, stretch=None):
            n = node("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = scale; n.inputs["Detail"].default_value = detail
            if stretch: mp = node("ShaderNodeMapping"); mp.inputs["Scale"].default_value = stretch; L.new(tc.outputs["Object"], mp.inputs[0]); L.new(mp.outputs[0], n.inputs["Vector"])
            else: L.new(tc.outputs["Object"], n.inputs["Vector"])
            return n.outputs[0]
        big, fine, scr = noise(28), noise(420, 3), noise(1.0, 3, (1500, 90, 1500)); open_ = ramp(ao.outputs["AO"], .55, .95); w = math_("MULTIPLY", ramp(math_("ADD", math_("MULTIPLY", edge, 5.0), math_("MULTIPLY", big, .9)), 1.12 - wear * .75, 1.42 - wear * .75), open_); s = math_("MULTIPLY", ramp(scr, .64, .74), .28 * wear); wmask = math_("MAXIMUM", w, s, clamp=True) if wear else math_("MULTIPLY", w, 0.0); dirt = math_("MULTIPLY", ramp(cav, .18, .75), .72)
        var = math_("ADD", .78, math_("MULTIPLY", big, .44)); base = node("ShaderNodeVectorMath", operation="SCALE"); base.inputs[0].default_value = col; L.new(var, base.inputs["Scale"]); c = mixc(wmask, base.outputs[0], wcol); c = mixc(dirt, c, (.012, .010, .008)) if not glow else node_rgb(node, col)
        r = math_("ADD", rough - .10, math_("MULTIPLY", big, .20)); r = math_("ADD", r, math_("MULTIPLY", dirt, .30)); r = math_("ADD", math_("MULTIPLY", r, math_("SUBTRACT", 1.0, wmask)), math_("MULTIPLY", wmask, .32), clamp=True); mt = math_("ADD", math_("MULTIPLY", math_("SUBTRACT", 1.0, wmask), metal), math_("MULTIPLY", wmask, 1.0 if metal > .1 else 0.0), clamp=True); mt = math_("MULTIPLY", mt, math_("SUBTRACT", 1.0, dirt))
        em = node("ShaderNodeEmission"); out = node("ShaderNodeOutputMaterial"); bu = node("ShaderNodeBump"); bu.inputs["Strength"].default_value = min(1.0, bump); bu.inputs["Distance"].default_value = .00035; L.new(fine if bump < .8 else noise(900, 1), bu.inputs["Height"]); L.new(bv.outputs[0], bu.inputs["Normal"]); df = node("ShaderNodeBsdfDiffuse"); L.new(bu.outputs[0], df.inputs["Normal"]); m["glow"] = glow
        self.sock = getattr(self, "sock", {}); SOCK[m.name] = dict(col=c, rough=r, metal=mt, em=em, out=out, df=df, glow=glow); return m

    def bake(self, path, size=1024, ao_strength=.65):
        ob = self.ob; me = ob.data; sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.use_denoising = False
        res = {}
        for ch, smp in (("col", 12), ("rough", 8), ("metal", 8), ("glow", 1), ("nrm", 12), ("ao", 32)):
            img = bpy.data.images.new("bk", size, size, alpha=False, float_buffer=True); img.colorspace_settings.name = "Non-Color"
            for m in me.materials:
                s = SOCK[m.name]; nt = m.node_tree; t = nt.nodes.get("TARGET") or nt.nodes.new("ShaderNodeTexImage"); t.name = "TARGET"; t.image = img; nt.nodes.active = t
                if ch in ("nrm", "ao"): nt.links.new(s["df"].outputs[0], s["out"].inputs[0]); continue
                nt.links.new(s["em"].outputs[0], s["out"].inputs[0])
                if ch == "glow":
                    for l in list(s["em"].inputs["Color"].links): nt.links.remove(l)
                    s["em"].inputs["Color"].default_value = (s["glow"],) * 3 + (1,)
                else: nt.links.new(s[ch], s["em"].inputs["Color"])
            sc.cycles.samples = smp; bl.activate(ob); kw = dict(normal_space="TANGENT") if ch == "nrm" else {}
            for w in bpy.data.worlds: w.light_settings.distance = .09
            bpy.ops.object.bake(type={"nrm": "NORMAL", "ao": "AO"}.get(ch, "EMIT"), margin=6, margin_type="EXTEND", use_clear=True, **kw); px = np.empty(size * size * 4, np.float32); img.pixels.foreach_get(px); res[ch] = px.reshape(size, size, 4)[::-1].copy(); bpy.data.images.remove(img)
        ao = 1 - ao_strength * (1 - np.clip(res["ao"][..., 0] * 1.1, 0, 1)); g = res["glow"][..., 0:1]; c = res["col"][..., :3] * np.where(g > .5, 1, ao[..., None]); c = np.clip(c, 0, 1); c = np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)
        bl.save_png(path + "_albedo.png", np.concatenate([c, np.clip(g, .004, 1)], -1)); bl.save_png(path + "_nre.png", np.concatenate([res["nrm"][..., :2], res["rough"][..., :1], np.clip(res["metal"][..., :1], .004, 1)], -1)); print("  baked", self.name, flush=True)

    def export(self, path, scale=1.0):
        """Split back into moving groups and write a .glb (textures stay outside)."""
        ob = self.ob; me = ob.data; me.transform(Matrix.Scale(scale, 4)) if scale != 1.0 else None; root = bpy.data.objects.new(self.name, None); self.col.objects.link(root); a = np.empty(len(me.polygons), np.int32); me.attributes["grp"].data.foreach_get("value", a); outs = [root]; mat = bpy.data.materials.new("gun"); mat.use_nodes = True
        for gi, g in enumerate(self.groups):
            c = ob.copy(); c.data = me.copy(); self.col.objects.link(c); c.name = g; nr = np.empty(len(me.loops) * 3, np.float32); me.loops.foreach_get("normal", nr); nr = nr.reshape(-1, 3); at = c.data.attributes.new("ln", "FLOAT_VECTOR", "CORNER"); at.data.foreach_set("vector", nr.ravel())
            bm = bmesh.new(); bm.from_mesh(c.data); bm.faces.ensure_lookup_table(); bmesh.ops.delete(bm, geom=[f for f, v in zip(bm.faces, a) if v != gi], context="FACES"); bm.to_mesh(c.data); bm.free(); ln = np.empty(len(c.data.loops) * 3, np.float32); c.data.attributes["ln"].data.foreach_get("vector", ln); c.data.normals_split_custom_set(ln.reshape(-1, 3).tolist())
            for n in ("ln", "grp"): c.data.attributes.remove(c.data.attributes[n])
            c.data.materials.clear(); c.data.materials.append(mat); c.data.polygons.foreach_set("material_index", np.zeros(len(c.data.polygons), np.int32)); c.parent = root; outs.append(c)
        for k, p in self.marks.items(): e = bpy.data.objects.new(k, None); e.location = [v * scale for v in p]; self.col.objects.link(e); e.parent = root; outs.append(e)
        bl.activate(root, outs); bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True, export_normals=True, export_tangents=True, export_materials="PLACEHOLDER", export_animations=False)


SOCK = {}


def node_rgb(node, col):
    n = node("ShaderNodeRGB"); n.outputs[0].default_value = (*col, 1); return n.outputs[0]

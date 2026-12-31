"""The medals: struck metal and enamel, rendered in Blender, all on one sheet for the game.
python3 build_medals.py [names] [--draft]   -> Godot/assets/ui/medals.png  (and medals.json with their places)"""
import json, math, os, sys
import bpy, cv2
import numpy as np
from mathutils import Vector
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Godot", "assets", "ui")
CELL, COLS = 160, 8
DRAFT = "--draft" in sys.argv

ICONS = ["uav", "freeze", "strike", "sentry", "drive", "heli", "jugger", "gunship", "nuke", "scrap", "core", "relay", "nest", "person", "cell", "bolt", "bomb", "pod", "bag", "cross", "yard", "skull", "melee", "grenade", "bullet", "scope", "jump", "crouch", "reload", "swap", "pause",
         "hammer", "truck", "paw", "trophy", "medal", "gun", "wheel", "exit", "heart", "fist", "rocket", "s9", "lock", "tick", "flame", "scream", "wing", "car", "clock", "crown", "tent", "arrows", "worm", "eye"]
SHEET = np.array(Image.open(os.path.join(OUT, "shapes.png")).convert("RGBA")).astype(np.float32) / 255

# plate: metal colour, enamel colour, what stands behind it
PLATES = {
    "bronze": dict(metal=(0.62, 0.27, 0.10), field=(0.055, 0.022, 0.012), sign=(0.95, 0.52, 0.25), shape="hex", back=""),
    "silver": dict(metal=(0.62, 0.66, 0.74), field=(0.010, 0.035, 0.085), sign=(0.95, 0.97, 1.0), shape="shield", back=""),
    "gold": dict(metal=(1.0, 0.56, 0.11), field=(0.060, 0.016, 0.004), sign=(1.0, 0.72, 0.25), shape="shield", back="laurel"),
    "ruby": dict(metal=(1.0, 0.56, 0.13), field=(0.36, 0.006, 0.010), sign=(1.0, 0.80, 0.42), shape="hex", back="burst"),
    "void": dict(metal=(0.90, 0.72, 1.0), field=(0.11, 0.004, 0.32), sign=(0.93, 0.98, 1.0), shape="hex", back="wings"),
}

# name: plate, [(icon, x, y, size, turned)]
def skulls(*at): return [("skull", x, y, s, 0) for x, y, s in at]
MEDALS = {
    "double": ("bronze", skulls((-.27, 0, .40), (.27, 0, .40))),
    "triple": ("silver", skulls((-.27, -.20, .36), (.27, -.20, .36), (0, .28, .36))),
    "quad": ("gold", skulls((-.27, -.22, .33), (.27, -.22, .33), (-.27, .24, .33), (.27, .24, .33))),
    "mega": ("gold", skulls((0, .02, .37), (-.36, .28, .24), (.36, .28, .24), (-.33, -.27, .24), (.33, -.27, .24))),
    "massacre": ("ruby", [("skull", 0, -.12, .47, 0), ("flame", -.36, .36, .28, 14), ("flame", 0, .43, .32, 0), ("flame", .36, .36, .28, -14)]),
    "slaughter": ("ruby", [("skull", 0, -.15, .50, 0), ("crown", 0, .40, .42, 0)]),
    "extinction": ("void", [("skull", 0, -.12, .54, 0), ("crown", 0, .44, .40, 0)]),
    "collateral": ("silver", [("bullet", 0, .02, .60, 0)]),
    "skewer": ("gold", [("bullet", -.24, .02, .50, 0), ("bullet", .06, .02, .50, 0), ("bullet", .34, .02, .50, 0)]),
    "heads": ("gold", [("scope", 0, 0, .74, 0), ("skull", 0, 0, .30, 0)]),
    "long": ("silver", [("scope", 0, .02, .62, 0)]),
    "close": ("bronze", [("gun", 0, .0, .64, 0)]),
    "knife": ("silver", [("melee", 0, .02, .60, 0)]),
    "air": ("silver", [("wing", 0, .05, .60, 0)]),
    "blast": ("silver", [("bomb", 0, .02, .58, 0)]),
    "demolition": ("ruby", [("bomb", 0, -.06, .56, 0), ("flame", -.42, .36, .22, 12), ("flame", .44, .30, .22, -12)]),
    "road": ("silver", [("truck", 0, .02, .60, 0)]),
    "fetch": ("bronze", [("paw", 0, 0, .58, 0)]),
    "last": ("bronze", [("bullet", 0, .02, .58, 45)]),
    "hush": ("gold", [("scream", 0, .02, .56, 0)]),
    "worm": ("gold", [("worm", 0, .02, .58, 0)]),
    "brink": ("ruby", [("heart", 0, -.02, .56, 0)]),
    "ice": ("silver", [("freeze", 0, .02, .62, 0)]),
    "barbecue": ("silver", [("flame", 0, .04, .62, 0)]),
    "elite": ("gold", [("crown", 0, .02, .58, 0)]),
    "boss": ("void", [("skull", 0, .02, .66, 0)]),
    "bag": ("silver", [("bag", 0, .04, .56, 0)]),
    "first": ("bronze", [("strike", 0, 0, .54, 0)]),
    "clean": ("gold", [("jugger", 0, .02, .56, 0)]),
    "home": ("gold", [("person", -.32, -.02, .44, 0), ("person", .32, -.02, .44, 0), ("person", 0, .04, .56, 0)]),
    "wall": ("gold", [("yard", 0, .04, .58, 0)]),
    "bounty": ("gold", [("medal", 0, .02, .58, 0)]),
    "drop": ("void", [("s9", 0, .10, .50, 0), ("strike", 0, -.52, .22, 0)]),
    "stomp": ("void", [("s9", 0, .02, .60, 0)]),
}


# ---------------------------------------------------------------- shapes

_seen = {}
def outline(icon):
    """The icon's white parts as closed lines, -1..1"""
    if icon not in _seen:
        i = ICONS.index(icon)
        x, y = i % 10 * 192, i // 10 * 192 + (256 if i >= 40 else 0)
        a = SHEET[y:y + 192, x:x + 192]
        m = a[..., 0] * a[..., 3]
        m = cv2.GaussianBlur(cv2.resize(m, (768, 768), interpolation=cv2.INTER_CUBIC), (0, 0), 2.4)
        cs, tree = cv2.findContours((m > 0.5).astype(np.uint8), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
        out = []
        for c in cs:
            if cv2.contourArea(c) < 60: continue
            c = cv2.approxPolyDP(c, 1.3, True)[:, 0, :].astype(np.float32)
            if len(c) >= 3: out.append(np.stack([(c[:, 0] - 383.5) / 312, (383.5 - c[:, 1]) / 312], 1))
        _seen[icon] = out
    return _seen[icon]

def ring(n, r, turn=0.0, r2=None):
    return [((r if r2 is None or i % 2 == 0 else r2) * math.cos(turn + i / n * math.tau), (r if r2 is None or i % 2 == 0 else r2) * math.sin(turn + i / n * math.tau)) for i in range(n)]

def shield(k=1.0):
    p = [(0, .98), (.30, .88), (.80, .80), (.86, .20), (.74, -.30), (.42, -.74), (0, -1.0)]
    return [(x * k, y * k) for x, y in p + [(-x, y) for x, y in p[1:-1]][::-1]]

SHAPES = {"hex": lambda k: ring(6, 1.0 * k, math.pi / 6 + math.pi / 3), "shield": shield}


def curve(name, lines, depth, bevel, mat, z=0.0, res=2, root=None):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "2D"; cu.fill_mode = "BOTH"; cu.extrude = depth; cu.bevel_depth = bevel; cu.bevel_resolution = res
    for l in lines:
        s = cu.splines.new("POLY"); s.points.add(len(l) - 1)
        for i, (x, y) in enumerate(l): s.points[i].co = (float(x), float(y), 0, 1)
        s.use_cyclic_u = True
    o = bpy.data.objects.new(name, cu); o.location.z = z
    o.data.materials.append(mat); bpy.context.collection.objects.link(o)
    if root: o.parent = root
    return o


_mats = {}
def metal(name, color, rough, metallic=1.0, coat=0.0):
    if name in _mats: return _mats[name]
    m = bpy.data.materials.new(name); m.use_nodes = True
    n = m.node_tree.nodes; b = n["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1); b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough; b.inputs["Coat Weight"].default_value = coat; b.inputs["Coat Roughness"].default_value = 0.08
    # the slightest unevenness, as on struck metal
    t = n.new("ShaderNodeTexNoise"); t.inputs["Scale"].default_value = 9; t.inputs["Detail"].default_value = 6
    k = n.new("ShaderNodeBump"); k.inputs["Strength"].default_value = 0.10 if metallic > .5 else 0.03; k.inputs["Distance"].default_value = 0.05
    m.node_tree.links.new(t.outputs["Fac"], k.inputs["Height"]); m.node_tree.links.new(k.outputs["Normal"], b.inputs["Normal"])
    _mats[name] = m
    return m


def scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"; s.cycles.device = "CPU"; s.cycles.samples = 24 if DRAFT else 96
    s.cycles.use_denoising = True; s.cycles.max_bounces = 4
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = CELL * 2; s.render.resolution_percentage = 50 if DRAFT else 100
    s.render.image_settings.file_format = "PNG"; s.render.image_settings.color_mode = "RGBA"
    s.view_settings.view_transform = "AgX"; s.view_settings.look = "AgX - Very High Contrast"; s.view_settings.exposure = 0.35
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 2.62
    cam.location = (0, 0, 6); bpy.context.collection.objects.link(cam); s.camera = cam
    # Something for the metal to mirror: a bright sky above, a warm floor below, and a dark line between
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True
    n = w.node_tree.nodes; l = w.node_tree.links
    g = n.new("ShaderNodeTexCoord"); x = n.new("ShaderNodeSeparateXYZ"); r = n.new("ShaderNodeValToRGB")
    mp = n.new("ShaderNodeMapRange"); mp.inputs["From Min"].default_value = -1
    l.new(g.outputs["Generated"], x.inputs[0]); l.new(x.outputs["Y"], mp.inputs["Value"]); l.new(mp.outputs[0], r.inputs[0]); l.new(r.outputs[0], n["Background"].inputs[0])
    e = r.color_ramp.elements; e[0].color = (.42, .20, .10, 1); e[1].color = (.75, .88, 1.0, 1)
    for p, c in ((.36, (.10, .05, .05, 1)), (.47, (.02, .02, .035, 1)), (.56, (.10, .12, .2, 1)), (.70, (.55, .66, .9, 1)), (.78, (.12, .16, .28, 1))):
        q = e.new(p); q.color = c
    n["Background"].inputs[1].default_value = 0.85
    for at, size, power, c in (((-3.2, 4.0, 4.6), 2.2, 420, (1, .97, .92)), ((3.6, 1.2, 3.4), 1.6, 120, (.75, .85, 1)), ((0, -4.2, 2.6), 2.4, 110, (1, .7, .45))):
        d = bpy.data.lights.new("a", "AREA"); d.size = size; d.energy = power; d.color = c
        o = bpy.data.objects.new("a", d); o.location = at; bpy.context.collection.objects.link(o)
        o.rotation_euler = (-Vector(at)).to_track_quat("-Z", "Y").to_euler()


def feather_wing(side):
    out = []
    for i in range(5):
        a = math.radians(62 - i * 23); L = 1.18 - i * .10; w = .13
        d = Vector((math.cos(a), math.sin(a))); n = Vector((-d.y, d.x)); o = Vector((.30, .02 - i * .05))
        p = [o - n * w * .7, o + d * L * .72 - n * w * 1.1, o + d * L + n * w * .4, o + d * L * .70 + n * w * 1.05, o + n * w * .8]
        out.append([(side * q.x, q.y) for q in p])
    return out


def build(name):
    plate, signs = MEDALS[name]
    P = PLATES[plate]
    root = bpy.data.objects.new("medal", None); bpy.context.collection.objects.link(root)
    M = metal(plate, P["metal"], .20); D = metal(plate + "_b", tuple(c * .42 for c in P["metal"]), .42)
    F = metal(plate + "_f", P["field"], .22, 0.0, 1.0); S = metal(plate + "_s", P["sign"], .16)
    big = SHAPES[P["shape"]]
    k = .84 if P["back"] else .98
    if P["back"] == "burst":
        curve("burst", [ring(32, 1.16, 0, .92)], .03, .018, D, -.12, 1, root)
        curve("burst2", [ring(16, 1.02, .196, .80)], .03, .02, M, -.04, 1, root)
    elif P["back"] == "wings":
        for s in (-1, 1):
            for i, l in enumerate(feather_wing(s)):
                o = curve("feather", [l], .018, .024, M if i % 2 == 0 else D, -.10 - i * .012, 2, root); o.location.y = .06
        k = .80
    elif P["back"] == "laurel":
        for s in (-1, 1):
            for i in range(8):
                a = math.radians(-78 + i * 19); c = Vector((math.cos(a) * .98, math.sin(a) * .98 - .02))
                for q, turn in ((0, .55), (1, -.35)):
                    d = Vector((math.cos(a + math.pi / 2 - turn), math.sin(a + math.pi / 2 - turn))); n = Vector((-d.y, d.x)); L = .27
                    p = [c, c + d * L * .35 + n * .065, c + d * L, c + d * L * .35 - n * .065]
                    curve("leaf", [[(s * v.x, v.y) for v in p]], .012, .018, M if q else D, -.08 + q * .03, 1, root)
        k = .82
    curve("plate", [big(k)], .07, .045, M, 0, 3, root)
    curve("groove", [big(k * .91), big(k * .865)], .012, .008, D, .098, 1, root)
    curve("field", [big(k * .83)], .012, .012, F, .098, 1, root)
    curve("lip", [big(k * .85), big(k * .80)], .02, .014, S, .108, 2, root)
    for j, (icon, x, y, s, turn) in enumerate(signs):
        s *= k * 1.03; c, q = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        ls = [[((px * c - py * q) * s + x * k, (px * q + py * c) * s + y * k) for px, py in l] for l in outline(icon)]
        # a dark edge under it keeps it readable when it is small
        curve("shade", ls, .004, .045 * k, metal("dark", (.004, .004, .006), .6, 0.0), .112 + j * .012, 1, root)
        curve("sign", ls, .040, .020 * k, S, .150 + j * .020, 3, root)
    root.rotation_euler = (math.radians(-13), math.radians(9), 0)
    return root


def render(name, path):
    scene(); _mats.clear(); build(name)
    bpy.context.scene.render.filepath = path; bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    want = [a for a in sys.argv[1:] if not a.startswith("--")] or list(MEDALS)
    tmp = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "build", "medals"); os.makedirs(tmp, exist_ok=True)
    for n in want:
        render(n, f"{tmp}/{n}.png"); print("medal", n, flush=True)
    if want == list(MEDALS) or "--sheet" in sys.argv:
        rows = -(-len(MEDALS) // COLS)
        S = Image.new("RGBA", (COLS * CELL, rows * CELL))
        for i, n in enumerate(MEDALS):
            S.paste(Image.open(f"{tmp}/{n}.png").convert("RGBA").resize((CELL, CELL), Image.LANCZOS), (i % COLS * CELL, i // COLS * CELL))
        S.save(os.path.join(OUT, "medals.png")); json.dump(list(MEDALS), open(os.path.join(OUT, "medals.json"), "w")); print("sheet", S.size)

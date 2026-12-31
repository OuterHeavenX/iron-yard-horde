"""The gunsmith's parts: silencer, brake, magnifier, laser, grip, thermal unit. All on one small texture.
python3 build_parts.py [--draft]  -> Godot/assets/guns/parts.glb + _albedo + _nre
Each one is its own group, modelled where it is bolted on: +Y forwards, Z up."""
import math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
import bpy, bl
from gunkit import Gun
OUT = os.path.join(HERE, "..", "Godot", "assets", "guns")


def parts(g):
    """everything on one sheet"""
    # a can for the muzzle: its back end sits at the tip of the barrel
    g.grp = "silencer"
    s = g.lathe([(-.012, .0110), (-.010, .0165), (.000, .0190), (.150, .0190), (.156, .0172), (.157, .0060)], "poly", 0, 0, 26)
    g.cut(s, [((0, .158, 0), (.0100, .04, .0100))])
    for y in (.012, .020, .028): g.lathe([(y, .0198), (y + .0045, .0198)], "steel", 0, 0, 26)
    g.lathe([(.134, .0197), (.143, .0197)], "steel", 0, 0, 26)
    for i in range(6):
        a = i / 6 * math.tau; g.box((math.cos(a) * .0188, .082, math.sin(a) * .0188), (.0050, .076, .0022), "grip", bev=.0004, seg=1, ry=-a)
    # a brake with ports that blow the gas sideways
    g.grp = "brake"
    b = g.lathe([(-.010, .0105), (-.006, .0150), (.052, .0150), (.057, .0132), (.058, .0062)], "steel", 0, 0, 22)
    g.cut(b, [((0, y, .002), (.045, .0072, .0125)) for y in (.012, .026, .040)] + [((0, .060, 0), (.0100, .04, .0100)), ((0, .026, .014), (.0050, .036, .010))])
    g.lathe([(-.004, .0158), (.002, .0158)], "bright", 0, 0, 22)
    # a magnifier: looked through from behind, so it is a ring, with a foot down to the rail
    g.grp = "magnifier"
    g.lathe([(-.026, .0152), (-.026, .0186), (-.018, .0196), (-.008, .0172), (.014, .0172), (.020, .0190), (.027, .0190), (.027, .0152)], "black", 0, 0, 30, close="ring")
    g.lathe([(-.020, .0180), (-.020, .0203), (-.013, .0203), (-.013, .0180)], "grip", 0, 0, 30, close="ring")
    g.box((0, 0, -.0205), (.012, .026, .0090), "black", bev=.0016); g.box((0, 0, -.0290), (.024, .034, .0090), "black", bev=.0020)
    g.cyl((-.012, 0, -.029), (-.0185, 0, -.029), .0062, "steel", n=14); g.cyl((.0, .004, .016), (.0, .004, .0225), .0055, "poly", n=14); g.screws([(-.010, -.0290), (.010, -.0290)], .0120, r=.0020)
    # a laser box for the side of the fore-end (it grows to the left)
    g.grp = "laser"
    g.box((-.0095, 0, 0), (.019, .062, .0230), "tan", bev=.0026, seg=3); g.box((-.0095, -.020, .0122), (.012, .014, .0030), "rubber", bev=.0010)
    g.cyl((-.0060, .030, .0040), (-.0060, .0345, .0040), .0058, "black", n=16); g.cyl((-.0060, .0346, .0040), (-.0060, .0352, .0040), .0042, "dot", n=14, bev=0)
    g.cyl((-.0135, .030, -.0050), (-.0135, .0340, -.0050), .0040, "black", n=14); g.box((-.0196, .004, 0), (.0010, .030, .010), "poly", bev=.0003, seg=1); g.screws([(.020, .0060), (-.024, -.0060)], -.0192, r=.0020)
    # a slanted grip under the fore-end
    g.grp = "grip"
    g.box((0, 0, -.0040), (.0250, .084, .0080), "black", bev=.0016)
    g.prof([(.040, -.006), (.036, -.024, .006), (-.014, -.060, .009), (-.034, -.062, .008), (-.040, -.050, .006), (-.028, -.018, .012), (-.040, -.006)], .0230, "poly", bev=.0062, seg=3)
    for i in range(5): t = i / 4; g.box((0, .020 - t * .040, -.0335 - t * .0235), (.0240, .0040, .0030), "grip", bev=.0005, seg=1, rx=-.62)
    # an eye for warm bodies, clamped to the front of the sniper's scope
    g.grp = "thermal"
    g.lathe([(-.020, .0300), (-.018, .0330), (.012, .0330), (.030, .0365), (.046, .0365), (.050, .0340), (.050, .0260)], "tan", 0, 0, 28, close="ring") if False else g.lathe([(-.020, .0295), (-.018, .0325), (.012, .0325), (.030, .0365), (.046, .0365), (.050, .0340)], "tan", 0, 0, 28)
    g.lathe([(.0470, .0330), (.0495, .0320)], "glass", 0, 0, 28); g.lathe([(.0440, .0374), (.0470, .0374)], "amber", 0, 0, 28)
    g.box((0, .006, .0380), (.030, .048, .016), "black", bev=.0030); g.box((0, -.004, .0468), (.012, .016, .0030), "rubber", bev=.001); g.box((-.034, .004, 0), (.012, .034, .022), "black", bev=.0026)
    for y in (-.012, .012): g.lathe([(y, .0332), (y + .005, .0332)], "steel", 0, 0, 28)


ALL = {"parts": (parts, 1.0, 512)}

if __name__ == "__main__":
    bl.reset(); bl.world_color((1, 1, 1), 1.0); g = Gun("parts"); parts(g); g.finish(512)
    if "--draft" not in sys.argv: g.bake(os.path.join(OUT, "parts"), 512)
    g.export(os.path.join(OUT, "parts.glb"))

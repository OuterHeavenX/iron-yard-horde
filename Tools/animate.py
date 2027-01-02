"""All creature motion, authored in code.  python animate.py [kind,...] -> build/creatures/<kind>_anim.npz

Every clip is baked to skinning matrices per frame; the game plays them on the GPU from one small
texture, so hundreds of enemies cost almost nothing to animate.
"""
import sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
from rig import Rig, Pose, keys, blend, eul, unit, Rx, Ry, Rz
OUT = os.path.join(HERE, "..", "build", "creatures")
TAU = 2 * np.pi
sin, cos = np.sin, np.cos
def saw(x): return x - np.floor(x)
def bump(t, a, b): return np.clip((t - a) / (b - a), 0, 1) if b != a else float(t > a)
def sm(x): x = np.clip(x, 0, 1); return x * x * (3 - 2 * x)


def load_rig(kind):
    d = np.load(os.path.join(OUT, kind + ".npz"))
    return Rig(d["heads"], d["parent"], d["names"]), d


# ------------------------------------------------------------------ zombies
class Zed:
    """Poses for the human skeleton."""

    def __init__(self, rig, kind):
        self.r = rig; self.kind = kind
        g = lambda n: rig.rest[rig.i[n]]
        self.hip = g("pelvis")[2]; self.k = self.hip / .98           # size compared with the walker
        self.ankle = g("foot_l")[2]
        self.wr = {s: g(f"hand_{s}") for s in "lr"}
        self.an = {s: g(f"foot_{s}") for s in "lr"}

    def stand(self, lean=12, drop=.03, sway=0, twist=0, head=(0, 0, 0), root=(0, 0)):
        p = self.r.pose()
        p.root = np.array([root[0], root[1], -drop * self.k])
        p.set("pelvis", -lean * .35, sway * .5, twist * -.4)
        p.set("spine_01", -lean * .25, sway * .4, twist * .4); p.set("spine_02", -lean * .25, sway * .4, twist * .5); p.set("spine_03", -lean * .15, sway * .3, twist * .5)
        p.set("neck", lean * .30 + head[0] * .4, head[1] * .5, head[2] * .5); p.set("head", lean * .35 + head[0] * .6, head[1] * .5, head[2] * .5)
        return p

    def arm(self, p, s, target, pole=(0, .3, -1), hand=None):
        """target is relative to the chest: (out, forward, up from the shoulder), in arm-ish metres."""
        x = 1 if s == "l" else -1; C = p.G[self.r.i["spine_03"]]; S = p.P[self.r.i[f"upperarm_{s}"]]
        t = S + C @ (np.array([target[0] * x, -target[1], target[2]]) * self.k)
        p.ik(f"upperarm_{s}", f"lowerarm_{s}", self.wr[s], t, C @ np.array([pole[0] * x, pole[1], pole[2]]))
        if hand is not None: p.turn(f"hand_{s}", *hand)
        return p

    def leg(self, p, s, foot, pitch=0, out=8, knee_out=.12):
        """foot: (sideways from its rest place, forward, up). pitch: + toes up."""
        x = 1 if s == "l" else -1; k = self.k
        t = np.array([self.an[s][0] + foot[0] * x * k, self.an[s][1] - foot[1] * k, self.ankle + foot[2] * k])
        p.ik(f"thigh_{s}", f"calf_{s}", self.an[s], t, np.array([knee_out * x, -1, .1]))
        return p.orient(f"foot_{s}", Rz(np.radians(out * x)) @ Rx(np.radians(-pitch)))

    def gait(self, ph, stride, lift, stance):
        """Foot path: -> (forward, up, pitch). ph 0 = heel strike."""
        ph = saw(ph)
        if ph < stance:
            u = ph / stance; return stride * (.5 - u), 0.0, 12 * (1 - sm(u * 4)) - 30 * sm((u - .72) / .28)
        u = (ph - stance) / (1 - stance); e = u * u * (3 - 2 * u)
        return stride * (-.5 + e), lift * sin(np.pi * u) ** .8, -30 * (1 - sm(u * 2)) + 14 * sm((u - .5) * 2)

    # -- loops
    def idle(self, t):
        a = TAU * t
        p = self.stand(16 + 3 * sin(a), .035 + .012 * sin(a * 2), 5 * sin(a), 6 * sin(a + 1), (-4 + 5 * sin(a * 2 + 1), 13 + 5 * sin(a + .6), 10 * sin(a + .4)), (.03 * sin(a), 0))
        self.leg(p, "l", (.03, .06, 0), 0, 12); self.leg(p, "r", (.02, -.10, 0), 0, 22)
        self.arm(p, "l", (.10, .16 + .03 * sin(a), -.47), (.3, .8, -.2), (-14, 0, 0)); self.arm(p, "r", (.13, .10 - .03 * sin(a), -.49), (.3, .8, -.2), (-10, 0, 0))
        return p

    def walk(self, t, stride=.88, lean=20, reach=.7, limp=1.0):
        a = TAU * t; st = .62
        p = self.stand(lean + 3 * sin(2 * a), .045 + .018 * cos(2 * a), 7 * sin(a), 9 * sin(a + .3),
                       (-6 + 5 * sin(2 * a), 14 * limp + 5 * sin(a + .8), -8 * sin(a)), (.045 * sin(a), 0))
        for s, o in (("l", 0), ("r", .5)):
            drag = limp if s == "r" else 0
            f, u, pi = self.gait(t + o, stride * (1 - .22 * drag), .13 * (1 - .75 * drag), st + .05 * drag)
            self.leg(p, s, (.02 + .04 * drag, f - .05 * drag, u), pi * (1 - .6 * drag) - 8 * drag * (u > .005), 10 + 26 * drag)
        self.arm(p, "l", (.02, .44 * reach + .05 * sin(a), -.05 - .28 * (1 - reach) + .05 * sin(2 * a)), (.55, .4, -1), (-32 + 8 * sin(a), 0, 0))
        self.arm(p, "r", (.09, .24 * reach - .07 * sin(a), -.36 + .04 * sin(2 * a + 1)), (.5, .6, -1), (-24, 0, 0))
        return p

    def run(self, t, stride=1.16, lean=33, stance=.36):
        a = TAU * t
        p = self.stand(lean + 4 * sin(2 * a), .075 - .045 * cos(2 * a + .5), 5 * sin(a), 17 * sin(a),
                       (4 + 5 * sin(2 * a), 8 * sin(a + 1), -12 * sin(a)), (.02 * sin(a), 0))
        for s, o in (("l", 0), ("r", .5)):
            f, u, pi = self.gait(t + o, stride, .40, stance)
            self.leg(p, s, (-.03, f - .04, u + .02), pi * 1.5 - 22 * (u > .02), 5)
        for s, o in (("l", 0), ("r", np.pi)):
            self.arm(p, s, (.04 + .03 * sin(a + o), .36 + .17 * sin(a + o + .4), -.02 + .17 * sin(a + o + 1.2)), (.8, .3, -.8), (-38 + 16 * sin(2 * a + o), 0, 0))
        return p

    def climb(self, t):
        a = TAU * t
        p = self.stand(-6, .10, 7 * sin(a), 8 * sin(a), (16, 0, 0))
        for s, o in (("l", 0), ("r", np.pi)):
            self.arm(p, s, (.03, .33, .26 + .24 * sin(a + o)), (.8, .2, -.6), (-25, 0, 0))
            self.leg(p, s, (.05, .24, .34 - .22 * sin(a + o)), -28, 22, .5)
        return p

    # -- one-shots
    def attack(self, t):
        S = self.stand
        def fin(p, la, ra, ll=(.03, .10, 0), rl=(.02, -.22, 0), h=-20):
            self.leg(p, "l", ll, 0, 10); self.leg(p, "r", rl, -14, 24); self.arm(p, "l", la, (.8, .3, -.7), (h, 0, 0)); self.arm(p, "r", ra, (.8, .3, -.7), (h, 0, 0)); return p
        a = fin(S(16, .05, 0, 4), (.05, .38, -.12), (.07, .30, -.22))
        b = fin(S(-8, .03, 0, 16, (12, 0, 0), (0, .04)), (.16, .12, .40), (.20, .02, .38), h=30)
        c = fin(S(40, .12, 0, -14, (18, 0, 0), (0, -.16)), (-.10, .44, -.20), (-.14, .46, -.28), (.03, .30, 0), h=-45)
        d = fin(S(30, .09, 0, -6, (8, 0, 0), (0, -.08)), (.02, .34, -.34), (.02, .32, -.36), (.03, .20, 0), h=-30)
        return keys([(0, a, "io"), (.32, b, "out"), (.52, c, "in_"), (.70, d, "io"), (1, a, "io")], t)

    def attack2(self, t):
        def fin(p, la, ra, h=-25):
            self.leg(p, "l", (.02, -.14, 0), -8, 16); self.leg(p, "r", (.03, .16, 0), 0, 10); self.arm(p, "l", la, (.7, .4, -.8), (-20, 0, 0)); self.arm(p, "r", ra, (.9, .2, -.5), (h, 0, 0)); return p
        a = fin(self.stand(16, .05, 0, -4), (.05, .34, -.16), (.07, .30, -.22))
        b = fin(self.stand(8, .04, -6, -38, (0, 0, 22), (0, .03)), (.0, .40, -.14), (.44, -.06, .16), 20)
        c = fin(self.stand(26, .09, 6, 42, (6, 0, -26), (0, -.12)), (.16, .10, -.38), (-.34, .40, -.10), -40)
        return keys([(0, a, "io"), (.34, b, "out"), (.56, c, "in_"), (1, a, "io")], t)

    def hit(self, t):
        a = self.stand(16, .04); b = self.stand(-14, .07, 9, 24, (24, 14, 12), (0, .10))
        for p, y in ((a, 0), (b, .06)):
            self.leg(p, "l", (.03, .06 - y, 0), 0, 12); self.leg(p, "r", (.03, -.12 - y, 0), 0, 20)
        self.arm(a, "l", (.08, .28, -.30)); self.arm(a, "r", (.10, .22, -.36)); self.arm(b, "l", (.34, .20, -.06), (.8, .4, -.5)); self.arm(b, "r", (.36, .02, -.10), (.8, .4, -.5))
        return keys([(0, a, "io"), (.28, b, "out3"), (1, a, "io")], t)

    def lying(self, face_up):
        k = self.k; p = self.r.pose()
        z = .13 * k if face_up else .15 * k
        p.root = np.array([0, (.62 if face_up else -.42) * k, z - self.hip])
        p.set("pelvis", 86 if face_up else -84, 6, 8)
        p.set("spine_01", -4 if face_up else 6, 5, 0); p.set("spine_02", 0, 6, 0); p.set("spine_03", 3 if face_up else 2, 4, 0)
        p.set("neck", -8 if face_up else -14, 10, 22); p.set("head", 6 if face_up else -10, 12, 26)
        d = -1 if face_up else 1
        g = {"l": ((.55, .25 * d, 0), (.80, -.45 * d, 0)), "r": ((-.80, .10 * d, 0), (-.30, .75 * d, 0))} if face_up else \
            {"l": ((.50, -.55, -.02), (.10, -.85, -.02)), "r": ((-.85, -.10, -.02), (-.55, -.75, -.02))}
        for s in "lr":
            r = self.r.rest; i = self.r.i
            p.aim(f"upperarm_{s}", r[i[f"lowerarm_{s}"]] - r[i[f"upperarm_{s}"]], np.array(g[s][0]) + [0, 0, -.06])
            p.aim(f"lowerarm_{s}", r[i[f"hand_{s}"]] - r[i[f"lowerarm_{s}"]], np.array(g[s][1]) + [0, 0, -.02])
            x = 1 if s == "l" else -1
            kn = np.array([.30 * x, -.95 if face_up else .95, .16 if (s == "r") == face_up else -.02]); sh = np.array([.02 * x, -1.0 if face_up else 1.0, -.22 if (s == "r") == face_up else -.04])
            p.aim(f"thigh_{s}", r[i[f"calf_{s}"]] - r[i[f"thigh_{s}"]], kn); p.aim(f"calf_{s}", r[i[f"foot_{s}"]] - r[i[f"calf_{s}"]], sh)
        return p

    def death(self, t):
        """Thrown onto its back."""
        a = self.stand(14, .04); b = self.stand(-30, .10, -6, 18, (-16, 8, 0), (0, .16)); c = self.stand(-52, .46, -8, 22, (-26, 10, 0), (0, .42))
        for p, f in ((a, 0), (b, -.03), (c, .0)):
            self.leg(p, "l", (.03, .10 + f, 0), 0, 12); self.leg(p, "r", (.03, -.10 + f, 0), 0, 20)
        self.arm(a, "l", (.08, .28, -.30)); self.arm(a, "r", (.10, .22, -.36)); self.arm(b, "l", (.42, .22, .05), (.8, .4, -.5)); self.arm(b, "r", (.44, .10, .10), (.8, .4, -.5)); self.arm(c, "l", (.46, .10, .20), (.8, .4, -.5)); self.arm(c, "r", (.44, .10, .26), (.8, .4, -.5))
        d = self.lying(True); e = d.copy(); e.root = d.root + [0, 0, .05 * self.k]; e.turn("spine_03", -6); e.turn("neck", -10)
        return keys([(0, a, "io"), (.16, b, "out"), (.42, c, "in_"), (.66, d, "in_"), (.76, e, "out"), (.88, d, "in_"), (1, d, "lin")], t)

    def death2(self, t):
        """Drops to its knees, then onto its face."""
        a = self.stand(14, .04); b = self.stand(26, .20, 5, -8, (-14, 6, 0)); k = self.stand(20, .50, 6, -10, (-24, 10, 0), (0, -.10))
        self.leg(a, "l", (.03, .10, 0), 0, 12); self.leg(a, "r", (.03, -.10, 0), 0, 20); self.leg(b, "l", (.03, .10, 0), 0, 12); self.leg(b, "r", (.03, -.14, 0), -20, 20)
        for s in "lr":
            x = 1 if s == "l" else -1
            k.aim(f"thigh_{s}", self.r.rest[self.r.i[f"calf_{s}"]] - self.r.rest[self.r.i[f"thigh_{s}"]], (.18 * x, -.42, -1)); k.aim(f"calf_{s}", self.r.rest[self.r.i[f"foot_{s}"]] - self.r.rest[self.r.i[f"calf_{s}"]], (.05 * x, 1, -.12))
        for p, u in ((a, -.30), (b, -.38), (k, -.46)): self.arm(p, "l", (.10, .16, u), (.5, .8, -.4)); self.arm(p, "r", (.12, .12, u), (.5, .8, -.4))
        d = self.lying(False); e = d.copy(); e.root = d.root + [0, 0, .04 * self.k]
        return keys([(0, a, "io"), (.14, b, "out"), (.36, k, "in_"), (.48, k, "lin"), (.76, d, "in_"), (.84, e, "out"), (.93, d, "in_"), (1, d, "lin")], t)

    def drag(self, t, lunge=0.0, sink=0.0):
        """On its belly, hauling itself along on its arms; whatever is left of the legs trails behind."""
        k = self.k; r = self.r.rest; i = self.r.i; p = self.r.pose(); w = sin(2 * np.pi * t); up = 1 - sink
        p.root = np.array([.02 * w * k, .34 * k, (.155 + .012 * abs(w)) * k - self.hip])
        p.set("pelvis", -84, 7 * w, 9 * w); p.set("spine_01", 13 * up + 5 * lunge, 5 * w, -4 * w); p.set("spine_02", 13 * up + 7 * lunge, 4 * w, -6 * w); p.set("spine_03", 8 * up + 6 * lunge, 3 * w, -6 * w)
        p.set("neck", 20 * up - 6 * lunge, 4 * w, 7 * w); p.set("head", 26 * up - 8 * lunge, 6 * w, 9 * w)
        for s, off in (("l", 0.0), ("r", .5)):
            x = 1 if s == "l" else -1; ph = saw(t + off); S = p.P[i[f"upperarm_{s}"]]
            if ph < .62: y, z = -.50 + .56 * ph / .62, .035
            else: u = sm((ph - .62) / .38); y, z = .06 - .56 * u, .035 + .15 * sin(np.pi * u)
            p.ik(f"upperarm_{s}", f"lowerarm_{s}", self.wr[s], np.array([(.27 + .05 * sin(np.pi * ph)) * x * k, S[1] + y * k, z * k]), np.array([.9 * x, .5, .55])); p.turn(f"hand_{s}", -20, 0, 0)
            q = sin(2 * np.pi * (t + off)); p.aim(f"thigh_{s}", r[i[f"calf_{s}"]] - r[i[f"thigh_{s}"]], (.16 * x, .97, -.04 + .05 * q)); p.aim(f"calf_{s}", r[i[f"foot_{s}"]] - r[i[f"calf_{s}"]], ((.05 + .10 * q) * x, 1, -.05))
        return p

    def drag_attack(self, t):
        """Rears up on one arm and rakes with the other."""
        def claw(p, y, z, out=.16): p.ik("upperarm_r", "lowerarm_r", self.wr["r"], p.P[self.r.i["upperarm_r"]] * [1, 1, 0] + np.array([-out + .10, y, z]) * self.k, np.array([-.8, .3, .6])); return p
        a = self.drag(.55); b = claw(self.drag(.55, 1.6), -.16, .86, .30); c = claw(self.drag(.55, .7), -.66, .22, .02); d = claw(self.drag(.55, .1), -.52, .05)
        return keys([(0, a, "io"), (.34, b, "out"), (.52, c, "in_"), (.64, d, "out"), (1, a, "io")], t)

    def drag_death(self, t):
        a = self.drag(.2); b = self.drag(.2, 1.2); c = self.drag(.2, 0, 1.0); c.turn("head", -14, 0, 20)
        return keys([(0, a, "io"), (.28, b, "out"), (.72, c, "in_"), (1, c, "lin")], t)

    def trip(self, t):
        """Its leg is gone from under it."""
        a = self.stand(18, .06); b = self.stand(46, .44, 9, -12, (-6, 8, 0), (0, -.14)); c = self.drag(.05, -.4, .7)
        self.leg(a, "l", (.03, .10, 0), 0, 12); self.leg(a, "r", (.03, -.10, 0), 0, 20); self.leg(b, "l", (.05, .12, 0), 0, 12); self.leg(b, "r", (.05, -.38, .08), -50, 20)
        for p, f, u in ((a, .26, -.32), (b, .46, -.34)): self.arm(p, "l", (.14, f, u), (.8, .4, -.5)); self.arm(p, "r", (.18, f - .06, u), (.8, .4, -.5))
        return keys([(0, a, "io"), (.34, b, "in_"), (.70, c, "in_"), (1, self.drag(0), "io")], t)

    def getup(self, t):
        """Up again from its back."""
        a = self.lying(True); b = self.stand(6, .80, 5, 10, (10, 6, 0), (0, .46)); c = self.stand(46, .44, -6, -8, (20, 0, 0), (0, .16)); d = self.walk(0)
        self.leg(b, "l", (.10, .02, .0), 20, 16); self.leg(b, "r", (.08, -.14, .0), 0, 20); self.leg(c, "l", (.06, .12, 0), 0, 14); self.leg(c, "r", (.05, -.16, 0), -14, 20)
        self.arm(b, "l", (.34, -.20, -.44), (.8, -.4, -.5)); self.arm(b, "r", (.36, -.14, -.46), (.8, -.4, -.5)); self.arm(c, "l", (.12, .24, -.46), (.8, .4, -.5)); self.arm(c, "r", (.16, .20, -.44), (.8, .4, -.5))
        return keys([(0, a, "io"), (.36, b, "io"), (.66, c, "io"), (1, d, "io")], t)

    def spawn(self, t):
        """Claws its way out of the ground."""
        k = self.k; deep = self.hip * 2.0
        def reach(p, l, r): self.arm(p, "l", l, (.8, .3, -.3), (-30, 0, 0)); self.arm(p, "r", r, (.8, .3, -.3), (-30, 0, 0)); return p
        def legs(p, z, l=(.03, .10, 0), r=(.03, -.12, 0)): self.leg(p, "l", (l[0], l[1], l[2] + z), 0, 12); self.leg(p, "r", (r[0], r[1], r[2] + z), -10, 20); return p
        a = self.stand(0, deep / k * .98, 0, 0, (20, 0, 0)); reach(a, (.02, .10, .60), (.05, .06, .52)); legs(a, -deep / k * .98)
        b = self.stand(4, deep / k * .66, 8, 10, (26, 8, 0)); reach(b, (.10, .30, .34), (.10, .40, .08)); legs(b, -deep / k * .66)
        c = self.stand(34, .74, -8, -14, (24, -8, 0)); reach(c, (.12, .34, -.30), (.16, .22, -.46)); legs(c, -.36, (.10, .28, .36), (.03, -.20, 0))
        d = self.stand(40, .34, 6, 8, (20, 8, 0)); reach(d, (.10, .28, -.46), (.14, .24, -.42)); legs(d, 0, (.08, .22, 0), (.03, -.26, 0))
        e = self.walk(0)
        return keys([(0, a, "io"), (.22, b, "out"), (.48, c, "io"), (.72, d, "io"), (1, e, "io")], t)

    def slam(self, t):
        """Brute: both fists overhead, then into the ground."""
        def fin(p, la, ra, h, f=0): self.leg(p, "l", (.10, .16 + f, 0), 0, 18); self.leg(p, "r", (.10, -.14, 0), -6 - f * 30, 26); self.arm(p, "l", la, (.9, .2, -.4), (h, 0, 0)); self.arm(p, "r", ra, (.9, .2, -.4), (h, 0, 0)); return p
        a = fin(self.stand(18, .08), (.16, .26, -.34), (.18, .24, -.34), -10)
        b = fin(self.stand(-20, .02, 0, 0, (14, 0, 0), (0, .06)), (-.06, .10, .58), (-.06, .10, .58), 30)
        c = fin(self.stand(74, .40, 0, 0, (34, 0, 0), (0, -.22)), (-.10, .50, .02), (-.10, .50, .02), -20, .18)
        return keys([(0, a, "io"), (.40, b, "io"), (.50, b, "lin"), (.62, c, "in3"), (.76, c, "lin"), (1, a, "io")], t)

    def roar(self, t):
        a = self.stand(18, .08); b = self.stand(30, .12, 0, 0, (-10, 0, 0)); c = self.stand(-24, .05, 0, 0, (30, 0, 0), (0, .06))
        for p in (a, b, c): self.leg(p, "l", (.12, .12, 0), 0, 20); self.leg(p, "r", (.12, -.12, 0), 0, 24)
        for p, q in ((a, (.16, .26, -.34)), (b, (.0, .34, -.30)), (c, (.52, .02, -.04))): self.arm(p, "l", q, (.8, .5, -.4), (-10, 0, 0)); self.arm(p, "r", q, (.8, .5, -.4), (-10, 0, 0))
        p = keys([(0, a, "io"), (.22, b, "io"), (.40, c, "out"), (.78, c, "lin"), (1, a, "io")], t)
        if .38 < t < .8: p.turn("head", 0, 5 * sin(t * 90), 7 * sin(t * 70)); p.turn("spine_03", 1.5 * sin(t * 110), 0, 0)
        return p


    def scream(self, t):
        """Folds up, draws breath, then throws everything back and lets it out."""
        a = self.stand(14, .04); b = self.stand(38, .17, 0, 0, (-22, 0, 0)); c = self.stand(-6, .05, 0, 0, (-14, 0, 0), (0, .02))
        for p, l, q in ((a, .06, .08), (b, .10, .10), (c, .14, .26)): self.leg(p, "l", (l, q, 0), 0, 16); self.leg(p, "r", (l, -q, 0), 0, 22)
        for s in "lr": self.arm(a, s, (.10, .10, -.48), (.3, .8, -.2), (-10, 0, 0)); self.arm(b, s, (-.10, .30, -.20), (.9, .2, -.5), (-60, 0, 0)); self.arm(c, s, (.40, -.24, -.30), (.6, .8, .2), (34, 0, 0))
        p = keys([(0, a, "io"), (.26, b, "io"), (.32, b, "lin"), (.40, c, "out3"), (.84, c, "lin"), (1, a, "io")], t)
        if .36 < t < .86: k = 1 - (t - .36) / .6; p.turn("head", 3 * k * sin(t * 160), 6 * k * sin(t * 121), 5 * k * sin(t * 97)); p.turn("spine_03", 2.5 * k * sin(t * 140), 1.5 * k * sin(t * 90), 0)
        return p


def zombie_clips(kind, rig):
    z = Zed(rig, kind)
    big = kind == "brute"; fat = kind == "bloater"; fast = kind == "runner"; tall = kind == "screamer"
    walk = (lambda t: z.walk(t, .92, 16, .35, .15)) if big else (lambda t: z.walk(t, .62, 6, .55, .35)) if fat else z.walk
    ws = {True: 0}
    C = [("idle", z.idle, 2.4, 24, True, 0)]
    if big: C += [("walk", walk, 1.45, 24, True, .92 / .62 / 1.45 * z.k), ("run", lambda t: z.run(t, 1.10, 30, .40), .86, 18, True, 1.10 / .40 / .86 * z.k)]
    elif fat: C += [("walk", walk, 1.30, 22, True, .62 / .62 / 1.30 * z.k), ("run", lambda t: z.walk(t, .80, 12, .7, .1), .92, 18, True, .80 / .62 / .92 * z.k)]
    elif tall: C += [("walk", lambda t: z.walk(t, .80, 6, .12, .25), 1.30, 24, True, .80 / .62 / 1.30 * z.k), ("run", lambda t: z.run(t, 1.24, 22, .36), .68, 16, True, 1.24 / .36 / .68 * z.k)]
    else: C += [("walk", walk, 1.40, 24, True, .88 / .62 / 1.40 * z.k), ("run", lambda t: z.run(t, 1.16, 36 if fast else 30, .36), .60 if fast else .66, 16, True, 1.16 / .36 / (.60 if fast else .66) * z.k)]
    C += [("attack", z.slam if big else z.attack, 1.55 if big else .95, 24 if big else 18, False, 0), ("attack2", z.attack2, 1.1 if big else .85, 16, False, 0), ("hit", z.hit, .42, 9, False, 0),
          ("death", z.death, 1.15 if big else .95, 24, False, 0), ("death2", z.death2, 1.5 if big else 1.25, 26, False, 0), ("spawn", z.spawn, 1.7, 28, False, 0), ("climb", z.climb, .85, 14, True, 0)]
    if not big: C += [("trip", z.trip, .72, 14, False, 0), ("crawl", z.drag, 1.25, 22, True, .56 / .62 / 1.25 * z.k), ("crawl_attack", z.drag_attack, .85, 16, False, 0), ("crawl_death", z.drag_death, .55, 10, False, 0), ("getup", z.getup, 1.15, 20, False, 0)]
    if big: C.append(("roar", z.roar, 2.0, 26, False, 0))
    if tall: C.append(("scream", z.scream, 2.4, 36, False, 0))
    return C


def survivor_clips(kind, rig):
    """The living: upright, quick, frightened."""
    z = Zed(rig, kind)
    def feet(p, f=.05, w=.02, out=10): z.leg(p, "l", (w, f, 0), 0, out); z.leg(p, "r", (w, -f, 0), 0, out + 4); return p
    def idle(t):          # looks over one shoulder, then the other
        a = TAU * t; p = feet(z.stand(7 + 1.5 * sin(2 * a), .03 + .008 * sin(2 * a), 2 * sin(a), 10 * sin(a), (3, 2 * sin(a), 38 * sin(a) + 8 * sin(3 * a)), (.015 * sin(a), 0)), .05, -.06)
        z.arm(p, "l", (-.12, .26, -.20 + .012 * sin(2 * a)), (.7, .2, -1), (-20, 0, 0)); z.arm(p, "r", (-.10, .24, -.26 + .012 * sin(2 * a)), (.7, .2, -1), (-20, 0, 0)); return p
    def rest(t):          # safe inside the walls: arms folded, shifting weight
        a = TAU * t; p = feet(z.stand(1 + 1.2 * sin(2 * a), .018 + .006 * sin(2 * a), 4 * sin(a), 5 * sin(a), (2 + 2 * sin(a + 1), 3 * sin(a), 22 * sin(a + .8)), (.03 * sin(a), 0)), .02, -.075, 14)
        z.arm(p, "l", (-.30, .21, -.24), (1, .1, -.5), (0, 0, 0)); z.arm(p, "r", (-.28, .25, -.20), (1, .1, -.5), (0, 0, 0)); return p
    def wave(t):          # over here!
        a = TAU * t; p = feet(z.stand(-2 + 2 * sin(2 * a), .03 + .02 * sin(4 * a), 5 * sin(2 * a), 8 * sin(2 * a), (10, 0, 6 * sin(a))), .04, -.04)
        z.arm(p, "r", (.10 + .20 * sin(4 * a), .08, .50), (1, .3, .2), (0, 0, 0)); z.arm(p, "l", (.16 + .06 * sin(4 * a + 1), .14, .30 + .06 * sin(4 * a)), (1, .3, -.1), (0, 0, 0)); return p
    def cower(t):         # crouched, hands over the head
        a = TAU * t; p = z.stand(44 + 2 * sin(3 * a), .40 + .008 * sin(6 * a), 2 * sin(3 * a), 3 * sin(a), (26, 3 * sin(5 * a), 10 * sin(a)), (0, .06))
        z.leg(p, "l", (.05, .16, 0), 0, 16); z.leg(p, "r", (.05, -.14, 0), -26, 18); z.arm(p, "l", (-.12, .16, .20), (.9, .9, -.2), (20, 0, 0)); z.arm(p, "r", (-.12, .14, .22), (.9, .9, -.2), (20, 0, 0)); return p
    def stride(t, length, lift, stance, lean, swing, bob):
        a = TAU * t; p = z.stand(lean + 1.5 * sin(2 * a), .035 + bob - bob * cos(2 * a + .5), 2.5 * sin(a), 12 * sin(a), (-lean * .5 + 2 * sin(2 * a), 0, -9 * sin(a)), (.012 * sin(a), 0))
        for s, o in (("l", 0), ("r", .5)): f, u, pi = z.gait(t + o, length, lift, stance); z.leg(p, s, (-.03, f, u), pi * (1.4 if lift > .2 else 1) - 18 * (u > .02) * (lift > .2), 5)
        for s, o in (("l", np.pi), ("r", 0)): c = cos(a + o); z.arm(p, s, (.02 - .06 * max(0, c), .06 + swing * c, -.36 + (.20 if lift > .2 else .03) * abs(c) + (.06 if lift > .2 else 0)), (.35, -1.0, -.6) if False else (.35, .9, -.6), (0, 0, 0))
        return p
    walk = lambda t: stride(t, .78, .11, .60, 6, .17, .012); run = lambda t: stride(t, 1.22, .36, .36, 15, .30, .035)
    def cheer(t):
        a = TAU * t; up = abs(sin(a)); p = z.stand(-4, .05 - .10 * up, 0, 0, (14, 0, 0)); z.leg(p, "l", (-.06, .03, .10 * up), 14 * up, 8); z.leg(p, "r", (-.06, -.03, .10 * up), 14 * up, 8)
        for s in "lr": z.arm(p, s, (.12, .08, .40 + .14 * up), (1, .3, .2), (0, 0, 0))
        return p
    return [("idle", idle, 2.6, 26, True, 0), ("rest", rest, 5.0, 30, True, 0), ("wave", wave, 1.5, 24, True, 0), ("cower", cower, 1.8, 24, True, 0), ("walk", walk, 1.05, 20, True, .78 / .60 / 1.05 * z.k), ("run", run, .62, 18, True, 1.22 / .36 / .62 * z.k),
            ("cheer", cheer, .95, 18, True, 0), ("hit", z.hit, .42, 9, False, 0), ("death", z.death, .95, 24, False, 0)]


# ------------------------------------------------------------------ skitter
def skitter_clips(kind, rig):
    r = rig.rest; I = rig.i
    foot = {("mid", 1): (.74, -.16), ("rear", 1): (.72, .58), ("mid", -1): (-.74, -.16), ("rear", -1): (-.72, .58)}
    side = {1: "l", -1: "r"}
    tip = {1: np.array([.27, -.95, .20]), -1: np.array([-.27, -.95, .20])}

    def base(z=0, pitch=0, roll=0, yaw=0, y=0, ab=0, head=0, mand=0, x=0):
        p = rig.pose(); p.root = np.array([x, y, z]); p.set("thorax", pitch, roll, yaw); p.set("abdomen", ab, 0, -yaw * .8); p.set("head", head, 0, -yaw * .5)
        p.set("mand_l", 0, 0, mand); p.set("mand_r", 0, 0, -mand); return p
    def legs(p, off):
        for (nm, s), (fx, fy) in foot.items():
            dx, dy, dz = off(nm, s); t = side[s]
            c = np.array([s * (abs(fx)), fy, 0.0]); p.ik(f"{nm}1_{t}", f"{nm}2_{t}", c, c + np.array([dx * s, dy, dz]), (s * .5, 0, 1))
        return p
    def scythe(p, up, fwd, close=0, s_only=None):
        """up 0 folded .. 1 raised; fwd reaches out."""
        for s in ((1, -1) if s_only is None else (s_only,)):
            t = side[s]; G = p.G[0]
            p.aim(f"scy1_{t}", r[I[f"scy2_{t}"]] - r[I[f"scy1_{t}"]], G @ unit([s * (.62 - .35 * fwd - close * .5), -.55 - fwd * .5, .75 + up * .4 - fwd * .5]))
            p.aim(f"scy2_{t}", tip[s] - r[I[f"scy2_{t}"]], G @ unit([s * (-.22 - close * .3), -.55 - fwd * .7 - .3 * up, -.95 + 1.1 * up + .35 * fwd]))
        return p
    def cyc(t, stride, lift, st, order):
        def off(nm, s):
            ph = saw(t + order[(nm, s)])
            if ph < st: return 0, -stride * (.5 - ph / st), 0
            u = (ph - st) / (1 - st); return .05 * sin(np.pi * u), -stride * (-.5 + u * u * (3 - 2 * u)), lift * sin(np.pi * u)
        return off
    trot = {("mid", 1): 0, ("rear", -1): .08, ("mid", -1): .5, ("rear", 1): .58}
    def idle(t):
        a = TAU * t; p = base(-.02 + .02 * sin(a), 2 * sin(a), 2 * sin(a), 5 * sin(a), 0, 4 * sin(a + 1), 6 * sin(2 * a), 8 + 8 * sin(4 * a)); legs(p, lambda n, s: (0, 0, 0)); return scythe(p, .12 + .08 * sin(a), 0)
    def walk(t):
        a = TAU * t; p = base(.015 * sin(2 * a), 3 * sin(2 * a), 3 * sin(a), 5 * sin(a), 0, 4 * sin(2 * a + 1), 0, 8); legs(p, cyc(t, .42, .14, .56, trot)); return scythe(p, .10 + .06 * sin(2 * a), .08)
    def run(t):
        a = TAU * t; p = base(.03 + .03 * sin(2 * a), -5 + 5 * sin(2 * a), 4 * sin(a), 8 * sin(a), 0, 8 + 8 * sin(2 * a + 1), 8, 16 + 6 * sin(2 * a)); legs(p, cyc(t, .64, .22, .46, trot)); return scythe(p, .22 + .08 * sin(2 * a), .16)
    def attack(t):
        z = keysf([(0, 0), (.30, -.10), (.50, .22), (.66, .02), (1, 0)], t); y = keysf([(0, 0), (.30, .14), (.52, -.42), (.7, -.26), (1, 0)], t); pi = keysf([(0, 0), (.30, 16), (.52, -14), (.72, -6), (1, 0)], t)
        up = keysf([(0, .1), (.30, 1.0), (.50, .7), (.60, 0), (1, .1)], t); fw = keysf([(0, 0), (.30, 0), (.52, 1.0), (.66, .8), (1, 0)], t)
        p = base(z, pi, 0, 0, y, 10 * up, 0, 30 * up); legs(p, lambda n, s: (0, -.18 * fw if n == "mid" else 0, .05 * (t > .32) * (t < .55))); return scythe(p, up, fw, .4 * fw)
    def hit(t):
        k = sin(np.pi * t) ** .7; p = base(-.05 * k, 14 * k, 8 * k, 12 * k, .12 * k, 10 * k, 10 * k, 20 * k); legs(p, lambda n, s: (.04 * k, 0, 0)); return scythe(p, .4 * k, 0)
    def death(t):
        k = sm(t / .45); m = sm((t - .25) / .5); p = base(0, 0, 0, 0)
        p.root = np.array([.10 * k, .25 * k, .32 * sin(np.pi * min(1, t / .45)) * .9 - .34 * m]); p.set("thorax", -12 * k, 176 * sm(t / .5), 14 * k); p.set("abdomen", -22 * m, 0, 0); p.set("head", 24 * m, 0, 10 * m)
        G = p.G[0]; tw = .10 * sin(t * 60) * (1 - sm((t - .55) / .35)) * (t > .4)
        for nm, y in (("mid", -.35), ("rear", .35)):
            for s in (1, -1):
                q = side[s]; o = 1 - m * .78 + tw
                p.aim(f"{nm}1_{q}", r[I[f"{nm}2_{q}"]] - r[I[f"{nm}1_{q}"]], G @ unit([s * (.8 * o + .15), y * o, .4 - 1.15 * m])); c = np.array([s * .74, foot[(nm, s)][1], 0])
                p.aim(f"{nm}2_{q}", c - r[I[f"{nm}2_{q}"]], G @ unit([s * (.35 - 1.25 * m + tw), y * .3, -.9 + .15 * m]))
        return scythe(p, .5 - .4 * m, .3 * (1 - m), .5 * m)
    def spawn(t):
        k = sm(t / .55); z = -1.0 * (1 - k) + .28 * sin(np.pi * np.clip((t - .35) / .5, 0, 1)); p = base(z, 50 * (1 - k), 0, 25 * sin(t * 9) * (1 - t), 0, -10 * (1 - k), 0, 26 * (1 - t)); legs(p, lambda n, s: (-.30 * (1 - k), 0, min(0, z) + .1 * (1 - k))); return scythe(p, 1 - .85 * sm((t - .5) / .5), 0)
    return [("idle", idle, 1.8, 20, True, 0), ("walk", walk, .46, 14, True, .42 / .56 / .46), ("run", run, .27, 14, True, .64 / .46 / .27), ("attack", attack, .70, 18, False, 0), ("hit", hit, .32, 8, False, 0),
            ("death", death, .95, 24, False, 0), ("spawn", spawn, .9, 18, False, 0)]


def keysf(k, t):
    for (a, x), (b, y) in zip(k, k[1:]):
        if t <= b: u = (t - a) / (b - a); return x + (y - x) * u * u * (3 - 2 * u)
    return k[-1][1]


# ------------------------------------------------------------------ stalker
def stalker_clips(kind, rig):
    r = rig.rest; I = rig.i
    def body(drop=0, lean=0, sway=0, twist=0, head=(0, 0, 0), root=(0, 0)):
        p = rig.pose(); p.root = np.array([root[0], root[1], -drop]); p.set("pelvis", -lean * .4, sway * .5, -twist * .4); p.set("spine", -lean * .4, sway * .5, twist * .6); p.set("chest", -lean * .2, sway * .5, twist * .8)
        p.set("neck", lean * .5 + head[0] * .5, head[1] * .5, head[2] * .5 - twist * .4); p.set("head", lean * .5 + head[0] * .5, head[1] * .5, head[2] * .5 - twist * .4); return p
    ball = {s: r[I[f"toe_{s}"]] for s in "lr"}; hock = {s: r[I[f"foot_{s}"]] for s in "lr"}
    def leg(p, s, f, ang=0, toe=0):
        x = 1 if s == "l" else -1; b = ball[s] + np.array([f[0] * x, -f[1], f[2]]); m = Rx(np.radians(ang)) @ (hock[s] - ball[s]); h = b + m
        p.ik(f"thigh_{s}", f"shin_{s}", hock[s], h, (.10 * x, -1, .15)); p.aim(f"foot_{s}", ball[s] - hock[s], b - h); return p.orient(f"toe_{s}", Rx(np.radians(-toe)))
    def larm(p, up, fo, hand=(0, 0, 0)):
        C = p.G[I["chest"]]; p.aim("arm1_l", r[I["arm2_l"]] - r[I["arm1_l"]], C @ unit(up)); p.aim("arm2_l", r[I["hand_l"]] - r[I["arm2_l"]], C @ unit(fo)); return p.turn("hand_l", *hand)
    def rarm(p, up, fo, world=False):
        C = np.eye(3) if world else p.G[I["chest"]]; p.aim("arm1_r", r[I["arm2_r"]] - r[I["arm1_r"]], C @ unit(up)); p.aim("arm2_r", r[I["hand_r"]] - r[I["arm2_r"]], C @ unit(fo)); return p.set("hand_r")
    REST_L = ((.55, .10, -1), (.0, -.85, -.65)); REST_R = ((-.55, .12, -1), (.05, -1, -.30))
    def gait(ph, stride, lift, st):
        ph = saw(ph)
        if ph < st: u = ph / st; return stride * (.5 - u), 0, -26 * sm((u - .6) / .4), 0
        u = (ph - st) / (1 - st); return stride * (-.5 + u * u * (3 - 2 * u)), lift * sin(np.pi * u), -26 * (1 - sm(u * 1.6)) + 14 * sin(np.pi * u), -34 * sin(np.pi * u)
    def idle(t):
        a = TAU * t; p = body(.03 + .015 * sin(a), 4 + 2 * sin(a), 2 * sin(a), 4 * sin(a), (3 * sin(2 * a), 6 * sin(a), 12 * sin(a + .5))); leg(p, "l", (.02, .08, 0)); leg(p, "r", (.02, -.10, 0)); larm(p, *REST_L, (10 * sin(a), 0, 0)); return rarm(p, *REST_R)
    def loco(t, stride, lift, st, lean, bob, aim):
        a = TAU * t; p = body(.05 + bob * cos(2 * a), lean + 2 * sin(2 * a), 4 * sin(a), 10 * sin(a), (0, 0, 0), (.03 * sin(a), 0))
        for s, o in (("l", 0), ("r", .5)):
            f, u, an, to = gait(t + o, stride, lift, st); leg(p, s, (-.03, f, u), an, to)
        larm(p, (.5, .15 - .35 * sin(a), -1), (.05, -.9, -.45 + .25 * sin(a))); return rarm(p, *(((-.5, -.35, -.75), (.10, -1, -.02)) if aim else ((-.5, .15 + .3 * sin(a), -1), (.05, -1, -.3))))
    walk = lambda t: loco(t, .86, .16, .60, 8, .02, True); run = lambda t: loco(t, 1.24, .34, .40, 24, .045, False)
    def shoot(t):
        k = keysf([(0, 0), (.42, 1), (.80, 1), (1, 0)], t); rec = keysf([(0, 0), (.50, 0), (.55, 1), (.78, 0), (1, 0)], t); ch = keysf([(0, 0), (.48, 1), (.52, 0), (1, 0)], t)
        p = body(.05 + .03 * k, 4 - 10 * rec, 0, -16 * k + 7 * rec, (0, 0, 4 * k), (0, .05 * rec)); leg(p, "l", (.03, .20 * k, 0)); leg(p, "r", (.05, -.22 * k, 0)); larm(p, (.6, .3 * k, -1), (.0, -.8, -.6)); G = eul(18 * rec - 1.5 * ch * sin(t * 160))
        A = np.array(REST_R[0]) * (1 - k) + np.array([-.42, -.45, -.42]) * k; B = np.array(REST_R[1]) * (1 - k) + np.array([.05, -1, .0]) * k; return rarm(p, G @ A, G @ B, k > .3)
    def attack(t):
        k = [(0, 0), (.36, -1), (.56, 1), (.74, .8), (1, 0)]; w = keysf(k, t); p = body(.08, 12 + 14 * max(0, w), 0, -40 * min(0, w) * -1 - 34 * max(0, w), (0, 0, 0), (0, -.14 * max(0, w))); leg(p, "l", (.02, .24 * max(0, w), 0)); leg(p, "r", (.02, -.18, 0))
        b, c = max(0, -w), max(0, w); U = np.array(REST_L[0]) * (1 - b - c) + np.array([.95, .45, .55]) * b + np.array([-.15, -1, -.05]) * c; F = np.array(REST_L[1]) * (1 - b - c) + np.array([.45, -.2, 1]) * b + np.array([-.65, -.8, -.45]) * c; larm(p, U, F, (-30 * c, 0, 0)); return rarm(p, *REST_R)
    def hit(t):
        k = sin(np.pi * t) ** .7; p = body(.06 * k, -16 * k, 8 * k, 16 * k, (18 * k, 8 * k, 0), (0, .12 * k)); leg(p, "l", (.02, .06, 0)); leg(p, "r", (.03, -.16 * k, 0)); larm(p, (.8, .1, -.7 + .4 * k), (.3, -.7, -.3)); return rarm(p, (-.8, .1, -.7 + .3 * k), (-.2, -.9, -.2))
    def dead():
        p = rig.pose(); p.root = np.array([.05, .30, .19 - r[0][2]]); p.set("pelvis", 78, 14, 12); p.set("spine", -10, 10, 0); p.set("chest", 6, 8, 0); p.set("neck", 14, 12, 20); p.set("head", 12, 18, 24)
        def ax(b, c, d): p.aim(b, r[I[c]] - r[I[b]], d)
        ax("arm1_l", "arm2_l", (.95, .25, -.08)); ax("arm2_l", "hand_l", (.4, .9, -.06)); ax("arm1_r", "arm2_r", (-.9, -.3, -.08)); ax("arm2_r", "hand_r", (-.5, -.85, -.02))
        for s, x, u in (("l", 1, .55), ("r", -1, .05)): ax(f"thigh_{s}", f"shin_{s}", (.5 * x, -.75, u)); ax(f"shin_{s}", f"foot_{s}", (.15 * x, -.75, -u * 1.1 - .05)); ax(f"foot_{s}", f"toe_{s}", (.1 * x, -1, -.10))
        return p
    D = dead()
    def death(t):
        a = idle(0); b = hit(.5); c = body(.42, -46, 10, 20, (-20, 10, 0), (0, .24)); leg(c, "l", (.04, .10, 0)); leg(c, "r", (.05, -.06, 0)); larm(c, (.9, .0, .3), (.5, -.5, .7)); rarm(c, (-.9, .1, .2), (-.4, -.6, .6))
        e = D.copy(); e.root = D.root + [0, 0, .06]; return keys([(0, a, "io"), (.16, b, "out"), (.42, c, "io"), (.68, D, "in_"), (.78, e, "out"), (.90, D, "in_"), (1, D, "lin")], t)
    def spawn(t):
        c = body(.50, 46, 0, 12, (-20, 0, 0), (0, -.06)); leg(c, "l", (.06, .18, 0)); leg(c, "r", (.06, -.12, 0)); larm(c, (.5, -.5, -.9), (.0, -.5, -1)); rarm(c, (-.8, .4, -.4), (-.3, -.4, -.8)); a = c.copy(); a.root = c.root + [0, 0, 1.6]
        return keys([(0, a, "lin"), (.18, c, "in_"), (.45, c, "lin"), (1, idle(0), "io")], t)
    return [("idle", idle, 2.2, 22, True, 0), ("walk", walk, .90, 20, True, .86 / .60 / .90), ("run", run, .56, 16, True, 1.24 / .40 / .56), ("attack", attack, .85, 18, False, 0), ("shoot", shoot, 1.15, 26, False, 0), ("hit", hit, .36, 8, False, 0),
            ("death", death, 1.15, 26, False, 0), ("spawn", spawn, 1.0, 20, False, 0)]


# ------------------------------------------------------------------ drifter
def drifter_clips(kind, rig):
    r = rig.rest; I = rig.i
    def make(t, z=0, tilt=(0, 0, 0), spread=0, wave=1.0, trail=0, core=0, wt=None):
        a = TAU * t; p = rig.pose(); p.root = np.array([0, 0, z]); p.set("bell", *tilt); p.set("core", 0, 0, core); G = p.G[0]
        for i in range(6):
            an = i * np.pi / 3 + np.pi / 6; d = np.array([cos(an), sin(an), 0])
            for k in range(3):
                b = f"t{i}_{k}"; e = r[I[f"t{i}_{k + 1}"]] if k < 2 else np.array([cos(an) * .42, sin(an) * .42, .30]); w = sin(a * (wt or 1) + i * 1.05 - k * .9) * wave
                p.aim(b, e - r[I[b]], G @ unit(unit(e - r[I[b]]) + d * (.22 * w + spread * (.7 + .5 * k)) + np.array([-d[1], d[0], 0]) * .14 * w + np.array([0, trail * (.4 + .5 * k), 0])))
        return p
    idle = lambda t: make(t, .10 * sin(TAU * t), (3 * sin(TAU * t), 3 * cos(TAU * t), 0), 0, 1)
    walk = lambda t: make(t, .08 * sin(TAU * t), (-14 + 3 * sin(TAU * t), 3 * cos(TAU * t), 0), 0, 1, .55)
    def shoot(t):
        k = keysf([(0, 0), (.45, 1), (.52, -.5), (.75, 0), (1, 0)], t); return make(t, .08 * k, (-9 * k, 0, 0), .55 * k, .5, 0, 40 * k)
    hit = lambda t: make(t, -.10 * sin(np.pi * t), (15 * sin(np.pi * t), 9 * sin(np.pi * t), 0), .5 * sin(np.pi * t), .6)
    def death(t):
        k = t * t; f = min(1, k * 1.5); return make(t, -1.72 * f, (38 * f + 12 * sin(t * 18) * (1 - t), 34 * f, 60 * k), -.10 * (1 - f) + 1.5 * f, 1 - f, 0, 0)
    spawn = lambda t: make(t, 1.9 * (1 - sm(t)), (0, 0, 220 * (1 - sm(t))), .9 * (1 - sm(t)), .7)
    return [("idle", idle, 2.6, 24, True, 0), ("walk", walk, 1.7, 20, True, 2.0), ("run", walk, 1.1, 20, True, 4.0), ("shoot", shoot, 1.2, 22, False, 0), ("attack", shoot, 1.0, 20, False, 0), ("hit", hit, .4, 8, False, 0), ("death", death, 1.1, 22, False, 0), ("spawn", spawn, 1.3, 20, False, 0)]


# ------------------------------------------------------------------ matriarch
def matriarch_clips(kind, rig):
    r = rig.rest; I = rig.i; X = {"l": 1, "r": -1}
    fist = {s: np.array([X[s] * .79, -.60, .22]) for s in "lr"}; paw = {s: np.array([X[s] * .43, .62, .05]) for s in "lr"}
    def body(drop=0, pitch=0, sway=0, twist=0, head=(0, 0, 0), jaw=0, root=(0, 0)):
        p = rig.pose(); p.root = np.array([root[0], root[1], -drop]); p.set("pelvis", pitch * .4, sway * .5, -twist * .3); p.set("spine", pitch * .35, sway * .3, twist * .4); p.set("chest", pitch * .25, sway * .3, twist * .5)
        p.set("neck", -pitch * .4 + head[0] * .5, head[1] * .5, head[2] * .5); p.set("head", -pitch * .5 + head[0] * .5, head[1] * .5, head[2] * .5); p.set("jaw", -jaw, 0, 0); return p
    def fore(p, s, off, fl=0):
        x = X[s]; w0 = r[I[f"hand_{s}"]]; t = w0 + np.array([off[0] * x, -off[1], off[2]]); p.ik(f"arm1_{s}", f"arm2_{s}", w0, t, (x * .9, .9, .1)); return p.orient(f"hand_{s}", Rx(np.radians(-fl)))
    def hind(p, s, off, fl=0):
        x = X[s]; w0 = r[I[f"foot_{s}"]]; t = w0 + np.array([off[0] * x, -off[1], off[2]]); p.ik(f"thigh_{s}", f"shin_{s}", w0, t, (x * .3, -1, .1)); return p.orient(f"foot_{s}", Rx(np.radians(-fl)))
    def step(ph, stride, lift, st):
        ph = saw(ph)
        if ph < st: return stride * (.5 - ph / st), 0, 0
        u = (ph - st) / (1 - st); return stride * (-.5 + u * u * (3 - 2 * u)), lift * sin(np.pi * u), -34 * sin(np.pi * u)
    def loco(t, stride, lift, st, bob, off, pitch=0, jaw=6):
        a = TAU * t; p = body(.03 + bob * cos(2 * a), pitch + 3 * sin(2 * a), 5 * sin(a), 7 * sin(a), (4 * sin(2 * a), 0, -5 * sin(a)), jaw + 4 * sin(2 * a))
        for s, o in off["f"]: f, u, fl = step(t + o, stride, lift, st); fore(p, s, (.02, f, u), fl)
        for s, o in off["h"]: f, u, fl = step(t + o, stride * .9, lift * .7, st); hind(p, s, (.0, f, u), -fl)
        return p
    def plant(p, l=(0, 0, 0), q=(0, 0, 0), hl=(0, 0, 0), hr=(0, 0, 0), fl=0): fore(p, "l", l, fl); fore(p, "r", q, fl); hind(p, "l", hl); return hind(p, "r", hr)
    idle = lambda t: plant(body(.02 + .02 * sin(TAU * t), 2 * sin(TAU * t), 2 * sin(TAU * t), 3 * sin(TAU * t), (4 * sin(2 * TAU * t), 0, 9 * sin(TAU * t)), 6 + 6 * sin(TAU * t)))
    walk = lambda t: loco(t, .62, .20, .64, .018, dict(f=(("l", 0), ("r", .5)), h=(("l", .72), ("r", .22))))
    run = lambda t: loco(t, .96, .30, .46, .05, dict(f=(("l", 0), ("r", .14)), h=(("l", .52), ("r", .62))), 0, 22)
    def slam(t):
        up = body(-.10, 34, 0, 0, (10, 0, 0), 30, (0, .16)); hind(up, "l", (0, 0, 0)); hind(up, "r", (0, 0, 0)); fore(up, "l", (-.25, .36, 1.62), -70); fore(up, "r", (-.25, .36, 1.62), -70)
        dn = body(.16, -14, 0, 0, (-6, 0, 0), 26, (0, -.18)); plant(dn, (-.10, .42, 0), (-.10, .42, 0), (0, -.05, 0), (0, -.05, 0)); a = idle(0)
        return keys([(0, a, "io"), (.42, up, "io"), (.52, up, "lin"), (.62, dn, "in3"), (.78, dn, "lin"), (1, a, "io")], t)
    def swipe(t):
        a = idle(0); b = body(.04, 10, -8, -30, (0, 0, 20), 16, (0, .05)); plant(b, (0, 0, 0)); fore(b, "r", (.55, -.10, .85), -30); c = body(.08, -6, 8, 34, (0, 0, -24), 26, (0, -.10)); plant(c, (0, 0, 0)); fore(c, "r", (-.95, .55, .42), 20)
        return keys([(0, a, "io"), (.38, b, "io"), (.56, c, "in_"), (.68, c, "lin"), (1, a, "io")], t)
    def roar(t):
        a = idle(0); b = body(.12, -10, 0, 0, (-20, 0, 0), 4); plant(b); c = body(-.06, 24, 0, 0, (30, 0, 0), 40, (0, .06)); plant(c, (.10, .12, 0), (.10, .12, 0)); p = keys([(0, a, "io"), (.20, b, "io"), (.36, c, "out"), (.82, c, "lin"), (1, a, "io")], t)
        if .34 < t < .84: p.turn("head", 2 * sin(t * 130), 4 * sin(t * 90), 9 * sin(t * 40))
        return p
    def shoot(t):
        k = keysf([(0, 0), (.45, -1), (.55, 1), (.72, .5), (1, 0)], t); return plant(body(.06 * abs(k), -9 * k if k > 0 else -16 * k, 0, 0, (12 * -k, 0, 0), 14 + 30 * max(0, k), (0, -.12 * k)))
    hit = lambda t: plant(body(.07 * sin(np.pi * t), 9 * sin(np.pi * t), 10 * sin(np.pi * t), 10 * sin(np.pi * t), (16 * sin(np.pi * t), 12 * sin(np.pi * t), 0), 34 * sin(np.pi * t)))
    def death(t):
        a = idle(0); b = body(-.06, 26, 10, 14, (30, 14, 0), 40, (0, .10)); plant(b, (0, .10, 0), (.10, .20, .30)); c = body(.42, -14, 14, 10, (-18, 16, 10), 24, (.05, -.05)); plant(c, (.30, .25, 0), (.20, .05, 0), (.10, -.10, 0), (.10, -.10, 0))
        d = rig.pose(); d.root = np.array([.22, -.10, -.66]); d.set("pelvis", -4, 24, 6); d.set("spine", -4, 14, 0); d.set("chest", -6, 14, 0); d.set("neck", -14, 14, 12); d.set("head", -10, 22, 16); d.set("jaw", -26)
        fore(d, "l", (.50, .30, -.22), 60); fore(d, "r", (.42, -.55, -.22), 60); hind(d, "l", (.35, .15, 0)); hind(d, "r", (.30, -.25, 0)); e = d.copy(); e.root = d.root + [0, 0, .05]
        return keys([(0, a, "io"), (.18, b, "out"), (.34, b, "lin"), (.52, c, "in_"), (.62, c, "lin"), (.82, d, "in_"), (.89, e, "out"), (.96, d, "in_"), (1, d, "lin")], t)
    def spawn(t):
        k = sm(t / .6); p = body(1.75 * (1 - k), 40 * (1 - k), 8 * sin(t * 14) * (1 - t), 0, (20 * (1 - k), 0, 0), 30 * (1 - t) + 6); z = -1.75 * (1 - k); fore(p, "l", (.1, .2 * (1 - k), max(z, -1.2) + .9 * (1 - k)), -40 * (1 - k)); fore(p, "r", (.1, .3 * (1 - k), max(z, -1.2) + 1.2 * (1 - k)), -40 * (1 - k)); hind(p, "l", (0, 0, z)); return hind(p, "r", (0, 0, z))
    return [("idle", idle, 3.0, 24, True, 0), ("walk", walk, 1.45, 24, True, .62 / .64 / 1.45), ("run", run, .78, 20, True, .96 / .46 / .78), ("attack", slam, 1.9, 34, False, 0), ("attack2", swipe, 1.35, 24, False, 0), ("shoot", shoot, 1.3, 22, False, 0),
            ("roar", roar, 2.4, 32, False, 0), ("hit", hit, .6, 10, False, 0), ("death", death, 3.0, 44, False, 0), ("spawn", spawn, 2.6, 34, False, 0)]


# ------------------------------------------------------------------ burrower: rooted in the ground, so everything is in the trunk
def burrower_clips(kind, rig):
    r = rig.rest; I = rig.i; X = {"l": 1, "r": -1}; H = r[I["head"]]
    def make(lean=(0, 0, 0, 0, 0), side=(0, 0, 0, 0, 0), twist=0, head=(0, 0, 0), open_=.3, z=0, arms=(0, 0, 0), roll=0):
        """lean / side: degrees for each part of the trunk, bottom to top; + is forward / to its left. open_: 0 shut .. 1 wide."""
        p = rig.pose(); p.root = np.array([0, 0, z])
        for i, b in enumerate(("base", "s1", "s2", "s3", "neck")): p.set(b, -lean[i], side[i], twist / 5)
        p.set("head", -head[0], head[1], head[2] + roll); G = p.G[I["head"]]
        for i in range(4):
            b = f"p{i}"; a = np.pi / 4 + i * np.pi / 2; ax = unit((0, -.94, .34)); up = unit((0, .34, .94)); o = np.array([cos(a), 0, 0]) + up * sin(a); d = unit(o * .24 + ax * .84); p.aim(b, d, G @ unit(o * (-.10 + 1.25 * open_) + ax * (1.0 - .55 * open_)))
        for q in "lr": p.set(f"arm1_{q}", -arms[0], X[q] * arms[1] * .4, X[q] * arms[1]); p.set(f"arm2_{q}", -arms[2], 0, X[q] * arms[1] * .5)
        return p
    def idle(t): a = TAU * t; return make([3 * sin(a - i * .7) for i in range(5)], [6 * sin(a * 1 - i * .8 + 1) for i in range(5)], 10 * sin(a), (5 * sin(a + 2), 0, 8 * sin(a + .5)), .32 + .12 * sin(2 * a), 0, (6 * sin(a), 5 * sin(a), 9 * sin(a + 1)))
    def attack(t):
        a = idle(0); b = make((-6, -12, -16, -18, -16), head=(20, 0, 0), open_=1.0, arms=(-34, 22, -30)); c = make((10, 22, 30, 26, 14), head=(-26, 0, 0), open_=.95, arms=(46, -10, 34)); d = make((10, 23, 31, 27, 16), head=(-22, 0, 0), open_=.02, arms=(50, -14, 40))
        return keys([(0, a, "io"), (.38, b, "io"), (.44, b, "lin"), (.56, c, "in_"), (.62, d, "in_"), (.76, d, "lin"), (1, a, "io")], t)
    def sweep(t):
        a = idle(0); b = make((4, 8, 10, 6, 2), (-6, -10, -14, -12, -8), -70, (0, 0, -20), .5, 0, (10, 40, -20)); c = make((8, 14, 18, 14, 8), (8, 12, 14, 12, 8), 95, (0, 0, 30), .7, 0, (34, 30, 10))
        return keys([(0, a, "io"), (.36, b, "io"), (.62, c, "in_"), (.74, c, "lin"), (1, a, "io")], t)
    def hit(t): k = sin(np.pi * t); return make((-7 * k, -10 * k, -10 * k, -8 * k, -6 * k), (4 * k, 6 * k, 6 * k, 0, 0), 14 * k, (18 * k, 10 * k, 0), .3 + .6 * k)
    def up(t):            # bursts out, turning like a drill, then opens its jaws
        k = sm(t / .55); w = 1 - k; return make([-4 * w, -4 * w, -6 * sin(t * 9) * (1 - t), -10 * sin(t * 9 + 1) * (1 - t), -12 * w], (0, 0, 0, 0, 0), 0, (30 * sm((t - .35) / .3) * (1 - sm((t - .75) / .25)), 0, 0), .02 + sm((t - .42) / .2) * (.98 - .66 * sm((t - .8) / .2)), -3.75 * w, (-60 * w, -20 * w, -50 * w), 300 * w)
    def death(t):
        a = idle(0); b = make((-10, -18, -22, -20, -14), (6, 10, 12, 8, 4), 40, (34, 20, 30), 1.0, 0, (-40, 40, -40)); c = make((8, 10, -6, -12, 10), (-10, -16, -18, -14, -8), -60, (-10, -20, -30), .7, 0, (20, 50, 10)); d = make((14, 34, 40, 26, 8), (8, 12, 10, 4, 0), 24, (-20, 16, 20), .55, -.35, (30, 60, 30)); e = make((13, 33, 39, 24, 6), (8, 12, 10, 4, 0), 24, (-17, 16, 20), .6, -.35, (28, 62, 28))
        return keys([(0, a, "io"), (.16, b, "out"), (.34, c, "io"), (.50, b, "io"), (.74, d, "in_"), (.80, e, "out"), (.88, d, "in_"), (1, d, "lin")], t)
    dive = lambda t: up(1 - t)
    return [("idle", idle, 2.6, 24, True, 0), ("walk", idle, 1.6, 8, True, 6.5), ("run", idle, 1.6, 8, True, 6.5), ("attack", attack, 1.25, 24, False, 0), ("attack2", sweep, 1.2, 22, False, 0), ("hit", hit, .42, 8, False, 0), ("death", death, 2.0, 34, False, 0), ("spawn", up, 1.3, 26, False, 0), ("dive", dive, .85, 18, False, 0)]


# ------------------------------------------------------------------ harbinger: wings, a tail and four arms that pick things up
def harbinger_clips(kind, rig):
    r = rig.rest; I = rig.i; X = {"l": 1, "r": -1}
    def make(flap=(0, 0), sweep=0, z=0, pitch=0, roll=0, yaw=0, tail=(0, 0), head=(0, 0), jaw=0, arms=(0, 0), hind=0, root=(0, 0)):
        """flap: degrees up at the shoulder and at the elbow. sweep: wings back. arms: (spread, reach down/forward)."""
        p = rig.pose(); p.root = np.array([root[0], root[1], z]); p.set("body", -pitch, roll, yaw); p.set("head", -head[0], 0, head[1])
        for q in "lr":
            x = X[q]; p.set(f"jaw_{q}", 0, 0, -x * jaw); p.R[I[f"wing1_{q}"]] = Rz(np.radians(x * sweep)) @ Ry(np.radians(-x * flap[0])); p.update(); p.R[I[f"wing2_{q}"]] = Rz(np.radians(x * sweep * .9)) @ Ry(np.radians(-x * flap[1])); p.update(); p.set(f"hind_{q}", 0, -x * (flap[0] * .7 + hind), 0)
        for i in range(3): p.set(f"tail{i + 1}", tail[0] * (.7 + .3 * i), 0, tail[1] * (.7 + .4 * i))
        for i in range(4):
            fw = 1 if i < 2 else -1; x = 1 if i % 2 == 0 else -1; p.set(f"t{i}_0", -arms[1] * (1 if fw > 0 else .4), -x * arms[0], 0); p.set(f"t{i}_1", -arms[1] * .8, -x * arms[0] * .6, 0)
        return p
    def fly(t, amp=26, bob=.05, pitch=0, sweep=0, w=1):
        a = TAU * t; return make((amp * sin(a) + 6, amp * .95 * sin(a - .9)), sweep, -bob * sin(a - .5), pitch + 2 * sin(a), 0, 0, (6 * sin(a - 1), 8 * sin(a * w)), (4 * sin(a + 1), 0), 6 + 6 * sin(a), (6 + 5 * sin(a), 10 * sin(a - 1)))
    idle = lambda t: fly(t, 24, .06)
    run = lambda t: fly(t, 34, .08, -8, 10)
    def swoop(t):          # wings folded back, then flung open to pull up
        a = idle(0); b = make((38, 26), 4, .06, 20, 0, 0, (-10, 0), (-10, 0), 20, (20, -20)); c = make((10, -8), 48, 0, -26, 0, 0, (10, 0), (18, 0), 4, (-6, -60), -10); d = make((46, 34), -6, 0, 26, 0, 0, (-18, 0), (-16, 0), 30, (26, 30), 10)
        return keys([(0, a, "io"), (.18, b, "io"), (.34, c, "io"), (.66, c, "lin"), (.80, d, "out"), (1, a, "io")], t)
    def shoot(t):
        a = idle(0); b = make((30, 20), 6, .05, 16, 0, 0, (-14, 0), (-14, 0), 34, (30, 10)); c = make((4, -10), 0, -.05, 30, 0, 0, (16, 0), (22, 0), 40, (36, 40)); a2 = make((14, 4), 0, 0, 28, 0, 0, (10, 0), (20, 0), 36, (34, 36))
        return keys([(0, a, "io"), (.30, b, "io"), (.42, c, "out"), (.60, a2, "io"), (.82, c, "io"), (1, a, "io")], t)
    def lift(t):           # hangs in the air with its arms spread while it holds things up
        a = TAU * t; return make((18 * sin(2 * a) + 14, 16 * sin(2 * a - .9) + 4), -4, -.03 * sin(2 * a), 14, 0, 0, (4 * sin(a), 10 * sin(a)), (-6 + 4 * sin(a), 0), 30 + 6 * sin(3 * a), (40 + 6 * sin(3 * a), 24))
    def roar(t):
        a = idle(0); b = make((-20, -24), 14, -.06, -12, 0, 0, (16, 0), (20, 0), 0, (-10, -20)); c = make((44, 40), -8, .08, 30, 0, 0, (-24, 0), (-30, 0), 46, (44, 30)); p = keys([(0, a, "io"), (.24, b, "io"), (.40, c, "out"), (.80, c, "lin"), (1, a, "io")], t)
        if .38 < t < .82: p.turn("head", 3 * sin(t * 120), 0, 5 * sin(t * 60))
        return p
    def hit(t): k = sin(np.pi * t); return make((24 + 14 * k, 8 + 20 * k), 0, -.05 * k, 12 * k, 14 * k, 8 * k, (-12 * k, 16 * k), (-14 * k, 10 * k), 30 * k, (24 * k, 10))
    D = make((-20, -34), 22, -.52, -4, 9, 0, (6, 26), (-10, 24), 30, (66, 40), 20)                                 # on the ground, wings spread out flat
    def down(t):           # knocked out of the sky
        a = hit(.5); b = make((60, 50), 10, .10, 34, 46, 20, (-20, 20), (-20, 20), 40, (30, 0)); c = make((30, 10), 30, -.30, -30, -24, 0, (20, -20), (10, 0), 20, (20, -20)); e = D.copy(); e.root = D.root + [0, 0, .10]
        return keys([(0, a, "lin"), (.30, b, "io"), (.66, c, "in_"), (.76, D, "in_"), (.84, e, "out"), (.92, D, "in_"), (1, D, "lin")], t)
    def stunned(t): a = TAU * t; p = D.copy(); p.turn("head", 6 * sin(a), 0, 8 * sin(a + 1)); p.turn("wing2_l", 0, -5 * sin(2 * a), 0); p.turn("wing2_r", 0, 6 * sin(2 * a + 1), 0); p.turn("tail2", 0, 0, 10 * sin(a)); p.turn("body", 1.5 * sin(2 * a), 0, 0); return p
    def rise(t): a = idle(0); b = make((52, 44), -4, -.30, 12, 0, 0, (-10, 0), (-20, 0), 40, (30, 10)); c = make((-34, -30), 6, .04, 4, 0, 0, (10, 0), (0, 0), 10, (6, 0)); return keys([(0, D, "lin"), (.24, b, "io"), (.42, c, "in_"), (.66, b.copy(), "io"), (.82, c, "in_"), (1, a, "io")], t)
    def death(t):
        a = hit(.5); b = make((58, 60), -6, .12, 40, 20, 30, (-26, 20), (-36, 20), 46, (50, 20)); c = make((20, -40), 30, -.20, -34, -50, 60, (24, -26), (14, 0), 26, (10, -30)); e = make((-24, -40), 30, -.56, -8, 22, 70, (10, 40), (16, 34), 20, (74, 50), 24)
        return keys([(0, a, "lin"), (.20, b, "io"), (.34, b, "lin"), (.64, c, "in_"), (.74, e, "in_"), (1, e, "lin")], t)
    return [("idle", idle, 1.7, 24, True, 0), ("walk", idle, 1.5, 24, True, 6.0), ("run", run, 1.05, 20, True, 11.0), ("attack", swoop, 3.0, 40, False, 0), ("shoot", shoot, 2.2, 30, False, 0), ("lift", lift, 2.0, 28, True, 0), ("roar", roar, 2.4, 32, False, 0), ("hit", hit, .5, 9, False, 0), ("down", down, 1.8, 30, False, 0), ("stunned", stunned, 2.2, 24, True, 0), ("rise", rise, 1.8, 28, False, 0), ("death", death, 3.0, 40, False, 0), ("spawn", run, 1.05, 20, False, 0)]


MAKE = dict(walker=zombie_clips, runner=zombie_clips, bloater=zombie_clips, brute=zombie_clips, skitter=skitter_clips, stalker=stalker_clips, drifter=drifter_clips, matriarch=matriarch_clips, survivor=survivor_clips, screamer=zombie_clips, burrower=burrower_clips, harbinger=harbinger_clips)


def bake(kind):
    rig, d = load_rig(kind)
    mats, info, row = [], [], 0
    for name, fn, dur, n, loop, speed in MAKE[kind](kind, rig):
        # Loops store one extra frame equal to the first, so blending never wraps
        ts = [i / n for i in range(n + 1)]
        for t in ts: mats.append(fn((t % 1.0) if loop else t).matrices())
        info.append((name, row, n, dur, int(loop), speed)); row += n + 1
    M = np.array(mats, np.float32)
    np.savez_compressed(os.path.join(OUT, kind + "_anim.npz"), M=M, names=np.array([i[0] for i in info]), info=np.array([i[1:] for i in info], np.float64))
    print(kind, M.shape, "frames", row, [(i[0], round(i[5], 2)) for i in info if i[5]], flush=True)


if __name__ == "__main__":
    for k in (sys.argv[1].split(",") if len(sys.argv) > 1 else MAKE):
        bake(k)

"""Loads the CC0 MakeHuman base mesh (from MPFB2) and shapes it with morph targets.

Everything is returned in metres, Blender axes: Z up, the body faces -Y, feet at z = 0.
"""
import gzip, json, os
import numpy as np

DATA = os.environ.get("MPFB_DATA", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "source", "makehuman"))
SCALE = 0.1


class Human:
    def __init__(self):
        verts, uvs, faces, fuv, groups = [], [], [], [], {}
        cur = None
        with open(f"{DATA}/3dobjs/base.obj") as f:
            for line in f:
                p = line.split()
                if not p:
                    continue
                if p[0] == "v":
                    verts.append([float(a) for a in p[1:4]])
                elif p[0] == "vt":
                    uvs.append([float(a) for a in p[1:3]])
                elif p[0] == "g":
                    cur = p[1]
                    groups.setdefault(cur, [])
                elif p[0] == "f":
                    idx = [q.split("/") for q in p[1:]]
                    groups[cur].append(len(faces))
                    faces.append([int(q[0]) - 1 for q in idx])
                    fuv.append([int(q[1]) - 1 for q in idx])
        self.base = np.array(verts)
        self.v = self.base.copy()
        self.uv = np.array(uvs)
        self.faces = faces
        self.fuv = fuv
        self.groups = groups

    # ---- morphs -----------------------------------------------------------
    def target(self, path, w=1.0):
        fn = f"{DATA}/targets/{path}.target.gz"
        with gzip.open(fn, "rt") as f:
            for line in f:
                if line.startswith("#") or not line.strip():
                    continue
                i, x, y, z = line.split()
                self.v[int(i)] += w * np.array([float(x), float(y), float(z)])
        return self

    def macro(self, gender="male", age="young", muscle=0.5, weight=0.5, height=0.5, race="caucasian", proportions=0.5):
        """muscle / weight / height / proportions: 0..1, 0.5 is average."""
        self.target(f"macrodetails/{race}-{gender}-{age}", 1.0)

        def split(x):  # -> [(name, weight)]
            if x < 0.5:
                return [("min", 1 - 2 * x), ("average", 2 * x)]
            return [("max", 2 * x - 1), ("average", 2 - 2 * x)]
        for mn, mw in split(muscle):
            for wn, ww in split(weight):
                k = mw * ww
                if k <= 0.001:
                    continue
                stem = f"{gender}-{age}-{mn}muscle-{wn}weight"
                self.target(f"macrodetails/universal-{stem}", k)
                if height != 0.5:
                    hn = "minheight" if height < 0.5 else "maxheight"
                    self.target(f"macrodetails/height/{stem}-{hn}", k * abs(height - 0.5) * 2)
                if proportions != 0.5:
                    pn = "uncommonproportions" if proportions < 0.5 else "idealproportions"
                    self.target(f"macrodetails/proportions/{stem}-{pn}", k * abs(proportions - 0.5) * 2)
        return self

    # ---- output -----------------------------------------------------------
    def world(self):
        """Vertices in metres, Z up, facing -Y, standing on z = 0."""
        v = self.v * SCALE
        out = np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1)
        ground = out[self._group_verts("joint-ground")].mean(0)
        out[:, 2] -= ground[2]
        return out

    def _group_verts(self, name):
        s = set()
        for f in self.groups[name]:
            s.update(self.faces[f])
        return np.array(sorted(s))

    def joint(self, name, world=None):
        w = self.world() if world is None else world
        return w[self._group_verts(name)].mean(0)

    def submesh(self, names, world=None):
        """-> verts, faces (quads as lists), original vertex index per vertex."""
        w = self.world() if world is None else world
        fs = []
        for n in names:
            fs += [self.faces[i] for i in self.groups[n]]
        used = sorted({i for f in fs for i in f})
        remap = {o: k for k, o in enumerate(used)}
        return w[used], [[remap[i] for i in f] for f in fs], np.array(used)

    def weights(self, rig="game_engine"):
        return json.load(open(f"{DATA}/rigs/standard/weights.{rig}.json"))

    def rig(self, rig="game_engine"):
        r = json.load(open(f"{DATA}/rigs/standard/rig.{rig}.json"))
        return r.get("bones", r)

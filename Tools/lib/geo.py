"""Mesh, collision and walk-grid builder for the map. Godot axes throughout: x east, y up, z south, metres."""
import json, os, math
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
META = json.load(open(os.path.join(HERE, "..", "..", "build", "layers.json")))
L = META["layers"]
HALF = 256
FACADES = dict(brick=0, plaster=1, office=2, industrial=3, shop=4, far=5)


def V(*a): return np.array(a, np.float64)
def nrm(v): v = np.asarray(v, float); return v / (np.linalg.norm(v) + 1e-12)
def rot_y(a): c, s = math.cos(a), math.sin(a); return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
def hexc(h): return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


class World:
    def __init__(self, seed=5):
        self.parts = []          # visual pieces: dict(pos, nrm, tan, uv, layer, tint, idx, kind)
        self.boxes = []          # collision: centre, half size, yaw
        self.lights = []         # for the bake: pos, colour, watts, radius
        self.points = {}         # named markers
        self.H = np.zeros((2 * HALF, 2 * HALF), np.float32)      # walkable height of each 1 m cell [z][x]
        self.rng = np.random.default_rng(seed)
        self.fires, self.glows, self.lamps = [], [], []

    # ---------------------------------------------------------------- visual pieces
    def add(self, pos, nrm_, tan, uv, idx, layer, tint=(1, 1, 1), kind="solid"):
        n = len(pos)
        self.parts.append(dict(pos=np.asarray(pos, np.float32), nrm=np.asarray(nrm_, np.float32), tan=np.asarray(tan, np.float32), uv=np.asarray(uv, np.float32),
                               idx=np.asarray(idx, np.int32).reshape(-1, 3), layer=np.full(n, L[layer] if isinstance(layer, str) else layer, np.int32), tint=np.broadcast_to(np.asarray(tint, np.float32), (n, 3)).copy(), kind=kind))

    def quad(self, p, du, dv, layer, tint=(1, 1, 1), size=None, uv0=(0, 0), uv1=None, step=(3.2, 3.2), kind="solid"):
        """A flat panel. du points right and dv up as seen from outside. size: metres per texture repeat,
        or give uv1 to stretch uv0..uv1 across it. Split into cells no bigger than `step` for the light bake."""
        p, du, dv = np.asarray(p, float), np.asarray(du, float), np.asarray(dv, float)
        W, Hh = np.linalg.norm(du), np.linalg.norm(dv); N = nrm(np.cross(du, dv)); T = du / (W + 1e-9)
        nu, nv = max(1, int(math.ceil(W / step[0] - 1e-3))), max(1, int(math.ceil(Hh / step[1] - 1e-3)))
        a, b = np.meshgrid(np.linspace(0, 1, nu + 1), np.linspace(0, 1, nv + 1)); a, b = a.ravel(), b.ravel()
        pos = p + a[:, None] * du + b[:, None] * dv
        if uv1 is None: uv = np.stack([uv0[0] + a * W / size, uv0[1] - b * Hh / size], 1)
        else: uv = np.stack([uv0[0] + a * (uv1[0] - uv0[0]), uv0[1] + b * (uv1[1] - uv0[1])], 1)
        i, j = np.meshgrid(np.arange(nu), np.arange(nv)); k = (j * (nu + 1) + i).ravel(); r = nu + 1
        idx = np.concatenate([np.stack([k, k + 1, k + 1 + r], 1), np.stack([k, k + 1 + r, k + r], 1)])      # counter-clockwise from outside
        n = len(pos)
        self.add(pos, np.tile(N, (n, 1)), np.tile(np.append(T, 1), (n, 1)), uv, idx, layer, tint, kind)

    def facade(self, o, a, ln, H, style, layer, tile=2.4, tint=(1, 1, 1), bay=3.2, storey=3.2, seed=0.5, kind="solid", step=(3.2, 3.2)):
        """A wall whose windows the shader works out (Godot/shaders/facade.gdshader). o: lower left corner seen from
        outside, a: direction to the right. Bays are stretched so that they fit the wall exactly."""
        o, a = np.asarray(o, float), np.asarray(a, float); n = max(1, int(round(ln / bay))); self.quad(o, a * ln, (0, H, 0), layer, tint, uv0=(0, 0), uv1=(ln, H), step=step, kind=kind)
        self.parts[-1]["fac"] = np.tile(np.array([ln / n, storey, FACADES[style] * 16 + round(tile * 4), seed], np.float32), (len(self.parts[-1]["pos"]), 1)); return n, ln / n

    def box(self, c, s, layer, tint=(1, 1, 1), size=3.0, yaw=0.0, top=None, collide=True, stamp=True, faces="xXzZY", step=(3.2, 3.2), pitch=0.0, roll=0.0, uvo=0.0, top_tint=None, top_size=None, kind="solid"):
        """Box with its base centre at c. faces: x -x, X +x, z -z, Z +z, y bottom, Y top."""
        c = np.asarray(c, float); w, h, d = s; R = rot_y(yaw)
        if pitch or roll:
            cp, sp, cr, sr = math.cos(pitch), math.sin(pitch), math.cos(roll), math.sin(roll); R = R @ np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]])
        X, Y, Z = R[:, 0], R[:, 1], R[:, 2]; o = c
        P = lambda x, y, z: o + X * x * w / 2 + Y * y * h + Z * z * d / 2
        u = uvo
        if "Z" in faces: self.quad(P(-1, 0, 1), X * w, Y * h, layer, tint, size, (u, 0), step=step, kind=kind)
        if "X" in faces: self.quad(P(1, 0, 1), -Z * d, Y * h, layer, tint, size, (u + w / size, 0), step=step, kind=kind)
        if "z" in faces: self.quad(P(1, 0, -1), -X * w, Y * h, layer, tint, size, (u, 0), step=step, kind=kind)
        if "x" in faces: self.quad(P(-1, 0, -1), Z * d, Y * h, layer, tint, size, (u + w / size, 0), step=step, kind=kind)
        tl = top or layer
        if "Y" in faces: self.quad(P(-1, 1, 1), X * w, -Z * d, tl, tint if top_tint is None else top_tint, top_size or size, (u, 0), step=step, kind=kind)
        if "y" in faces: self.quad(P(-1, 0, -1), X * w, Z * d, tl, tint if top_tint is None else top_tint, top_size or size, (u, 0), step=step, kind=kind)
        if collide: self.collide(c, s, yaw, stamp)

    def collide(self, c, s, yaw=0.0, stamp=True):
        self.boxes.append((np.array([c[0], c[1] + s[1] / 2, c[2]]), np.array(s, float) / 2, yaw))
        if stamp: self.stamp(c[0], c[2], s[0], s[2], yaw, c[1] + s[1])

    def stamp(self, x, z, w, d, yaw, top, grow=.18):
        """Raise the walk grid under a (rotated) rectangle."""
        r = math.hypot(w, d) / 2 + 1; x0, x1, z0, z1 = [int(math.floor(q)) for q in (x - r + HALF, x + r + HALF + 1, z - r + HALF, z + r + HALF + 1)]
        x0, z0 = max(x0, 0), max(z0, 0); x1, z1 = min(x1, 2 * HALF), min(z1, 2 * HALF)
        if x1 <= x0 or z1 <= z0: return
        gx, gz = np.meshgrid(np.arange(x0, x1) + .5 - HALF - x, np.arange(z0, z1) + .5 - HALF - z); c, s = math.cos(yaw), math.sin(yaw)
        lx, lz = gx * c - gz * s, gx * s + gz * c; m = (np.abs(lx) <= w / 2 + grow) & (np.abs(lz) <= d / 2 + grow); H = self.H[z0:z1, x0:x1]; H[m] = np.maximum(H[m], top)

    def light(self, p, color, watts, radius=.15): self.lights.append((np.asarray(p, float), np.asarray(color, float), watts, radius))
    def mark(self, name, p): self.points.setdefault(name, []).append([round(float(q), 2) for q in p])

    # ---------------------------------------------------------------- reusable shapes
    def mesh(self, m, at, yaw=0.0, scale=1.0, tint=(1, 1, 1), collide=None, stamp=True, tilt=None, kind="solid"):
        """Place a kit mesh. collide: (w, h, d) box, True for its bounds, None for none."""
        R = rot_y(yaw)
        if tilt is not None: R = R @ tilt
        s = np.broadcast_to(np.asarray(scale, float), 3); at = np.asarray(at, float); pos = (m["pos"] * s) @ R.T + at; N = (m["nrm"] / s) @ R.T; N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9; T = m["tan"].copy(); T[:, :3] = (m["tan"][:, :3] * s) @ R.T; T[:, :3] /= np.linalg.norm(T[:, :3], axis=1, keepdims=True) + 1e-9
        self.parts.append(dict(pos=pos.astype(np.float32), nrm=N.astype(np.float32), tan=T.astype(np.float32), uv=m["uv"], idx=m["idx"], layer=m["layer"], tint=(m["tint"] * np.asarray(tint, np.float32)).astype(np.float32), kind=kind))
        if collide is not None:
            lo, hi = m["pos"].min(0) * s, m["pos"].max(0) * s; size = hi - lo if collide is True else np.asarray(collide, float); mid = (lo + hi) / 2 if collide is True else np.array([0, lo[1] + size[1] / 2, 0]); q = rot_y(yaw) @ np.array([mid[0], 0, mid[2]]); self.collide((at[0] + q[0], at[1] + lo[1], at[2] + q[2]), size, yaw, stamp)


class Kit:
    """Builds one reusable mesh out of simple shapes (same calls as World, without collision)."""

    def __init__(self): self.w = World()
    def __getattr__(self, k): return getattr(self.w, k)
    def box(self, *a, **k): k["collide"] = False; self.w.box(*a, **k)
    def quad(self, *a, **k): k.setdefault("step", (99, 99)); self.w.quad(*a, **k)

    def cyl(self, a, b, ra, rb, layer, tint=(1, 1, 1), size=2.0, seg=8, caps=True):
        a, b = np.asarray(a, float), np.asarray(b, float); ax = b - a; H = np.linalg.norm(ax); ax /= H; u = nrm(np.cross(ax, [0, 0, 1] if abs(ax[2]) < .9 else [1, 0, 0])); v = np.cross(ax, u); t = np.arange(seg + 1) / seg * 2 * np.pi
        d = np.cos(t)[:, None] * u + np.sin(t)[:, None] * v; pos = np.concatenate([a + d * ra, b + d * rb]); sl = (ra - rb) / H; N = d + ax * sl; N /= np.linalg.norm(N, axis=1, keepdims=True); N = np.tile(N, (2, 1)); tg = -np.sin(t)[:, None] * u + np.cos(t)[:, None] * v; T = np.concatenate([np.tile(tg, (2, 1)), np.ones((2 * seg + 2, 1))], 1)
        per = max(1, round(2 * np.pi * max(ra, rb) / size)) if 2 * np.pi * max(ra, rb) > size * .5 else 2 * np.pi * max(ra, rb) / size; U = np.tile(t / (2 * np.pi) * per, 2); Vv = np.concatenate([np.zeros(seg + 1), np.full(seg + 1, -H / size)]); i = np.arange(seg); r = seg + 1
        flip = np.dot(np.cross(tg[0], ax), d[0]) < 0; f = np.concatenate([np.stack([i, i + 1, i + 1 + r], 1), np.stack([i, i + 1 + r, i + r], 1)]); f = f[:, ::-1] if flip else f; T[:, 3] = -1 if flip else 1
        self.w.add(pos, N, T, np.stack([U, Vv], 1), f, layer, tint)
        if caps:
            for c, rr, n in ((a, ra, -ax), (b, rb, ax)):
                if rr < .01: continue
                q = np.concatenate([[c], c + d[:-1] * rr]); k = np.arange(seg); f = np.stack([np.zeros(seg, int), 1 + k, 1 + (k + 1) % seg], 1); f = f if np.dot(np.cross(q[1] - q[0], q[2] - q[0]), n) > 0 else f[:, ::-1]
                self.w.add(q, np.tile(n, (seg + 1, 1)), np.tile(np.append(u, 1), (seg + 1, 1)), np.stack([(q - c) @ u, (q - c) @ v], 1) / size, f, layer, tint)

    def extrude(self, prof, width, layer, tint=(1, 1, 1), size=2.0, x=0.0, taper=1.0, cap_layer=None, cap_tint=None, smooth=False):
        """Side silhouette (list of (z, y), counter-clockwise seen from +x) pulled out to `width` along x."""
        P = np.asarray(prof, float); n = len(P); h = width / 2; ymin, ymax = P[:, 1].min(), P[:, 1].max(); k = 1 - (1 - taper) * (P[:, 1] - ymin) / max(ymax - ymin, 1e-6)
        for i in range(n):
            a, b = P[i], P[(i + 1) % n]; ka, kb = k[i], k[(i + 1) % n]; pa, pb = np.array([x + h * ka, a[1], a[0]]), np.array([x + h * kb, b[1], b[0]]); qa, qb = np.array([x - h * ka, a[1], a[0]]), np.array([x - h * kb, b[1], b[0]]); N = nrm(np.cross(qa - pa, pb - pa)); L_ = np.linalg.norm(pb - pa); W = width / size
            self.w.add([pa, qa, qb, pb], np.tile(N, (4, 1)), np.tile(np.append(nrm(qa - pa), 1), (4, 1)), [(0, 0), (W, 0), (W, -L_ / size), (0, -L_ / size)], [(0, 1, 2), (0, 2, 3)], layer, tint)
        tri = triangulate(P)
        for s in (1, -1):
            pos = np.stack([x + s * h * k, P[:, 1], P[:, 0]], 1); f = tri if s > 0 else tri[:, ::-1]
            if np.dot(np.cross(pos[f[0][1]] - pos[f[0][0]], pos[f[0][2]] - pos[f[0][0]]), [s, 0, 0]) < 0: f = f[:, ::-1]
            self.w.add(pos, np.tile([s, 0, 0], (n, 1)), np.tile([0, 0, -s, 1], (n, 1)), np.stack([-s * P[:, 0], -P[:, 1]], 1) / size, f, cap_layer or layer, tint if cap_tint is None else cap_tint)

    def done(self):
        ps = self.w.parts; off = np.cumsum([0] + [len(p["pos"]) for p in ps[:-1]])
        out = {k: np.concatenate([p[k] for p in ps]) for k in ("pos", "nrm", "tan", "uv", "layer", "tint")}; out["idx"] = np.concatenate([p["idx"] + o for p, o in zip(ps, off)]); return out


def triangulate(P):
    """Ear clipping for a simple polygon."""
    idx = list(range(len(P))); area = 0.5 * sum(P[i][0] * P[(i + 1) % len(P)][1] - P[(i + 1) % len(P)][0] * P[i][1] for i in range(len(P)))
    if area < 0: idx.reverse()
    cr = lambda a, b, c: (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]); out = []; guard = 0
    while len(idx) > 3 and guard < 999:
        guard += 1
        for k in range(len(idx)):
            i, j, l = idx[k - 1], idx[k], idx[(k + 1) % len(idx)]
            if cr(P[i], P[j], P[l]) <= 1e-9: continue
            if any(cr(P[i], P[j], P[q]) >= 0 and cr(P[j], P[l], P[q]) >= 0 and cr(P[l], P[i], P[q]) >= 0 for q in idx if q not in (i, j, l)): continue
            out.append((i, j, l)); idx.pop(k); break
        else: break
    out.append(tuple(idx[:3])); return np.array(out)

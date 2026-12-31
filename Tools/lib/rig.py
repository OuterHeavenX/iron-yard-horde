"""Tiny skeleton toolkit: forward kinematics, aiming, two-bone IK, pose blending.

Rest frames are all aligned with the model axes (X = its left, -Y = forward, Z = up), so a bone's
local rotation is simply "turn relative to the parent" in those axes.
"""
import numpy as np

def Rx(a): c, s = np.cos(a), np.sin(a); return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
def Ry(a): c, s = np.cos(a), np.sin(a); return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
def Rz(a): c, s = np.cos(a), np.sin(a); return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
def eul(x=0, y=0, z=0):
    """Degrees. x: + leans back / raises the front, y: + tips to its left, z: + turns to its left."""
    return Rz(np.radians(z)) @ Ry(np.radians(y)) @ Rx(np.radians(-x))
def unit(v): v = np.asarray(v, float); return v / (np.linalg.norm(v) + 1e-12)

def between(a, b):
    a, b = unit(a), unit(b)
    c = float(a @ b)
    if c < -.9999:
        ax = unit(np.cross(a, [1, 0, 0]) if abs(a[0]) < .9 else np.cross(a, [0, 1, 0]))
        return 2 * np.outer(ax, ax) - np.eye(3)
    v = np.cross(a, b)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)

def q_of(R):
    t = np.trace(R)
    if t > 0:
        s = 2 * np.sqrt(t + 1); q = [s / 4, (R[2, 1] - R[1, 2]) / s, (R[0, 2] - R[2, 0]) / s, (R[1, 0] - R[0, 1]) / s]
    else:
        i = int(np.argmax(np.diag(R))); j, k = (i + 1) % 3, (i + 2) % 3
        s = 2 * np.sqrt(max(1e-12, 1 + R[i, i] - R[j, j] - R[k, k])); q = [0] * 4
        q[0] = (R[k, j] - R[j, k]) / s; q[1 + i] = s / 4; q[1 + j] = (R[j, i] + R[i, j]) / s; q[1 + k] = (R[k, i] + R[i, k]) / s
    return unit(q)

def R_of(q):
    w, x, y, z = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])

def slerp(a, b, t):
    d = float(a @ b)
    if d < 0: b, d = -b, -d
    if d > .9995: return unit(a + (b - a) * t)
    th = np.arccos(d)
    return (np.sin((1 - t) * th) * a + np.sin(t * th) * b) / np.sin(th)


class Rig:
    def __init__(self, heads, parent, names):
        self.rest = np.asarray(heads, float)
        self.parent = [int(p) for p in parent]
        self.names = [str(n) for n in names]
        self.i = {n: k for k, n in enumerate(self.names)}
        self.kids = {k: [c for c in range(len(self.parent)) if self.parent[c] == k] for k in range(len(self.parent))}

    def pose(self): return Pose(self)


class Pose:
    def __init__(self, rig):
        self.rig = rig
        n = len(rig.names)
        self.R = [np.eye(3) for _ in range(n)]   # local rotations
        self.root = np.zeros(3)                  # moves the whole body
        self.update()

    def copy(self):
        p = Pose.__new__(Pose); p.rig = self.rig; p.R = [r.copy() for r in self.R]; p.root = self.root.copy(); p.update(); return p

    def update(self):
        r = self.rig
        self.G, self.P = [None] * len(self.R), [None] * len(self.R)
        for b, p in enumerate(r.parent):
            if p < 0:
                self.G[b] = self.R[b]; self.P[b] = r.rest[b] + self.root
            else:
                self.G[b] = self.G[p] @ self.R[b]; self.P[b] = self.P[p] + self.G[p] @ (r.rest[b] - r.rest[p])
        return self

    def turn(self, name, x=0, y=0, z=0):
        b = self.rig.i[name]; self.R[b] = self.R[b] @ eul(x, y, z); return self.update()

    def set(self, name, x=0, y=0, z=0):
        self.R[self.rig.i[name]] = eul(x, y, z); return self.update()

    def aim(self, name, rest_dir, world_dir, twist=0.0):
        """Point the bone's rest direction along world_dir, following the parent's twist."""
        b = self.rig.i[name]; p = self.rig.parent[b]
        Gp = self.G[p] if p >= 0 else np.eye(3)
        want = between(Gp @ unit(rest_dir), world_dir) @ Gp
        if twist:
            a = unit(world_dir); k = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
            t = np.radians(twist); want = (np.eye(3) + np.sin(t) * k + (1 - np.cos(t)) * k @ k) @ want
        self.R[b] = Gp.T @ want
        return self.update()

    def ik(self, a, b, c_rest, target, pole):
        """Two bones a -> b -> point (rest position c_rest): reach `target`, bending towards `pole` (a direction)."""
        r = self.rig; ia, ib = r.i[a], r.i[b]
        A = self.P[ia]; l1 = np.linalg.norm(r.rest[ib] - r.rest[ia]); l2 = np.linalg.norm(np.asarray(c_rest) - r.rest[ib])
        d = np.asarray(target, float) - A; L = np.clip(np.linalg.norm(d), abs(l1 - l2) + 1e-3, (l1 + l2) * .9985); u = unit(d)
        pv = np.asarray(pole, float); pv = pv - u * (pv @ u); pv = unit(pv)
        ca = (l1 * l1 + L * L - l2 * l2) / (2 * l1 * L); x = l1 * ca; h = np.sqrt(max(0, l1 * l1 - x * x))
        knee = A + u * x + pv * h
        self.aim(a, r.rest[ib] - r.rest[ia], knee - A)
        return self.aim(b, np.asarray(c_rest) - r.rest[ib], A + u * L - self.P[ib])

    def orient(self, name, G):
        """Give the bone this world orientation."""
        b = self.rig.i[name]; p = self.rig.parent[b]
        self.R[b] = (self.G[p].T if p >= 0 else np.eye(3)) @ G
        return self.update()

    def matrices(self):
        """(bones, 3, 4) taking rest-pose points to posed points."""
        M = np.zeros((len(self.R), 3, 4))
        for b in range(len(self.R)):
            M[b, :, :3] = self.G[b]; M[b, :, 3] = self.P[b] - self.G[b] @ self.rig.rest[b]
        return M


def blend(a, b, t):
    p = a.copy()
    p.R = [R_of(slerp(q_of(x), q_of(y), t)) for x, y in zip(a.R, b.R)]
    p.root = a.root * (1 - t) + b.root * t
    return p.update()

EASE = dict(lin=lambda t: t, io=lambda t: t * t * (3 - 2 * t), in_=lambda t: t * t, out=lambda t: 1 - (1 - t) ** 2, in3=lambda t: t ** 3, out3=lambda t: 1 - (1 - t) ** 3)

def keys(seq, t):
    """seq: [(time, pose, ease into it)]"""
    if t <= seq[0][0]: return seq[0][1].copy()
    for (t0, p0, _), (t1, p1, e) in zip(seq, seq[1:]):
        if t <= t1: return blend(p0, p1, EASE[e]((t - t0) / (t1 - t0)))
    return seq[-1][1].copy()

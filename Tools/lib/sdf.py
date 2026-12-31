"""Signed-distance sculpting on a voxel grid (numpy), for creatures and hive growths."""
import numpy as np
from skimage.measure import marching_cubes


class Sculpt:
    """Shapes are blended into one distance field; each voxel remembers which part is closest."""

    def __init__(self, lo, hi, h):
        self.lo, self.h = np.array(lo, np.float32), h
        n = np.ceil((np.array(hi) - self.lo) / h).astype(int) + 1
        self.n = n
        self.d = np.full(n, 1.0, np.float32)
        self.part = np.zeros(n, np.int16)

    def _box(self, lo, hi, pad):
        a = np.clip(np.floor((np.asarray(lo) - pad - self.lo) / self.h).astype(int), 0, self.n - 1)
        b = np.clip(np.ceil((np.asarray(hi) + pad - self.lo) / self.h).astype(int) + 1, 1, self.n)
        s = tuple(slice(i, j) for i, j in zip(a, b))
        g = np.meshgrid(*[np.arange(i, j, dtype=np.float32) for i, j in zip(a, b)], indexing="ij")
        return s, [self.lo[k] + g[k] * self.h for k in range(3)]

    def _blend(self, s, dn, k, part, sub=False):
        d = self.d[s]
        if sub:
            if k <= 0:
                self.d[s] = np.maximum(d, -dn)
            else:
                t = np.clip(.5 - .5 * (d + dn) / k, 0, 1)
                self.d[s] = d * (1 - t) - dn * t + k * t * (1 - t)
            if part:
                self.part[s] = np.where(-dn > d, part, self.part[s])
            return
        if k <= 0:
            m = np.minimum(d, dn)
        else:
            t = np.clip(.5 + .5 * (d - dn) / k, 0, 1)
            m = d * (1 - t) + dn * t - k * t * (1 - t)
        self.part[s] = np.where(dn < d, part, self.part[s])
        self.d[s] = m

    def cone(self, a, b, ra, rb, k=.03, part=0, sub=False, squash=None):
        """Rounded cone from a (radius ra) to b (radius rb)."""
        a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
        r = max(ra, rb)
        s, (x, y, z) = self._box(np.minimum(a, b), np.maximum(a, b), r + k * 2 + self.h * 2)
        ba = b - a
        L2 = float(ba @ ba) + 1e-12
        t = np.clip(((x - a[0]) * ba[0] + (y - a[1]) * ba[1] + (z - a[2]) * ba[2]) / L2, 0, 1)
        d = np.sqrt((x - a[0] - ba[0] * t) ** 2 + (y - a[1] - ba[1] * t) ** 2 + (z - a[2] - ba[2] * t) ** 2) - (ra + (rb - ra) * t)
        self._blend(s, d, k, part, sub)

    def tube(self, pts, radii, k=.02, part=0):
        for i in range(len(pts) - 1):
            self.cone(pts[i], pts[i + 1], radii[i], radii[i + 1], k, part)

    def ell(self, c, r, k=.03, part=0, rot=None, sub=False, shell=None, clip=None):
        """Ellipsoid, optionally a shell of given thickness, optionally clipped by a half space (n, d) in its local frame."""
        c, r = np.asarray(c, np.float32), np.asarray(r, np.float32)
        m = float(r.max())
        s, (x, y, z) = self._box(c - m, c + m, k * 2 + self.h * 2 + (shell or 0))
        p = np.stack([x - c[0], y - c[1], z - c[2]], -1)
        if rot is not None:
            p = p @ np.asarray(rot, np.float32)
        q = p / r
        k0 = np.sqrt((q * q).sum(-1))
        k1 = np.sqrt(((q / r) ** 2).sum(-1))
        d = np.where(k1 > 1e-9, k0 * (k0 - 1) / (k1 + 1e-9), -r.min())
        if shell:
            d = np.abs(d) - shell
        for nrm, off in (clip or []):
            d = np.maximum(d, p @ np.asarray(nrm, np.float32) - off)
        self._blend(s, d, k, part, sub)

    def sheet(self, a, b, c, t, k=.02, part=0):
        """A triangle of skin, t thick on either side."""
        a, b, c = (np.asarray(q, np.float32) for q in (a, b, c)); s, (x, y, z) = self._box(np.minimum(np.minimum(a, b), c), np.maximum(np.maximum(a, b), c), t + k * 2 + self.h * 2)
        P = np.stack([x, y, z], -1); e = [(b - a, P - a), (c - b, P - b), (a - c, P - c)]; n = np.cross(b - a, a - c); inside = sum(np.sign((np.cross(u, n) * q).sum(-1)) for u, q in e) >= 2
        edge = np.min([((u * np.clip((q @ u) / (u @ u + 1e-9), 0, 1)[..., None] - q) ** 2).sum(-1) for u, q in e], 0); flat = (e[0][1] @ n) ** 2 / (n @ n + 1e-12)
        self._blend(s, np.sqrt(np.where(inside, flat, edge)) - t, k, part)

    def mirror_x(self):
        """Copy +x onto -x (the grid must be symmetric)."""
        f = self.d[::-1]
        g = self.part[::-1]
        m = f < self.d
        self.part = np.where(m, g, self.part)
        self.d = np.minimum(self.d, f)

    def displace(self, fn, band=.06):
        """d -= fn(points) near the surface."""
        idx = np.nonzero(np.abs(self.d) < band)
        p = np.stack([self.lo[i] + idx[i] * self.h for i in range(3)], 1).astype(np.float32)
        self.d[idx] -= fn(p, self.part[idx])

    def mesh(self):
        v, f, n, _ = marching_cubes(self.d, 0.0)
        ijk = np.clip(np.round(v).astype(int), 0, self.n - 1)
        part = self.part[ijk[:, 0], ijk[:, 1], ijk[:, 2]]
        return v * self.h + self.lo, f[:, ::-1], part

    def cavity(self, p, dist):
        """How enclosed each point is (0 open .. 1 deep): cheap curvature / occlusion from the field."""
        from scipy.ndimage import map_coordinates, gaussian_filter
        if not hasattr(self, "_blur"):
            self._blur = {}
        if dist not in self._blur:
            self._blur[dist] = gaussian_filter((self.d < 0).astype(np.float32), dist / self.h)
        c = ((p - self.lo) / self.h).T
        return map_coordinates(self._blur[dist], c, order=1, mode="nearest")

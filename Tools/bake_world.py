"""Bakes the map's light: lamps, fires and alien glow with one bounce, open-sky occlusion, and sun shadows.

Every wall and prop vertex gets a colour; the ground gets two 1024 px images the game also reads to light
the enemies as they move. Ray casting: Embree through trimesh.
"""
import os, sys, time, json
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np, trimesh
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter
from trimesh.ray.ray_pyembree import RayMeshIntersector
BUILD = os.path.join(HERE, "..", "build"); ART = os.path.join(HERE, "..", "Godot", "assets", "world")
os.makedirs(os.path.join(BUILD, "preview"), exist_ok=True)
SUN = np.array([-.835, .335, -.436]); SUN /= np.linalg.norm(SUN); SUN_RGB = np.array([1.0, .52, .28]) * 1.5; SKY_RGB = np.array([.34, .36, .52]) * .8
RAYS = int(os.environ.get("RAYS", 64)); LAMP = 1 / (4 * np.pi) * 1.15
rng = np.random.default_rng(1)

def main():
    d = np.load(os.path.join(BUILD, "world_raw.npz")); t0 = time.time(); H, N = d["H"], 1024
    sv, sn, si = d["solid_pos"].astype(np.float32), d["solid_nrm"].astype(np.float32), d["solid_idx"]; gv, gi = d["ground_pos"].astype(np.float32), d["ground_idx"]; fv = d["far_pos"]; fi = d["far_idx"]
    pv, pi_ = d["proxy_pos"].astype(np.float32), d["proxy_idx"]              # cars: they cast shadows, but the game draws them by itself
    V_ = np.concatenate([sv, gv, pv]); F = np.concatenate([si, gi + len(sv), pi_ + len(sv) + len(gv)]); ray = RayMeshIntersector(trimesh.Trimesh(V_, F, process=False))
    # mean colour of each texture layer, for bounced light
    meta = json.load(open(os.path.join(BUILD, "layers.json"))); nc, nr = meta["cols"], meta["rows"]; im = np.asarray(Image.open(os.path.join(BUILD, "world", "world_albedo.png")).convert("RGB").resize((nc * 32, nr * 32), Image.BOX), np.float32) / 255; mean = np.stack([im[(i // nc) * 32:(i // nc) * 32 + 32, (i % nc) * 32:(i % nc) * 32 + 32].reshape(-1, 3).mean(0) ** 2.2 for i in range(meta["count"])])
    alb_t = np.concatenate([mean[d["solid_layer"][si[:, 0]]] * np.clip(d["solid_tint"][si[:, 0]], 0, 1.3), np.tile([.10, .09, .08], (len(gi), 1)), np.tile([.05, .05, .05], (len(pi_), 1))]).astype(np.float32)
    # sample points: vertices pulled a little into their faces, and ground texels
    acc = np.zeros_like(sv); cnt = np.zeros(len(sv), np.float32); c = sv[si].mean(1); [np.add.at(acc, si[:, k], c) for k in range(3)]; [np.add.at(cnt, si[:, k], 1) for k in range(3)]; c = acc / np.maximum(cnt, 1)[:, None]; pull = c - sv; L = np.linalg.norm(pull, axis=1, keepdims=True); Ps = sv + pull * np.minimum(.12, .25 / (L + 1e-6)) + sn * .05
    q = (np.arange(N) + .5) / 2 - 256; gx, gz = np.meshgrid(q, q); G = d["ground_h"]; fx, fz = (gx + 256) / 4, (gz + 256) / 4; i, j = np.minimum(fx.astype(int), 127), np.minimum(fz.astype(int), 127); u, v = fx - i, fz - j; a, b, cc, dd = G[j, i], G[j, i + 1], G[j + 1, i + 1], G[j + 1, i]; y = np.where(u > v, a + u * (b - a) + v * (cc - b), a + v * (dd - a) + u * (cc - dd))
    nx = np.where(u > v, a - b, dd - cc) / 4; nz = np.where(u > v, b - cc, a - dd) / 4; gn = np.stack([nx, np.ones_like(nx), nz], -1).reshape(-1, 3); gn /= np.linalg.norm(gn, axis=1, keepdims=True); Pg = np.stack([gx, y + .17, gz], -1).reshape(-1, 3)
    P = np.concatenate([Ps, Pg]).astype(np.float32); Nn = np.concatenate([sn, gn]).astype(np.float32); M = len(P); ns = len(Ps); print("points", M, "tris", len(F), flush=True)

    def lit(P, Nn, soft=3):
        out = np.zeros((len(P), 3), np.float32); from scipy.spatial import cKDTree; tr = cKDTree(P)
        for li in d["lights"]:
            p, col, e, r = li[:3], li[3:6], li[6], li[7]; Rm = np.sqrt(e * LAMP / .012); idx = np.array(tr.query_ball_point(p, Rm), np.int64)
            if not len(idx): continue
            t = p - P[idx]; dist = np.linalg.norm(t, axis=1); w = t / dist[:, None]; cs = (w * Nn[idx]).sum(1); k = cs > .01; idx, dist, w, cs = idx[k], dist[k], w[k], cs[k]
            if not len(idx): continue
            vis = np.zeros(len(idx), np.float32)
            for s in range(soft):
                o = p + rng.normal(size=(len(idx), 3)) * r * .6; tt = o - P[idx]; ds = np.linalg.norm(tt, axis=1); dr = tt / ds[:, None]
                # an occluder counts only if it is nearer than the lamp
                hit = ray.intersects_first(P[idx] + dr * .02, dr); m = hit >= 0
                if m.any(): cen = V_[F[hit[m]]]; nn = np.cross(cen[:, 1] - cen[:, 0], cen[:, 2] - cen[:, 0]); den = (nn * dr[m]).sum(1); th = ((cen[:, 0] - P[idx[m]]) * nn).sum(1) / np.where(np.abs(den) < 1e-9, 1e-9, den); blk = np.zeros(len(idx), bool); blk[np.nonzero(m)[0]] = th < ds[m] - max(.45, r * 2.2)
                else: blk = np.zeros(len(idx), bool)
                vis += ~blk
            f = np.clip(1 - (dist / Rm) ** 4, 0, 1) ** 2; out[idx] += ((e * LAMP * cs * f * vis / soft / (dist ** 2 + .35))[:, None] * col).astype(np.float32)
        return out
    D = lit(P, Nn); print("lamps %.0f s" % (time.time() - t0), flush=True)
    S = np.zeros(M, np.float32); ss = 8
    for s in range(ss): j_ = SUN + rng.normal(size=(M, 3)) * .012; j_ /= np.linalg.norm(j_, axis=1, keepdims=True); S += ~ray.intersects_any(P, j_.astype(np.float32))
    S /= ss; print("sun %.0f s" % (time.time() - t0), flush=True)
    # radiance leaving each triangle, for the bounce (ground triangles are averaged from their texels)
    st = np.clip(Nn @ SUN, 0, 1) * S; E = D + st[:, None] * SUN_RGB; Et = np.concatenate([E[:ns][si].mean(1), np.zeros((len(gi) + len(pi_), 3), np.float32)]); eg = E[ns:].reshape(N, N, 3).reshape(128, 8, 128, 8, 3).mean((1, 3)); Et[len(si):len(si) + len(gi)] = np.repeat(eg.reshape(-1, 3), 2, 0); Et *= alb_t
    A = np.zeros(M, np.float32); I = np.zeros((M, 3), np.float32); hx = np.abs(Nn[:, 0]) > .8; t1 = np.cross(Nn, np.where(hx[:, None], [0, 1, 0], [1, 0, 0])); t1 /= np.linalg.norm(t1, axis=1, keepdims=True); t2 = np.cross(Nn, t1)
    for s in range(RAYS):
        r1 = (s + rng.random(M)) / RAYS; r2 = rng.random(M) * 2 * np.pi; r = np.sqrt(r1); dr = (t1 * (r * np.cos(r2))[:, None] + t2 * (r * np.sin(r2))[:, None] + Nn * np.sqrt(1 - r1)[:, None]).astype(np.float32); h = ray.intersects_first(P, dr); m = h >= 0
        A += np.where(m, 0, .55 + .45 * np.clip(dr[:, 1] * 1.6, -.4, 1)); I[m] += Et[h[m]]
        if s % 16 == 15: print("  gather", s + 1, "%.0f s" % (time.time() - t0), flush=True)
    A = np.clip(A / RAYS, 0, 1); I /= RAYS; T = D + I * 1.25
    # ground images: fill in what lies under buildings and props from the nearest open ground
    B = np.repeat(np.repeat(H, 2, 0), 2, 1); y1 = y; under = (B - y1) > .45; Tg = T[ns:].reshape(N, N, 3); Ag = A[ns:].reshape(N, N); Sg = S[ns:].reshape(N, N); near = distance_transform_edt(under, return_distances=False, return_indices=True); Tg, Ag, Sg = Tg[near[0], near[1]], Ag[near[0], near[1]], Sg[near[0], near[1]]
    Tg = np.stack([gaussian_filter(Tg[..., k], .7) for k in range(3)], -1); Ag = gaussian_filter(Ag, .8); Sg = gaussian_filter(Sg, .6); enc = lambda L: np.sqrt(np.clip(L, 0, 4) / 4)
    lm = np.concatenate([enc(Tg), Ag[..., None]], -1); sp = d["splat"]; sp = np.concatenate([sp[..., 1:4], Sg[..., None]], -1); to8 = lambda x: np.clip(x * 255 + .5, 1, 255).astype(np.uint8)
    Image.fromarray(to8(lm)).save(os.path.join(ART, "ground_light.png")); Image.fromarray(to8(sp)).save(os.path.join(ART, "ground_splat.png")); Image.fromarray(to8(lm)[..., :3]).save(os.path.join(HERE, "..", "build", "preview", "lm.png")); Image.fromarray(to8(np.stack([Ag, Sg, Ag], -1))).save(os.path.join(HERE, "..", "build", "preview", "ao.png"))
    vh = d["veh"]; top = np.array([1.5, 1.5, 1.8, 2.35, 3.15, 3.0])[vh[:, 0].astype(int)]; ln = np.array([1.7, 1.7, 1.9, 2.1, 4.5, 2.8])[vh[:, 0].astype(int)]; fw = np.stack([np.sin(vh[:, 4]), np.zeros(len(vh)), np.cos(vh[:, 4])], 1); cs = []      # how much sun each car gets, front and back
    for sg in (1, -1):
        a = 0
        for k in range(12): o = vh[:, 1:4] + fw * (ln * sg)[:, None] + np.stack([rng.uniform(-.7, .7, len(vh)), top + rng.uniform(.02, .3, len(vh)), rng.uniform(-.7, .7, len(vh))], 1); a = a + ~ray.intersects_any(o.astype(np.float32), np.tile(SUN, (len(vh), 1)).astype(np.float32))
        cs.append(a / 12)
    np.stack(cs, 1).astype("<f4").tofile(os.path.join(BUILD, "car_sun.bin"))
    np.savez(os.path.join(BUILD, "world_bake.npz"), col=np.concatenate([enc(T[:ns]), A[:ns, None]], 1).astype(np.float32), sun=S[:ns]); print("done %.0f s" % (time.time() - t0), "light max", T.max(), "mean", T.mean())

if __name__ == "__main__":
    main()

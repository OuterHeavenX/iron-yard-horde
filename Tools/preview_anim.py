"""python preview_anim.py out.png kind clip,clip,... [frames] [gap] [side|front] - contact sheet of posed game meshes."""
import sys, os
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np, bpy, bl
from preview_creature import material, OUT
def skin(d, M, lod=1):
    p = d[f"lod{lod}_pos"]; b = d[f"lod{lod}_bone"].astype(int); w = d[f"lod{lod}_weight"]
    ph = np.concatenate([p, np.ones((len(p), 1), np.float32)], 1)
    return (np.einsum("vkij,vj->vki", M[b], ph) * w[..., None]).sum(1)
if __name__ == "__main__":
    out, kind, clips = sys.argv[1], sys.argv[2], sys.argv[3].split(",")
    nf = int(sys.argv[4]) if len(sys.argv) > 4 else 7; gap = float(sys.argv[5]) if len(sys.argv) > 5 else 1.6; view = sys.argv[6] if len(sys.argv) > 6 else "side"
    bl.reset(); d = np.load(os.path.join(OUT, kind + ".npz")); a = np.load(os.path.join(OUT, kind + "_anim.npz")); names = list(a["names"]); m = material(kind)
    H = d["lod0_pos"][:, 2].max(); rowh = H * 1.35 + .35
    for r, c in enumerate(clips):
        row, n, dur, loop, sp = a["info"][names.index(c)]
        for k in range(nf):
            f = int(row + round(k * (n if not loop else n * (nf - 1) / nf) / (nf - 1)))
            p = skin(d, a["M"][f])
            if view == "side": p = np.stack([p[:, 1], -p[:, 0], p[:, 2]], 1)      # forward (-Y) becomes left
            ob = bl.make_mesh("p", p + np.array([k * gap, 0, -r * rowh]), d["lod1_idx"])
            vi = np.empty(len(ob.data.loops), np.int32); ob.data.loops.foreach_get("vertex_index", vi)
            ob.data.uv_layers.new(name="UVMap").data.foreach_set("uv", d["lod1_uv"][vi].astype(np.float32).ravel()); ob.data.materials.append(m)
        fl = bl.make_mesh("fl", [(-gap, -1, -r * rowh), (nf * gap, -1, -r * rowh), (nf * gap, 1, -r * rowh), (-gap, 1, -r * rowh)], [(0, 1, 2, 3)])
    W = (nf - 1) * gap; cx = W / 2; cz = -(len(clips) - 1) * rowh / 2 + H * .5
    bl.world_color((.5, .53, .6), .8); bl.light("SUN", (cx + 3, -6, 8), (cx, 0, 0), 2.6, (1, .9, .8))
    cam = bl.camera((cx, -30, cz + 3), (cx, 0, cz), 50); cam.data.type = "ORTHO"
    wv, hv = W + gap * 1.5, len(clips) * rowh + .3; cam.data.ortho_scale = max(wv, hv); px = 1500 / max(wv, hv)
    bl.render(out, int(wv * px), int(hv * px), 6)

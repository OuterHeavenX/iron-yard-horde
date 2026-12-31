"""python build_creatures.py walker,runner,...  ->  build/creatures/<kind>.npz + textures"""
import sys, os, time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
from scipy.spatial import cKDTree
import bpy
import bl, lowpoly

OUT = os.path.join(HERE, "..", "build", "creatures")

HUMAN_BONES = ["pelvis", "spine_01", "spine_02", "spine_03", "neck", "head", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
               "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]
HUMAN_PARENT = [-1, 0, 1, 2, 3, 4, 3, 6, 7, 8, 3, 10, 11, 12, 0, 14, 15, 0, 17, 18]
JOINT_OF = {"pelvis": "joint-pelvis", "spine_01": "joint-spine-4", "spine_02": "joint-spine-3", "spine_03": "joint-spine-2",
            "neck": "joint-neck", "head": "joint-head", "clavicle": "joint-{s}-clavicle", "upperarm": "joint-{s}-shoulder",
            "lowerarm": "joint-{s}-elbow", "hand": "joint-{s}-hand", "thigh": "joint-{s}-upper-leg", "calf": "joint-{s}-knee", "foot": "joint-{s}-ankle"}


def human_rig(h, W):
    heads = []
    for b in HUMAN_BONES:
        k, s = (b[:-2], b[-1]) if b[-2] == "_" and b[-1] in "lr" else (b, "")
        heads.append(h.joint(JOINT_OF[k].format(s=s), W))
    heads = np.array(heads)
    src = h.weights()["weights"]
    dense = np.zeros((len(W), len(HUMAN_BONES)), np.float32)
    for name, lst in src.items():
        n = name.replace("neck_01", "neck")
        s = n[-2:] if n[-2:] in ("_l", "_r") else ""
        if n in HUMAN_BONES:
            b = n
        elif any(n.startswith(f) for f in ("index", "middle", "ring", "pinky", "thumb")):
            b = "hand" + s
        elif n.startswith("ball"):
            b = "foot" + s
        else:
            continue
        j = HUMAN_BONES.index(b)
        for i, w in lst:
            dense[int(i), j] += w
    verts = np.concatenate([h._group_verts("body"), h._group_verts("helper-tights")])
    tree = cKDTree(W[verts])
    dense = dense[verts]

    def fn(p, k=4):
        d, i = tree.query(p, k=6, workers=-1)
        w = 1 / (d + 2e-3) ** 2
        w /= w.sum(1, keepdims=True)
        full = (dense[i] * w[..., None]).sum(1)
        order = np.argsort(-full, 1)[:, :k]
        ww = np.take_along_axis(full, order, 1)
        ww[ww < .02] = 0
        ww /= ww.sum(1, keepdims=True) + 1e-9
        return order.astype(np.uint8), ww.astype(np.float32)
    return heads, np.array(HUMAN_PARENT), fn


def build_zombie(kind, size=1024):
    import zombie_sculpt as zs
    bl.reset()
    t = time.time()
    objs, h, W = zs.sculpt(kind)
    big = kind == "brute"
    print(kind, "sculpt %.0f s" % (time.time() - t), sum(len(o.data.vertices) for o in objs), "verts", flush=True)
    low = lowpoly.merge_solid(objs, {"shirt": .022, "pants": .026, "shoes": .018, "skirt": .018, "hair": .024}, .0085 if big else .0068)
    print("  solid", len(low.data.polygons), flush=True)
    heads, parent, wf = human_rig(h, W)
    p = bl.co(low)
    fld = zs.Field(h, W, np.concatenate([h._group_verts("body"), h._group_verts("helper-tights")]))
    R = fld(p)
    # Keep more triangles in the face and hands
    centre = np.where((R["head"] > .02)[:, None], heads[HUMAN_BONES.index("neck")], 0)
    hs = np.where((p[:, 0] > 0)[:, None], heads[HUMAN_BONES.index("hand_l")], heads[HUMAN_BONES.index("hand_r")])
    centre = np.where((R["hand"] > .02)[:, None], hs, centre)
    grow = 1 + .75 * R["head"] + .45 * R["hand"]
    lowpoly.decimate(low, 6200 if big else 4600, (centre, grow))
    lowpoly.unwrap(low, size)
    maps = lowpoly.bake_maps(low, objs, size, .007, ray=.09 if big else .07)
    finish(kind, low, maps, heads, parent, wf, HUMAN_BONES, lods=(2200, 700) if big else (1500, 460))


def finish(kind, low, maps, heads, parent, wf, names, lods, emission_scale=1.0):
    os.makedirs(OUT, exist_ok=True)
    lowpoly.pack_textures(maps, os.path.join(OUT, kind), emission_scale)
    data = dict(heads=heads, parent=parent, names=np.array(names))
    cur = low
    for i in range(len(lods) + 1):
        if i:
            c = cur.copy(); c.data = cur.data.copy()
            bpy.context.scene.collection.objects.link(c)
            lowpoly.decimate(c, lods[i - 1])
            cur = c
        a = lowpoly.game_arrays(cur, wf, 4 if i == 0 else (3 if i == 1 else 2))
        for k, v in a.items():
            data[f"lod{i}_{k}"] = v
        print("  lod%d" % i, len(a["idx"]), "tris", len(a["pos"]), "verts", flush=True)
    np.savez_compressed(os.path.join(OUT, kind + ".npz"), **data)
    for o in list(bpy.data.objects):
        if o.name != low.name and o is not low and o.type == "MESH" and len(o.data.polygons) > 20000:
            bpy.data.objects.remove(o)


if __name__ == "__main__":
    for k in sys.argv[1].split(","):
        if k in ("walker", "runner", "bloater", "brute", "survivor", "screamer"):
            build_zombie(k)
        else:
            import alien_sculpt
            alien_sculpt.build(k)

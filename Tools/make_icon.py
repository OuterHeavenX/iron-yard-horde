"""The app icon and the loading picture: python3 make_icon.py [clean game picture.png]
A zombie in front of a blood moon, from the same mesh and textures the game uses."""
import os, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np, bpy, bl
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance
from preview_creature import OUT
from render_lineup import add
WEB = os.path.join(HERE, "..", "Godot", "web"); S = 1024; tmp = os.path.join(tempfile.gettempdir(), "zombie_icon.png")
bl.reset(); YAW = 4; ob = add("walker", "attack", .30, 0, 0, YAW); head = np.load(os.path.join(OUT, "walker.npz")); v = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get("co", v); v = v.reshape(-1, 3); mid = v[np.abs(v[:, 0]) < .13]; top = mid[mid[:, 2] > mid[:, 2].max() - .24].mean(0); r = np.radians(YAW); top = np.array([top[0] * np.cos(r) - top[1] * np.sin(r), top[0] * np.sin(r) + top[1] * np.cos(r), top[2]]); print("head at", top)
bl.world_color((.16, .08, .10), .7); t = tuple(top)
bl.light("AREA", (t[0] - 1.6, t[1] - .7, t[2] + .5), t, 60, (1, .30, .14), .7); bl.light("AREA", (t[0] + 1.5, t[1] + .5, t[2] + .6), t, 85, (1, .52, .26), .6); bl.light("AREA", (t[0] + .5, t[1] - 2, t[2] + .5), t, 26, (.80, .85, 1), 1.2)
bl.camera((t[0] + .22, t[1] - 1.5, t[2] - .10), (t[0] + .012, t[1], t[2] - .02), 98); bpy.context.scene.render.film_transparent = True; bpy.context.scene.render.image_settings.color_mode = "RGBA"; bl.render(tmp, S, S, 48)
z = Image.open(tmp).convert("RGBA")
bg = Image.new("RGB", (S, S)); y, x = np.mgrid[0:S, 0:S] / S; d = np.hypot(x - .5, y - .44); base = np.stack([.20 - .16 * y, .035 - .025 * y, .05 - .03 * y], -1); moon = np.clip((.385 - d) * S / 3, 0, 1)[..., None]
R = np.random.default_rng(4); n = sum(np.asarray(Image.fromarray((R.random((k, k)) * 255).astype(np.uint8)).resize((S, S), Image.BICUBIC), float) / 255 * w for k, w in ((6, .5), (15, .3), (44, .2))); n = np.clip((n - .5) * 2.4 + .5, 0, 1); face = np.stack([.72 + .30 * n, .20 + .26 * n, .10 + .12 * n], -1) * (1.08 - .9 * d[..., None] ** 2)
glow = np.exp(-np.clip(d - .385, 0, 1) * 9)[..., None] * np.array([.55, .13, .07]); im = base + glow * (1 - moon); im = im * (1 - moon) + face * moon; im = np.clip(im, 0, 1)
bg = Image.fromarray((im * 255).astype(np.uint8)).convert("RGBA"); sh = Image.new("RGBA", (S, S), (0, 0, 0, 0)); sh.putalpha(z.getchannel("A").filter(ImageFilter.GaussianBlur(26)).point(lambda v: int(v * .75))); bg.alpha_composite(sh); bg.alpha_composite(z); bg = bg.convert("RGB"); bg.save("/tmp/icon_full.png")
bg.resize((512, 512), Image.LANCZOS).save(os.path.join(WEB, "icon-512.png")); bg.resize((180, 180), Image.LANCZOS).save(os.path.join(WEB, "icon-180.png")); bg.resize((64, 64), Image.LANCZOS).save(os.path.join(WEB, "icon.png")); bg.resize((256, 256), Image.LANCZOS).save(os.path.join(HERE, "..", "Godot", "icon.png"))
if len(sys.argv) > 1: c = Image.open(sys.argv[1]).convert("RGB"); w = 1600; c = c.resize((w, int(c.height * w / c.width)), Image.LANCZOS); ImageEnhance.Contrast(c).enhance(1.05).save(os.path.join(WEB, "cover.jpg"), quality=74, optimize=True, progressive=True); print("cover", c.size, os.path.getsize(os.path.join(WEB, "cover.jpg")) // 1024, "KB")

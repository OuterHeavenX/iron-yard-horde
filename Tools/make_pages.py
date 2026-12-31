"""Pages of the city's texture set that are drawn rather than scanned: neon and shop signs, graffiti and posters, things
lying in the street, plants, planks.   python3 make_pages.py [page ...]   then   python3 join_layers.py

Every page is 1024 px: colour with, in alpha, either how much it glows (signs) or how solid it is (the rest)."""
import os, sys, math
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "lib"))
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
from scipy.ndimage import gaussian_filter
from noise3 import fbm, smooth
OUT = os.path.join(HERE, "..", "build", "layers"); os.makedirs(OUT, exist_ok=True); S = 1024; R = np.random.default_rng(5)
def font(n, px): return ImageFont.truetype(os.path.join(HERE, "source", "fonts", n + ".ttf"), int(px))
def noise(w, h, f, seed=0, o=4): x, y = np.meshgrid(np.arange(w) / S * f, np.arange(h) / S * f); return fbm(np.stack([x.ravel(), y.ravel(), np.full(w * h, seed * 7.3)], 1), 1, o, seed).reshape(h, w)
def fit(d, txt, fn, w, h, sp=0):
    px = h
    while px > 6:
        f = font(fn, px); b = d.textbbox((0, 0), txt, font=f, stroke_width=0)
        if b[2] - b[0] <= w and b[3] - b[1] <= h: return f, b
        px -= 2
    return f, b
def nre(h, rough, metal=0.0, strength=1.0):
    """height (0..1) -> normal, roughness, metal page at half size"""
    h = np.asarray(h, np.float32); gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength; n = np.stack([-gx, gy, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    q = np.concatenate([n[..., :2] * .5 + .5, np.broadcast_to(np.asarray(rough, np.float32), h.shape)[..., None], np.broadcast_to(np.asarray(metal, np.float32), h.shape)[..., None]], -1).reshape(S // 2, 2, S // 2, 2, 4).mean((1, 3)); q = np.clip(q * 255 + .5, 1, 255).astype(np.uint8); return Image.fromarray(q)
def save(name, col, a, N): Image.fromarray(np.concatenate([np.clip(np.asarray(col, np.float32), 0, 255).astype(np.uint8), np.clip(np.asarray(a, np.float32) * 255 + .5, 1, 255).astype(np.uint8)[..., None]], -1)).save(f"{OUT}/{name}_a.png", compress_level=1); N.save(f"{OUT}/{name}_n.png", compress_level=1); print(name, flush=True)


# ---------------------------------------------------------------- signs
def neon(w, h, txt, color, fn="tilt-neon", border=True, dead=()):
    """Glass tubes on a dark board. Returns colour (float 0..1) and glow."""
    k = 2; W, H = w * k, h * k; L = Image.new("L", (W, H)); d = ImageDraw.Draw(L)
    if border: d.rounded_rectangle([H * .09, H * .09, W - H * .09, H - H * .09] if w > h else [W * .10, W * .10, W - W * .10, H - W * .10], min(W, H) * .16, outline=170, width=int(min(W, H) * .030))
    T = Image.new("L", (W, H)); dt = ImageDraw.Draw(T); tw = max(3, int(min(W, H) * .045))
    if w > h: f, b = fit(dt, txt, fn, W * .80, H * .54); dt.text(((W - b[2] + b[0]) / 2 - b[0], (H - b[3] + b[1]) / 2 - b[1]), txt, font=f, fill=0, stroke_width=tw // 2, stroke_fill=255) if fn in ("anton", "bebas-neue", "bungee") else dt.text(((W - b[2] + b[0]) / 2 - b[0], (H - b[3] + b[1]) / 2 - b[1]), txt, font=f, fill=255)
    else:
        n = len(txt); ch = (H - W * .44) / n
        for i, c in enumerate(txt):
            if i in dead: continue
            f, b = fit(dt, c, fn, W * .62, ch * .74); dt.text(((W - b[2] + b[0]) / 2 - b[0], W * .22 + ch * i + (ch - b[3] + b[1]) / 2 - b[1]), c, font=f, fill=255)
    t = np.asarray(T, np.float32) / 255; e = np.asarray(L, np.float32) / 255; tube = np.maximum(t, e * .9); g1, g2 = gaussian_filter(tube, W * .004 + 3), gaussian_filter(tube, W * .012 + 9); c = np.array(color)
    rgb = np.ones((H, W, 3)) * np.array([.050, .050, .060]); rgb = rgb + g2[..., None] * c * .55 + g1[..., None] * c * .75; rgb = rgb * (1 - tube[..., None]) + tube[..., None] * (c * .55 + .45); gl = np.clip(tube * .95 + g1 * .55 + g2 * .45, 0, 1)
    return [np.asarray(Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).resize((w, h), Image.LANCZOS), np.float32) / 255, np.asarray(Image.fromarray((gl * 255).astype(np.uint8)).resize((w, h), Image.LANCZOS), np.float32) / 255]
def board(w, h, txt, bg, fg, fn="anton", lit=0.0, sub=None):
    """Painted board, or a plastic light box when lit"""
    im = Image.new("RGB", (w * 2, h * 2), tuple(int(c * 255) for c in bg)); d = ImageDraw.Draw(im); W, H = w * 2, h * 2; top = .60 if sub else .66; f, b = fit(d, txt, fn, W * .86, H * top); y = (H * (.82 if sub else 1) - b[3] + b[1]) / 2 - b[1]; d.text(((W - b[2] + b[0]) / 2 - b[0], y), txt, font=f, fill=tuple(int(c * 255) for c in fg)); d.rectangle([4, 4, W - 5, H - 5], outline=tuple(int(c * 255) for c in fg), width=5)
    if sub: f, b = fit(d, sub, "bebas-neue", W * .7, H * .15); d.text(((W - b[2] + b[0]) / 2 - b[0], H * .78), sub, font=f, fill=tuple(int(c * 255) for c in fg))
    a = np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255; n = noise(w, h, 9, len(txt)); n2 = noise(w, h, 40, len(txt) + 9); wear = smooth(.18, .42, n + n2 * .5); a = a * (1 - wear[..., None] * .55) * (.86 + .3 * n2[..., None]); return [a, np.full((h, w), lit) * (1 - wear * .7) * (.5 + .5 * a.mean(-1) / max(.05, a.mean()))]
SIGNS = {}
def signs():
    red, blue, green, amber, pink, white, cyan, violet = (1, .10, .07), (.12, .35, 1), (.12, 1, .32), (1, .55, .10), (1, .16, .55), (.95, .95, 1), (.08, .85, 1), (.55, .15, 1)
    A = np.zeros((S, S, 3), np.float32); G = np.zeros((S, S), np.float32); hz = [("DINER", red, 0), ("LIQUOR", green, 0), ("PHARMACY", (.86, .93, .88), (.02, .34, .16), .9), ("PAWN SHOP", amber, 0), ("Laundromat", cyan, 1), ("NOODLES", pink, 0), ("HARDWARE", (.70, .55, .14), (.10, .08, .06), 0), ("Barber", white, 1), ("MARKET", (.62, .10, .07), (.95, .88, .72), .8), ("Records", violet, 1)]
    for i, q in enumerate(hz):
        x, y = (i % 2) * 512, (i // 2) * 128; a, g = neon(512, 128, q[0], q[1], "pacifico" if q[2] else "tilt-neon") if len(q) == 3 else board(512, 128, *q[:3], lit=q[3], fn="anton"); A[y:y + 128, x:x + 512] = a; G[y:y + 128, x:x + 512] = g
    for i, (t, c, dead) in enumerate([("HOTEL", red, (1,)), ("BAR", pink, ()), ("PIZZA", amber, ()), ("CINEMA", cyan, (3,)), ("ROOMS", blue, ()), ("TATTOO", violet, ()), ("OPEN", green, ()), ("LOANS", amber, (0,)), ("MOTEL", red, ()), ("GUNS", white, ())]):
        x = i * 102; a, g = neon(102, 384, t, c, dead=dead); A[640:, x:x + 102] = a; G[640:, x:x + 102] = g
    save("signs0", A * 255, G, nre(A.mean(-1) * .6, .35, .1, 1.2))
    A = np.zeros((S, S, 3), np.float32); G = np.zeros((S, S), np.float32)
    for i, q in enumerate([("BUTCHER", (.80, .78, .72), (.55, .06, .05), .0), ("Coffee", amber, 1), ("ARCADE", pink, 0), ("VIDEO RENTAL", (.08, .14, .42), (.95, .80, .20), .85), ("BAKERY", (.42, .22, .12), (.95, .86, .66), .0), ("GUNS & AMMO", red, 0), ("BOOKS", (.10, .26, .20), (.90, .85, .66), .0), ("Karaoke", violet, 1)]):
        x, y = (i % 2) * 512, (i // 2) * 128; a, g = neon(512, 128, q[0], q[1], "pacifico" if q[2] else "tilt-neon") if len(q) == 3 else board(512, 128, *q[:3], lit=q[3]); A[y:y + 128, x:x + 512] = a; G[y:y + 128, x:x + 512] = g
    for i, (t, s, bg, fg) in enumerate([("STAY INDOORS", "EMERGENCY BROADCAST 88.7 FM", (.86, .72, .10), (.06, .05, .05)), ("EVACUATE NOW", "FOLLOW THE BLUE LIGHTS TO THE YARD", (.60, .06, .05), (.96, .94, .90)), ("ZEST SODA", "WAKE UP YOUR MOUTH", (.05, .10, .30), (.95, .93, .80)), ("RIVERSIDE HOMES", "A SAFE PLACE TO GROW UP", (.70, .82, .88), (.08, .22, .34))]):
        x, y = (i % 2) * 512, 512 + (i // 2) * 256; a, g = board(512, 256, t, bg, fg, "anton" if i < 2 else "bungee", .55, s); A[y:y + 256, x:x + 512] = a; G[y:y + 256, x:x + 512] = g
    save("signs1", A * 255, G, nre(A.mean(-1) * .6, .45, .05, 1.0))

# ---------------------------------------------------------------- graffiti and posters
def spray(w, h, txt, color, fn, drip=True, seed=0, tilt=0):
    k = 2; W, H = w * k, h * k; L = Image.new("L", (W, H)); d = ImageDraw.Draw(L); lines = txt.split("|"); lh = H * .92 / len(lines)
    for i, t in enumerate(lines): f, b = fit(d, t, fn, W * .90, lh * .78); d.text(((W - b[2] + b[0]) / 2 - b[0], H * .04 + lh * i + (lh - b[3] + b[1]) / 2 - b[1]), t, font=f, fill=255)
    if tilt: L = L.rotate(tilt, Image.BICUBIC)
    a = np.asarray(L, np.float32) / 255
    if drip:
        r = np.random.default_rng(seed); ys, xs = np.nonzero(a > .6)
        if len(xs):
            for _ in range(int(W / 60)):
                q = r.integers(len(xs)); x, y = xs[q], ys[q]; ln = int(r.uniform(.05, .28) * H); ww = r.integers(1, 4); a[y:min(H, y + ln), max(0, x - ww):x + ww] = np.maximum(a[y:min(H, y + ln), max(0, x - ww):x + ww], np.linspace(1, .5, min(H, y + ln) - y)[:, None])
    soft = gaussian_filter(a, 1.6); mist = gaussian_filter(a, 16); a = np.clip(soft * 1.05 + mist * .35, 0, 1); n = noise(W, H, 40, seed + 3); a = a * (1 - .75 * smooth(.10, .40, n)); a = np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((w, h), Image.LANCZOS), np.float32) / 255
    return np.ones((h, w, 3)) * np.array(color), a
def shape(w, h, color, draw, seed=0): L = Image.new("L", (w * 2, h * 2)); draw(ImageDraw.Draw(L), w * 2, h * 2); a = np.asarray(L, np.float32) / 255; a = np.clip(gaussian_filter(a, 2.2) + gaussian_filter(a, 18) * .35, 0, 1) * (1 - .7 * smooth(.1, .4, noise(w * 2, h * 2, 40, seed))); a = np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((w, h), Image.LANCZOS), np.float32) / 255; return np.ones((h, w, 3)) * np.array(color), a
def poster(w, h, kind, seed):
    r = np.random.default_rng(seed); k = 4; W, H = w * k, h * k; P = Image.new("RGB", (W, H), (214, 205, 182)); d = ImageDraw.Draw(P); ink = (32, 28, 26)
    def line(t, y, hh, fn="anton", c=ink): f, b = fit(d, t, fn, W * .86, H * hh); d.text(((W - b[2] + b[0]) / 2 - b[0], H * y - b[1]), t, font=f, fill=c)
    if kind == 0:
        line("MISSING", .05, .13, c=(150, 24, 18)); d.rectangle([W * .18, H * .24, W * .82, H * .70], fill=(120, 116, 108)); s = r.integers(60, 100); d.ellipse([W * .37, H * .29, W * .63, H * .51], fill=(s + 50, s + 30, s + 15)); d.pieslice([W * .22, H * .52, W * .78, H * .95], 180, 360, fill=(s, s, s + 10)); d.pieslice([W * .35, H * .26, W * .65, H * .50], 180, 360, fill=(s // 3, s // 4, s // 5)); d.rectangle([0, H * .70, W, H], fill=(214, 205, 182)); line(["ANNA, 24", "MARCUS, 31", "LILY, 22", "TOM, 45"][seed % 4], .74, .08); line("LAST SEEN AT THE PLAZA", .85, .05, "special-elite"); line("PLEASE CALL", .92, .045, "special-elite")
    elif kind == 1: d.rectangle([0, 0, W, H], fill=(196, 158, 26)); line("QUARANTINE", .06, .13); d.polygon([(W * .5, H * .26), (W * .82, H * .66), (W * .18, H * .66)], fill=ink); line("!", .36, .24, c=(196, 158, 26)); line("DO NOT ENTER", .72, .08); line("BY ORDER OF THE CITY", .85, .05, "special-elite")
    elif kind == 2: d.rectangle([0, 0, W, H], fill=(28, 24, 40)); line("THE LAST", .06, .14, "bungee", (230, 80, 60)); line("SHOW", .20, .16, "bungee", (230, 80, 60)); [d.ellipse([W * (.5 - q), H * .60 - W * q, W * (.5 + q), H * .60 + W * q], outline=(230, 190, 90), width=6) for q in (.08, .15, .22, .29)]; line("ONE NIGHT ONLY", .90, .05, "special-elite", (220, 210, 190))
    else: line("CURFEW", .06, .16, c=(20, 40, 90)); line("6 PM", .25, .20, c=(150, 24, 18)); [d.rectangle([W * .12, H * y, W * r.uniform(.6, .88), H * y + 9], fill=(90, 84, 76)) for y in np.arange(.54, .90, .055)]
    a = np.asarray(P.resize((w, h), Image.LANCZOS), np.float32) / 255; n = noise(w, h, 24, seed + 20); n2 = noise(w, h, 90, seed); a = a * (.74 + .5 * n[..., None]) * (1 - .35 * smooth(.2, .5, n2)[..., None]); yy, xx = np.mgrid[0:h, 0:w]; e = np.minimum.reduce([xx, w - 1 - xx, yy, h - 1 - yy]) / w; torn = e * 14 + noise(w, h, 60, seed + 5) * 1.3 - .35; corner = np.hypot(xx - (w if seed % 2 else 0), yy - (h if seed % 3 else 0)) / w; torn = np.minimum(torn, (corner - r.uniform(.1, .45)) * 12 + n * 4); return a, smooth(0, .12, torn)
def tags():
    A = np.zeros((S, S, 3), np.float32); O = np.zeros((S, S), np.float32); red, white, black, yel, blue, grn = (.62, .05, .04), (.86, .86, .82), (.045, .04, .045), (.86, .66, .06), (.08, .36, .78), (.10, .50, .16)
    def put(x, y, q): h, w = q[1].shape; A[y:y + h, x:x + w] = q[0]; O[y:y + h, x:x + w] = q[1]
    put(0, 0, spray(512, 192, "THEY COME|AT DARK", red, "permanent-marker", True, 1)); put(512, 0, spray(512, 192, "SAFE|IN THE YARD", blue, "permanent-marker", True, 2)); put(0, 192, spray(512, 160, "GOD LEFT FIRST", white, "rock-salt", True, 3)); put(512, 192, spray(512, 160, "DONT OPEN|DEAD INSIDE", red, "rubik-wet-paint", False, 4))
    put(0, 352, spray(256, 192, "RUN", yel, "permanent-marker", True, 5, 6)); put(256, 352, spray(256, 192, "HELP|US", white, "permanent-marker", True, 6, -4)); put(512, 352, spray(256, 192, "NO FOOD|LEFT", black, "rock-salt", False, 7)); put(768, 352, spray(256, 192, "HEAR THEM?", grn, "permanent-marker", True, 8, 5))
    def skull(d, W, H): d.ellipse([W * .22, H * .10, W * .78, H * .64], fill=255); d.rounded_rectangle([W * .34, H * .52, W * .66, H * .84], 20, fill=255); [d.ellipse([W * (x - .085), H * .30, W * (x + .085), H * .48], fill=0) for x in (.38, .62)]; d.polygon([(W * .5, H * .48), (W * .46, H * .57), (W * .54, H * .57)], fill=0); [d.rectangle([W * x - 4, H * .64, W * x + 4, H * .84], fill=0) for x in (.42, .5, .58)]
    def cross(d, W, H): d.line([W * .15, H * .15, W * .85, H * .85], fill=255, width=34); d.line([W * .85, H * .15, W * .15, H * .85], fill=255, width=34)
    def arrow(d, W, H): d.line([W * .10, H * .5, W * .80, H * .5], fill=255, width=40); d.line([W * .58, H * .22, W * .88, H * .5], fill=255, width=40); d.line([W * .58, H * .78, W * .88, H * .5], fill=255, width=40)
    def tally(d, W, H): [(d.line([W * (.12 + i * .16 + j * .032 if False else .10 + i * .30 + j * .055), H * (.2 + r_ * .42), W * (.10 + i * .30 + j * .055 + .01), H * (.50 + r_ * .42)], fill=255, width=9)) for r_ in range(2) for i in range(3) for j in range(4)]; [d.line([W * (.07 + i * .30), H * (.46 + r_ * .42), W * (.29 + i * .30), H * (.24 + r_ * .42)], fill=255, width=9) for r_ in range(2) for i in range(3)]
    for i, (c, f) in enumerate(((red, skull), (red, cross), (blue, arrow), (white, tally))): put(i * 256, 544, shape(256, 256, c, f, i))
    for i in range(8): put(i * 128, 800, poster(128, 170, [0, 1, 0, 2, 0, 3, 1, 0][i], i))
    for i, (t, c) in enumerate((("POLICE", (.05, .10, .34)), ("AMBULANCE", (.62, .05, .04)), ("TAXI", (.04, .04, .045)), ("KEEP OUT", white))):      # lettering for doors and bonnets
        L = Image.new("L", (512, 108)); d = ImageDraw.Draw(L); f, b = fit(d, t, "anton", 490, 100); d.text(((512 - b[2] + b[0]) / 2 - b[0], (108 - b[3] + b[1]) / 2 - b[1]), t, font=f, fill=255); put(i * 256, 970, (np.ones((54, 256, 3)) * np.array(c), np.asarray(L.resize((256, 54), Image.LANCZOS), np.float32) / 255 * (1 - .6 * smooth(.2, .45, noise(256, 54, 50, i)))))
    save("tags", A * 255, O, nre(np.zeros((S, S)), .62))

# ---------------------------------------------------------------- the street
def street():
    A = np.zeros((S, S, 3), np.float32); O = np.zeros((S, S), np.float32); Hh = np.full((S, S), .5, np.float32); Rg = np.full((S, S), .75, np.float32); Mt = np.zeros((S, S), np.float32)
    def put(x, y, c, a, h=None, r=None, m=None):
        hh, w = a.shape; sl = (slice(y, y + hh), slice(x, x + w)); A[sl] = c; O[sl] = a
        if h is not None: Hh[sl] = h
        if r is not None: Rg[sl] = r
        if m is not None: Mt[sl] = m
    def edge(w, h, m=.1): yy, xx = np.mgrid[0:h, 0:w]; return smooth(0, m, np.minimum.reduce([xx / w, 1 - xx / w, yy / h, 1 - yy / h]))
    for i in range(4):                                                      # cracks
        L = Image.new("L", (512, 512)); d = ImageDraw.Draw(L); r = np.random.default_rng(40 + i)
        def walk(x, y, a, n, wd):
            for _ in range(n):
                a += r.normal(0, .32); x2, y2 = x + math.cos(a) * 11, y + math.sin(a) * 11; d.line([x, y, x2, y2], fill=255, width=max(1, int(wd))); x, y = x2, y2; wd *= .985
                if r.random() < .075 and wd > 1.6: walk(x, y, a + r.choice([-1, 1]) * r.uniform(.5, 1.2), n // 2, wd * .7)
        [walk(256 + r.uniform(-60, 60), 256 + r.uniform(-60, 60), r.uniform(0, 6.28), 30, 5.5) for _ in range(4)]; a = np.asarray(L.resize((256, 256), Image.LANCZOS), np.float32) / 255; soft = gaussian_filter(a, 3); put(i * 256, 0, np.array([.018, .016, .016]), np.clip(a * 1.1 + soft * .5, 0, .96) * edge(256, 256, .05), .5 - a * .5, .9)
    yy, xx = np.mgrid[0:256, 0:256]; rr = np.hypot(xx - 127.5, yy - 127.5) / 128; an = np.arctan2(yy - 127.5, xx - 127.5)
    grid = (np.abs(np.sin(xx * .20)) > .38) & (np.abs(np.sin(yy * .20)) > .38); h = np.where(rr < .86, .55 + .35 * grid, np.where(rr < .93, .35, .8)); h = gaussian_filter(h, .8); n = noise(256, 256, 30, 3); put(0, 256, (np.array([.13, .125, .12]) * (.6 + .9 * h[..., None])) * (1 + n[..., None] * .8) + smooth(.1, .5, n)[..., None] * np.array([.08, .035, .01]), (rr < .99) * 1.0, h, .45 - h * .15, .75)     # manhole
    bar = (xx % 22 < 12) & (np.abs(yy - 64) < 50); a = (np.abs(yy - 64) < 60)[:128]; put(256, 256, np.where(bar[:128, :, None], .15, .012) * np.ones(3), a * 1.0, np.where(bar[:128], .8, .1), .5, .6)              # drain
    def blob(w, h, f, seed, k): Y, X = np.mgrid[0:h, 0:w]; q = np.hypot((X / w - .5) * 2, (Y / h - .5) * 2); return smooth(0, .10, k - q + noise(w, h, f, seed) * 1.0)
    a = blob(256, 256, 14, 11, .52); put(512, 256, np.array([.020, .018, .022]), a * .72 * (.6 + .4 * noise(256, 256, 30, 2) + .3), .5, .12)          # oil
    a = np.maximum(blob(256, 256, 16, 21, .44), smooth(.62, .70, noise(256, 256, 60, 22) * 1.3 + .30 * (1 - rr)) * (rr < .95)); put(768, 256, np.array([.16, .006, .005]) * (.45 + .8 * noise(256, 256, 24, 5)[..., None] + .4), np.clip(a, 0, .97), .5 + a * .12, .10)      # blood
    X, Y = np.meshgrid(np.arange(512) / 512, np.arange(256) / 256); st = noise(512, 256, 5, 30); streak = fbm(np.stack([X.ravel() * 3, Y.ravel() * 46, np.zeros(X.size)], 1), 1, 3, 31).reshape(256, 512); a = smooth(.0, .16, .27 - np.abs(Y - .5 - .06 * np.sin(X * 5)) + streak * .34 - .12) * smooth(0, .12, X) * smooth(0, .55, 1 - X); put(0, 512, np.array([.13, .006, .005]), np.clip(a, 0, .92), .5, .16)      # dragged away
    a = sum(smooth(0, .02, .055 - np.abs(Y - c - .05 * np.sin(X * 3 + 1))) for c in (.28, .72)) * (.55 + .5 * fbm(np.stack([X.ravel() * 5, Y.ravel() * 70, np.zeros(X.size)], 1), 1, 3, 33).reshape(256, 512)) * smooth(0, .2, X) * smooth(0, .3, 1 - X); put(512, 512, np.array([.012, .011, .012]), np.clip(a, 0, .85), .5, .7)       # skid marks
    def scatter(fn, n, seed, w=256, h=256):
        im = Image.new("RGBA", (w * 3, h * 3)); r = np.random.default_rng(seed)
        for _ in range(n): t = fn(r); t = t.rotate(r.uniform(0, 360), Image.BICUBIC, expand=True); q = r.normal(0, .24, 2) + .5; x, y = int(q[0] * w * 3 - t.width / 2), int(q[1] * h * 3 - t.height / 2); x, y = np.clip(x, 4, w * 3 - t.width - 4), np.clip(y, 4, h * 3 - t.height - 4); sh = Image.new("RGBA", t.size, (0, 0, 0, 0)); sh.putalpha(t.getchannel("A").point(lambda v: v * .55)); im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(3)), (int(x) + 4, int(y) + 5)); im.alpha_composite(t, (int(x), int(y)))
        q = np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255; return q[..., :3], q[..., 3]
    def paper(r):
        w, h = int(r.uniform(80, 130)), int(r.uniform(110, 170)); t = Image.new("RGBA", (w, h), (int(r.uniform(150, 200)),) * 2 + (int(r.uniform(130, 170)), 255)); d = ImageDraw.Draw(t); d.rectangle([w * .1, h * .08, w * .9, h * .17], fill=(50, 48, 46, 255)); [d.rectangle([w * .1 + c * w * .42, h * y, w * .1 + c * w * .42 + w * .36, h * y + 3], fill=(105, 100, 94, 255)) for y in np.arange(.24, .92, .05) for c in (0, 1)]; return t
    def leaf(r): w = int(r.uniform(16, 34)); t = Image.new("RGBA", (w * 2, w)); d = ImageDraw.Draw(t); c = [(96, 58, 22), (120, 78, 26), (74, 50, 24), (92, 84, 34)][r.integers(4)]; c = tuple(int(q * r.uniform(.6, 1.1)) for q in c); d.ellipse([0, w * .14, w * 2 - 2, w * .86], fill=c + (255,)); d.line([0, w // 2, w * 2, w // 2], fill=(40, 26, 12, 255), width=2); return t
    def junk(r):
        k = r.integers(4)
        if k == 0: w, h = 62, 104; t = Image.new("RGBA", (w, h)); d = ImageDraw.Draw(t); c = [(150, 26, 20), (30, 70, 130), (36, 96, 52)][r.integers(3)]; d.rounded_rectangle([0, 0, w - 1, h - 1], 12, fill=c + (255,)); d.rectangle([14, 6, 22, h - 6], fill=(230, 230, 230, 150)); d.ellipse([4, 0, w - 4, 22], fill=(170, 170, 170, 255)); return t
        if k == 1: w, h = int(r.uniform(90, 190)), int(r.uniform(70, 130)); t = Image.new("RGBA", (w, h), (104, 78, 50, 255)); d = ImageDraw.Draw(t); d.line([0, h * .5, w, h * .5], fill=(74, 54, 34, 255), width=4); return t
        if k == 2: w = int(r.uniform(60, 110)); t = Image.new("RGBA", (w, w)); d = ImageDraw.Draw(t); p = [(w / 2 + math.cos(a) * w * r.uniform(.28, .5), w / 2 + math.sin(a) * w * r.uniform(.28, .5)) for a in np.linspace(0, 6.28, 11)[:-1]]; d.polygon(p, fill=(int(r.uniform(16, 40)),) * 3 + (255,)); return t
        return paper(r)
    def shard(r): w = int(r.uniform(12, 46)); t = Image.new("RGBA", (w, w)); d = ImageDraw.Draw(t); d.polygon([(r.uniform(0, w), r.uniform(0, w)) for _ in range(3)], fill=(150, 190, 196, 190)); return t
    for i, (f, n, rg) in enumerate(((paper, 13, .8), (leaf, 190, .7), (junk, 12, .6), (shard, 130, .08))): c, a = scatter(f, n, 60 + i); put(i * 256, 768, c ** 1.25, a, .5 + a * .2, rg)
    save("street", A * 255, O, nre(gaussian_filter(Hh, .6), Rg, Mt, 1.6))

# ---------------------------------------------------------------- plants
def plants():
    k = 3; im = Image.new("RGBA", (S * k, S * k)); d = ImageDraw.Draw(im)
    def blade(x, y, ln, lean, w, c):
        n = 9; P = [(x + lean * ln * (t ** 1.7), y - ln * t * (1 - .18 * abs(lean) * t)) for t in np.linspace(0, 1, n)]; L_ = [(p[0] - w * (1 - i / (n - 1)) * .5, p[1]) for i, p in enumerate(P)]; Q = [(p[0] + w * (1 - i / (n - 1)) * .5, p[1]) for i, p in enumerate(P)]
        for i in range(n - 1): t = i / (n - 1); cc = tuple(int(v * (.35 + .75 * t)) for v in c); d.polygon([L_[i], Q[i], Q[i + 1], L_[i + 1]], fill=cc + (255,))
    G = [(92, 98, 40), (120, 112, 52), (74, 86, 36), (140, 124, 66), (104, 92, 46)]
    for i in range(4):                                                      # tufts of grass, 256 px each
        r = np.random.default_rng(80 + i); x0, y0 = i * 256 * k, 256 * k
        for _ in range(int(60 + 34 * i)): blade(x0 + 128 * k + r.normal(0, 26) * k, y0 - 3, r.uniform(80, 225 - 20 * (i == 0)) * k * .92, r.normal(0, .34), r.uniform(4, 9) * k * .55, G[r.integers(5)])
    r = np.random.default_rng(90)                                            # weeds with leaves
    def leafy(x, y, ln, a, sz, cs, stem=(70, 60, 34)):
        n = int(ln / (sz * .42)); px, py = x, y
        for i in range(n):
            a += r.normal(0, .12); qx, qy = px + math.cos(a) * ln / n, py + math.sin(a) * ln / n; d.line([px, py, qx, qy], fill=stem + (255,), width=max(2, int(sz * .10)))
            for s in (-1, 1):
                if r.random() < .82: b = a + s * r.uniform(.7, 1.3); z = sz * r.uniform(.6, 1.1) * (1 - .5 * i / n); lx, ly = qx + math.cos(b) * z, qy + math.sin(b) * z; nx, ny = -math.sin(b) * z * .30, math.cos(b) * z * .30; mx, my = (qx + lx) / 2, (qy + ly) / 2; c = cs[r.integers(len(cs))]; c = tuple(int(v * r.uniform(.6, 1.15)) for v in c); d.polygon([(qx, qy), (mx + nx, my + ny), (lx, ly), (mx - nx, my - ny)], fill=c + (255,)); d.line([qx, qy, lx, ly], fill=tuple(int(v * .6) for v in c) + (255,), width=2)
            px, py = qx, qy
    W = [(66, 84, 34), (86, 100, 42), (52, 68, 30), (110, 104, 44)]
    for i in range(2):
        x0, y0 = i * 256 * k, 512 * k
        for _ in range(9): leafy(x0 + 128 * k + r.normal(0, 18) * k, y0 - 4, r.uniform(110, 215) * k, -math.pi / 2 + r.normal(0, .38), r.uniform(34, 52) * k * .8, W)
    I_ = [(44, 66, 30), (58, 82, 34), (36, 52, 28), (92, 70, 32), (78, 44, 26)]
    for _ in range(64): leafy(512 * k + r.uniform(30, 482) * k, 768 * k - r.uniform(0, 60) * k * 0 - 4, r.uniform(120, 480) * k, -math.pi / 2 + r.normal(0, .22), r.uniform(30, 46) * k * .75, I_, (50, 38, 24))        # ivy climbing, 512 x 512
    for _ in range(26): leafy(r.uniform(20, 492) * k, 516 * k, r.uniform(140, 480) * k, math.pi / 2 + r.normal(0, .07), r.uniform(22, 34) * k * .75, I_, (50, 38, 24))                                                 # hanging, 512 x 512
    for i in range(4):                                                      # dead reeds, bigger
        x0, y0 = 512 * k + i * 128 * k, 1024 * k; [blade(x0 + 64 * k + r.normal(0, 12) * k, y0 - 3, r.uniform(120, 245) * k, r.normal(0, .14), r.uniform(4, 8) * k * .55, [(150, 128, 78), (124, 104, 62), (168, 146, 92)][r.integers(3)]) for _ in range(34)]
    q = np.asarray(im.resize((S, S), Image.LANCZOS), np.float32) / 255; a = q[..., 3]; c = q[..., :3] / np.maximum(a[..., None], .02) * 1.0; c = np.where(a[..., None] > .02, c, 0); blur = np.stack([gaussian_filter(c[..., i] * a, 5) for i in range(3)], -1) / np.maximum(gaussian_filter(a, 5)[..., None], 1e-3); c = np.where(a[..., None] > .3, c, blur); c = c * (.8 + .5 * noise(S, S, 30, 7)[..., None] + .2)
    save("plants", np.clip(c, 0, 1) * 255 * .92, a, nre(gaussian_filter(a * c.mean(-1), .7), .75, 0, 1.0))

# ---------------------------------------------------------------- planks
def wood():
    X, Y = np.meshgrid(np.arange(S) / S, np.arange(S) / S); n = 7; row = np.floor(Y * n); r = np.random.default_rng(9); c0 = np.array([(.30, .20, .12), (.36, .26, .17), (.27, .20, .14), (.40, .31, .22), (.32, .23, .15), (.25, .17, .11), (.37, .29, .21)])
    g = np.zeros((S, S), np.float32)
    for i in range(n): m = row == i; P = np.stack([X[m] * 2.0 * 1.0 + i * 9, Y[m] * 40, np.full(m.sum(), i * 3.0)], 1); a = X[m] * 2 * np.pi; P = np.stack([np.cos(a) * .7 + i * 9, np.sin(a) * .7, Y[m] * 34], 1); g[m] = fbm(P, 1, 5, 50 + i) + .5 * np.sin(Y[m] * 260 + 5 * fbm(np.stack([np.cos(a) * .5 + i, np.sin(a) * .5, Y[m] * 6], 1), 1, 3, 60 + i))
    f = Y * n - row; e = np.minimum(f, 1 - f); gap = smooth(0, .035, e); joint = np.ones_like(X)
    for i in range(n): xx = r.random(); joint[row == i] = smooth(0, .004, np.abs((X[row == i] - xx + .5) % 1 - .5))
    col = c0[row.astype(int)] * (1 + .34 * g[..., None]) * (.25 + .75 * (gap * joint)[..., None]); nail = np.zeros_like(X)
    for i in range(n):
        for x in (.06, .5, .94): nail = np.maximum(nail, smooth(.006, .003, np.hypot(X - x, (Y - (i + .5) / n))))
    col = col * (1 - .8 * nail[..., None]); save("wood", np.clip(srgb(col), 0, 1) * 255, np.zeros((S, S)), nre(gaussian_filter(.5 + g * .12, .7) * gap * joint, .82, 0, 2.4))

# ---------------------------------------------------------------- burlap and tent cloth
def canvas():
    """Woven cloth with folds and stains, nearly colourless so that the map can tint it. 90 threads to a tile."""
    X, Y = np.meshgrid(np.arange(S) / S, np.arange(S) / S); n = 90; r = np.random.default_rng(12)
    def ring(f, o, sd): a, b = X * 2 * np.pi, Y * 2 * np.pi; k = f / (2 * np.pi); return fbm(np.stack([np.cos(a) * k + 3 * sd, np.sin(a) * k + np.cos(b) * k, np.sin(b) * k], -1).reshape(-1, 3), 1, o, sd).reshape(S, S)
    wob = ring(5, 3, 3) * .9; fx, fy = X * n + wob, Y * n + ring(5, 3, 4) * .9; ix, iy = np.floor(fx), np.floor(fy); u, v = fx - ix, fy - iy; over = (ix + iy) % 2
    fat = r.uniform(.72, 1.0, (2, n)); warp_ = np.sqrt(np.clip(np.sin(np.pi * u), 0, 1)) * (.62 + .38 * np.sin(np.pi * v)) * fat[0][ix.astype(int) % n]; weft = np.sqrt(np.clip(np.sin(np.pi * v), 0, 1)) * (.62 + .38 * np.sin(np.pi * u)) * fat[1][iy.astype(int) % n]
    h = np.where(over > .5, np.maximum(warp_, weft * .55), np.maximum(weft, warp_ * .55)); shade = np.where(over > .5, r.uniform(.80, 1.12, n)[ix.astype(int) % n], r.uniform(.80, 1.12, n)[iy.astype(int) % n])
    fold = 1 - np.abs(ring(4, 3, 7)) * 2.4; fold = np.clip(fold, 0, 1) ** 3; soft = ring(3, 4, 9); stain = smooth(.02, .36, ring(3.2, 5, 15)); dirt_ = smooth(-.1, .5, ring(14, 4, 21))
    col = np.array([.66, .60, .49]) * (.42 + .62 * h[..., None]) * shade[..., None] * (1 - .30 * fold[..., None]) * (1 + .22 * soft[..., None]); col = col * (1 - .42 * stain[..., None] * np.array([.9, 1.0, 1.1])) * (1 - .18 * dirt_[..., None])
    save("canvas", np.clip(srgb(col), 0, 1) * 255, np.zeros((S, S)), nre(gaussian_filter(h, .8) * .30 + gaussian_filter(soft, 6) * 2.6 - gaussian_filter(fold, 5) * 1.5, .93, 0, 3.0))
def srgb(c): c = np.clip(c, 0, 1); return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)

if __name__ == "__main__":
    for f in [globals()[n] for n in (sys.argv[1:] or ["signs", "tags", "street", "plants", "wood", "canvas"])]: f()

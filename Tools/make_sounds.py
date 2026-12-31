"""Mixes the game's sounds from real recordings (source/sounds, all CC0, see CREDITS.md there):   python3 make_sounds.py [name ...]

Every sound that repeats has several versions, name.wav, name_2.wav ... and the game never plays the same one twice in a row.
Outdoor sounds carry the street with them: slaps from the house fronts and a long dull tail, because a phone's browser
cannot add echo while the game runs."""
import os, sys, wave, subprocess, glob
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve, resample_poly
HERE = os.path.dirname(os.path.abspath(__file__)); SRC = os.path.join(HERE, "source", "sounds"); OUT = os.path.join(HERE, "..", "Godot", "assets", "sfx"); SR = 44100; ONLY = set(sys.argv[1:]); R = np.random.default_rng(12); MADE = {}
_c = {}
def raw(n):
    if n not in _c:
        x = np.frombuffer(subprocess.run(["ffmpeg", "-v", "quiet", "-i", os.path.join(SRC, n + ".flac"), "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True).stdout, np.float32).astype(float); assert len(x), n; _c[n] = x
    return _c[n].copy()
def T(d): return np.arange(int(d * SR)) / SR
def hp(x, f, o=2): return sosfilt(butter(o, f, "high", fs=SR, output="sos"), x)
def lp(x, f, o=2): return sosfilt(butter(o, min(f, SR * .49), "low", fs=SR, output="sos"), x)
def bp(x, a, b, o=2): return sosfilt(butter(o, [a, min(b, SR * .49)], "band", fs=SR, output="sos"), x)
def norm(x, p=1.0): return x / (np.abs(x).max() + 1e-9) * p
def pitch(x, k): n = max(8, int(len(x) / k)); return np.interp(np.arange(n) * k, np.arange(len(x)), lp(x, SR * .45 / k) if k > 1.02 else x)
def trim(x, th=.012, pre=.002):
    e = np.abs(x) > th * np.abs(x).max(); i = np.flatnonzero(e); return x[max(0, i[0] - int(pre * SR)):min(len(x), i[-1] + int(.03 * SR))] if len(i) else x
def hitat(x, th=.35, pre=.0015):
    """Starts a blow at the blow itself, so that layers land together and nothing comes late"""
    x = norm(x); return fade(x[max(0, int(np.argmax(np.abs(x) > th)) - int(pre * SR)):], .0006, .02)
def fade(x, a=.0008, b=.03): x = x.copy(); n, m = max(1, int(a * SR)), min(len(x), max(1, int(b * SR))); x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m) ** 1.5; return x
def cut(x, d, b=.05): return fade(x[:int(d * SR)], .0008, min(b, d * .5))
def at(x, s): return np.concatenate([np.zeros(int(s * SR)), x])
def mix(*xs): n = max(map(len, xs)); o = np.zeros(n); [o.__setitem__(slice(0, len(x)), o[:len(x)] + x) for x in xs]; return o
def sat(x, g): return np.tanh(x * g) / np.tanh(g)
def sweep(a, b, d, k=.5, r=8): t = T(d); u = (t / d) ** k; return np.sin(2 * np.pi * np.cumsum(a * (b / a) ** u) / SR) * np.exp(-t * r) * np.minimum(1, t / .0012) * np.minimum(1, (d - t) / d * 3.5)
def squash(x, thr=.30, ratio=3.0, rel=.09):
    """A compressor: evens out the loud and the quiet parts"""
    e = np.abs(x); k = int(.004 * SR); e = np.maximum.reduceat(e, np.arange(0, len(e), k)); g = np.zeros(len(e)); s = 0.0; r = np.exp(-.004 / rel)
    for i, q in enumerate(e): s = max(q, s * r); g[i] = 1.0 if s < thr else (thr * (s / thr) ** (1 / ratio)) / s
    return x * np.interp(np.arange(len(x)), np.arange(len(g)) * k, g)
def street(x, wet=.30, size=1.0, dark=2600, seed=0, tail=1.1):
    """House fronts on both sides: a few hard slaps, then a dull wash"""
    r = np.random.default_rng(100 + seed); n = int(tail * 1.3 * SR); ir = np.zeros(n)
    for t, g in ((.058, .50), (.091, .42), (.143, .34), (.212, .26), (.305, .20), (.43, .13)): i = int(t * size * r.uniform(.94, 1.06) * SR); L = int(.006 * SR); ir[i:i + L] += r.normal(size=L) * np.hanning(L) * g * .55
    w = r.normal(size=n) * np.exp(-np.arange(n) / SR * 5.2 / tail) * np.minimum(1, np.arange(n) / SR / .05) * .045; ir = lp(hp(ir + w, 160), dark); y = fftconvolve(x, ir); y = y / (np.sqrt((y ** 2).sum()) + 1e-9) * np.sqrt((x ** 2).sum()) * wet; return mix(x, y)
def forward(x, g=.9, drive=3.0):
    """Brings out what a small speaker can play: the growl between 300 and 2500 Hz, made from the sound's own harmonics"""
    x = norm(x); return sat(mix(x, g * bp(sat(x, drive), 320, 2500)), 1.5)
def loud(x, sec=.12):
    """Loudness of the loudest moment"""
    k = int(sec * SR); return np.sqrt(np.convolve(x ** 2, np.ones(k) / k, "same").max()) if len(x) > k else np.sqrt((x ** 2).mean() + 1e-12)
_ear = (butter(2, 60, "high", fs=SR, output="sos"), butter(3, 280, "high", fs=SR, output="sos"), butter(1, 1800, "high", fs=SR, output="sos"))
def ear(x):
    """How loud it is to somebody, in dB: the loudest eighth of a second, halfway between good headphones and a phone's little speaker"""
    o = []
    for f in _ear[:2]: y = sosfilt(f, x); y = y + .6 * sosfilt(_ear[2], y); k = int(.12 * SR); e = np.convolve(y ** 2, np.ones(k) / k, "same").max() if len(y) > k else (y ** 2).sum() / k; o.append(10 * np.log10(e + 1e-9))
    return sum(o) / 2
def save(name, versions, rms=.22, peak=.94, loop=False, sr=32000):
    """rms: how loud its loudest tenth of a second is; all versions of a sound end up equally loud"""
    if ONLY and name not in ONLY: return
    for f in glob.glob(os.path.join(OUT, name + "_[0-9].wav")): os.remove(f)
    vs = versions if isinstance(versions, list) else [versions]; vs = [np.asarray(x, float) for x in vs]; vs = [(x - x.mean() if loop else x) for x in vs]; vs = [x * rms / loud(x) for x in vs]; e = [ear(x) for x in vs]; m = float(np.median(e))
    for i, x in enumerate(vs):
        x = x * 10 ** (np.clip(m - e[i], -4, 3) / 20); x = np.where(np.abs(x) > .7, np.sign(x) * (.7 + (peak - .7) * np.tanh((np.abs(x) - .7) / (peak - .7))), x); x = x if loop else fade(x, .0006, .02); q = x if sr == SR else resample_poly(x, sr, SR)
        n = name if i == 0 else f"{name}_{i + 1}"
        with wave.open(os.path.join(OUT, n + ".wav"), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes((np.clip(q, -1, 1) * 32700).astype("<i2").tobytes())
        MADE[n] = len(q) / sr

# ------------------------------------------------------------------------------------------------ guns
def shape(x, pts, most=20.0, fine=.006):
    """Gives a sound the fall it should have: pts = [(ms, dB) ...]. The grain of the recording stays, only the level is led"""
    k = max(8, int(fine * SR)); n = -(-len(x) // k); e = np.sqrt(np.array([(x[i * k:(i + 1) * k] ** 2).mean() for i in range(n)]) + 1e-12); e = np.convolve(np.pad(e, 2, "edge"), [.15, .22, .26, .22, .15], "same")[2:-2]
    t = (np.arange(n) + .5) * k / SR * 1000; want = 10 ** (np.interp(t, [q[0] for q in pts], [q[1] for q in pts]) / 20); g = np.minimum(want / e * e[:3].max(), 10 ** (most / 20) * np.maximum(1, 1)); return x * np.interp(np.arange(len(x)), (np.arange(n) + .5) * k, g)
def chest(f, d=.075, g=9): t = T(d); return np.tanh(3.2 * np.sin(2 * np.pi * np.cumsum(f * np.exp(-t * g) + 60) / SR)) * np.exp(-t * 34) * np.minimum(1, t / .0008)   # the thump that a phone speaker can still play
# Your own guns, in stereo, from where the shooter stands: one microphone at his right next to the bolt, a pair behind him, both hearing the same shot.
# Nothing here is synthesised. The weight is the same shot played slower, the echo is the echo that was recorded.
_w = {}
def wide(n):
    """A stereo take, starting just before the crack"""
    if n not in _w:
        x = np.frombuffer(subprocess.run(["ffmpeg", "-v", "quiet", "-i", os.path.join(SRC, n + ".flac"), "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"], capture_output=True).stdout, np.float32).reshape(-1, 2).astype(float); assert len(x), n
        m = np.abs(x).max(1); x = x[max(0, int(np.argmax(m > .25 * m.max())) - int(.0015 * SR)):]; _w[n] = x / np.abs(x).max()
    return _w[n].copy()
def both(n): x = norm(raw(n)); return np.stack([x, x], 1)
def F2(x, s): return sosfilt(s, x, axis=0)
def hp2(x, f, o=2): return F2(x, butter(o, f, "high", fs=SR, output="sos"))
def lp2(x, f, o=2): return F2(x, butter(o, f, "low", fs=SR, output="sos"))
def peq(x, f, db, q=1.0):
    A = 10 ** (db / 40); w = 2 * np.pi * f / SR; al = np.sin(w) / (2 * q); b = np.array([1 + al * A, -2 * np.cos(w), 1 - al * A]); a = np.array([1 + al / A, -2 * np.cos(w), 1 - al / A]); return F2(x, np.concatenate([b / a[0], a / a[0]])[None])
def env2(x, rel, k=32):
    m = np.abs(x).max(1); e = np.maximum.reduceat(m, np.arange(0, len(m), k)); r = np.exp(-k / SR / rel); s = 0.0; o = np.empty_like(e)
    for i, q in enumerate(e): s = max(q, s * r); o[i] = s
    o = np.maximum(o, np.concatenate([o[1:], o[-1:]])); o = np.convolve(np.pad(o, 1, "edge"), [.25, .5, .25], "valid"); return np.interp(np.arange(len(m)), (np.arange(len(o)) + .5) * k, o)
def smash(x, keep=.5, most=28, rel=.008):
    """Turns the quiet parts up and leaves the loud ones: the bolt, the ground and the walls come up from behind the crack"""
    e = env2(x, rel); e = e / e.max() + 1e-9; return x * np.minimum(e ** (keep - 1), 10 ** (most / 20))[:, None]
def slow(x, k): t = np.arange(int(len(x) / k)) * k; return np.stack([np.interp(t, np.arange(len(x)), x[:, c]) for c in range(x.shape[1])], 1)
def fade2(x, a=.0004, b=.05): x = x.copy(); n, m = int(a * SR), min(len(x), int(b * SR)); x[:n] *= np.linspace(0, 1, n)[:, None]; x[-m:] *= (np.linspace(1, 0, m) ** 1.5)[:, None]; return x
def put(o, x, t, g=1.0): a = int(t * SR); n = max(0, min(len(x), len(o) - a)); o[a:a + n] += g * x[:n]
def lead(x, pts, most=16, fine=.004):
    """Leads the level down a curve: pts = [(ms, dB) ...], slowly enough to leave every detail alone"""
    k = int(fine * SR); n = len(x) // k; e = np.sqrt(np.array([(x[i * k:(i + 1) * k] ** 2).mean() for i in range(n)]) + 1e-14); w = np.exp(-.5 * (np.arange(-6, 7) / 2.6) ** 2); w /= w.sum(); e = np.convolve(np.pad(e, 6, "edge"), w, "valid"); t = (np.arange(n) + .5) * k / SR * 1000
    g = np.clip(10 ** (np.interp(t, [q[0] for q in pts], [q[1] for q in pts]) / 20) / (e / e[:3].max()), 10 ** (-30 / 20), 10 ** (most / 20)); return x * np.interp(np.arange(len(x)), (np.arange(n) + .5) * k, g)[:, None]
def own(crack, body, d, fall, drive=2.0, weight=1.0, chest_=1.0, near=.17, eq=(), low_k=.50, ring=.040, bolt=None, k=1.0, wet=.098, sides=(.85, .85), dull=0):
    r, b = (both(n) if not n.startswith("w_") else wide(n) for n in (crack, body)); r, b = (slow(x, k) if k != 1 else x for x in (r, b)); n = int(d * SR); o = np.zeros((n, 2))
    i = int(np.argmax(np.abs(r).max(1) > .25)); r = r[max(0, i - int(.0015 * SR)):]; put(o, norm(smash(hp2(r, 140), .52, 30)), 0, sides[0]); put(o, norm(smash(hp2(b, 60), .52, 28)), 0, sides[1])
    if near: e = norm(smash(hp2(b[int(wet * SR):], 220), .6, 20)); put(o, lp2(e, 5600), .028, near); put(o, lp2(e[:, ::-1], 4600), .061, near * .82)      # house fronts are closer than the hills it was recorded in
    if bolt: c = norm(hp2(both(bolt[0])[:int(.3 * SR)], 700)); put(o, c, bolt[1], bolt[3]); put(o, c[:, ::-1], bolt[2], bolt[3] * .85)
    o = norm(lead(o, fall))
    for f, g, q in eq: o = peq(o, f, g, q)
    if dull: o = lp2(o, dull)
    o = norm(o); low = slow(b, low_k); low = norm(lp2(hp2(low, 38, 1), 190, 2)) * np.exp(-np.arange(len(low)) / SR / ring)[:, None]; mid = slow(b, .70); mid = norm(lp2(hp2(mid, 130), 900)) * np.exp(-np.arange(len(mid)) / SR / (ring * .8))[:, None]
    put(o, low, 0, weight); put(o, mid, 0, chest_); return fade2(sat(norm(o), drive), .0003, min(.5, d * .3))
def echo(takes, d=1.7, dark=4200, dies=1.1):
    """What the street answers when you let go of the trigger: the recorded echo alone, of several shots, so that no single one can be told apart"""
    n = int(d * SR); o = np.zeros((n, 2))
    for i, (t, g, flip) in enumerate(takes): e = smash(hp2(wide(t)[int(.100 * SR):], 150), .72, 16, .03); e = e[:, ::-1] if flip else e; put(o, norm(e) * np.minimum(1, np.arange(len(e)) / SR / .012)[:, None], i * .013, g)
    t = np.arange(n) / SR; o = o * np.exp(-t * dies)[:, None]; w = np.clip(t / (d * .53), 0, 1)[:, None]; return fade2(peq(lp2(o, dark) * (1 - w) + lp2(o, 1300) * w, 234, -4, 2), .004, .6)
def save2(name, versions, sr=44100):
    """Stereo. All versions equally loud, the peaks rounded off"""
    if ONLY and name not in ONLY: return
    for f in glob.glob(os.path.join(OUT, name + "_[0-9].wav")): os.remove(f)
    vs = [np.asarray(x, float) for x in (versions if isinstance(versions, list) else [versions])]; vs = [x / np.abs(x).max() * .94 for x in vs]; e = [ear(x.mean(1)) for x in vs]; m = float(np.median(e))
    for i, x in enumerate(vs):
        x = x * 10 ** (np.clip(m - e[i], -3, 3) / 20); x = np.where(np.abs(x) > .75, np.sign(x) * (.75 + .20 * np.tanh((np.abs(x) - .75) / .20)), x); n = name if i == 0 else f"{name}_{i + 1}"; q = x if sr == SR else resample_poly(x, sr, SR, axis=0)
        with wave.open(os.path.join(OUT, n + ".wav"), "wb") as w: w.setnchannels(x.shape[1]); w.setsampwidth(2); w.setframerate(sr); w.writeframes((np.clip(q, -1, 1) * 32700).astype("<i2").tobytes())
        MADE[n] = len(q) / sr
OWN = {"rifle": [(0, 0), (13, 0), (26, -5), (46, -11.5), (72, -18.5), (105, -22), (160, -26), (240, -32), (340, -44)], "heavy": [(0, 0), (13, 0), (26, -5.5), (48, -9.5), (75, -13), (110, -17), (170, -22), (250, -30), (360, -44)],
       "hand": [(0, 0), (13, 0), (26, -4.5), (48, -8), (80, -12), (125, -15.5), (210, -20), (360, -26), (600, -35), (900, -54)], "hush": [(0, 0), (9, 0), (18, -7), (34, -13), (60, -20), (110, -29), (210, -44)],
       "shot": [(0, 0), (17, 0), (34, -4), (60, -7.5), (100, -11), (160, -14), (260, -17.5), (420, -22), (700, -29), (1100, -39), (1600, -58)], "long": [(0, 0), (14, 0), (28, -5), (55, -9), (95, -12), (150, -14.5), (260, -17.5), (500, -22), (900, -29), (1500, -38), (2200, -58)]}
CRISP = ((230, 1.0, .8), (620, -2.5, .9), (3000, 4.5, .7), (7000, 2.5, .8))
save2("shot", [own(r, b, .36, OWN["rifle"], 2.8, .52, .40, .17, CRISP, .42, bolt=("bolt_r2", .024, .066, .13)) for r, b in (("w_ar_r1", "w_ar_b1"), ("w_ar2_r1", "w_ar2_b1"), ("w_ar_r2", "w_ar_b2"), ("w_ar2_r2", "w_ar2_b2"), ("w_ar_r3", "w_ar_b3"))])
save2("echo_r", echo([("w_ar_b1", 1, 0), ("w_ar2_b1", .9, 1), ("w_ar_f1", .6, 0), ("w_ar2_f1", .6, 1)]))
save2("lmg", [own(f"w_ak_r{i}", f"w_ak_b{i}", .38, OWN["heavy"], 2.3, .70, .42, .17, ((210, 2.0, .8), (650, -2.0, .9), (2600, 3.5, .7)), .39, .048, ("bolt_l", .022, .058, .14), .94) for i in (1, 2, 3, 4, 5)])
save2("echo_l", echo([("w_ak_b1", 1, 0), ("w_ak_b3", .9, 1), ("w_ak_far1", .7, 0), ("w_ak_far2", .7, 1)], 1.9, 3600, 1.0))
save2("pistol", [own(r, b, .92, OWN["hand"], 2.7, .52, .46, .15, ((260, 1.5, .8), (700, -2.0, .9), (2800, 4.0, .7)), .42, .040, ("slide_p", .020, .070, .13)) for r, b in (("w_pi_r1", "w_pi_b1"), ("w_pi2_r1", "w_pi2_b1"), ("w_pi_r2", "w_pi_b2"), ("w_pi2_r2", "w_pi2_b2"))])
save2("smg", [own(b, b, .25, OWN["hush"], 1.8, .55, .70, 0, ((330, 4.0, .8), (1100, 2.0, .8), (3500, -5.0, .7)), .50, .030, ("bolt_s", .012, .034, .55), dull=5200) for b in ("w_su_b1", "w_su2_b1", "w_su_b2", "w_su2_b2")])
# With a silencer on: the suppressed recordings again, heavier or lighter, with each gun's own bolt
for name, k, d, low, bolt, dull in (("quiet_r", .96, .27, .62, ("bolt_r2", .013, .040, .50), 5600), ("quiet_p", 1.16, .24, .42, ("slide_p", .012, .038, .52), 6000), ("quiet_l", .86, .30, .75, ("bolt_l", .014, .045, .48), 4800), ("quiet_t", .74, .45, .95, ("bolt_t", .030, .075, .22), 4600)):
    save2(name, [own(b, b, d, OWN["hush"], 1.8, low, .70, 0, ((330, 4.0, .8), (1100, 2.0, .8), (3500, -5.0, .7)), .48, .034, bolt, k, dull=dull) for b in ("w_su_b1", "w_su2_b1", "w_su_b2", "w_su2_b2")])
save2("shotgun", [own(r, b, 1.6, OWN["shot"], 2.5, .95, .50, .15, ((180, 2.0, .8), (650, -2.0, .9), (2600, 3.0, .7)), .34, .075) for r, b in (("sg_n1", "w_sg_b1"), ("sg_n2", "w_sg2_b1"), ("sg_n3", "w_mb_b1"), ("sg_n1", "w_sg2_b2"))])
save2("sniper", [own(r, b, 2.2, OWN["long"], 2.9, .90, .46, .15, ((200, 1.0, .8), (650, -2.0, .9), (3000, 4.0, .7)), .34, .072) for r, b in (("sn_n1", "w_mo_b1"), ("sn_n2", "w_ti_b1"), ("sn_n3", "w_mo2_b1"), ("sn_n1", "w_ti_b2"), ("sn_n2", "w_mo_b2"))])
save("turret", [own(f"w_ak_r{i}", f"w_ak_b{i}", .34, OWN["rifle"], 2.0, .34, .40, .15, ((230, 1.5, .8), (2800, 3.5, .7)), .56, .034, ("bolt_l", .020, .055, .16), 1.14).mean(1) for i in (1, 3, 5)], .20, sr=SR)
BIG = [(0, 0), (30, 0), (90, -2), (180, -4.5), (320, -8), (550, -12), (900, -18), (1400, -27), (1900, -45)]
save("cannon", [cut(sat(mix(norm(shape(street(mix(norm(trim(raw(q))) * 1.0, .8 * norm(pitch(raw(m), .74))[:int(1.6 * SR)], .6 * norm(pitch(trim(raw("mechboom")), .8))), .5, 1.4, 1900, i + 30, 1.5), BIG)), .8 * chest(230, .11, 7), .9 * sweep(74, 26, .6, .5, 6)), 1.7), 1.9, .7) for i, (q, m) in enumerate((("sn_n1", "tk_m1"), ("sg_n2", "sn_m2")))], .33)
save("launcher", cut(sat(mix(norm(shape(mix(norm(cut(pitch(raw("sg_n3"), .62), .5, .2)), .5 * norm(cut(pitch(trim(raw("mechboom")), 1.3), .6, .3)), .35 * norm(cut(trim(raw("fireball"))[int(.45 * SR):], .8, .4))), [(0, 0), (15, 0), (50, -3), (110, -7), (220, -13), (450, -20), (900, -45)])), .9 * chest(300, .10, 8), .6 * sweep(150, 50, .22, .5, 14), at(.10 * norm(trim(raw("w_metal_slam1"))), .02)), 1.5), .9, .3), .28)
save("pump", norm(trim(raw("pump"), .02)), .16); save("bolt", [norm(trim(raw(n), .02)) for n in ("cycle1", "cycle2")], .15); save("empty", [norm(trim(raw(n), .02)) for n in ("dry_r", "dry_p")], .12)
for g, o, i, b in (("r", "magout_r", "magin_r", "bolt_r"), ("p", "magout_p", "magin_p", "slide_p"), ("s", "magout_s", "magin_s", "bolt_s"), ("l", "magout_l", "magin_l", "pull_l"), ("t", "magout_t", "magin_t", "bolt_t")): save("out_" + g, norm(trim(raw(o), .02)), .13); save("in_" + g, norm(trim(raw(i), .02)), .16); save("rack_" + g, norm(trim(raw(b), .02)), .16)
save("shell", [norm(trim(raw(f"shell{i}"), .03)) for i in (1, 2, 3)], .13)
save("casing", [cut(hp(pitch(norm(trim(raw(n))), k), 1500), .34, .2) for n, k in (("b_metal_falling3", 1.7), ("b_metal_falling4", 1.9), ("b_metal_hit1", 1.5), ("w_keys3", 1.8) if os.path.exists(os.path.join(SRC, "w_keys3.flac")) else ("b_metal_falling5", 1.8))], .05)

# ------------------------------------------------------------------------------------------------ what bullets do
flesh = [("splat7", 1.05), ("splat8", 1.0), ("squish4", .85), ("splat3", 1.25), ("splat6", 1.3)]; bone = [("wet1", "deep1"), ("wet3", "deep2"), ("wet7", "deep8"), ("wet6", "deep7"), ("wet2", "deep10")]
SNAP = [(0, 0), (16, 0), (45, -4), (95, -9), (180, -16), (320, -27), (520, -46)]; SLAP = [(0, 0), (14, 0), (40, -5), (90, -12), (170, -24), (260, -44)]
save("flesh", [cut(shape(mix(hitat(pitch(raw(n), k))[:int(.35 * SR)], .8 * hitat(raw(f"punch{p}"))[:int(.2 * SR)], .5 * sweep(150, 55, .10, .5, 26)), SLAP), .26, .12) for (n, k), p in zip(flesh, (10, 12, 17, 23, 31))], .17)
save("headshot", [cut(sat(mix(norm(shape(mix(hitat(raw(a)), .9 * hitat(raw(b)), .7 * at(hitat(pitch(raw("splat1"), 1.15))[:int(.4 * SR)], .012)), SNAP)), .5 * chest(330, .06, 9), .6 * sweep(125, 42, .16, .5, 17)), 1.6), .52, .25) for a, b in bone], .26)
save("hit", [cut(shape(mix(.6 * np.sin(2 * np.pi * f * T(.04)) * np.exp(-T(.04) * 120), .8 * hitat(raw(f"punch{p}"))[:int(.09 * SR)], .35 * hitat(raw(q))[:int(.08 * SR)]), [(0, 0), (10, 0), (28, -7), (55, -17), (95, -36)]), .10, .05) for f, p, q in ((2050, 9, "splat8"), (2180, 12, "squish4"), (1940, 17, "splat7"))], .15)
save("kill", [cut(mix(norm(shape(mix(hitat(raw(f"punch{p}"))[:int(.25 * SR)], .7 * hitat(raw(d))[:int(.25 * SR)]), SLAP)), .5 * sweep(120, 45, .16, .5, 14), .13 * np.sin(2 * np.pi * 1180 * T(.10)) * np.exp(-T(.10) * 40), at(.11 * np.sin(2 * np.pi * 1770 * T(.12)) * np.exp(-T(.12) * 34), .035)), .27, .12) for p, d in ((19, "deep4"), (21, "deep6"), (36, "deep9"))], .20)
save("concrete", [cut(mix(norm(trim(raw(a))), .55 * norm(trim(raw(b))), .30 * hp(R.normal(size=int(.05 * SR)), 1800) * np.exp(-T(.05) * 60)), .36, .2) for a, b in (("b_rock_hit1", "b_rock_falling4"), ("b_rock_breaking3", "b_rock_falling7"), ("b_hit10", "b_rock_falling8"), ("b_rock_falling5", "b_rock_falling6"))], .13)
save("metal", [cut(mix(norm(trim(raw(a))), .5 * norm(trim(raw(b)))), .42, .25) for a, b in (("b_metal_hit3", "w_metal_sheet1"), ("b_metal_hit6", "w_metal_hit4"), ("w_metal_sheet2", "b_metal_hit1"), ("b_metal_hit2", "w_metal_hit2"))], .15)
save("window", [cut(mix(norm(trim(raw(a))), .7 * norm(trim(raw(b)))), .85, .3) for a, b in (("b_glass_breaking6", "b_glass_falling2"), ("b_glass_breaking4", "b_glass_falling3"), ("b_glass_breaking1", "b_glass_falling4"))], .17)
save("shatter", [cut(shape(mix(hitat(raw(a)), .8 * hitat(raw(b)), .6 * hitat(pitch(raw(c), .85)), .5 * at(hitat(raw("b_glass_falling3")), .09), .5 * sweep(140, 50, .12, .5, 20)), [(0, 0), (25, 0), (70, -5), (160, -10), (330, -15), (560, -23), (950, -44)]), .95, .45) for a, b, c in (("ice5", "b_glass_breaking4", "ice33"), ("ice33", "b_glass_breaking6", "ice4"), ("ice4", "b_glass_falling4", "ice5"), ("ice", "b_glass_breaking1", "ice33"))], .22)
def crackles(d, n, src, lo, hi, seed): r = np.random.default_rng(seed); return mix(*[at(norm(cut(trim(pitch(raw(src[r.integers(len(src))]), r.uniform(lo, hi))), r.uniform(.08, .4), .06)) * r.uniform(.2, 1) ** 1.5, d * r.random() ** 1.4) for _ in range(n)])
rush = norm(bp(R.normal(size=int(1.7 * SR)), 380, 5200) * np.interp(T(1.7), [0, .05, .35, 1.7], [0, 1, .4, 0])); save("freeze", street(mix(.75 * rush, .9 * crackles(1.3, 22, ["ice2", "ice", "ice4", "ice5", "b_glass_falling3"], .45, 1.0, 4), .9 * sweep(170, 32, .9, .5, 4), .35 * norm(pitch(raw("s_glass4"), .42))[:int(1.6 * SR)]), .35, 1.2, 5200, 3, 1.4), .33)
save("bounce", [cut(pitch(norm(trim(raw(n))), k), .22, .1) for n, k in (("w_metal_hit3", 1.3), ("b_metal_hit5", 1.6), ("w_metal_hit1", 1.2))], .11)
save("slash", [cut(norm(trim(pitch(raw(f"swosh{n}"), k))), .34, .15) for n, k in ((15, 1.35), (17, 1.3), (20, 1.4))], .13); save("stab", [cut(shape(mix(hitat(raw(a)), .8 * hitat(raw(b)), .5 * sweep(140, 55, .12, .5, 22)), SNAP), .42, .2) for a, b in (("wet9", "splat4"), ("wet5", "splat7"), ("wet10", "splat8"))], .21)

# ------------------------------------------------------------------------------------------------ explosions
def darken(x, pts):
    """The highs die first: pts = [(seconds, highest frequency) ...]"""
    t = np.arange(len(x)) / SR; f = np.interp(t, [q[0] for q in pts], [np.log(q[1]) for q in pts]); steps = np.log(np.array([350, 600, 1000, 1700, 3000, 5500, 10000, 20000])); o = np.zeros(len(x))
    for i, c in enumerate(steps): w = np.clip(1 - np.abs(f - c) / (steps[1] - steps[0]), 0, 1) if 0 < i < len(steps) - 1 else np.clip(1 - (f - c) / .54 * (1 if i == 0 else -1), 0, 1); o += lp(x, np.exp(c)) * w
    return o
def boom(hit, body, deb, low, d, seed, k=1.0, big=1.0, fall=None):
    """A hard crack, the fireball's roar, weight, then bricks and glass coming down in the street"""
    n = int(d * SR); roar = pitch(raw("chunky"), .8 * k); x = mix(1.2 * sat(norm(cut(pitch(raw(hit), .55), .25, .15)), 2.4), .9 * sat(norm(trim(pitch(raw(body), k))), 2.0), .55 * norm(roar)[:n], .6 * lp(hp(R.normal(size=int(1.1 * SR)), 60), 900) * np.exp(-T(1.1) * 5) * .4)
    x = shape(street(x, .55, 1.35, 1900, seed, 1.7)[:n], fall or [(0, 0), (35, 0), (90, -1.5), (180, -3.5), (320, -6.5), (550, -10.5), (900, -16), (1400, -23), (2000, -33), (2500, -48)], 24, .010); x = darken(x, [(0, 18000), (.12, 11000), (.35, 4200), (.8, 1500), (1.5, 700), (6, 350)] if big < 2 else [(0, 14000), (.3, 9000), (1.0, 2800), (2.2, 1000), (3.5, 500), (6, 350)])
    grit = mix(*[at(norm(trim(raw(q))) * g, t) for q, t, g in deb]); return cut(sat(mix(norm(x), 1.0 * chest(210, .14, 6), 1.05 * sweep(low, 25, .8 * big, .45, 5 / big), .13 * street(grit, .5, 1.2, 3500, seed + 3, 1.2)), 1.9), d, d * .35)
DEB = [[("b_rock_falling1", .30, 1), ("b_falling4", .47, .8), ("b_glass_falling2", .66, .7), ("b_rock_falling9", .95, .6)], [("b_falling5", .28, 1), ("b_metal_falling1", .55, .8), ("b_rock_falling3", .85, .7)], [("b_glass_breaking6", .22, 1), ("b_rock_falling2", .46, .9), ("b_falling1", .75, .6), ("b_metal_falling2", 1.05, .5)]]
save("blast", [forward(x, .7, 2.4) for x in (boom("sn_n1", "metalboom", DEB[0], 95, 2.5, 1, 1.0), boom("sg_n1", "mechboom", DEB[1], 88, 2.4, 2, .86), boom("sn_n2", "sp3boom4", DEB[2], 100, 2.4, 3, .80))], .40)
save("boom", forward(boom("sn_n3", "mechboom", DEB[0] + DEB[1] + DEB[2], 62, 5.6, 4, .52, 2.4, [(0, -2), (60, 0), (250, -1), (600, -3), (1200, -7), (2000, -12), (3200, -19), (4400, -28), (5600, -48)]), 1.5, 4), .42)
FAR = [(0, -26), (60, -6), (140, 0), (400, -2), (900, -7), (1700, -14), (2600, -24), (3600, -45)]
save("distant", [cut(lp(shape(street(norm(pitch(raw(n), k)), .7, 2.0, 700, 7 + i, 2.6)[:int(3.6 * SR)], FAR, 24, .02), 900), 3.6, 1.4) for i, (n, k) in enumerate((("farboom", 1.0), ("muffled", 1.25), ("farboom", .82)))], .13, sr=22050)
save("slam", [cut(street(mix(1.1 * norm(trim(raw("c2stomp1"))), .8 * norm(trim(raw(f"punch{p}"))), 1.0 * sweep(82, 28, .4, .5, 8), .4 * mix(*[at(norm(trim(raw(q))) * .8, t) for q, t in (("b_rock_breaking2", .03), ("b_rock_falling1", .16))])), .35, 1.0, 2000, 9 + p), 1.1, .5) for p in (19, 35)], .32)
save("burst", [cut(sat(mix(norm(shape(mix(hitat(raw(a)), .9 * hitat(raw(b)), .8 * hitat(raw("splash4")), .5 * at(hitat(raw(c)), .12), .3 * at(hitat(raw("splat3")), .30)), [(0, 0), (45, 0), (120, -4), (260, -9), (480, -15), (800, -25), (1100, -45)])), .7 * chest(200, .10, 7), .8 * sweep(120, 40, .25, .5, 11)), 1.6), 1.1, .5) for a, b, c in (("splat1", "splat5", "splash7"), ("splat2", "splat4", "splash11"))], .28)
bt = raw("bigthunder"); save("thunder", [cut(norm(bt[int(21.35 * SR):int(28.6 * SR)]), 6.8, 3.0), cut(lp(norm(bt[int(24.2 * SR):int(33 * SR)]), 1500) * np.minimum(1, np.arange(int(33 * SR) - int(24.2 * SR)) / SR / .5), 6.4, 3.2), cut(norm(raw("thunder1")[int(.62 * SR):]), 4.2, 1.4)], .24, sr=22050)

# ------------------------------------------------------------------------------------------------ the dead
def dead(n, k=1.0, wet=.16, top=6500, seed=0, grit=1.3): return cut(street(fade(squash(sat(lp(norm(trim(pitch(raw(n), k))), top), grit), .3, 2.5), .006, .16), wet, .8, 2400, seed, .8), len(raw(n)) / SR / k + .35, .3)
save("z_idle", [dead(f"zom{n}", k, seed=n) for n, k in ((1, .92), (15, .90), (16, .95), (17, .88), (18, .92), (20, .94), (21, .86), (23, .97))], .17)
save("z_attack", [dead(f"zom{n}", k, .16, 7500, n, 1.8) for n, k in ((10, .97), (11, .92), (12, .95), (13, .95), (14, .92), (22, 1.0))], .21)
save("z_death", [dead(n, k, .20, 6500, i, 1.5) for i, (n, k) in enumerate((("zom19", .90), ("zom9", .92), ("zdie2", .82), ("zdie3", .85), ("zom8", .84), ("zdie4", .80)))], .19)
sn = raw("snarl"); ev = [(.10, 1.21), (1.64, 2.78), (3.43, 4.14)]; _c.update({f"sn{i}": sn[int(a * SR):int(b * SR)] for i, (a, b) in enumerate(ev)})
save("r_idle", [dead(n, k, .18, 8000, i, 1.5) for i, (n, k) in enumerate((("sn0", 1.12), ("sn1", 1.10), ("mon2_12", .82), ("mon2_14", .80)))], .18); save("r_attack", [dead(n, k, .2, 9000, i, 1.9) for i, (n, k) in enumerate((("c1scream1", .80), ("c1scream2", .76), ("sn2", 1.15), ("mon2_11", .78)))], .21)
def huge(a, ka, b, kb, d, seed, gate=.35): return cut(street(squash(sat(mix(norm(trim(pitch(raw(a), ka))), .8 * norm(trim(pitch(raw(b), kb))), .5 * lp(norm(trim(pitch(raw(a), ka * .5))), 220)), 2.2), .3, 3), gate, 1.4, 1800, seed, 1.5), d, d * .35)
save("brute", [huge("beast2", .72, "c1monster4", .7, 2.6, 1), huge("beast5", .82, "c2roar5", .66, 2.8, 2), huge("demon", 1.15, "c2grunt7", .6, 2.6, 3)], .28); save("brute_attack", [huge("c2roar4", .62, "c2monster9", .62, 1.5, 4), huge("beast2", 1.0, "c2grunt6", .6, 1.6, 5)], .30)
save("bloat", [cut(mix(norm(trim(pitch(raw(a), .72))), .7 * norm(trim(pitch(raw(b), .70)))), 1.3, .4) for a, b in (("c1burble1", "c1burp2"), ("c1burble2", "c1burp1"), ("c1burble1", "c2grunt9"))], .17)
# ------------------------------------------------------------------------------------------------ the others
def chitter(ns, ks, gaps, seed): t = 0; p = []; [(p.append(at(norm(trim(pitch(raw(n), k))), t)), None) for n, k, t in zip(ns, ks, np.cumsum([0] + list(gaps))[:len(ns)])]; return cut(street(squash(mix(*p), .3, 2.5), .18, .7, 5200, seed, .6), len(mix(*p)) / SR + .3, .25)
save("k_idle", [chitter(("c1bug2", "c2bug6", "c1bug2"), (.85, .8, 1.0), (.16, .15), 1), chitter(("c1bug4", "c2bug10"), (.8, .85), (.18,), 2), chitter(("c2bug7", "c2bug5", "c2bug8"), (.75, .8, .9), (.17, .13), 3), chitter(("c2bug13", "c1bug3", "c2bug9"), (.7, .75, .8), (.11, .12), 4)], .13)
save("k_attack", [chitter((a, b), (.8, .9), (.05,), i + 5) for i, (a, b) in enumerate((("c2attack3", "c2bug8"), ("c1alien3", "c1bug4"), ("c2attack2", "c2bug10")))], .19); save("k_death", [chitter((a, b), (.75, .7), (.10,), i + 8) for i, (a, b) in enumerate((("c2die1", "c2slime2"), ("c2die4", "c2slime8"), ("c1alien2", "slime15")))], .18)
wl = raw("wild2"); _c.update(wildA=wl[int(.1 * SR):int(2.21 * SR)], wildB=wl[int(2.39 * SR):int(3.87 * SR)], wildC=wl[int(4.26 * SR):int(4.82 * SR)])
save("a_idle", [huge("wildA", 1.05, "suck2", .8, 2.4, 11, .3), huge("wildB", 1.0, "c1alien2", .55, 2.0, 12, .3), huge("wildC", .8, "suck1", .9, 1.7, 13, .3), huge("suck2", .85, "c2monster17", .7, 1.9, 14, .3)], .17)
save("a_attack", [huge("c2monster16", .66, "c1roar3", .6, 1.3, 15, .28), huge("c2attack4", .62, "c2monster12", .6, 1.5, 16, .28), huge("c1monster1", .60, "c1roar3", .7, 1.5, 17, .28)], .23); save("a_death", [huge("c2die2", .58, "wildC", .7, 1.7, 18, .3), huge("c2monster19", .72, "suck3", .8, 2.1, 19, .3), huge("dying", .85, "c1alien4", .6, 1.9, 20, .3)], .20)
save("d_idle", [cut(street(norm(pitch(raw(f"moan{n}"), k)) + .15 * norm(pitch(raw("suck3"), .8))[:len(pitch(raw(f"moan{n}"), k))].mean() * 0, .5, 1.5, 3000, n, 1.8), 2.6, .9) for n, k in ((1, 3.1), (2, 4.2), (4, 3.8))], .13)
save("plasma", [cut(street(mix(sweep(1300, 170, .34, .6, 9) * (.7 + .3 * np.sin(2 * np.pi * 67 * T(.34))), .6 * norm(cut(pitch(raw(n), k), .4, .2)), .5 * bp(R.normal(size=int(.3 * SR)), 900, 6000) * np.exp(-T(.3) * 20)), .3, .9, 4500, i, .7), .75, .35) for i, (n, k) in enumerate((("suck1", 1.7), ("c1alien4", .9), ("c1alien1", .8)))], .18)
save("plasma_hit", [cut(street(mix(sweep(620, 60, .3, .5, 12), .7 * bp(R.normal(size=int(.35 * SR)), 500, 7500) * np.exp(-T(.35) * 18), .5 * norm(cut(raw(n), .35, .2))), .3, .9, 4000, i + 3, .7), .7, .35) for i, n in enumerate(("c1spit" if False else "splash8", "splash6"))], .18)
save("boss_roar", [forward(cut(street(shape(squash(sat(mix(norm(trim(pitch(raw("beast3"), .56))), .9 * norm(trim(pitch(raw("demon"), .8))), .8 * at(norm(trim(pitch(raw("c2roar6"), .5))), .15), .7 * at(norm(trim(pitch(raw("wildA"), .55))), .4), .8 * lp(norm(trim(pitch(raw("beast3"), .28))), 160)), 2.6), .3, 3.5)[:int(4.2 * SR)], [(0, -16), (120, -4), (380, 0), (1500, -1), (2200, -4), (3000, -11), (3700, -22), (4200, -40)], 12, .03), .5, 1.9, 1700, 21, 2.4), 5.2, 1.6), 1.3)], .38)

# ------------------------------------------------------------------------------------------------ you
for q, ns, f in (("step", (1, 4, 6, 9, 11, 18), 3800), ("wade", (1, 2, 3), 6000), ("dirt", (4, 8, 10, 12, 14, 18), 3600)):
    if q == "step": v = [cut(mix(lp(norm(trim(pitch(raw(f"step{n}"), .80))), f), .5 * norm(trim(raw(f"softstep{1 + n % 2}"))), .35 * sweep(120, 60, .06, .5, 40)), .22, .1) for n in ns]
    elif q == "wade": v = [cut(mix(norm(trim(raw(f"wetstep{n}"))), .45 * lp(norm(trim(pitch(raw(f"step{n + 3}"), .8))), 2600), .35 * norm(trim(raw(f"splash{s}")))[:int(.25 * SR)]), .34, .15) for n, s in ((1, 9), (2, 10), (3, 14), (1, 15))]
    else: v = [cut(lp(norm(squash(trim(raw(f"gravel{n}"), .05), .15, 4)), f), .34, .15) for n in ns]
    save(q, v, .10)
save("jump", [cut(mix(.8 * hitat(raw("softstep1"), .2)[:int(.3 * SR)], .32 * lp(hitat(raw(f"man{n}"), .15), 2600)), .4, .2) for n in (1, 11)], .09); save("land", [cut(mix(hitat(pitch(raw("step25"), .75)), .8 * hitat(raw("softstep2"), .25), .7 * hitat(raw(f"punch{p}"))[:int(.2 * SR)], .7 * sweep(95, 40, .14, .5, 18)), .34, .16) for p in (37, 25)], .15)
save("hurt", [cut(mix(at(lp(hitat(pitch(raw(f"man{n}"), .92), .18), 5200), .012), .9 * hitat(raw(f"punch{p}"))[:int(.2 * SR)], .5 * sweep(100, 45, .12, .5, 18)), .55, .25) for n, p in ((4, 19), (5, 21), (7, 3), (9, 36), (12, 23))], .21)
save("death", mix(lp(norm(trim(pitch(raw("man15"), .80))), 4200), at(norm(trim(pitch(raw("step25"), .6))), .55), at(1.1 * norm(trim(raw("punch35"))), .75), at(.9 * sweep(80, 26, 1.1, .5, 3), .7)), .26)

# ------------------------------------------------------------------------------------------------ things that go on and on
def loop(x, over): n = int(over * SR); a = x[:len(x) - n].copy(); f = np.linspace(0, 1, n); a[:n] = a[:n] * np.sqrt(f) + x[-n:] * np.sqrt(1 - f); return a
r = np.random.default_rng(6); d = 11.0; crowd = np.zeros(int((d + 3) * SR))
for i in range(120): q = lp(norm(trim(pitch(raw(f"zom{r.integers(1, 25)}"), r.uniform(.70, .98)))), r.uniform(900, 2400)) * r.uniform(.15, 1) ** 1.4; t = int(r.uniform(0, d) * SR); crowd[t:t + len(q)] += q[:len(crowd) - t]
n = int(d * SR); crowd[:len(crowd) - n] += crowd[n:]; crowd = crowd[:n]; crowd = squash(crowd + .5 * np.roll(lp(crowd, 700), int(.11 * SR)) + .35 * np.roll(lp(crowd, 500), int(.27 * SR)), .3, 2.5, .3); save("crowd", crowd, .15, loop=True, sr=22050)
save("rain", loop(hp(raw("rainbed")[:int(13 * SR)], 120), 1.2), .10, loop=True, sr=32000)
def gusts(d, seed, f0=300, f1=820, slow=.33):
    """Wind: noise in a band that wanders up and gets louder with every gust"""
    q = np.random.default_rng(seed); n = int(d * SR); u = np.interp(np.arange(n) / SR, np.arange(int(d * slow) + 3) / slow, q.random(int(d * slow) + 3)); u = u * u * (3 - 2 * u); x = q.normal(size=n); o = np.zeros(n); fs = np.geomspace(f0, f1, 6)
    for i, f in enumerate(fs): o += bp(x, f * .72, f * 1.38) * np.clip(1 - np.abs(u * 5 - i), 0, 1)
    return norm(o * (.22 + u ** 1.4) + .30 * lp(q.normal(size=n), 160) * (.4 + .6 * u))
w1 = np.tile(raw("windloop"), 3)[:int(14 * SR)]; save("wind", loop(mix(gusts(14, 5), .16 * norm(w1) * (.3 + .7 * np.abs(gusts(14, 9, 60, 90))), .20 * gusts(14, 7, 900, 1900, .5)), 1.5), .10, loop=True, sr=22050)
fl = raw("flames")[int(1.25 * SR):int(7.5 * SR)]; m = len(fl); fl = shape(fl, [(0, 0), (9000, 0)], 40, .05); flick = lp(R.normal(size=m), 9); flick = .6 + .4 * np.tanh(flick / flick.std()); pops = crackles(m / SR - .5, 60, ["b_rock_hit1", "b_hit5", "b_metal_hit1", "b_hit9", "b_hit11"], .8, 2.0, 11)[:m]
save("fire", loop(mix(.55 * norm(hp(fl, 300)), .55 * norm(lp(R.normal(size=m), 240)) * flick, .22 * norm(bp(R.normal(size=m), 700, 3400)) * flick, .42 * lp(norm(pops), 7500)), .8), .13, loop=True, sr=32000)
h = raw("heli"); h = h[int(.6 * SR):int(4.2 * SR)]; save("rotor", loop(mix(norm(h), .6 * lp(norm(h), 220)), .4), .22, loop=True, sr=32000)
si = raw("sirens"); save("siren", cut(street(norm(si[int(3.53 * SR):int(7.5 * SR)]), .5, 1.8, 2400, 2, 1.8), 4.6, 1.0), .22); save("far_siren", [cut(lp(street(norm(si[int(a * SR):int(b * SR)]), .9, 2.6, 900, 3, 3.0), 1100), 6.0, 2.4) for a, b in ((8.6, 10.98), (3.53, 7.5))], .09, sr=22050)
save("far_guns", [cut(lp(street(norm(pitch(raw("ak_burst"), .95)), .9, 2.4, 1100, 5, 2.4), 1300), 5.0, 1.8), cut(lp(street(mix(*[at(norm(raw("ar_m1"))[:int(.8 * SR)], t) for t in (0, .21, .39, .95, 1.12)]), .9, 2.4, 1100, 6, 2.4), 1300), 4.4, 1.8)], .09, sr=22050)
save("far_howl", [cut(lp(street(norm(pitch(raw(q), k)), .9, 2.6, 1300, 9, 3.2), 1500), 5.6, 2.2) for q, k in (("wildA", .62), ("moan3", 2.6), ("c1scream2", .5), ("beast3", .8))], .09, sr=22050)
arc = np.zeros(int(.42 * SR)); 
for i in range(26): t = int(r.random() ** 1.3 * .36 * SR); L = int(r.uniform(.004, .022) * SR); arc[t:t + L] += (hp(r.normal(size=L), 1400) * np.hanning(L) * r.uniform(.3, 1.2))[:max(0, len(arc) - t)]
save("arc", [cut(street(mix(sat(norm(arc) * 2, 2) * np.exp(-T(.42) * 5), .5 * norm(np.sign(np.sin(2 * np.pi * f * T(.30))) * np.exp(-T(.30) * 12) * (.5 + .5 * np.sin(2 * np.pi * 31 * T(.30)))), .5 * sweep(300, 60, .15, .5, 18)), .3, .9, 6000, i, .7), .62, .3) for i, f in enumerate((118, 132, 109))], .20)
save("incoming", cut(mix(np.sin(2 * np.pi * np.cumsum(np.interp(T(1.5), [0, 1.5], [1500, 420])) / SR) * np.interp(T(1.5), [0, .3, 1.35, 1.5], [0, .25, 1, 0]) * .35, bp(R.normal(size=int(1.5 * SR)), 400, 2600) * np.interp(T(1.5), [0, 1.35, 1.5], [0, 1, 0]) ** 2 * .35), 1.5, .1), .18)
save("buy", mix(norm(trim(raw("w_lock_open1"))) * .9, at(.8 * norm(trim(raw("bolt_r"))), .10), at(.25 * np.sin(2 * np.pi * 990 * T(.3)) * np.exp(-T(.3) * 11), .16), at(.22 * np.sin(2 * np.pi * 1320 * T(.35)) * np.exp(-T(.35) * 9), .23)), .17)
save("pickup", [mix(norm(trim(raw(a))) * .9, at(.6 * norm(trim(raw(b))), .09)) for a, b in (("magin_l", "shell1"), ("magin_s", "magin_p"))], .15); save("deploy", mix(norm(trim(raw("w_metal_slam1"))), at(.7 * norm(trim(raw("cycle1"))), .15), at(.6 * norm(trim(raw("bolt_l"))), .75)), .20)
# ------------------------------------------------------------------------------------------------ missions
def bell(f, d, r=5, parts=((1, 1), (2.01, .5), (2.99, .28), (4.2, .14))): t = T(d); return sum(g * np.sin(2 * np.pi * f * k * t) * np.exp(-t * r * (.7 + .3 * k)) for k, g in parts) * np.minimum(1, t / .002)
gl = [at(norm(trim(pitch(raw(f"slime{a}"), k))) * g, t) for a, k, g, t in ((9, .55, 1, .1), (10, .5, .8, .9), (15, .6, .9, 1.7), (16, .5, 1, 2.5), (4, .5, .7, 3.2), (3, .45, .8, 3.7))]; hb = mix(*[at(sweep(62, 38, .32, .5, 9), t) for t in (0, .30, 1.6, 1.9, 3.2, 3.5)])
save("hive", loop(mix(np.zeros(int(5.2 * SR)), *gl, .55 * at(norm(pitch(raw("c1burble1"), .5)), 1.2), .9 * hb, .16 * norm(lp(R.normal(size=int(5.2 * SR)), 420)))[:int(5.2 * SR)], .4), .16, loop=True)
save("hive_die", cut(street(sat(mix(norm(shape(mix(hitat(raw("splat1")), hitat(raw("splat5")), .8 * hitat(raw("splash4")), .6 * at(hitat(raw("splat2")), .16), .5 * at(hitat(raw("splash7")), .33)), [(0, 0), (60, 0), (200, -4), (500, -10), (1000, -20), (1500, -40)])), .55 * at(norm(trim(pitch(raw("wildA"), .62))), .05), .9 * sweep(95, 28, .6, .5, 6), .7 * chest(180, .12, 6)), 1.7), .4, 1.3, 2600, 41, 1.6), 3.0, 1.2), .32)
mo = raw("machine8")[:int(4.4 * SR)]; mo2 = np.tile(raw("machine6"), 2)[:len(mo)]; save("mule", loop(mix(.8 * norm(lp(mo, 1800)), .5 * norm(lp(pitch(mo2, .8), 900))[:len(mo)], .10 * norm(np.tile(raw("machine4"), 8)[:len(mo)])), .35), .15, loop=True, sr=22050)
def horn(d): t = T(d); return np.tanh(2.2 * sum(np.sin(2 * np.pi * f * t + i) for i, f in enumerate((233, 294, 349.5)))) * np.minimum(1, t / .02) * np.minimum(1, (d - t) / .06)
save("horn", cut(street(mix(horn(.22), at(horn(.62), .34)), .4, 1.3, 2200, 44, 1.4), 1.9, .7), .20)
save("cell", mix(norm(trim(raw("magin_l"))), at(.35 * bell(660, .5, 8), .05), at(.28 * bell(990, .5, 8), .12)), .15); hum = T(1.5); hum = np.tanh(3 * np.sin(2 * np.pi * np.cumsum(np.interp(hum, [0, 1.2, 1.5], [55, 190, 200])) / SR)) * np.interp(hum, [0, 1.1, 1.5], [.15, 1, 0])
save("cell_in", cut(street(mix(1.0 * norm(trim(raw("w_metal_slam1"))), at(.8 * norm(trim(raw("bolt_l"))), .16), at(.40 * lp(hum, 2400), .15), at(.8 * norm(hp(arc, 900))[:int(.4 * SR)], 1.45), at(1.0 * sweep(140, 34, .7, .5, 5), 1.45)), .35, 1.1, 3200, 45, 1.0), 2.6, .8), .30)
z = np.random.default_rng(8); zap = mix(*[at(norm(arc) * z.uniform(.3, 1) * np.exp(-t * 1.5), t) for t in np.sort(z.uniform(0, 1.7, 13))], 1.2 * sweep(210, 30, 1.3, .5, 3), .30 * np.sign(np.sin(2 * np.pi * 60 * T(1.9))) * np.exp(-T(1.9) * 2.4)); save("tesla", forward(cut(street(sat(norm(zap), 2.4), .5, 1.5, 4200, 46, 1.7), 3.6, 1.6), 1.2), .38)
save("beep", .5 * np.tanh(2 * np.sin(2 * np.pi * 1760 * T(.09))) * np.minimum(1, T(.09) / .003) * np.minimum(1, (.09 - T(.09)) / .02), .13)
save("crate_land", cut(street(mix(1.0 * hitat(pitch(raw("w_metal_slam1"), .7)), .8 * hitat(raw("punch35")), .5 * at(hitat(raw("b_falling4")), .05), .8 * sweep(80, 32, .35, .5, 9)), .35, 1.1, 2200, 47, 1.0), 1.5, .6), .27); save("crate_open", mix(norm(trim(raw("w_lock_open1"))), at(.9 * norm(trim(pitch(raw("w_metal_sheet3"), .7))), .16), at(.35 * bell(784, .8, 5), .20), at(.32 * bell(1175, .9, 5), .29)), .18)
def chord(fs, d, r): return sum(np.tanh(1.6 * np.sin(2 * np.pi * f * T(d) + 2 * np.sin(2 * np.pi * f * 1.003 * T(d)) * np.exp(-T(d) * 7))) for f in fs) * np.exp(-T(d) * r) * np.minimum(1, T(d) / .004)
save("power", cut(street(mix(.8 * sweep(60, 200, .30, 1.6, 0) * np.interp(T(.30), [0, .28, .30], [.1, 1, .8]), at(.42 * chord((220, 330, 440, 660), 1.4, 2.6), .28), at(.9 * sweep(120, 38, .5, .5, 7), .28), at(.35 * bell(1320, 1.1, 4), .30)), .4, 1.3, 5000, 48, 1.4), 2.4, .9), .25)
save("power_end", cut(mix(.5 * sweep(620, 160, .5, .8, 3), .3 * bell(330, .6, 6)), .65, .3), .13); save("job", mix(at(.6 * norm(trim(raw("w_keys3"))), 0), .55 * bell(1046, .9, 5), at(.6 * bell(1568, 1.1, 4.5), .11)), .17)
save("elite", forward(huge("beast5", .66, "c2roar4", .5, 3.4, 49, .55), 1.3), .36); save("gate_shut", forward(cut(street(mix(1.1 * hitat(pitch(raw("s_metal8"), .55)), .8 * hitat(pitch(raw("w_metal_slam1"), .5)), 1.0 * sweep(70, 26, .7, .5, 5), at(.5 * hitat(pitch(raw("s_metal12"), .6)), .22)), .5, 1.6, 1900, 50, 1.8), 3.0, 1.3), 1.4), .36)
save("looter", [cut(street(norm(trim(pitch(raw(f"zyell{n}"), k))), .2, .9, 5200, n, .8), 1.4, .4) for n, k in ((3, 1.35), (6, 1.30), (9, 1.4))], .18)
save("flare", cut(street(mix(.8 * norm(cut(pitch(raw("sg_n1"), 1.4), .2, .1)), at(.5 * bp(R.normal(size=int(1.3 * SR)), 900, 5200) * np.interp(T(1.3), [0, .05, .4, 1.3], [0, 1, .5, 0]), .02)), .4, 1.2, 4000, 52, 1.0), 1.8, .8), .18)

# ------------------------------------------------------------------------------------------------ the newer enemies
def layer(*q):
    """[(name, pitch, level, delay) ...] on top of each other"""
    return mix(*[at(norm(trim(pitch(raw(n), k))) * g, t) for n, k, g, t in q])
breath = bp(R.normal(size=int(.40 * SR)), 900, 5200) * np.interp(T(.40), [0, .30, .36, .40], [0, 1, .3, 0]) ** 1.6
save("scream", [forward(cut(street(sat(mix(.10 * breath, at(shape(squash(layer((a, .92, 1, 0), (b, .70, .8, .03), (a, 1.27, .55, .05), (b, .56, .5, .42), (a, .80, .8, .50)), .3, 3.5), [(0, -10), (90, 0), (700, 0), (1150, -4), (1500, -18), (1750, -40)], 14, .02), .32)), 1.9), .55, 1.7, 5200, i + 60, 2.0), 3.1, 1.2), .8) for i, (a, b) in enumerate((("c1scream1", "c1scream2"), ("c1scream2", "c1scream1")))], .34)
save("scream_idle", [cut(street(squash(norm(trim(pitch(raw(n), k))), .3, 2.5), .35, 1.1, 5200, i + 62, 1.0), 1.3, .5) for i, (n, k) in enumerate((("zyell6", 1.05), ("zyell9", 1.35), ("zyell5", 1.5), ("wild1", .62)))], .15)
save("scream_die", [cut(street(shape(layer((a, k, 1, 0), (b, .8, .7, .10)), [(0, 0), (300, 0), (700, -8), (1100, -30)], 14, .02), .4, 1.2, 4600, i + 66, 1.2), 1.7, .6) for i, (a, b, k) in enumerate((("c1scream1", "zdie2", .74), ("c1scream2", "zdie4", .82)))], .22)
ru = raw("rumble"); hu = raw("hum"); grit2 = crackles(5.4, 70, ["b_rock_falling1", "b_rock_falling5", "b_rock_falling6", "b_rock_falling8", "gravel4", "gravel10"], .5, 1.1, 71)
save("rumble", loop(forward(mix(1.0 * norm(ru[int(1.0 * SR):int(6.6 * SR)]), .55 * lp(norm(grit2), 2600)[:int(5.6 * SR)]), .9, 2.6), .7), .18, loop=True, sr=22050)
save("quake", cut(street(sat(mix(1.0 * norm(shape(pitch(ru[int(4.4 * SR):int(8.6 * SR)], 1.25), [(0, -14), (250, 0), (1300, -1), (2100, -9), (3000, -30)], 14, .03)), .7 * lp(norm(crackles(2.2, 34, ["b_rock_breaking2", "b_rock_falling1", "b_rock_falling3", "b_rock_falling9", "b_falling4"], .5, .95, 72)), 3200), .6 * sweep(70, 26, 1.0, .5, 3)), 2.0), .4, 1.3, 1700, 73, 1.6), 3.3, 1.4), .27)
save("burst_up", [forward(cut(street(sat(mix(norm(shape(mix(1.1 * hitat(pitch(raw(a), .7)), .9 * hitat(pitch(raw(b), .8)), .8 * hitat(pitch(raw("boomer1"), .8)), .6 * at(hitat(raw("b_rock_falling1")), .16), .5 * at(hitat(raw("b_falling4")), .42), .5 * at(hitat(raw("b_rock_falling9")), .70)), [(0, 0), (60, 0), (200, -4), (500, -10), (1100, -20), (1700, -40)], 18, .012)), .9 * chest(170, .13, 6), .9 * sweep(90, 28, .5, .5, 7)), 1.8), .4, 1.3, 2300, i + 74, 1.5), 2.5, 1.0), .9) for i, (a, b) in enumerate((("b_rock_breaking2", "chunky"), ("b_rock_breaking3", "mechboom")))], .33)
save("dig", [cut(street(shape(lp(mix(norm(pitch(raw(f"gravel{a}"), .6)), .9 * at(norm(pitch(raw(f"gravel{b}"), .55)), .16), .8 * at(norm(pitch(raw(f"gravel{c}"), .62)), .33), .6 * norm(pitch(raw("b_rock_falling5"), .7))), 3400), [(0, -6), (120, 0), (520, -2), (900, -14), (1200, -36)], 14, .02), .25, .9, 2200, a + 76, .8), 1.4, .5) for a, b, c in ((4, 8, 10), (12, 14, 18))], .19)
save("bur_idle", [huge("bear1", .62, "c2monster17", .62, 2.0, 80, .3), huge("bear2", .58, "c1burble2", .6, 2.2, 81, .3), huge("suck2", .7, "bear1", .5, 2.2, 82, .3)], .17)
save("bur_attack", [huge("bear2", .78, "c2attack4", .62, 1.5, 83, .28), huge("bear1", .82, "c2monster12", .62, 1.5, 84, .28), huge("c1roar3", .62, "bear2", .7, 1.5, 85, .28)], .23)
save("bur_death", [huge("dying", .72, "bear2", .55, 2.3, 86, .32), huge("c2die2", .5, "bear1", .5, 2.2, 87, .32)], .21)
hb1 = bp(raw("bighorn1"), 60, 5000)
save("harbinger_roar", forward(cut(street(shape(squash(sat(mix(.75 * norm(trim(pitch(hb1, .62)))[:int(3.4 * SR)], .9 * norm(trim(pitch(raw("beast3"), .66))), .8 * at(norm(trim(pitch(raw("bear2"), .42))), .10), .8 * at(norm(trim(pitch(raw("wildA"), .72))), .30), .6 * at(norm(trim(pitch(raw("c1scream2"), .42))), .22), .7 * lp(norm(trim(pitch(raw("beast3"), .33))), 170)), 2.4), .3, 3.5)[:int(4.2 * SR)], [(0, -14), (140, -3), (420, 0), (1700, -1), (2400, -5), (3200, -14), (4200, -40)], 12, .03), .6, 2.2, 2300, 88, 2.6), 5.4, 1.8), 1.2), .38)
save("harbinger_call", [cut(street(shape(squash(mix(norm(trim(pitch(raw("wildA"), k))), .6 * norm(trim(pitch(raw("c1scream1"), k * .52))), .4 * norm(trim(pitch(hb1, k * 1.1)))[:int(1.6 * SR)]), .3, 3), [(0, -10), (120, 0), (900, -2), (1600, -12), (2300, -36)], 12, .03), .9, 2.4, 2600, i + 89, 2.4), 3.6, 1.5) for i, k in enumerate((.86, .74))], .22)
save("harbinger_hurt", [cut(street(squash(sat(mix(norm(trim(pitch(raw("c2roar4"), k))), .8 * norm(trim(pitch(raw("c1scream2"), k * .72))), .6 * norm(trim(pitch(raw("beast2"), k)))[:int(1.5 * SR)]), 2.2), .3, 3), .5, 1.8, 2600, i + 91, 1.8), 2.4, .9) for i, k in enumerate((.70, .82))], .28)
bm = raw("beam"); save("harbinger_charge", cut(street(mix(1.0 * norm(shape(bm[:int(2.0 * SR)], [(0, -22), (900, -10), (1900, 0), (2000, -3)], 30, .03)), .35 * norm(shape(pitch(raw("morph"), .72)[:int(2.0 * SR)], [(0, -30), (1800, 0), (2000, 0)], 30, .03))), .3, 1.4, 4200, 93, 1.4), 2.7, .7), .22)
bs = bm[int(1.96 * SR):int(3.3 * SR)]; save("harbinger_beam", forward(cut(street(sat(mix(1.0 * norm(shape(mix(bs, at(.8 * bs[int(.12 * SR):], .55), at(.7 * bs[int(.12 * SR):], 1.15)), [(0, 0), (1500, -1), (2100, -6), (2700, -26)], 14, .03)), .7 * norm(shape(raw("launch")[int(.3 * SR):int(3.0 * SR)], [(0, 0), (1700, -2), (2600, -22)], 14, .03)), .8 * sweep(110, 40, 1.4, .6, 2)), 1.9), .5, 1.8, 3200, 94, 1.8), 3.6, 1.3), .8), .32)
save("wings", [cut(mix(1.0 * norm(pitch(raw(f"flap{i}"), k)), .5 * lp(norm(pitch(raw(f"swosh{n}"), .45)), 1800)), .95, .4) for i, k, n in ((1, .62, 5), (2, .56, 13), (3, .67, 20))], .16)

# ------------------------------------------------------------------------------------------------ the truck
def tile(x, n, over=.012):
    """A short loop, several times over"""
    m = int(over * SR); o = x.copy()
    for _ in range(n - 1): y = x.copy(); y[:m] *= np.sqrt(np.linspace(0, 1, m)); o[-m:] *= np.sqrt(np.linspace(1, 0, m)); o = np.concatenate([o[:-m], np.zeros(len(y) - m)]) if False else np.concatenate([o[:-m], o[-m:] + y[:m], y[m:]])
    return o
eng = tile(raw("race1"), 5); tex = pitch(raw("carloop2"), 1.0)[:len(eng)]; eng = eng[:len(tex)]
wob = 1 + .10 * lp(R.normal(size=len(eng)), 9) / lp(R.normal(size=len(eng)), 9).std()
save("truck_engine", loop(forward(mix(1.0 * norm(eng) * wob, .32 * norm(bp(tex, 300, 5200)), .25 * norm(lp(tile(raw("mecha"), 3)[:len(eng)], 900))), 1.0, 2.6), .35), .20, loop=True)
st = raw("carstart"); save("truck_start", cut(street(mix(.7 * norm(raw("starter")[:int(.95 * SR)]) * np.interp(T(.95), [0, .8, .95], [1, 1, 0]), at(1.0 * norm(pitch(st, .80)), .55), at(.9 * shape(norm(tile(raw("race2"), 4))[:int(2.0 * SR)], [(0, -20), (160, 0), (500, -3), (1300, -9), (2000, -30)], 18, .02), .80)), .25, 1.0, 2600, 95, .9), 3.1, 1.0), .24)
save("truck_door", mix(1.0 * norm(trim(raw("caropen"))), at(1.0 * hitat(raw("cardoor")), .34), at(.35 * norm(trim(raw("rattle1"))), .37)), .18)
hn = bighorn = raw("bighorn1"); hn = shape(norm(hp(mix(pitch(hn, .74)[:int(.95 * SR)], .8 * pitch(hn, .93)[:int(.95 * SR)]), 90)), [(0, -8), (40, 0), (820, 0), (950, -26)], 12, .02); save("truck_horn", forward(cut(street(sat(hn, 2.0), .5, 1.6, 2600, 96, 1.6), 2.0, .8), 1.0), .30)
save("skid", [cut(shape(hp(mix(norm(pitch(raw(a), k)), .5 * bp(R.normal(size=int(.9 * SR)), 900, 2600)), 500)[:int(.9 * SR)], [(0, -8), (60, 0), (450, -4), (900, -30)], 12, .02), .9, .4) for a, k in (("scrape3", 1.25), ("scrape1", 1.4))], .13)
save("runover", [cut(sat(mix(norm(shape(mix(hitat(raw(f"punch{p}")), .9 * hitat(raw(b)), .8 * hitat(pitch(raw(q), .85)), .45 * hitat(pitch(raw("b_metal_hit3"), .6))[:int(.3 * SR)]), SNAP)), .7 * chest(150, .09, 8), .7 * sweep(110, 38, .22, .5, 13)), 1.7), .55, .28) for p, b, q in ((19, "wet1", "splat1"), (21, "deep2", "splat2"), (35, "wet6", "splat5"), (37, "deep7", "splat4"))], .27)
save("nitro", cut(street(mix(1.0 * norm(shape(raw("launch")[:int(2.2 * SR)], [(0, -6), (60, 0), (900, -4), (1700, -14), (2200, -36)], 16, .02)), .5 * norm(shape(pitch(raw("caracc"), 1.15)[:int(2.2 * SR)], [(0, -10), (300, 0), (1400, -6), (2200, -34)], 16, .02)), .6 * sweep(150, 45, .5, .5, 6)), .3, 1.0, 3800, 97, 1.0), 2.5, .9), .27)
save("crash", [cut(street(sat(mix(norm(shape(mix(1.1 * hitat(raw("smash")), .8 * hitat(pitch(raw(a), .75)), .7 * hitat(pitch(raw(c), .8)), .5 * at(hitat(raw(g)), .06), .4 * at(hitat(raw(d)), .24)), [(0, 0), (40, 0), (130, -4), (320, -10), (700, -20), (1200, -42)], 18, .010)), .8 * chest(170, .10, 7), .7 * sweep(105, 36, .28, .5, 10)), 1.7), .3, 1.0, 3400, i + 98, .9), 1.5, .6) for i, (a, c, g, d) in enumerate((("w_metal_slam1", "clang3", "b_glass_breaking6", "drop1"), ("s_metal8", "clang5", "b_glass_breaking4", "drop3"), ("b_metal_hit2", "clang2", "b_glass_falling4", "clatter")))], .30)

# ------------------------------------------------------------------------------------------------ Rusty: a dog's voice out of a small steel chest
_chest = trim(raw("clang6"))[int(.03 * SR):int(.13 * SR)]; _chest = _chest * np.exp(-np.arange(len(_chest)) / SR * 38); _chest = _chest / np.sqrt((_chest ** 2).sum())
def tin(x, wet=.30): x = norm(x); return mix(x, wet * norm(fftconvolve(x, _chest)))
save("dog_bark", [cut(street(squash(tin(mix(norm(trim(pitch(raw(a), .62))), .8 * norm(trim(pitch(raw(b), .84))))), .3, 2.5), .25, .9, 4200, i, .8), .8, .35) for i, (a, b) in enumerate((("d_bark1", "d_woof1"), ("d_bark2", "d_woof2"), ("d_bark3", "d_woof3"), ("d_bark4", "d_woof4")))], .20)
save("dog_growl", [cut(tin(squash(sat(mix(*[at(norm(trim(pitch(raw(n), k))) * g, t) for n, k, g, t in q]), 1.6), .3, 3), .25), 1.3, .4) for q in ((("d_growl", .72, 1, 0), ("d_grumble", .70, .9, .45)), (("d_grumble", .78, 1, 0), ("d_growl", .66, .9, .5)))], .17)
save("dog_attack", [cut(street(tin(squash(sat(mix(norm(trim(pitch(raw("d_snarl"), k))), .7 * at(norm(trim(pitch(raw(b), .66))), .28)), 1.9), .3, 3)), .2, .8, 4600, i, .7), .95, .35) for i, (k, b) in enumerate(((.84, "d_bark2"), (.76, "d_bark3"), (.92, "d_bark5")))], .21)
save("dog_bite", [cut(shape(mix(.9 * hitat(raw("clank1"))[:int(.2 * SR)], 1.0 * hitat(raw(a)), .8 * hitat(raw(b)), .4 * hitat(raw("lightclunk1"))), SNAP), .40, .2) for a, b in (("wet9", "splat4"), ("deep6", "splat7"), ("wet5", "splat8"))], .20)
save("dog_happy", [cut(tin(mix(*[at(norm(trim(pitch(raw(n), k))) * g, t) for n, k, g, t in q]), .25), 1.0, .3) for q in ((("d_yelp1", .84, .8, 0), ("d_woof2", .95, 1, .32)), (("d_yelp3", .80, 1, 0), ("d_yelp3", .92, .8, .26)), (("d_yelp2", .86, 1, 0),))], .16)
save("dog_hurt", [cut(tin(norm(trim(pitch(raw(n), k))), .3), 1.2, .4) for n, k in (("d_yelp4", .92), ("d_whine3", .80), ("d_yelp2", 1.05))], .17)
save("dog_step", [cut(mix(.8 * lp(hitat(raw(a))[:int(.10 * SR)], 5200), .5 * hitat(raw(f"softstep{1 + i % 2}"))[:int(.1 * SR)]), .11, .06) for i, a in enumerate(("lightclunk1", "wclink1", "wclink2", "b_metal_hit5"))], .06)

# ------------------------------------------------------------------------------------------------ building, finding, winning
def blows(n, most=4):
    """The single strokes in a recording of somebody hammering"""
    x = norm(raw(n)); e = lp(np.abs(x), 40); o = []; i = 0
    while i < len(x) and len(o) < most:
        if e[i] > .22 * e.max(): j = max(0, i - int(.012 * SR)); o.append(x[j:j + int(.30 * SR)]); i += int(.24 * SR)
        else: i += 64
    return o
hm = [b for n in ("ham1", "ham3", "ham5", "ham7") for b in blows(n, 2)]
save("hammer", [cut(street(hitat(b), .3, .9, 4200, i, .8), .7, .35) for i, b in enumerate(hm[:6])], .14)
save("build", cut(street(mix(*[at(.9 * hitat(b), t) for b, t in zip(hm * 2, (.05, .42, .80, 1.55, 1.95, 2.30, 2.62))], .5 * at(norm(raw("drillshort1")), 1.05), .45 * at(norm(raw("ratchet2"))[:int(1.0 * SR)], 2.0), at(1.0 * hitat(pitch(raw("w_metal_slam1"), .7)), 3.05), at(.6 * hitat(raw("tools")), 3.12), at(.7 * sweep(80, 34, .4, .5, 8), 3.05)), .3, 1.1, 3000, 99, 1.0), 4.4, .9), .21)
save("power_down", cut(street(mix(.8 * norm(shape(pitch(raw("morph"), .6)[::-1][:int(2.4 * SR)], [(0, 0), (700, -3), (1700, -12), (2400, -36)], 14, .03)), .9 * sweep(190, 24, 1.8, 1.2, 1.2), .5 * hitat(pitch(raw("w_metal_slam1"), .6))), .4, 1.4, 2600, 100, 1.4), 3.2, 1.2), .24)
save("loot_drop", cut(street(mix(.45 * norm(shape(pitch(raw("whooshes"), 2.2)[:int(.7 * SR)], [(0, -10), (120, 0), (420, -10), (700, -34)], 14, .02)), at(.8 * norm(trim(pitch(raw("ding2"), .84)))[:int(1.1 * SR)], .10), at(.35 * norm(trim(pitch(raw("ding1"), 1.25)))[:int(.9 * SR)], .20)), .3, 1.1, 6000, 101, 1.0), 1.7, .7), .17)
def steel(*q): return mix(*[at(norm(trim(pitch(raw(n), k)))[:int(d * SR)] * g, t) for n, k, g, t, d in q])
gun_in = mix(.9 * norm(trim(raw("magin_r"))), at(.8 * norm(trim(raw("bolt_r"))), .22))
save("loot_1", cut(mix(gun_in, at(steel(("ding3", 1.26, .5, 0, 1.0)), .20)), 1.2, .5), .17); save("loot_2", cut(mix(gun_in, at(steel(("ding2", .9, .55, 0, 1.2), ("ding3", 1.68, .4, .10, 1.0)), .20)), 1.5, .6), .18)
save("loot_3", cut(street(mix(gun_in, at(steel(("ding2", .84, .6, 0, 1.3), ("ding1", 1.0, .5, .11, 1.3), ("ding2", 1.26, .45, .22, 1.3)), .20), at(.6 * sweep(120, 45, .4, .5, 7), .20)), .25, 1.2, 6000, 102, 1.2), 2.0, .8), .20)
save("loot_4", cut(street(mix(gun_in, at(steel(("ding4", .84, .8, 0, 2.0), ("ding2", .84, .6, .02, 1.4), ("ding1", 1.0, .5, .13, 1.4), ("ding2", 1.26, .5, .26, 1.4), ("ding2", 1.68, .45, .40, 1.4)), .20), at(.9 * sweep(95, 34, .8, .5, 4), .20), at(.35 * norm(shape(pitch(raw("morph"), 1.1), [(0, -20), (600, 0), (1500, -14), (2600, -40)], 14, .03)), .10)), .4, 1.6, 6500, 103, 1.8), 3.2, 1.3), .24)
save("coin", [cut(hp(mix(.9 * hitat(pitch(raw(a), k))[:int(.4 * SR)], .5 * at(hitat(pitch(raw(b), k * 1.1))[:int(.35 * SR)], .05)), 900), .45, .25) for a, b, k in (("jingle2", "wclink1", 1.25), ("jingle4", "wclink3", 1.35), ("jingle3", "wclink2", 1.2), ("jingle5", "wping", 1.3))], .11)
def zing(n, a, b, d): x = norm(trim(raw(n))); t = np.arange(int(d * SR)); k = np.interp(t / SR, [0, d], [a, b]); q = np.cumsum(k); return np.interp(q, np.arange(len(x)), x) * np.exp(-t / SR * 7) * (q < len(x) - 2)
save("ricochet", [cut(street(hp(zing(n, a, b, .5), 700), .25, .9, 6500, i, .8), .7, .35) for i, (n, a, b) in enumerate((("clang2", 3.0, 1.7), ("clang3", 3.4, 1.6), ("clang4", 2.6, 1.5), ("wping2", 2.4, 1.4)))], .12)
save("ice", [cut(shape(mix(hitat(raw(a)), .6 * hitat(pitch(raw("s_glass4"), k))[:int(.3 * SR)]), [(0, 0), (30, 0), (110, -7), (300, -18), (520, -40)]), .55, .3) for a, k in (("ice5", 1.1), ("ice33", 1.3), ("ice4", .95))], .15)
wh = raw("whooshes"); save("whoosh", [cut(mix(1.0 * norm(shape(pitch(wh, k)[int(a * SR):int((a + .8) * SR)], [(0, -16), (180, 0), (380, -5), (800, -34)], 16, .02)), .4 * lp(norm(pitch(raw(f"swosh{n}"), .5)), 2600)), .8, .35) for k, a, n in ((1.5, .3, 24), (1.7, 1.1, 26), (1.4, 2.0, 33))], .17)
save("hole", forward(cut(street(sat(mix(.9 * norm(shape(pitch(ru[int(2 * SR):int(6 * SR)], 1.4), [(0, -20), (300, -2), (2300, 0), (2600, -14), (2800, -40)], 16, .03)), .6 * norm(shape(pitch(wh, .7)[::-1][:int(2.8 * SR)], [(0, -24), (400, -6), (2300, 0), (2500, -20), (2800, -40)], 20, .03)), .5 * np.sin(2 * np.pi * np.cumsum(np.interp(T(2.7), [0, .3, 2.5, 2.7], [150, 70, 38, 34])) / SR) * np.interp(T(2.7), [0, .3, 2.5, 2.7], [0, 1, 1, 0])), 2.0), .4, 1.6, 2600, 104, 1.6), 3.6, 1.0), 1.0), .26)
# A medal: a struck bell of steel, richer the rarer it is
save("medal_0", cut(steel(("wping", 1.0, .8, 0, .5), ("ding3", 1.5, .45, .012, .8), ("clang7", 2.4, .25, 0, .5)), .9, .4), .15)
save("medal_1", cut(steel(("clang7", 2.0, .45, 0, .7), ("ding3", 1.68, .6, .01, 1.0), ("wping", 1.2, .5, 0, .5)), 1.1, .5), .16)
save("medal_2", cut(street(steel(("clang7", 1.7, .5, 0, .8), ("ding2", 1.0, .8, .008, 1.3), ("ding1", 1.5, .4, .07, 1.0)), .18, 1.0, 7000, 105, .9), 1.5, .7), .18)
save("medal_3", cut(street(mix(steel(("clang7", 1.35, .6, 0, 1.0), ("ding2", .84, .9, .006, 1.4), ("ding1", 1.26, .5, .06, 1.2), ("ding2", 1.68, .4, .13, 1.0)), .6 * sweep(130, 45, .35, .5, 9)), .25, 1.2, 6500, 106, 1.1), 1.9, .8), .20)
save("medal_4", cut(street(mix(steel(("clang9", 1.3, .7, 0, 1.2), ("ding4", 1.0, .8, .004, 1.8), ("ding2", .84, .7, .05, 1.4), ("ding2", 1.26, .5, .12, 1.4), ("ding2", 1.68, .5, .20, 1.4)), .9 * sweep(110, 34, .6, .5, 5)), .35, 1.5, 6500, 107, 1.5), 2.6, 1.1), .23)
save("trophy", cut(street(mix(steel(("ding4", .84, .9, 0, 2.2), ("ding2", .84, .6, .02, 1.4), ("ding1", 1.06, .5, .16, 1.4), ("ding2", 1.26, .5, .32, 1.4), ("ding2", 1.68, .5, .50, 1.4)), at(.42 * norm(shape(raw("cheers"), [(0, -20), (300, -2), (1200, 0), (2000, -24)], 14, .03)), .35), .8 * sweep(100, 36, .6, .5, 5)), .3, 1.3, 6000, 108, 1.4), 3.4, 1.3), .23)

# ------------------------------------------------------------------------------------------------ the machine
sm = raw("shipwall"); sr2 = raw("shipram"); la = raw("launch"); ro = raw("rocket")
save("s9_fall", forward(cut(mix(1.0 * norm(shape(la[int(.2 * SR):int(1.9 * SR)], [(0, -30), (700, -14), (1300, -3), (1550, 0), (1700, -8)], 24, .02)), .7 * norm(shape(ro[:int(1.7 * SR)], [(0, -26), (1500, 0), (1700, -6)], 24, .02)), .22 * np.sin(2 * np.pi * np.cumsum(np.interp(T(1.7), [0, 1.6, 1.7], [1350, 520, 480])) / SR) * np.interp(T(1.7), [0, .4, 1.5, 1.7], [0, .15, 1, 0])), 1.7, .12), .8), .28)
save("s9_land", forward(cut(sat(mix(1.0 * norm(boom("sn_n3", "mechboom", DEB[0] + DEB[1] + DEB[2], 58, 4.8, 109, .50, 2.2, [(0, 0), (90, 0), (300, -2), (700, -6), (1400, -13), (2400, -22), (3600, -34), (4800, -50)])), .9 * hitat(pitch(raw("clang10"), .62))[:int(1.8 * SR)], .8 * hitat(pitch(raw("stomp"), .5)), .6 * at(hitat(pitch(raw("clang8"), .5)), .05)[:int(2.4 * SR)], .5 * at(norm(shape(pitch(sr2, .8)[:int(3 * SR)], [(0, -6), (500, 0), (1800, -10), (3000, -36)], 14, .03)), .35), 1.0 * sweep(64, 22, 1.4, .5, 3)), 2.2), 4.8, 1.8), 1.3), .42)
save("s9_step", [forward(cut(street(sat(mix(1.0 * hitat(pitch(raw("stomp"), k)), .55 * hitat(pitch(raw(c), .55))[:int(.8 * SR)], .5 * hitat(pitch(raw("b_rock_hit1"), .6)), .30 * at(norm(trim(pitch(raw(v), .55)))[:int(.35 * SR)], .10), .9 * sweep(78, 26, .5, .5, 6)), 2.0), .3, 1.1, 1700, i + 110, 1.0), 1.2, .5), 1.0) for i, (k, c, v) in enumerate(((.62, "clang10", "servo1"), (.57, "clang11", "servo2"), (.66, "clang8", "servo3"), (.60, "clang9", "servo1")))], .30)
mv = raw("morph"); save("s9_servo", [cut(mix(.9 * norm(shape(pitch(mv, k)[int(a * SR):int((a + 1.0) * SR)], [(0, -12), (90, 0), (600, -3), (1000, -30)], 14, .02)), .5 * lp(norm(pitch(raw(v), .5)), 5200)[:int(.9 * SR)], .4 * at(hitat(raw("carhood")), .72)), 1.3, .4) for k, a, v in ((.80, .3, "servo1"), (.92, .8, "servo2"), (.70, 1.3, "servo1"))], .19)
save("s9_hatch", cut(mix(.8 * norm(shape(pitch(mv, .62)[:int(.9 * SR)], [(0, -10), (100, 0), (700, -4), (900, -24)], 14, .02)), at(1.1 * hitat(pitch(raw("carhood"), .62)), .42), at(.9 * hitat(pitch(raw("w_metal_slam1"), .55)), .43), at(.6 * norm(trim(raw("click3"))), .72), at(.7 * hitat(raw("button")), 1.05), at(.8 * sweep(85, 30, .4, .5, 8), .42)), 1.7, .5), .26)
save("s9_boot", cut(mix(*[at(.55 * norm(trim(raw(c))), t) for c, t in (("click1", .02), ("click2", .22), ("click5", .40), ("button", .58))], at(.9 * norm(shape(pitch(mv, .85)[:int(2.4 * SR)], [(0, -24), (900, -4), (1500, 0), (2400, -26)], 20, .03)), .35), at(.6 * norm(shape(pitch(hu, 1.3)[:int(2.4 * SR)], [(0, -30), (900, 0), (1700, -4), (2400, -30)], 20, .03)), .35), at(steel(("ding2", .84, .4, 0, 1.2), ("ding2", 1.26, .4, .12, 1.2)), 1.12), at(1.0 * sweep(46, 130, 1.0, 1.3, 0) * np.interp(T(1.0), [0, .7, 1.0], [.2, 1, 0]), .5)), 3.0, .9), .25)
save("s9_engine", loop(forward(mix(1.0 * norm(hu[int(3 * SR):int(7.8 * SR)]), .5 * norm(tile(raw("mecha"), 4)[:int(4.8 * SR)]), .35 * norm(lp(ru[int(2 * SR):int(6.8 * SR)], 260))), .8, 2.2), .8), .15, loop=True, sr=22050)
# Six barrels: real rifle shots, one after the other, 24 a second, over the whirr of a motor
G = np.zeros(int(2.0 * SR)); q24 = np.random.default_rng(24)
for i in range(48):
    k = i / 24 + q24.uniform(-.0022, .0022); x = hitat(pitch(raw(("ak_n1", "ak_n2", "ak_n3", "ar_n1", "ar_n2")[i % 5]), q24.uniform(.68, .76)))[:int(.13 * SR)]; x = mix(x * np.exp(-np.arange(len(x)) / SR * 22), .55 * sweep(150, 52, .07, .5, 24)) * q24.uniform(.82, 1.0); a0 = int((k % 2.0) * SR)
    for j0, part in ((a0, x[:len(G) - a0]), (0, x[len(G) - a0:])): G[j0:j0 + len(part)] += part
wr = tile(raw("motor"), 3)[:len(G)]; wr = np.pad(wr, (0, len(G) - len(wr)), "wrap") if len(wr) < len(G) else wr; tail = np.roll(lp(G, 900), int(.06 * SR)) * .35 + np.roll(lp(G, 600), int(.15 * SR)) * .25
save("s9_gun", forward(sat(mix(1.0 * norm(G) + .5 * norm(tail), .16 * norm(hp(wr, 400))), 2.2), .9, 2.6), .30, loop=True, sr=SR)
save("s9_rocket", [cut(street(mix(1.0 * norm(shape(pitch(la, k)[:int(1.3 * SR)], [(0, 0), (40, 0), (260, -6), (700, -14), (1300, -36)], 16, .02)), .8 * hitat(pitch(raw(b), .9))[:int(.6 * SR)], .5 * sweep(160, 50, .25, .5, 10)), .3, 1.1, 3800, i + 114, 1.0), 1.6, .7) for i, (k, b) in enumerate(((1.15, "boomer1"), (1.28, "boomer2"), (1.05, "boomer3")))], .24)
save("s9_lock", mix(.7 * norm(trim(raw("click4")))[:int(.12 * SR)], .30 * np.tanh(2 * np.sin(2 * np.pi * 1480 * T(.06))) * np.minimum(1, T(.06) / .003) * np.minimum(1, (.06 - T(.06)) / .02)), .12)
save("s9_jet", forward(cut(street(sat(mix(1.0 * norm(shape(la[:int(2.0 * SR)], [(0, -4), (50, 0), (800, -2), (1400, -12), (2000, -36)], 18, .02)), .9 * norm(shape(ro[int(1 * SR):int(3 * SR)], [(0, -3), (80, 0), (900, -4), (1500, -14), (2000, -36)], 18, .02)), .8 * sweep(120, 38, .8, .5, 4)), 1.8), .35, 1.2, 3000, 118, 1.2), 2.5, .9), .8), .31)
save("s9_slam", [forward(cut(sat(mix(1.0 * norm(boom("sg_n2", "mechboom", DEB[i], 66, 2.6, 119 + i, .62, 1.7)), .8 * hitat(pitch(raw(c), .6))[:int(1.2 * SR)], .7 * hitat(pitch(raw("stomp"), .5)), .9 * sweep(74, 24, .8, .5, 5)), 2.0), 2.6, 1.0), 1.0) for i, c in enumerate(("clang10", "clang9"))], .37)
al = shape(norm(hp(mix(pitch(raw("bighorn1"), 1.5)[:int(.34 * SR)], .8 * pitch(raw("bighorn1"), 1.88)[:int(.34 * SR)]), 200)), [(0, -6), (20, 0), (280, 0), (340, -30)], 12, .01); save("s9_alarm", cut(street(sat(al, 1.8), .25, 1.0, 5200, 121, .8), .8, .35), .20)
save("s9_hurt", [cut(street(sat(mix(1.0 * lp(hitat(pitch(raw(a), .7)), 2600)[:int(.7 * SR)], .8 * lp(hitat(pitch(raw(b), .62)), 2200)[:int(.6 * SR)], .7 * sweep(95, 36, .25, .5, 11)), 1.6), .2, .8, 1800, i + 122, .7), .8, .4) for i, (a, b) in enumerate((("clang8", "w_metal_slam1"), ("clang11", "s_metal8"), ("clang9", "b_metal_hit2")))], .22)
save("s9_blast", forward(cut(sat(mix(1.0 * norm(boom("sn_n3", "metalboom", DEB[1] + DEB[2] + DEB[0], 54, 6.2, 125, .46, 2.8, [(0, 0), (120, 0), (400, -1), (900, -4), (1700, -10), (2800, -17), (4200, -27), (6200, -50)])), .55 * norm(shape(pitch(raw("shipdead"), .8)[int(.3 * SR):int(5.6 * SR)], [(0, -4), (300, 0), (1500, -5), (3500, -16), (5300, -40)], 14, .04)), at(.6 * hitat(pitch(raw("clang10"), .6))[:int(1.6 * SR)], .30), at(.5 * hitat(pitch(raw("clang8"), .5))[:int(2.0 * SR)], .75), 1.0 * sweep(60, 20, 1.8, .5, 2.4)), 2.2), 6.2, 2.4), 1.4), .43)

# ------------------------------------------------------------------------------------------------ the mix
# How loud each sound should be to the player, in ear() decibels: a rifle shot is -13, a footstep -31
WANT = dict(shot=-13, lmg=-12, echo_r=-25, echo_l=-24, smg=-18, pistol=-14, shotgun=-10.5, sniper=-10, launcher=-13.5, arc=-17, turret=-15, cannon=-13, pump=-22, bolt=-22, empty=-25, shell=-25, casing=-35, hit=-21, flesh=-20, headshot=-16, kill=-18, stab=-15, slash=-23, bounce=-24,
            concrete=-21, metal=-20, window=-19, shatter=-14, freeze=-10, burst=-12, slam=-11, blast=-8.5, boom=-8, distant=-28, thunder=-19, step=-31, dirt=-31, wade=-30, jump=-29, land=-25, hurt=-18, death=-14, z_idle=-18.5, z_attack=-16.5, z_death=-17.5, r_idle=-18, r_attack=-16, brute=-14, brute_attack=-12.5,
            bloat=-18, k_idle=-21, k_attack=-18, k_death=-19, a_idle=-18, a_attack=-15, a_death=-16, d_idle=-20, plasma=-17, plasma_hit=-18, boss_roar=-10, crowd=-23, rain=-31, wind=-35, fire=-24, rotor=-15, siren=-17, far_siren=-34, far_guns=-33, far_howl=-32, incoming=-15, buy=-18, pickup=-19, deploy=-17,
            hive=-20, hive_die=-10, mule=-21, horn=-18, cell=-19, cell_in=-14, tesla=-10, beep=-22, crate_land=-13, crate_open=-17, power=-14, power_end=-21, job=-18, elite=-11, gate_shut=-13, looter=-16, flare=-20,
            streak=-14, uav=-14, overdrive=-13, levelup=-14, skill=-15, respawn=-13, relay_on=-14, relay_done=-14, relay_hurt=-20, relay_lost=-14, shield=-12, wave=-15, win=-14, lose=-15, tap=-22, deny=-21, core=-16, heal=-18, death2=-14)
WANT.update(quiet_r=-19.5, quiet_p=-20, quiet_l=-18.5, quiet_t=-17, scream=-9.5, scream_idle=-21, scream_die=-16, rumble=-20, quake=-14, burst_up=-10, dig=-19, bur_idle=-18, bur_attack=-14, bur_death=-15, harbinger_roar=-9, harbinger_call=-16, harbinger_hurt=-12, harbinger_charge=-14, harbinger_beam=-9.5, wings=-17,
            truck_engine=-19, truck_start=-16, truck_door=-20, truck_horn=-12, skid=-21, runover=-13, nitro=-12, crash=-11.5, dog_bark=-16, dog_growl=-18, dog_attack=-15, dog_bite=-17, dog_happy=-18, dog_hurt=-17, dog_step=-32, hammer=-23, build=-16, power_down=-14,
            loot_drop=-17, loot_1=-18, loot_2=-17, loot_3=-15.5, loot_4=-13, coin=-22, ricochet=-22, ice=-19, whoosh=-18, hole=-12, medal_0=-19, medal_1=-18, medal_2=-17, medal_3=-15.5, medal_4=-14, trophy=-13,
            s9_fall=-10, s9_land=-6.5, s9_step=-12, s9_servo=-18, s9_hatch=-14, s9_boot=-14, s9_engine=-22, s9_gun=-11, s9_rocket=-13, s9_lock=-22, s9_jet=-10.5, s9_slam=-8.5, s9_alarm=-14, s9_hurt=-16, s9_blast=-6)
for g in "rpslt": WANT.update({"out_" + g: -25, "in_" + g: -23, "rack_" + g: -23})
import json, re
files = sorted(f[:-4] for f in os.listdir(OUT) if f.endswith(".wav")); names = sorted({f if re.fullmatch(r"(loot|medal)_\d", f) else re.sub(r"_[2-9]$", "", f) for f in files}); bank = {}
for n in names:
    v = [f for f in files if f == n or re.fullmatch(re.escape(n) + "_[2-9]", f)]
    with wave.open(os.path.join(OUT, n + ".wav")) as w: x = np.frombuffer(w.readframes(1 << 28), "<i2") / 32768.0; sr = w.getframerate(); x = x.reshape(-1, w.getnchannels()).mean(1)
    x = resample_poly(x, SR, sr); assert n in WANT, "no level for " + n; bank[n] = [len(v), round(min(3.0, WANT[n] - ear(x)), 1)]
json.dump(bank, open(os.path.join(OUT, "bank.json"), "w"), separators=(",", ":"))
if ONLY: print(MADE)
else:
    print(len(MADE), "files, %.0f seconds" % sum(MADE.values())); print(sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT) if f.endswith(".wav")) // 1024, "KB in the folder")

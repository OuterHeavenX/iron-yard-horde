"""Cuts the pieces that make_sounds.py needs out of the big free sound libraries and keeps them in source/sounds, so the
game's sounds can be remixed without downloading gigabytes again.   python3 collect_sounds.py /folder/with/the/clones [wide: only the stereo guns]

Everything here is CC0 (public domain): github.com/buddingmonkey/FreeFirearmsSFXLibrary and github.com/zuujis-cc0/opengameart-sound-effect*"""
import os, sys, re, glob, subprocess
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "source", "sounds"); os.makedirs(OUT, exist_ok=True); D = sys.argv[1]; F = "FreeFirearmsSFXLibrary/"; P = F + "Prepared SFX/"; M = F + "Master Tracks/"; O = "opengameart-sound-effect-"
CUTS = {  # name: file, start, end (seconds)
    "ar_n1": (P + "AR-15/D_32P.wav", .68, 1.6), "ar_n2": (P + "AR-15/D_32P.wav", 5.62, 6.6), "ar_m1": (P + "AR-15/D_24P.wav", .52, 3.2), "ar_m2": (P + "AR-15/D_24P.wav", 3.89, 6.4),
    "ak_n1": (P + "AK-47/C_28P.wav", .59, 1.5), "ak_n2": (P + "AK-47/C_28P.wav", 3.23, 4.1), "ak_n3": (P + "AK-47/C_28P.wav", 6.0, 6.9), "ak_m1": (P + "AK-47/C_31P.wav", .31, 2.6), "ak_m2": (P + "AK-47/C_31P.wav", 4.38, 6.8), "ak_burst": (P + "AK-47/C_34P.wav", .70, 4.2),
    "pi_n1": (P + "1911/A_42P.wav", .92, 1.7), "pi_n2": (P + "1911/A_42P.wav", 4.98, 5.8), "pi_m1": (P + "1911/A_34P.wav", 1.52, 4.0), "pi_m2": (P + "1911/A_34P.wav", 6.63, 9.0),
    "pp_n1": (P + "PPSh/P_30P.wav", .94, 1.7), "pp_n2": (P + "PPSh/P_30P.wav", 4.36, 5.1), "pp_n3": (P + "PPSh/P_30P.wav", 8.22, 9.0), "pp_n4": (P + "PPSh/P_30P.wav", 11.40, 12.2), "sk_m1": (P + "Carl Gustav M45/G_20P.wav", .32, 2.1), "sk_m2": (P + "Carl Gustav M45/G_20P.wav", 2.23, 4.6), "sk_n1": (P + "Carl Gustav M45/G_31P.wav", 3.48, 4.2),
    "sg_n1": (P + "Nova/O_21P.wav", .41, 1.4), "sg_n2": (P + "Nova/O_21P.wav", 3.44, 4.4), "sg_n3": (P + "Mossberg/N_30P.wav", 1.67, 2.6), "sg_m1": (P + "Nova/O_17P.wav", .67, 3.4), "sg_m2": (P + "Nova/O_17P.wav", 3.68, 6.4), "sg_m3": (P + "Mossberg/N_26P.wav", 4.55, 7.6),
    "sn_n1": (P + "Mosin Nagant/M_21P.wav", 1.01, 2.0), "sn_n2": (P + "Mosin Nagant/M_21P.wav", 5.0, 6.0), "sn_n3": (P + "Mosin Nagant/M_21P.wav", 9.13, 10.1), "sn_m1": (P + "Mosin Nagant/M_26P.wav", 1.11, 5.0), "sn_m2": (P + "Mosin Nagant/M_26P.wav", 6.08, 10.0), "tk_m1": (P + "Tikka/W_24P.wav", .73, 4.4), "tk_m2": (P + "Tikka/W_24P.wav", 5.35, 9.0),
    "magout_r": (M + "AR-15/D_3.wav", 1.42, 1.72), "magin_r": (M + "AR-15/D_2.wav", 7.70, 8.22), "bolt_r": (M + "AR-15/D_13.wav", .33, .62), "bolt_r2": (M + "AR-15/D_13.wav", 1.18, 1.48), "pull_r": (M + "AR-15/D_9.wav", .32, 1.40), "dry_r": (M + "AR-15/D_16.wav", .35, .58),
    "magout_p": (M + "1911/A_3.wav", 1.12, 1.46), "magin_p": (M + "1911/A_2.wav", .80, 1.04), "magin_p2": (M + "1911/A_2.wav", 2.23, 2.44), "slide_p": (M + "1911/A_17.wav", .88, 1.10), "dry_p": (M + "1911/A_19.wav", .68, .88),
    "magout_s": (M + "PPSh/P_7.wav", .12, .70), "magin_s": (M + "PPSh/P_6.wav", .26, .66), "bolt_s": (M + "PPSh/P_8.wav", 4.58, 4.98), "magout_l": (M + "AK-47/C_11.wav", .43, .66), "magin_l": (M + "AK-47/C_10.wav", .20, .46), "pull_l": (M + "AK-47/C_12.wav", .18, 1.20), "bolt_l": (M + "AK-47/C_13.wav", .13, .36),
    "shell1": (M + "Nova/O_3.wav", 1.28, 1.98), "shell2": (M + "Nova/O_3.wav", 6.88, 7.70), "shell3": (M + "Nova/O_3.wav", 11.67, 12.32), "pump": (M + "Nova/O_6.wav", 1.00, 1.56), "cycle1": (M + "Mosin Nagant/M_14.wav", .58, 1.80), "cycle2": (M + "Mosin Nagant/M_14.wav", 3.15, 4.20), "magout_t": (M + "Tikka/W_3.wav", .88, 1.30), "magin_t": (M + "Tikka/W_2.wav", .82, 1.50), "bolt_t": (M + "Tikka/W_16.wav", .34, 1.56)}
def number(f): n = re.findall(r"\d+", re.sub(r"\.(mp3|wav|ogg|flac)", "", os.path.basename(f))); return n[-1].lstrip("0") if n else ""
def grab(prefix, n, pat, pick=None, one=False):
    """name them prefix1, prefix2 ... after the number in the file's own name; one: a single sound, just the prefix"""
    fs = sorted(glob.glob(os.path.join(D, O + str(n), pat), recursive=True)); fs = [f for f in fs if pick is None or int(number(f) or 0) in pick]; assert fs, pat
    for f in fs[:1] if one else fs: k = prefix + ("" if one else number(f)); assert k not in CUTS, (k, f, CUTS[k]); CUTS[k] = (os.path.relpath(f, D), 0, 99)
grab("zom", 12, "zombies-sound-pack/**/*.wav"); grab("zdie", 10, "zombie-skeleton-monster-voice-effects/**/zombieDeath*.wav"); grab("zyell", 10, "zombie-skeleton-monster-voice-effects/**/zombieYell*.wav")
C1, C2 = "80-cc0-creature-sfx/**/", "80-cc0-creture-sfx-2/**/"
for k in ("alien", "bug", "burble", "burp", "scream", "roar", "monster", "eat", "grunt"): grab("c1" + k, 10, C1 + k + "_*.ogg")
for k in ("alien", "attack", "bug", "die", "monster", "roar", "stomp", "slime", "grunt"): grab("c2" + k, 10, C2 + k + "_*.ogg")
CUTS.update(beast2=(O + "11/monster-or-beast-sounds/monsters_or_beasts/Monsters or Beasts/Beast Growl 2.wav", 0, 9), beast3=(O + "11/monster-or-beast-sounds/monsters_or_beasts/Monsters or Beasts/Beast Growl 3.wav", 0, 9), beast5=(O + "11/monster-or-beast-sounds/monsters_or_beasts/Monsters or Beasts/Beast Growl 5.wav", 0, 9), demon=(O + "11/monster-or-beast-sounds/monsters_or_beasts/Monsters or Beasts/Demon Growl.wav", 0, 9), dying=(O + "11/monster-or-beast-sounds/monsters_or_beasts/Monsters or Beasts/Dieing Beast.wav", 0, 9))
grab("mon2_", 11, "monster-sound-effects-2/**/*onster-*.wav"); grab("moan", 11, "ghost-monster-voice-moaning-growling/**/wav/*.wav"); grab("wild", 11, "alien-animal-sounds/**/alien *.wav"); grab("suck", 11, "alien-sounds/**/alien_sucker*.flac"); grab("snarl", 10, "monster-snarls/*attack*.ogg")
grab("splat", 12, "8-wet-squish-slurp-impacts/**/*.flac"); grab("squish", 3, "squish-sounds-effects/**/squish_0*.mp3"); grab("deep", 8, "deep-bone-crackbreak-sfx/**/*.wav"); grab("wet", 8, "fleshy-bone-breaksnap-sfx/**/*.wav"); grab("punch", 12, "37-hitspunches/**/hit*.flac", {3, 9, 10, 12, 17, 19, 21, 23, 25, 31, 35, 36, 37})
grab("ice", 11, "ice-breakingshattering/**/*.ogg"); grab("chunky", 11, "chunky-explosion/**/*.mp3", one=True); grab("farboom", 11, "explosion-somewhere-far/**/*.mp3", one=True); grab("muffled", 11, "muffled-distant-explosion/**/*.wav", one=True); grab("metalboom", 12, "tiny-naval-battle-sounds-set/**/ExplosionMetal.wav", one=True); grab("navalgun", 12, "tiny-naval-battle-sounds-set/**/GunShot.wav", one=True); grab("mechboom", 8, "mechanical-explosion/**/*.wav", one=True); grab("sp3boom", 10, "soundpack-03/**/explosion*.wav"); grab("fuzzy", 11, "metal-clang-explosions-zing/**/explosion-fuzzy1.wav", one=True); grab("fireball", 11, "fireball-1/**/*.wav", one=True)
for k in ("glass_breaking", "glass_falling", "rock_breaking", "rock_falling", "rock_hit", "metal_hit", "metal_falling", "hit", "falling"): grab("b_" + k, 10, f"75-cc0-breaking-falling-hit-sfx/**/bfh1_{k}_*.ogg")
grab("step", 8, "metal-footsteps-on-concrete/**/*.wav"); grab("gravel", 12, "42-snow-and-gravel-footsteps/**/*covered_gravel_[0-9]*.flac"); grab("wetstep", 9, "100-cc0-sfx-2/**/*footstep_wet*.ogg"); grab("softstep", 9, "100-cc0-sfx-2/**/sfx100v2_footstep_0*.ogg"); grab("thunder", 9, "100-cc0-sfx-2/**/*thunder*.ogg"); grab("bigthunder", 9, "rain-long-thunder/**/*.ogg", one=True); CUTS["bigthunder"] = (CUTS["bigthunder"][0], 0, 60)
grab("man", 12, "15-vocal-male-strainhurtpainjump-sounds/**/*.flac"); grab("swosh", 12, "swish-bamboo-stick-weapon-swhoshes/**/*.flac", {5, 11, 13, 15, 17, 20, 22, 24, 26, 33}); CUTS["rainbed"] = (O + "11/rain-loopable/" + os.path.relpath(glob.glob(os.path.join(D, O + "11/rain-loopable/**/2.ogg"), recursive=True)[0], os.path.join(D, O + "11/rain-loopable")), 0, 20)
CUTS["heli"] = (os.path.relpath(glob.glob(os.path.join(D, O + "11/helicopter-sounds/**/*.mp3"), recursive=True)[0], D), 0, 16); CUTS["sirens"] = (os.path.relpath(glob.glob(os.path.join(D, O + "11/sirens-and-alarm-noise/**/*.mp3"), recursive=True)[0], D), 0, 42); CUTS["windloop"] = (os.path.relpath(glob.glob(os.path.join(D, O + "10/wind-whoosh-loop/**/*.ogg"), recursive=True)[0], D), 0, 9); CUTS["flames"] = (os.path.relpath(glob.glob(os.path.join(D, O + "9/synthesized-fire-sound-effect/**/*.mp3"), recursive=True)[0], D), 0, 20)
for k in ("metal_sheet", "metal_slam", "metal_hit", "metal_spring", "keys", "lock_open"): grab("w_" + k, 10, f"100-cc0-metal-and-wood-sfx/**/{k}_*.ogg")
grab("s_glass", 10, "100-cc0-sfx/**/glass_*.ogg"); grab("s_metal", 10, "100-cc0-sfx/**/metal_*.ogg"); grab("slime", 10, "40-cc0-water-splash-slime-sfx/**/slime_*.ogg"); grab("splash", 10, "40-cc0-water-splash-slime-sfx/**/splash_*.ogg"); grab("noise", 10, "30-cc0-sfx-loops/**/noise_*.ogg"); grab("machine", 10, "30-cc0-sfx-loops/**/machine_*.ogg")
# Your own guns are heard from where the shooter stands: one stereo pair behind him (_b) and one microphone at his right, next to the bolt (_r),
# the same shots at the same moment. In stereo and 24 bit, because the quiet parts are turned up a lot later on. name: recording, seconds, how long
W = F + "Master Tracks/"; WIDE = {}
def wide(name, f, times, d):
    for i, t in enumerate(times): WIDE[f"{name}{i + 1}"] = (W + f, t - .06, d)
wide("w_ar_b", "AR-15/D_27.wav", (.50, 4.79, 10.16), 1.7); wide("w_ar_r", "AR-15/D_28.wav", (.45, 5.46, 10.84), .5); wide("w_ar2_b", "AR-15/D_29.wav", (.63, 5.58), 1.7); wide("w_ar2_r", "AR-15/D_30.wav", (.50, 5.44), .5); wide("w_ar_f", "AR-15/D_25.wav", (.74,), 2.0); wide("w_ar2_f", "AR-15/D_26.wav", (.41,), 2.0)
wide("w_ak_b", "AK-47/C_39.wav", (.54, 3.77, 7.27, 10.98, 14.62), 1.5); wide("w_ak_r", "AK-47/C_45.wav", (.53, 3.76, 7.26, 10.97, 14.61), .5); wide("w_ak_far", "AK-47/C_42.wav", (.73, 3.90), 2.2)
wide("w_pi_b", "1911/A_35.wav", (1.54, 5.46), 1.4); wide("w_pi_r", "1911/A_37.wav", (1.32, 5.23), .5); wide("w_pi2_b", "1911/A_36.wav", (1.24, 5.30), 1.4); wide("w_pi2_r", "1911/A_38.wav", (1.20, 5.26), .5)
wide("w_su_b", "Savage 10 .300 Blackout/T_28.wav", (.69, 3.51), .5); wide("w_su2_b", "Savage 10 .300 Blackout/T_30.wav", (.75, 3.30), .5)
wide("w_sg_b", "Nova/O_18.wav", (1.48, 21.60), 1.9); wide("w_sg2_b", "Nova/O_20.wav", (1.14, 5.21), 1.9); wide("w_mb_b", "Mossberg/N_27.wav", (1.39,), 1.9); wide("w_mb2_b", "Mossberg/N_29.wav", (1.62,), 1.9)
wide("w_mo_b", "Mosin Nagant/M_20.wav", (1.84, 10.61, 18.73), 2.4); wide("w_mo2_b", "Mosin Nagant/M_22.wav", (1.18, 8.26), 2.4); wide("w_ti_b", "Tikka/W_28.wav", (.73, 11.68), 2.4)
if len(sys.argv) < 3 or sys.argv[2] != "small":
    for k, (f, a, d) in WIDE.items():
        r = subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{a:.3f}", "-t", str(d), "-i", os.path.join(D, f), "-ac", "2", "-ar", "44100", "-sample_fmt", "s32", os.path.join(OUT, k + ".flac")], capture_output=True, text=True); assert r.returncode == 0, (k, f, r.stderr)
if len(sys.argv) > 2 and sys.argv[2] == "wide": print(len(WIDE), "stereo takes"); sys.exit()
used = {}
for k, (f, a, b) in CUTS.items():
    r = subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(a), "-t", str(b - a), "-i", os.path.join(D, f), "-ac", "1", "-ar", "44100", "-sample_fmt", "s16", os.path.join(OUT, k + ".flac")], capture_output=True, text=True); assert r.returncode == 0, (k, f, r.stderr); used.setdefault(f.split("/")[0] + "/" + f.split("/")[1], []).append(k)
# who made them
by = {}
for n in range(1, 13):
    d = os.path.join(D, O[:-1] if n == 1 else O + str(n)); t = subprocess.run(["git", "show", "HEAD:README.md"], cwd=d, capture_output=True, text=True).stdout
    for slug, title, who in re.findall(r'<a href="([a-z0-9-]+)">([^<]+)</a></b><br><sub>by ([^·<]+) ·', t): by[slug] = (title.strip(), who.strip())
with open(os.path.join(OUT, "CREDITS.md"), "w") as fh:
    fh.write("# Where the sounds come from\n\nEverything here is CC0 (public domain). Nobody asks to be named, but they deserve it.\n\n- **The Free Firearm Sound Library**, Ben Jaszczak and Still North Media: every gunshot, magazine, bolt and pump (mirror: github.com/buddingmonkey/FreeFirearmsSFXLibrary)\n"); [fh.write("- **%s**, %s: https://opengameart.org/content/%s\n" % (*by.get(s, (s.replace("-", " "), "see page")), s)) for s in sorted({k.split("/")[1] for k in used if k.startswith("open")})]
print(len(CUTS), "pieces", sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT)) // 1024, "KB"); print(open(os.path.join(OUT, "CREDITS.md")).read()[:3500])

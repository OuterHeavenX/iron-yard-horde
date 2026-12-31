"""More pieces for make_sounds.py, for the base, the truck, the dog, loot, the newer enemies and the machine.
python3 collect_more.py /folder/with/the/clones     Everything is CC0: github.com/zuujis-cc0/opengameart-sound-effect*"""
import os, sys, re, glob, subprocess
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "source", "sounds"); D = sys.argv[1]; O = "opengameart-sound-effect-"
def find(n, pat):
    f = sorted(glob.glob(os.path.join(D, (O + str(n)) if n != 1 else O[:-1], pat), recursive=True)); assert f, (n, pat); return os.path.relpath(f[0], D)
CUTS = {}
def add(name, n, pat, a=0, b=99): CUTS[name] = (find(n, pat), a, b)
W = "68-workshop-sounds/**/workshop - "
for i, (f, a, b) in enumerate((("Dog Bark.wav", .22, .74), ("Dog Bark.wav", .90, 1.20), ("Dog Bark.wav", 2.64, 2.95), ("Dog Bark.wav", 8.15, 8.40), ("Dog Bark.wav", 9.40, 9.63))):
    q = sorted((x for x in glob.glob(os.path.join(D, O + "11", "dog-sounds/**/*"), recursive=True) if os.path.basename(x) == f), key=os.path.getsize)[::-1]; CUTS[f"d_bark{i + 1}"] = (os.path.relpath(q[0], D), a, b)
for i, (a, b) in enumerate(((0, .27), (.52, .75), (1.12, 1.39), (1.68, 2.03))): add(f"d_woof{i + 1}", 11, "dog-barking-mono/**/dog_barking_mono.wav", a, b)
add("d_yelp1", 11, "dog-sounds/**/Dog.wav", 1.38, 1.66); add("d_yelp2", 11, "dog-sounds/**/Dog.wav", 6.16, 6.63); add("d_yelp3", 11, "dog-sounds/**/Dog.wav", .27, .47); add("d_yelp4", 11, "dog-sounds/**/Dog 2.wav", 8.80, 9.46); add("d_whine1", 11, "dog-sounds/**/Sad Dog.wav", .02, 1.68); add("d_whine2", 11, "dog-sounds/**/Sad Dog.wav", 1.72, 3.0); add("d_whine3", 11, "dog-sounds/**/Sad Dog.wav", 3.05, 3.80)
for k in ("snarl", "grumble", "growl"): add("d_" + k, 11, f"dog-snarl-grunt-grumble/**/dog-{k}.flac")
add("stomp", 11, "mech-stomp-step-sound/**/stomp.flac"); add("smash", 11, "crash-collision/**/*.ogg"); add("bighorn1", 11, "their-coming-generic-horn-sound/**/theircoming_0.ogg", 0, 2.75); add("bighorn2", 11, "their-coming-generic-horn-sound/**/theircoming3_0.ogg", 0, 4.2)
for i in range(1, 12): add(f"clang{i}", 11, f"metal-clang-sounds/**/clang - Marker #{i}.wav", 0, 1.9)
for i in range(1, 5): add(f"ding{i}", 11, f"bell-dingschimes/**/bell_ding{i}.wav")
for k, f in dict(ham1="metal hammering", ham2="metal hammering 2", ham3="metal hammering 3", ham4="metal hammering 4", ham5="metal hammering 5", ham6="metal hammering 6", ham7="metal hammering 7", ham8="low hammering", drill1="drill1", drill2="drill2", drill3="drill3", drillshort1="drill short 1", drillshort2="drill short 2", ratchet1="ratchet1", ratchet2="ratchet2", jingle1="jingle", jingle2="jingle2", jingle3="jingle3", jingle4="jingle4", jingle5="jingle5", wclink1="clink1", wclink2="clink2", wclink3="clink3", wping="ping", wping2="ping2", dullping="dull ping", tools="tool clatter", clatter="metal clatter", loudclatter="loud clatter", drop1="metal drop", drop2="metal drop 2", drop3="metal drop 3", drag="dragging metal", scrape1="scrape1", scrape3="scrape3", scrape4="scrape4", wmachine="machine").items(): add(k, 11, W + f + ".wav")
add("starter", 10, "car-engine-start-up-02/**/*.wav"); add("mecha", 10, "enginemechanic-working-sound/**/loop.flac")
for i in (1, 2, 3): add(f"servo{i}", 10, f"robotic-transformations/**/*Insect_0{i}*.wav")
add("morph", 10, "robotic-transformations/**/*Sweep_03*.wav"); add("launch", 12, "rocket-launch/**/launch.wav", .66, 5.9); add("fan", 12, "defect-motor-loop/**/*.wav")
for i in range(1, 6): add(f"click{i}", 12, f"7-mechanical-clicks-and-buzzes/**/mechanical_clicks-0{i}.flac")
add("button", 12, "7-mechanical-clicks-and-buzzes/**/mechanical_button-01.flac"); add("scifi", 12, "sci-fi-vehicle-sound/**/*.wav")
for i, a in enumerate((0, 1.05, 2.10)): add(f"flap{i + 1}", 9, "large-wings-flap/**/wings_flap_large.flac", a, a + .53)
for i in (1, 2): add(f"bear{i}", 9, f"bear-growls/**/bear_0{i}.flac")
add("beam", 9, "doomsday-laser-cannon-sound-effect/**/*short*.wav"); add("beamlong", 9, "doomsday-laser-cannon-sound-effect/**/*midium*.wav")
for k, f in dict(shipwall="cannon_hit_wall_1", shipfire="cannon_fire_1", shiphit="cannon_hit_1", shipram="ship_ram_ship_shortened", shipdead="ship_destroyed_short", shipcannon="cannon_hit_cannon_1").items(): add(k, 9, f"battle-at-sea/**/{f}.ogg")
for i in (1, 2, 3): add(f"boomer{i}", 9, f"25-cc0-bang-firework-sfx/**/cannon_0{i}.ogg")
for k, f in dict(carstart="Car_Engine_Start_Up", carloop="Car_Engine_Loop", carloop2="Car_Engine_Loop_2", caracc="Car_Acceleration", carbrake="Car_Parking_Brake", cardoor="Car_Door_Close", caropen="Car_Door_Open", carhood="Car_Hood_Close", caroff="Car_Engine_Turning_Off", carhorn="Car_Horn").items(): add(k, 8, f"car-sound-effects-pack-low-quality/**/{f}.ogg")
for i in ("", "_1", "_2", "_3", "_4", "_5"): add("race" + (i[1:] or "0"), 11, f"racing-car-engine-sound-loops/**/loop{i}_0.wav")
add("whooshes", 3, "air-whoosh/**/*.wav"); add("motor", 3, "motor-sound-effect/**/*.mp3"); add("rumble", 6, "underwater-or-space-engine-rumble/**/deep_rumble.ogg", 10, 26); add("hum", 6, "underwater-or-space-engine-rumble/**/underwater_or_space_engine_0.ogg", 10, 26); add("rocket", 4, "rocket-engine/**/*.wav"); add("cheers", 8, "cheers-0/**/*.ogg")
for k in ("mechanical1", "mechanical2", "clank1", "rattle1", "lightclunk1"): add(k, 9, f"mechanical-sounds/**/{k}.wav")
used = set()
for k, (f, a, b) in CUTS.items():
    r = subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(a), "-t", str(b - a), "-i", os.path.join(D, f), "-ac", "1", "-ar", "44100", "-sample_fmt", "s16", os.path.join(OUT, k + ".flac")], capture_output=True, text=True); assert r.returncode == 0, (k, f, r.stderr); used.add(f.split("/")[1])
by = {}
for n in range(1, 13):
    d = os.path.join(D, O[:-1] if n == 1 else O + str(n)); t = subprocess.run(["git", "show", "HEAD:README.md"], cwd=d, capture_output=True, text=True).stdout
    for slug, title, who in re.findall(r'<a href="([a-z0-9-]+)">([^<]+)</a></b><br><sub>by ([^·<]+) ·', t): by[slug] = (title.strip(), who.strip())
p = os.path.join(OUT, "CREDITS.md"); s = open(p).read().rstrip("\n").split("\n"); have = "\n".join(s)
s += ["- **%s**, %s: https://opengameart.org/content/%s" % (*by.get(u, (u.replace("-", " "), "see page")), u) for u in sorted(used) if "/" + u + "\n" not in have + "\n"]
open(p, "w").write("\n".join(s) + "\n"); print(len(CUTS), "pieces;", len(used), "packs;", sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT)) // 1024, "KB"); print("\n".join(s[-len(used):]))

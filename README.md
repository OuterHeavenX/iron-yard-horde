# Iron Yard: Horde

**[Play it in your browser](https://outerheavenx.github.io/iron-yard-horde/)** (63 MB on the first visit, on a phone hold it sideways)

![Zombies and aliens under a blood moon: a picture from the game](Godot/web/cover.jpg)

A first-person horde game for the browser, built for phones. Zombies and aliens come in waves across a 512 x 512 m city. Every wave is a mission out there; then you run for the Yard, the one place they cannot enter.

This is a separate game next to the original Iron Yard. Nothing in the original was changed.

## What a wave can bring

- **Seven missions:** hold a relay, burn out alien nests, bring survivors home (they live in the Yard from then on), carry power cells to a lightning tower, walk a bomb robot to its target, hunt three marked monsters, or stay alive after the gates jam behind you. The same one never comes twice in a row.
- **Twists** on about every other wave from wave 4: fog, blackout, meteors, low gravity, frenzy, exploding zombies, headshots that hit twice as hard, giants.
- **On the way:** twelve kinds of side jobs, supply pods, a looter to chase, meteors with alien cores, named elites, five power-ups, and fuel barrels and cars that blow up.
- **A boss every fifth wave:** the Matriarch and the Colossus take turns.
- **Nine kill streaks,** from UAV at 10 kills to the nuke at 150. Deep Freeze (15) replaced the old Counter UAV.

## What is in here

| Folder | What it is |
|---|---|
| `Godot/` | The game. Open `Godot/project.godot` in **Godot 4.7.2** and press F5. |
| `Blender/` | The 8 creatures and the survivors (rigged, every animation an action), the 6 vehicles, the alien nest, the 8 weapons, knife and grenade, the machines and pickups, and the soldier from the gear page. |
| `Tools/` | The Python scripts that made all of the art, sound and the map, and the one that builds the browser version. |
| `web/` | The finished browser version. This is the folder to put online. |

## Put it online

`web/` works on any plain web host. No file is over 18 MB, so GitHub Pages, Cloudflare Pages and itch.io all take it.

- **GitHub Pages:** the link at the top is the `gh-pages` branch of the repository, a copy of `web/`. After building a new version and committing it, `git subtree push --prefix web origin gh-pages` puts it online.
- **Try it on your PC first:** `python -m http.server 8000 -d web`, then open `http://localhost:8000`. Opening `index.html` by double-click does not work.

After changing something in Godot, build it again with `python Tools/build_web.py web`. That needs Godot 4.7.2 with its web export templates (Editor > Manage Export Templates). If `godot` is not on your PATH, set `GODOT` to the full path of the program.

Always use the script rather than Godot's own export button: it shrinks the engine from 39 to 10 MB, cuts the big files into pieces and keeps them stored in the browser, and makes the game lie sideways on a phone whose rotation lock is on.

## Controls

| | Touch | Keys and mouse | Controller |
|---|---|---|---|
| Move / run | Left stick, all the way to run | WASD / Shift | Left stick / click it |
| Look / fire | Right side / any bullet button | Mouse / left button | Right stick / RT |
| Aim | Crosshair button, above fire | Right button | LT |
| Reload / swap weapon | Round arrows | R / Q | X / Y |
| Jump / crouch | Right edge / below fire | Space / C | A / B |
| Grenade / knife / turret (once you have the Turret skill) | Buttons | G / V / T | RB / R3 / LB |
| Use a streak reward | Tap it, under the radar | F, then 4 5 6 | D-pad |
| Shops in the Yard | Tap | 1 2 3 | D-pad |
| Start the wave | Tap | Enter | Y |
| Pause | Left of the radar | Esc | Start |

The game saves itself every time you are back in the Yard, in the middle of a wave or at the end of one: the wave, your streak with its unused rewards, and everything you own. CONTINUE on the title screen takes you back there. Dying costs the streak, not the wave. Saves live in the browser the game was played in. To start over, open Settings from the title screen and choose Erase.

## Where to change things

Everything below is in `Godot/scripts/`.

| To change | Look at |
|---|---|
| How many enemies, how long a wave lasts, boss waves, rushes | `_plan()` in `main.gd` |
| How much tougher they get per wave | `_set_scales()` in `main.gd` |
| Enemy health, speed, damage, XP and scrap | `STATS` in `horde.gd` |
| Missions, twists, elites and surprises | `LIST`, `TWISTS`, `AFFIX` and `event()` in `missions.gd` |
| Side jobs and what they pay | `LIST` in `jobs.gd` |
| Barrels, cars and nests blowing up | `things.gd` |
| Kill streak rewards and the kills they need | `REWARDS` in `streaks.gd` |
| Weapons, damage, prices | `arsenal.gd` |
| Gear, skills, XP per level, prices | `progress.gd` |
| What is saved, and when | `keep_run()` in `main.gd`, `save()` in `progress.gd` |
| The five nights (light, fog, rain) | `NIGHTS` in `weather.gd` |
| Touch button places and sizes | `touch.gd` |

The most enemies alive at once is 70 on Low, 105 on Medium and 150 on High. "Auto" measures the phone the first time and picks one of the three. If you change the graphics a lot, raise `LOOK` in `settings.gd` by one, so that every phone is measured again.

## Making the art again

You only need this to change models or the map. Work files go into a `build/` folder that is not included, so the first time you have to run all steps of a row; after that a single name is enough (`build_creatures.py walker`). Install Python 3.13 with `pip install bpy==5.2.6 numpy scipy pillow scikit-image trimesh embreex xatlas fast_simplification numba`, then run scripts from `Tools/`.

| To rebuild | Run, in this order |
|---|---|
| Creatures | `build_creatures.py walker,runner,bloater,brute,skitter,stalker,drifter,matriarch,survivor`, `animate.py`, `export_creatures.py`, then in `Godot/`: `godot --headless --path . --script ../Tools/make_resources.gd` |
| Weapons, arms | `build_guns.py rifle`, `build_arms.py`, `render_icons.py` |
| Machines, pickups, nest | `build_gadgets.py relay`, `build_hive.py` |
| Gear page | `build_soldier.py`, `build_soldier.py icons`, `pack_gear_art.py` |
| Fire and explosions | `simulate_fire.py boom fire`, `make_fx.py` |
| Sounds | `synth_sounds.py`, then `make_sounds.py` (one name rebuilds one sound: `make_sounds.py shot`) |
| Vehicles | `build_cars.py`, then in `Godot/` the script `make_cars.gd`, then the last two steps of the map |
| Map | `make_textures.py`, `make_pages.py`, `world_gen.py`, `bake_world.py`, `export_world.py`, then in `Godot/` the scripts `make_world.gd` and `squeeze_world.gd`, then `join_layers.py` and `pack_world_textures.py` |
| Buttons, icons and bars on the screen | `draw_shapes.gd`, from `Godot/` and with a window (not `--headless`) |
| Blender files | `make_blends.py` |

After any of these, open the project in Godot once (or run `godot --headless --path . --import` in `Godot/`), so that it takes in the new pictures.

The map scripts borrow props and scanned textures from the original game, so keep this folder inside `MyFPSGame` for those, or set `CITY_GLB` and `POLYHAVEN` to where they are.

The files in `Blender/` are for looking at, rendering or building on. Saving a change there does not change the game by itself: export it as `.glb` over the file of the same name in `Godot/assets/`, or change the script that makes it.

## Licences

- Bodies: shaped from the MakeHuman base mesh, CC0 (`Tools/source/makehuman/LICENSE-CC0.md`).
- Scanned textures and some street props: Poly Haven, CC0.
- Fonts: Chakra Petch and Barlow Condensed, SIL Open Font License (`Godot/assets/fonts/LICENSE-OFL.txt`; keep that file with the web version).
- Sounds: mixed from real recordings, all CC0. The guns are the Free Firearm Sound Library, recorded from the shooter's position. Nobody has to be named; `Tools/source/sounds/CREDITS.md` names them anyway. Buttons and signals are synthesised.
- Music comes from your original Iron Yard.
- Lettering on the neon signs and posters: fonts under the SIL Open Font License or Apache 2.0, licences in `Tools/source/fonts/`.
- Godot Engine: MIT.

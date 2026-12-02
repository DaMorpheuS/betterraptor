# Better Raptor

An original roguelike vertical shooter in Godot 4 (GDScript), steampunk sci-fi.
Inspired by the genre of 1990s DOS shooters (cash for kills, shop between
missions), but it must stay an original game: no ships, levels, art or music
taken from an existing game. The title "Better Raptor" is a deliberate nod to
the 1994 shooter Raptor and is the only borrowed name; reconsider it before
any public release.

## Run and test

- Play: `godot --path .`
- Editor: `godot -e --path .`
- After adding or renaming scripts: `godot --headless --path . --import`
- Developed on Godot 4.7.2 (Forward+ renderer).

Debug flags go after `--`:

| Flag | Effect |
|---|---|
| `--autoplay` | A crude bot flies, buys and launches; prints `AUTOPLAY END ...` and quits |
| `--god` | Player takes no damage |
| `--fast=N` | Time scale |
| `--seed=N` | Fixed run seed |
| `--res=N` | Draw the 3D scene N lines high (720, 1080, 1440, 2160, 2880), whatever is saved |
| `--low` | Low effects, whatever is saved |
| `--perf` | Print frame rate, slowest frame and shader compile counts every second |
| `--streak=N` | Start as if N runs were already won in a row (harder, fewer bombs) |
| `--sector=N` | Start at sector index N (0-based) |
| `--boss` | Skip the waves and go straight to the sector's boss |
| `--music` | With `--autoplay`: play music and print each track as it starts |
| `--start=shop` / `--start=play` | Skip the title |
| `--start=ship` | Model studio: shows the clockwork ship through a fixed camera sequence |
| `--start=foes` | Enemy line-up: the clockwork enemy and ground models next to the ship, then a pass round each (48 s) |
| `--start=bosses` | Boss studio: each clockwork boss hull in turn, from above and then low (48 s) |
| `--start=drydock` | The drydock on its own: a damaged ship lands, the cards show, a part is fitted, it takes off (13 s) |
| `--start=biomes` | Biome tour: each biome for 8 s, low and then from the game camera, with its depot and ruin (48 s) |
| `--shot=PREFIX --shot-at=3,9` | Save `PREFIX_0.png`, ... at those game-seconds, then quit |

How changes are verified:

- Script errors: `godot --headless --path . -- --autoplay --god --fast=6 --seed=1234`
  must reach `AUTOPLAY END won=true` with no `SCRIPT ERROR`.
- Balance check: the same without `--god`, over several seeds. The bot barely
  dodges; it currently dies in sectors 3 to 5. A bot that wins means too easy.
- Bosses: an autoplay run prints one `BOSS sector=.. seconds=.. hits=..`
  line per boss killed and `DIED sector=.. during=..` when the bot is shot
  down. With `--god` the bot does not dodge, so `hits` compares how dense
  each boss's fire is; both numbers should rise with the sector. To try one
  boss by hand: `godot --path . -- --sector=5 --boss --start=play`.
- Visuals: render screenshots in a virtual display and look at them, e.g.
  `xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 -- --autoplay --god --shot=/tmp/x --shot-at=10`.
  Run these one at a time, not in parallel.
- Records are not saved when `--autoplay` or `--god` is set.
- Filming a model: `godot --path . --resolution 1280x720 --write-movie out.avi --fixed-fps 30 --quit-after 1380 -- --start=ship`
  records the whole 46 s studio sequence; convert with ffmpeg.

## Windows build

The preset "Windows Desktop" in `export_presets.cfg` builds a single x86_64
exe with the game data embedded. Output goes to `build/`, which is ignored
by git.

One-time setup: the export templates must match the Godot version exactly.
Download `Godot_v4.7.2-stable_export_templates.tpz` from the Godot GitHub
releases (about 1.2 GB; it is a zip) and put these files from its
`templates/` folder in `~/.local/share/godot/export_templates/4.7.2.stable/`:
`windows_debug_x86_64.exe`, `windows_debug_x86_64_console.exe`,
`windows_release_x86_64.exe`, `windows_release_x86_64_console.exe`,
`version.txt`. After a Godot upgrade, repeat this for the new version.

Build steps:

1. Run the script-error check from "Run and test" first.
2. `godot --headless --path . --import`
3. `mkdir -p build/windows && godot --headless --path . --export-release "Windows Desktop" build/windows/BetterRaptor.exe`
   The exit code must be 0 and the output must have no `ERROR` lines.
4. `cd build && rm -f BetterRaptor-windows-test.zip && zip -j BetterRaptor-windows-test.zip windows/*`

Notes:

- For a tester who reports a crash, use `--export-debug` instead. It also
  writes `BetterRaptor.console.exe`, which shows the error output; ship
  both files. Debug builds run slower, so do not use them to judge
  performance.
- The exe is unsigned: Windows SmartScreen warns on first run ("More info",
  then "Run anyway").
- There is no Wine on the dev machine, so the exe itself is not run here.
- The export option `shader_baker/enabled` has no effect: materials are
  built in code, so the baker finds nothing. Shader compile freezes are
  handled at runtime by `scripts/warmup.gd` instead. Anything new that can
  appear in a sector (enemy kind, ground target, bullet look, pickup, effect
  with its own material) must be reachable from `_build_sector()` there, or it will
  freeze the game the first time it shows up.
- Never build a new material per effect or per sector (`StandardMaterial3D.new()`
  in code that runs during play). When the last material of its kind is
  freed its compiled shader goes with it, and the next one compiles again
  mid-play; on a slow machine that is a low frame rate for the first
  sector. Take materials from `mats.gd` and fade a single object with its
  `transparency`. A material that one object must own goes through
  `M.keep(key, mat)`, which holds the first one for the whole session.
- To check: move `shader_cache` and `vulkan` out of the game's user data
  folder, run with `--perf --autoplay --god --fast=6` (on NVIDIA also
  `__GL_SHADER_DISK_CACHE=0`) and look at the `(+N)` after
  `PERF warm-up done`. A whole run should compile fewer than ten.

## Linux build

The preset "Linux" builds a single x86_64 binary with the game data
embedded. It needs `linux_release.x86_64` (and `linux_debug.x86_64` for a
debug build) from the same templates archive, in the same folder as the
Windows ones.

1. Run the script-error check and the import, as for Windows.
2. `mkdir -p build/linux && godot --headless --path . --export-release "Linux" build/linux/BetterRaptor.x86_64`
3. Check it here: `build/linux/BetterRaptor.x86_64 --headless -- --autoplay --god --fast=6 --seed=1234`
   must reach `AUTOPLAY END won=true`.
4. `cd build && tar -czf BetterRaptor-linux-test.tar.gz -C linux BetterRaptor.x86_64`
   (tar keeps the file executable).

## macOS build

The preset "macOS" builds a universal app (Intel and Apple Silicon) as a
zip that holds `Better Raptor.app`, signed ad hoc by Godot itself. It
needs `macos.zip` from the same templates archive, in the same folder as
the other templates. Apple Silicon requires the project setting
`rendering/textures/vram_compression/import_etc2_astc`, which is on.

1. Run the script-error check and the import, as for Windows.
2. `mkdir -p build/macos && godot --headless --path . --export-release "macOS" build/macos/BetterRaptor.zip`
3. `cp build/macos/BetterRaptor.zip build/BetterRaptor-macos-test.zip`

Notes:

- It cannot be run on the dev machine; a tester on a Mac is the first
  real check. Never tried on Apple hardware, so performance is unknown.
- The app is not signed with an Apple developer account or notarised, so
  macOS blocks it on first start. The tester right-clicks the app and
  chooses Open, or allows it under System Settings, Privacy & Security.
  If macOS calls it "damaged": `xattr -cr "Better Raptor.app"` in a
  terminal, in the folder where the app is.

## Design

- Gameplay is 2D on the y = 0 plane, rendered in real 3D. -Z is up the screen.
  Fixed tilted perspective camera; play bounds are derived from it in
  `game.gd` (`top_z`, `bottom_z`, `half_w_at(z)`).
- So far ships, terrain, effects and UI are built in code from primitive
  meshes, and sound effects are synthesised at startup. That is how the first
  version was made, not a rule: asset files are fine.
- Music lives in `music/<kind>/`. Each sector has its own tracks:
  `level/level<N>.ogg` from sector launch and `boss/boss<N>.ogg` from the
  boss warning (`Sfx.music(kind, fade, N)`; without a number, or if the file
  is missing, a random track of that kind). `menu` plays on the title and
  game-over screens, `shop` in the drydock. Tracks loop and crossfade.
- When a boss dies, `Sfx.jingle("victory")` fades the music out and plays
  `music/jingle/victory.ogg` once; the last boss gets `final_victory`. Shop
  and menu music wait until the jingle is over; launching a sector cuts it
  short. Dying plays no jingle.
- Music is silent in autoplay runs unless `--music` is given.
- Adding a track: `tools/prep_music.sh <file> <kind> [name] [extra seconds]`,
  then the import. The script trims silence from both ends, including a
  stray sound next to a long silence (supplied files had up to 22 s of that
  at the start), sets every track to the same loudness and writes Ogg
  Vorbis, which loops without the gap mp3 has. A very quiet intro is not
  silence to the script: measure it and pass the extra seconds to cut
  (level2 2.5, level3 1.5, level6 0.5). Originals are kept in `music_src/`,
  which is not in git or in the build. The tracks were made specially
  for this project and are free of licence restrictions (stated by the
  project owner, 2 December 2026), so they may be shipped in public
  builds.
- The title screen says the game's name: `Sfx.say("title")` plays
  `sounds/better_raptor.wav` (not in autoplay runs). The clip was generated
  with Piper, voice `en_US-joe-medium` (CC0), length scale 1.6, then pitched
  down 14% with a short echo in ffmpeg. New voice lines go in `sounds/` and
  in the `VOICE` table in `sfx.gd`.
- No physics engine. Collision is circle tests on the XZ plane (`hit_test`).
- A run is 6 sectors (`Run.MAX_SECTORS`). Everything about a sector (wave
  timeline, boss) comes from `Run.sector_rng()`, seeded by run seed and
  sector, so a seed reproduces a run. Hull carries over; shield resets.
- Each sector has its own biome, in a fixed order (`LevelGen.ORDER`):
  forest (The Gearwood), desert (The Rust Wastes), Boiler Sea, Frostworks,
  Cinder Fields, Cogtown.
- Ground and water: one ground shader and one water shader for all biomes
  (`ground_look.gd`), steered by the numbers in `LOOK` per biome. The
  ground carries on down under the water, which is see-through in the
  shallows; the same water shader does sea, ice (cracks, snow drifts) and
  lava (drifting crust, glow). Its `north0` is updated every tick so the
  surface scrolls with the terrain.
- Scenery (`scenery.gd`): each kind (tree, rock, house, ...) is modelled
  once from parts, baked into one mesh and drawn per terrain chunk as a
  MultiMesh, with a tint per instance. `_forest()`, `_city()` and so on
  decide what stands where. Scenery keeps clear of ground targets and of
  the rows that crawlers and gunboats drive along. A new kind needs a case
  in `_build()` and its name in `all_kinds()` (for the loading screen).
- Depots (`depots.gd`) are a different building per biome (sawmill, pump
  station, dock warehouse, boiler house, blast furnace, works), each with
  a brass cog, and `ruin()` builds what is left when one is destroyed.
- Slopes: depots and flak towers stand on the highest ground under them
  and have a plinth or drum that reaches down to the lowest. Crawlers take
  the mean height under their track ends and lean with the slope
  (`ground._ride()`).
- In the Cinder Fields fireballs jump out of the lava (`terrain.Fireball`).
  They are only for show and stay far below the play plane.
- Ground targets (`ground.gd`) stand on the terrain far below the play plane:
  depots (do not shoot; drop cogs, sometimes a bomb or repair), flak guns,
  crawler tanks (from sector 2) and gunboats (biomes with water). The terrain
  places them per chunk from the sector seed. Each has a node on the play
  plane at the spot where its model appears on screen (`game.to_plane()`), so
  every weapon hits what the player sees. They cannot be rammed, do not hold
  up the boss, and no new ones appear once the boss warning starts.
- Bosses: each sector ends with its own boss type, in a fixed order (table
  `TYPES` in `boss.gd`): Dreadnought, Gearwheel, Fortress, Mantis, Twin Coil,
  Citadel. A type fixes the hull, the way of moving, one signature attack and
  the difficulty numbers (health, pace, turret pairs). The rest of the attack
  set, which mounts carry turrets, the accent colour and the first half of
  the name come from the sector seed, so a boss differs per run.
- Boss hulls are clockwork models (`clockwork_bosses.gd`), built facing -Z
  and turned to face the player; `boss._from_model()` converts a point on
  the hull to boss space. Turret mounts are `Bosses.MOUNTS`; a platform is
  built only under a mount that carries a turret. `boss.gd` drives the hull:
  `model.fired()` (Dreadnought gallery guns, Mantis pincers), `model.charge`
  (Fortress hatches and flames, Twin Coil rings), `model.wheel_speed`,
  `model.pulse` (core, faster when enraged).
- The Gearwheel's signature attack fires from the gun ports on its rim
  (`model.port_now(i)`), which turn with the wheel; the wheel speeds up
  while it runs.
- The Mantis has no turrets (its back moves). Its six leg pincers fire
  seeking shots in turn (`bullets.enemy_seeker()`): these turn towards the
  player for 2 s, then fly straight, and cannot be shot down.
- The Citadel (sector 6) is a square fortress, larger than the other
  bosses, fought in three stages: six gun batteries, then four boilers that
  hold a shield over the core, then the core. Batteries and boilers are
  separate targets (`boss_part.gd`, positions `Bosses.BATTERY_AT` and
  `BOILER_AT`). The Citadel's own hit area is only the central keep, so
  shots reach the parts on its deck. Nothing on it rams (`ram` is 0, and
  targets with no `ram` are skipped), because the player has to fly over
  it to reach the rear batteries. It hangs lower than other bosses so all
  of it is on screen. Lightning runs over it by itself. Everything drawn
  for it hangs under `boss.sink`, which `place_visual()` scales away from
  the camera: on screen nothing changes, but the player's ship is then
  drawn in front of the fortress instead of inside it.
- After the boss dies the ship flies itself (`player.leaving`): it glides to
  the middle of the screen, holds there for `HOLD_TIME` (7 s) while the cogs
  fly in, then leaves off the top, and the shop or end screen opens.
  After the last boss it holds for `FINAL_HOLD_TIME` (20 s, the length of
  the `final_victory` jingle) and fires fireworks (`fx.firework()`).
- A target with `armoured` set cannot be hurt right now. Shots that hit it
  are absorbed; chain lightning, homing rockets and the bot pick something
  else.
- The player ship is the clockwork ship (`clockwork_ship.gd`): riveted
  copper and brass with working gear trains, a crank-driven piston, a
  governor and hinged control surfaces. The player sets its `bank` and
  `throttle`.
- Every weapon is a visible part that is only on the ship once owned:
  `ship.set_weapons(Run.weapons)`. Rivet Cannon: wing-root guns (a third on
  the nose at level 3, four across the wings from level 4, cooling jackets
  on the heavier ones). Scatter Boiler: bells beside the nose. Tesla Arc:
  the coil on the nose. Seeker Rockets: racks on the wingtips. Side Vents:
  steam horns on the rear flanks. Aether Lance: coil-wound barrels on the
  wings. Shots leave from `ship.muzzles(id)`, and `ship.fired(id)` moves
  the part. A new weapon needs a `_build_<id>()` there, a `muzzles()` entry
  and its id in `WEAPON_IDS`.
- Flying enemies and boss turrets use the clockwork models
  (`clockwork_foes.gd`): blackened iron plate, green copper, red furnace
  glow. `enemy.gd` draws them at `MODEL_SCALE` (1.25), sets `model.aim`
  (eye or turret dome looks at the player) and `model.charge` (lancer
  coils), and calls `model.fired()` on each shot; `boss.gd` does the same
  for its turrets. Meshes are built once per kind and shared (`_memo`), so
  a model must build its meshes in the same order every time.
- The flak tower, crawler tank and gunboat are clockwork models too
  (`Foes.GROUND_KINDS`); `ground.gd` wraps them, aims them and calls
  `fired()`. The flak tower is a round brick drum whose walls go 4 units
  below its origin, so it stands clear on sloping ground; its wreck leaves
  the stump.
- The shop keeps a gap above the cards where the parked ship shows; a
  bought part pops into place on it (`shop.bought`, `main._open_shop()`).
- The Aether Lance fires from one wing at a time until level 3, then from
  both.
- Flying enemies that overlap push each other apart (`game._separate()`).
- The hangar (title, game over, victory) is dressed by
  `title_art.gd`: plated floor with mist, furnace mouths in the back wall,
  two coils that arc, and a geared turntable under the ship.
- The title screen's name is a sign in the hangar, not text: a riveted
  nameplate on an iron frame behind the turntable. Its big wheel runs in a
  ring of upward teeth on the turntable, and `Art.Drive` sets the whole
  gear train from the turntable's angle, so it cannot drift out of mesh.
  The sizes are tied together by `SIGN_SCALE`, `SIGN_MODULE`, `SIGN_TEETH`
  and `CROWN_TEETH`: change one and the ring's radius follows. The sign is
  hidden on the other hangar screens, and the title uses a wider, flatter
  camera (`TITLE_EYE`) to fit it.
- Menus on the title, game-over and victory screens are brass plates that
  hang in front of the hangar camera (`Art.Menu`, placed by
  `main._plates()`): mouse, keyboard and gamepad all work. They read the
  input themselves, so any Control on those screens must ignore the mouse.
- Fonts are shipped in `fonts/` (both SIL Open Font License, licence texts
  beside them): Rye for the nameplate, Cinzel (weight 700) for all other
  text via `UI.font()`. Cinzel has no lower case; small letters show as
  small capitals.
- Between sectors: the drydock shop with 4 random offers, repair and restock.
- The shop's backdrop is its own scene, the drydock (`drydock.gd`), not
  the title's hangar: a hangar bay seen from just above eye level. The
  ship flies in through the door on the left with its wheels down, lands,
  rolls onto its spot (`_place()`, 3.8 s, any key skips), and the cards
  appear at `landed`. A purchase calls `fitted()` (crane, weld light,
  sparks); `set_hull()` makes a damaged ship smoke until it is repaired.
  LAUNCH plays the take-off (`_leave()`, 2.1 s) and the sector starts at
  `departed`. The bot skips both. The ship is drawn 1.8 times larger there
  (`SHIP_SCALE`) so it is aircraft-sized next to the workshop gear, and
  its undercarriage is part of the drydock scene, not of the ship model.
  Only the top third of the view shows above the cards, so the scene has
  no roof.
- All owned weapons fire together while fire is held. Currency is "cogs".
- Graphics settings live in `Run` (`gfx_lines`, `gfx_low`, `fullscreen`)
  and are changed in the options panel (`options.gd`), reached from the
  OPTIONS plate on the title screen and from the pause screen.
  `Run.apply_gfx()` puts them to work at once: the 3D scene is drawn
  `gfx_lines` high (default 1080, never more than the window) and scaled
  up, while text and menus keep the window's own resolution; low effects
  switch off the ambient shading, halve the shadow map and use two
  shadow steps instead of four. A world built with `game.build_world()`
  follows a change through the groups `gfx_env` and `gfx_sun`. Settings
  are saved in `user://settings.cfg` and ignored in bot and screenshot
  runs.
- Winning a run and choosing NEXT RUN starts a new run with a fresh ship
  and `Run.streak` one higher. Per win in a row: hostile health +18%
  (`Run.hp_mult()`, no limit), enemy shot damage +8% and shot speed +3%
  (both level off after five wins), and the bomb limit `Run.max_bombs()`
  drops by one from 5 down to 1. A loss or going back to the title resets
  the streak. The best streak is saved with the record and shown on the
  title screen. With a full bomb rack, bomb drops turn into cogs and the
  shop does not sell bombs.

## Code map (`scripts/`)

| File | Role |
|---|---|
| `run_state.gd` | Autoload `Run`: run state, prices and buying, input map, record, debug flags |
| `sfx.gd` | Autoload `Sfx`: synthesised sound effects, recorded voice lines, music and jingles |
| `main.gd` | Screen flow: title, sector, shop, game over; hangar backdrop; screenshot hook |
| `warmup.gd` | Startup loading screen that draws one of everything so shaders compile before play |
| `game.gd` | One sector: world, camera, spawning, pickups, ramming, state machine up to the boss |
| `level_gen.gd` | Biome table and wave timeline generation |
| `terrain.gd` | Scrolling noise terrain chunks, water, clouds, lava fireballs; places ground targets |
| `ground_look.gd` | Ground and water shaders and their numbers per biome |
| `scenery.gd` | Trees, rocks, ice, basalt, city blocks: baked meshes, placed per biome and drawn in batches |
| `depots.gd` | The depot building of each biome and its ruin |
| `biome_viewer.gd` | Biome tour for `--start=biomes` |
| `player.gd` | Movement, weapons, shield, bomb, autoplay bot |
| `enemy.gd` | Enemy stats and behaviours; also boss turrets (`is_part`) |
| `ground.gd` | Ground targets: depot, flak gun, crawler tank, gunboat (`is_ground`) |
| `boss.gd` | The six boss types: movement, attack patterns, Citadel stages; drives the clockwork hull |
| `boss_part.gd` | Destroyable areas of the Citadel: gun battery, boiler |
| `bullets.gd` | All projectiles and their collisions |
| `fx.gd` | Explosions, sparks, lightning, shockwave, steam trails |
| `ship_factory.gd` | Mesh helpers and the boss and ground models (`player_ship()` and `enemy_model()` are the old, unused models) |
| `mats.gd` | Shared material cache |
| `mesh_kit.gd` | Meshes built from code: lofted hulls, wings, toothed gears, bent tubes |
| `pbr.gd` | Realistic metal materials with generated textures (plates, rivets, tarnish), triplanar |
| `clockwork_ship.gd` | The player ship: clockwork model with working gears, crank, governor, control surfaces and a part per weapon |
| `ship_viewer.gd` | Model studio for `--start=ship` |
| `clockwork_foes.gd` | Clockwork models with moving parts: the nine flying enemy kinds, boss turrets, flak tower, crawler tank, gunboat |
| `foe_viewer.gd` | Enemy line-up for `--start=foes` |
| `clockwork_bosses.gd` | Clockwork hulls for the six bosses and the Citadel's battery and boiler, with their moving parts |
| `boss_viewer.gd` | Boss studio for `--start=bosses` |
| `drydock.gd` | The shop's hangar bay: hall, deck, crane, and the ship's landing, parking and take-off |
| `drydock_viewer.gd` | Drydock sequence for `--start=drydock` |
| `title_art.gd` | Hangar dressing, geared turntable, the nameplate sign and its gear drive, the brass-plate menu |
| `options.gd` | Options panel: 3D resolution, effects, fullscreen |
| `weapons.gd` | Weapon and passive upgrade data |
| `shop.gd`, `hud.gd`, `ui.gd` | Drydock screen, in-flight HUD, shared UI styling |

Conventions:

- Scripts reference each other with `const X = preload(...)`, not `class_name`.
- `game` references are untyped, so give explicit types to values read through
  them (`var p: Vector3 = game.player.position`); `:=` on those fails to parse.
- Anything in `game.targets` must offer `alive`, `is_boss`, `is_part`,
  `is_ground`, `armoured`, `ram`, `radius`, `value`, `hit_test()`, `take_damage()`,
  `tick()`. Its `global_position` must be its position on the play plane.
- `game.gd` drives `tick(delta)` on player, enemies, boss and bullets in a
  fixed order; only spinners and particles use their own `_process`.
- Colour language: player is brass and copper with cyan aether glow; enemies
  are dark iron and verdigris with red or orange glow; enemy shots are red,
  orange or magenta.

## Status

First playable version is done and pushed. Not yet played much by hand, so
balance numbers are a first guess.

Ideas not started, in no fixed order:

- Route map between sectors with a choice of risks and rewards
- Unlocks that persist between runs
- Proper modelled art (Blender) instead of primitives

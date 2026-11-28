# Brass Tempest

An original roguelike vertical shooter in Godot 4 (GDScript), steampunk sci-fi.
Inspired by the genre of 1990s DOS shooters (cash for kills, shop between
missions), but it must stay an original game: no names, ships, levels, art or
music taken from an existing game.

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
| `--sector=N` | Start at sector index N (0-based) |
| `--start=shop` / `--start=play` | Skip the title |
| `--shot=PREFIX --shot-at=3,9` | Save `PREFIX_0.png`, ... at those game-seconds, then quit |

How changes are verified:

- Script errors: `godot --headless --path . -- --autoplay --god --fast=6 --seed=1234`
  must reach `AUTOPLAY END won=true` with no `SCRIPT ERROR`.
- Balance check: the same without `--god`, over several seeds. The bot barely
  dodges; it currently dies in sectors 3 to 5. A bot that wins means too easy.
- Visuals: render screenshots in a virtual display and look at them, e.g.
  `xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 -- --autoplay --god --shot=/tmp/x --shot-at=10`.
  Run these one at a time, not in parallel.
- Records are not saved when `--autoplay` or `--god` is set.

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
3. `mkdir -p build/windows && godot --headless --path . --export-release "Windows Desktop" build/windows/BrassTempest.exe`
   The exit code must be 0 and the output must have no `ERROR` lines.
4. `cd build && rm -f BrassTempest-windows-test.zip && zip -j BrassTempest-windows-test.zip windows/*`

Notes:

- For a tester who reports a crash, use `--export-debug` instead. It also
  writes `BrassTempest.console.exe`, which shows the error output; ship
  both files. Debug builds run slower, so do not use them to judge
  performance.
- The exe is unsigned: Windows SmartScreen warns on first run ("More info",
  then "Run anyway").
- There is no Wine on the dev machine, so the exe itself is not run here.
- The export option `shader_baker/enabled` has no effect: materials are
  built in code, so the baker finds nothing. Shader compile freezes are
  handled at runtime by `scripts/warmup.gd` instead. Anything new that can
  appear in a sector (enemy kind, bullet look, pickup, effect with its own
  material) must be reachable from `_build_sector()` there, or it will
  freeze the game the first time it shows up.

## Design

- Gameplay is 2D on the y = 0 plane, rendered in real 3D. -Z is up the screen.
  Fixed tilted perspective camera; play bounds are derived from it in
  `game.gd` (`top_z`, `bottom_z`, `half_w_at(z)`).
- No asset files. Ships, terrain, effects and UI are built in code from
  primitive meshes; sound effects are synthesised at startup. No music yet.
- No physics engine. Collision is circle tests on the XZ plane (`hit_test`).
- A run is 6 sectors (`Run.MAX_SECTORS`). Everything about a sector (biome,
  wave timeline, boss) comes from `Run.sector_rng()`, seeded by run seed and
  sector, so a seed reproduces a run. Hull carries over; shield resets.
- Between sectors: the drydock shop with 4 random offers, repair and restock.
- All owned weapons fire together while fire is held. Currency is "cogs".

## Code map (`scripts/`)

| File | Role |
|---|---|
| `run_state.gd` | Autoload `Run`: run state, prices and buying, input map, record, debug flags |
| `sfx.gd` | Autoload `Sfx`: synthesised sound effects |
| `main.gd` | Screen flow: title, sector, shop, game over; hangar backdrop; screenshot hook |
| `warmup.gd` | Startup loading screen that draws one of everything so shaders compile before play |
| `game.gd` | One sector: world, camera, spawning, pickups, ramming, state machine up to the boss |
| `level_gen.gd` | Biome table and wave timeline generation |
| `terrain.gd` | Scrolling noise terrain chunks, props, water, clouds |
| `player.gd` | Movement, weapons, shield, bomb, autoplay bot |
| `enemy.gd` | Enemy stats and behaviours; also boss turrets (`is_part`) |
| `boss.gd` | Procedural boss: hull style, turrets, attack patterns, movement, name |
| `bullets.gd` | All projectiles and their collisions |
| `fx.gd` | Explosions, sparks, lightning, shockwave, steam trails |
| `ship_factory.gd` | Mesh helpers and all ship models |
| `mats.gd` | Shared material cache |
| `weapons.gd` | Weapon and passive upgrade data |
| `shop.gd`, `hud.gd`, `ui.gd` | Drydock screen, in-flight HUD, shared UI styling |

Conventions:

- Scripts reference each other with `const X = preload(...)`, not `class_name`.
- `game` references are untyped, so give explicit types to values read through
  them (`var p: Vector3 = game.player.position`); `:=` on those fails to parse.
- Anything in `game.targets` must offer `alive`, `is_boss`, `is_part`, `ram`,
  `radius`, `value`, `hit_test()`, `take_damage()`, `tick()`.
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
- Ground targets
- Music
- Proper modelled art (Blender) instead of primitives

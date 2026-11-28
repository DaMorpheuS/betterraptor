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

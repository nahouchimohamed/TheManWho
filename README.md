# The Man Who — Playable Prototype

A short Godot 4 vertical slice: Hollow Knight–like atmosphere, Sekiro-lite deflect combat, and a cinematic ending that renames the game.

## Requirements

- **Godot 4.3+** (Standard / non-.NET)

## How to play (easiest)

Run the Windows build:

`build/TheManWho.exe`

Keep the project folder together (the exe expects assets next to `build/`).

### Or from the Godot editor

1. Open Godot 4.3
2. Import `project.godot`
3. Press **F5**

### Controls

- **A / D** — move · **W / S** — aim up / down
- **Space** — jump (twice) · **Shift** — dash
- **Mouse** — aims the bow and the chain
- **LMB** — strike (tap again to combo) · **hold LMB** — heavy attack, different per weapon (bow: keep holding past full draw for a piercing shot)
  - W + strike cuts upward; S + strike in the air bounces off enemies and thorns
  - strike out of a dash, or straight after a parry, for a stronger blow
- **RMB** — parry (time it as the enemy telegraphs)
- **Tab** — tap: previous weapon · hold: weapon wheel (katana, spear, bow, twin daggers)
- **Q** — chain toward the mouse: grapple rings, cling to walls (W climbs, Space jumps off), pull small enemies, zip to big ones
- **R** — ultimate (full bar): katana iai flash · spear whirl and slam · bow arrow rain on the mouse · dagger shadow dash
- **G** — shadow scythe (full bar), whatever weapon is in hand
- **Z** — snap: a circle of slowed time around him until you snap again or the bar runs dry · **F** — life drain (half) · hold **C** — heal (half)
- **E** — deathblow / execute / take the blade
- **Q** — also spares the Ashen Blade when his posture breaks the second time

## Adding, removing and restyling moves

Each one is its own file. Delete the file, or set `"enabled": false`, to remove it.

| Folder | One file is | What you can change |
| --- | --- | --- |
| `data/weapons/` | a weapon on the wheel | its combo, up / down / air / dash / counter / heavy moves, colour |
| `data/moves/` | one attack | animation, timing, hitbox, damage, knockback, hit freeze, effect, colour |
| `data/finishers/` | one deathblow | enemies, weapon, animation, when it lands, camera beat, path |
| `scripts/abilities/` | one power (drain, heal, chain, scythe, snap, ultimates) | everything about it |

To restyle a move, redraw its sheet in `assets/characters/hero/` or point its `"clip"`
at another one. The animations are keyed in `design/hero/puppet.gd`; render with
`render_anim.gd -- hero`, then `python export.py hero`.

The **Sandbox** (title menu) has slow motion (V), freeze and step (P, O), hitboxes (H)
and on / off switches for every weapon, move and finisher (M).

## The Ridge (tutorial)

**Begin** starts on the Ridge, a short tutorial level in the style of Hollow Knight's opening: walking, jumping and held jumps, a thorn gap, crawlers to strike, flyers that dive (strike them as they pull up, or parry the dive and deathblow them), a climb, a thorn field crossed on stepping stones, a shrine that heals and saves your place, a shade that teaches parry and deathblow, and the Ridge Warden guarding the gate. Beyond the gate lies the Torii Path.

- The whole level shape is data: `data/levels/ridge.json` (platforms, thorns, shrines, hints, signs, enemies, gate, exit). Change a number there and both collision and art follow.
- Gameplay: `scripts/ridge.gd`; creatures: `scripts/creature.gd`, `crawler.gd`, `flyer.gd` (art roles `crawler` and `flyer`); art: `scripts/art/ridge_anime.gd`.
- Checks: `tools/verify_ridge.gd` (a bot walks the level with real inputs, so every jump is proven makeable) and `tools/verify_ridge_combat.gd`.

## The Torii Path and its four endings

The road (2 shades) → a villager ambush (8 s to kill her captor) → the bamboo grove (3 shades) → the Ashen Blade (two deathblows; on the second, execute or spare him) → the shrine fork (take his blade, or walk through the torii).

The credits rename the game according to your choices:

- **The Man Who Became the Blade**: execute the boss and take his sword.
- **The Man Who Lost It All**: the villager dies.
- **The Man Who Kept His Word**: save the villager and spare the boss.
- **The Man Who Walked Away**: save the villager, execute the boss, and leave the blade.

If you parry six or more of the boss's strikes perfectly, the credits add an extra line. The rules and texts live in `scripts/game_state.gd` (`ENDINGS`, `resolve_ending()`).

## Art is separate from gameplay

Gameplay scripts (`player.gd`, `enemy.gd`, `ally.gd`, `arena.gd`) never load a sprite,
texture or rig. They only talk to two small interfaces:

- **CharacterView** (`scripts/view/character_view.gd`) for characters: `play(anim)`,
  `animation`, `is_playing()`, `flip_h`, `scale`, and `cue(name, amount)` for moments
  like `telegraph`, `strike`, `broken`, `hurt`. The animation names each role must
  handle are listed at the top of that file.
- **LevelArt** (`scripts/view/level_art.gd`) for a level: `build(arena, layout)`,
  `set_mood("dim", amount)` and `make_pickup(id, pos)`.

`data/art_set.cfg` says which art draws each role (`player`, `shade`, `boss`,
`villager`, `level_torii_path`). Each entry can be a script, a `.tscn` scene, or a
sprite-sheet description. Three sets ship:

| Set | What it is |
| --- | --- |
| `anime` (default) | Cel-shaded sprite sheets of the hero, shades, boss and villager, night-blue level and title |
| `ink` | Hand-inked Gurei-style rigs and painted level |
| `classic` | The earlier pixel sprite sheets |
| `blank` | Grey boxes and a floor, with no art at all |

### Replacing a character's look (no code)

Each character of the `anime` set is a folder in `assets/characters/<name>/`
(`hero`, `shade`, `boss`, `villager`) holding a `manifest.json` and frame sheets:

- `right/<anim>.png`: the frames of one animation in a grid, drawn facing right.
  A `left/` folder is optional; without it the right-facing frames are mirrored.
- `right/<anim>_zones.png` (optional): same grid, red channel = clothing zone id x 40,
  used to recolour clothes in game (`StripView.set_zone_color("jacket", color)`).
- `manifest.json`: frame size, the anchor point between the feet, world scale, and per
  animation the frame count, grid columns, fps and loop. Format details are at the top of
  `scripts/view/strip_view.gd`.

To give the hero a new look, an artist draws new sheets with the same animation names
(`idle run jump fall swing parry hurt deathblow dead`, plus optional `swing_b` and `walk`),
writes the manifest, and runs `python tools/import_characters.py` so Godot imports them
smoothly. Match the timings the game uses: swing 0.38 s (the hit lands 0.12-0.26 s),
parry 0.28 s, hurt 0.28 s, deathblow 0.75 s (the blade lands at 0.32 s), dead 0.9 s; enemy
strike 0.28 s. Gameplay code does not change.

The current sheets are built from the layered parts by the tools in
`design/hero/` (`render_anim.gd` animates cut-out layers, `export.py` writes the folders;
`design/hero/index.html` previews every animation).

To change the art, edit or add a set and set `[art] active=...`, or pick one for a
single run: `Godot_v4.3-stable_win64.exe --path . -- --art=classic`.
If an art file is missing or broken, that role falls back to a grey box and the game
keeps running. `tools/verify_endings.gd -- --art=<set>` checks that all four endings
still play with a given set.

## Checks

- `Godot_v4.3-stable_win64_console.exe --headless --path . -s res://tools/verify_endings.gd` plays all four paths and checks each ending.
- `tools/verify_arsenal.gd` (run the same way) tries every weapon and new move in the sandbox.
- `Godot_v4.3-stable_win64_console.exe --path . -s res://tools/capture_beats.gd -- <folder>` saves a screenshot of each beat and of the credits.

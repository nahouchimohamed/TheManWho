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

- **A / D** — move
- **Space** — jump
- **LMB** — swing
- **RMB** — parry (time it as the enemy telegraphs)
- **E** — deathblow / execute / take the blade
- **Q** — spare (when the Ashen Blade's posture breaks the second time)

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
| `ink` (default) | Hand-inked Gurei-style rigs and painted level |
| `classic` | The earlier pixel sprite sheets |
| `blank` | Grey boxes and a floor, with no art at all |

To change the art, edit or add a set and set `[art] active=...`, or pick one for a
single run: `Godot_v4.3-stable_win64.exe --path . -- --art=classic`.
If an art file is missing or broken, that role falls back to a grey box and the game
keeps running. `tools/verify_endings.gd -- --art=<set>` checks that all four endings
still play with a given set.

## Checks

- `Godot_v4.3-stable_win64_console.exe --headless --path . -s res://tools/verify_endings.gd` plays all four paths and checks each ending.
- `Godot_v4.3-stable_win64_console.exe --path . -s res://tools/capture_beats.gd -- <folder>` saves a screenshot of each beat and of the credits.

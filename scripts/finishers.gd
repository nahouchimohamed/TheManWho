class_name Finishers
extends RefCounted

## The deathblows: three per enemy kind, picked at random, never the same twice in a row.
## Humans (shade, boss) are cut standing; only the crawler, which is on the ground, gets the
## downward thrust; small flyers get quick one-handed cuts at their height.
##
##   clip  - the hero animation          time  - length in seconds
##   hit   - when the blow lands         fx    - slash effect drawn on the enemy (SlashFx)
##   react - how the enemy's body goes   zoom / shake / stop - the camera beat
##   path  - [time, x, y]: x is measured from the enemy along the hero's facing (negative =
##           short of it), y from where the hero started. "air": y follows the enemy's height.

const DATA := {
	"shade": [
		{"name": "Twin cut", "clip": "f_cross", "time": 0.94, "hit": 0.36, "fx": "cross", "react": "fall", "zoom": 1.18, "shake": 1.6, "stop": 0.12,
			"path": [[0.16, -48, 0], [0.94, -40, 0]]},
		{"name": "Turning cut", "clip": "f_turn", "time": 0.99, "hit": 0.37, "fx": "horizontal", "react": "fly", "zoom": 1.16, "shake": 1.8, "stop": 0.14,
			"path": [[0.2, -58, 0], [0.45, -36, 0], [0.99, -36, 0]]},
		{"name": "Passing shadow", "clip": "f_pass", "time": 1.04, "hit": 0.5, "fx": "line", "react": "fall", "zoom": 1.1, "shake": 2.2, "stop": 0.16,
			"path": [[0.16, -70, 0], [0.26, 66, 0], [1.04, 74, 0]]},
	],
	"boss": [
		{"name": "Run through", "clip": "f_thrust", "time": 1.14, "hit": 0.34, "fx": "burst", "react": "fall", "zoom": 1.24, "shake": 2.6, "stop": 0.22,
			"path": [[0.24, -80, 0], [0.34, -48, 0], [0.74, -48, 0], [1.14, -66, 0]]},
		{"name": "Heavy cut", "clip": "f_sever", "time": 1.44, "hit": 0.68, "fx": "vertical", "react": "fall", "zoom": 1.26, "shake": 3.0, "stop": 0.24,
			"path": [[0.5, -62, 0], [0.69, -42, 0], [1.44, -42, 0]]},
		{"name": "Back to back", "clip": "f_reverse", "time": 1.14, "hit": 0.52, "fx": "burst", "react": "fall", "zoom": 1.2, "shake": 2.6, "stop": 0.2,
			"path": [[0.18, -58, 0], [0.34, 46, 0], [1.14, 46, 0]]},
	],
	"crawler": [
		{"name": "Pin down", "clip": "f_plunge", "time": 0.89, "hit": 0.38, "fx": "vertical", "react": "slam", "zoom": 1.16, "shake": 2.0, "stop": 0.1,
			"path": [[0.18, -36, -46], [0.38, -22, 0], [0.89, -22, 0]]},
		{"name": "Reaping sweep", "clip": "f_sweep", "time": 0.84, "hit": 0.3, "fx": "horizontal", "react": "fly", "zoom": 1.12, "shake": 1.4, "stop": 0.08,
			"path": [[0.18, -50, 0], [0.84, -26, 0]]},
		{"name": "Low drive", "clip": "f_drive", "time": 0.94, "hit": 0.4, "fx": "burst", "react": "slam", "zoom": 1.14, "shake": 1.8, "stop": 0.1,
			"path": [[0.14, -62, 0], [0.42, -26, 0], [0.94, -26, 0]]},
	],
	"flyer": [
		{"name": "Clean cut", "clip": "f_flick", "time": 0.94, "hit": 0.33, "fx": "horizontal", "react": "fall", "zoom": 1.14, "shake": 1.4, "stop": 0.12,
			"path": [[0.2, -54, 0], [0.34, -44, 0], [0.94, -44, 0]]},
		{"name": "Pierce", "clip": "f_pierce", "time": 0.94, "hit": 0.34, "fx": "line", "react": "fall", "zoom": 1.14, "shake": 1.5, "stop": 0.14,
			"path": [[0.24, -68, 0], [0.34, -52, 0], [0.94, -52, 0]]},
		{"name": "Falling leaf", "clip": "f_snip", "time": 0.94, "hit": 0.34, "fx": "cross", "react": "fall", "zoom": 1.14, "shake": 1.5, "stop": 0.12,
			"path": [[0.22, -54, 0], [0.35, -42, 0], [0.94, -42, 0]]},
	],
}


static func kind_of(target: Object) -> String:
	if target is Flyer:
		return "flyer"
	if target is Creature:
		return "crawler"
	if "is_boss" in target and target.is_boss:
		return "boss"
	return "shade"


## `last` remembers the previous choice for each kind; it is updated here.
static func pick(kind: String, last: Dictionary) -> Dictionary:
	var list: Array = DATA[kind]
	var i := randi() % list.size()
	if last.has(kind):
		i = (int(last[kind]) + 1 + randi() % (list.size() - 1)) % list.size()
	last[kind] = i
	return list[i]

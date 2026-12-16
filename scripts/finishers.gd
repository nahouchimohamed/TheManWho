class_name Finishers
extends RefCounted

## The deathblows, one file each in data/finishers/. A random one that fits is used,
## never the same twice in a row for the same kind of enemy.
##
##   kinds  - enemies it works on (shade, boss, crawler, flyer)
##   weapon - the weapon that performs it
##   needs  - optional: "air" (he is off the ground) or "parry" (straight after a parry);
##            when one of these fits, it is used instead of the ordinary ones
##   clip   - the hero animation          time  - length in seconds
##   hit    - when the blow lands         fx    - slash effect drawn on the enemy (SlashFx)
##   react  - how the enemy's body goes   zoom / shake / stop - the camera beat
##   path   - [time, x, y]: x is measured from the enemy along the hero's facing (negative =
##            short of it), y from where the hero started. "air": y follows the enemy's height.


static func kind_of(target: Object) -> String:
	if target is Flyer:
		return "flyer"
	if target is Creature:
		return "crawler"
	if "is_boss" in target and target.is_boss:
		return "boss"
	return "shade"


static func _fitting(kind: String, weapon: String, needs: String) -> Array:
	var out := []
	for f in MoveLib.all("finishers").values():
		if kind in f["kinds"] and f.get("weapon", "katana") == weapon and f.get("needs", "") == needs and MoveLib.enabled("finishers", f["id"]):
			out.append(f)
	out.sort_custom(func (a, b): return int(a.get("order", 0)) < int(b.get("order", 0)))
	return out


## `last` remembers the previous choice for each kind; it is updated here.
## `context` lists what is true now ("air", "parry"), most important first.
static func pick(kind: String, last: Dictionary, weapon: String = "katana", context: Array = []) -> Dictionary:
	var list := []
	for needs in context + [""]:
		list = _fitting(kind, weapon, needs)
		if not list.is_empty():
			break
	if list.is_empty():
		list = _fitting(kind, "katana", "")
	if list.is_empty():  # every deathblow removed: a plain one, so the game still works
		return {"name": "Cut", "clip": "swing", "time": 0.5, "hit": 0.14, "fx": "cross", "react": "fall", "zoom": 1.1, "shake": 1.0, "stop": 0.08, "path": [[0.14, -44, 0], [0.5, -44, 0]]}
	var names := list.map(func (f): return f["name"])
	var before: int = names.find(last.get(kind, ""))
	var i := randi() % list.size()
	if before >= 0 and list.size() > 1:
		i = (before + 1 + randi() % (list.size() - 1)) % list.size()
	last[kind] = list[i]["name"]
	return list[i]

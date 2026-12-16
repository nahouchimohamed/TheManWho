class_name MoveLib
extends RefCounted

## Every attack, weapon, deathblow and ability is its own file:
##   data/moves/<id>.json       one attack: timing, hitbox, damage, animation, effect
##   data/weapons/<id>.json     which moves a weapon uses; it shows up on the wheel
##   data/finishers/<id>.json   one deathblow (see Finishers)
##   scripts/abilities/<id>.gd  one ability (see Ability)
## To remove one, delete its file, or set "enabled": false. To restyle it, edit it.

static var _cache := {}
static var off := {}    # "moves/katana_3" -> true: switched off while playing (sandbox)


static func _files(dir: String, ext: String) -> Array:
	var out := []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		var n := f.trim_suffix(".remap").trim_suffix("c") if ext == ".gd" else f
		if n.ends_with(ext) and not dir.path_join(n) in out:
			out.append(dir.path_join(n))
	out.sort()
	return out


static func all(kind: String) -> Dictionary:
	if not _cache.has(kind):
		var found := {}
		for path in _files("res://data/" + kind, ".json"):
			var data = JSON.parse_string(FileAccess.get_file_as_string(path))
			if not data is Dictionary:
				push_warning("MoveLib: %s is not valid JSON; skipped" % path)
				continue
			var id: String = path.get_file().trim_suffix(".json")
			data["id"] = id
			found[id] = data
		_cache[kind] = found
	return _cache[kind]


static func enabled(kind: String, id: String) -> bool:
	var d: Dictionary = all(kind).get(id, {})
	return not d.is_empty() and bool(d.get("enabled", true)) and not off.has(kind + "/" + id)


static func toggle(kind: String, id: String) -> void:
	var key := kind + "/" + id
	if off.has(key):
		off.erase(key)
	else:
		off[key] = true


## The move, or {} when it is missing or switched off.
static func move(id: String) -> Dictionary:
	return all("moves")[id] if id != "" and enabled("moves", id) else {}


static func weapon(id: String) -> Dictionary:
	return all("weapons").get(id, {})


## Weapons on the wheel, in order.
static func wheel() -> Array:
	var out := all("weapons").values().filter(func (w): return enabled("weapons", w["id"]) and not w.get("hidden", false))
	out.sort_custom(func (a, b): return int(a.get("order", 0)) < int(b.get("order", 0)))
	return out


static func abilities() -> Array:
	var out := []
	for path in _files("res://scripts/abilities", ".gd"):
		if path.get_file() == "ability.gd":
			continue
		var script: GDScript = load(path)
		if script:
			out.append(script.new())
	return out


static func reload() -> void:
	_cache.clear()

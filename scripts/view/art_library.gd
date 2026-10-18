class_name ArtLibrary
extends RefCounted

## Builds the art for every role from data/art_set.cfg. Gameplay asks for a role
## ("player", "shade", "boss", "villager") or a level id; the active set decides what
## draws it. Switch sets by editing [art] active=..., or per run with --art=<set>.
##
## A role entry may be:
##   "res://...gd"    a script extending CharacterView (or LevelArt for levels)
##   "res://...tscn"  a scene whose root extends CharacterView / LevelArt
##   { "sheet": ... } settings for a SheetView (frame-animated sprite sheet)
##   "" or missing    BlankView greybox

const CONFIG_PATH := "res://data/art_set.cfg"

static var override_set := ""
static var _cfg: ConfigFile


static func active_set() -> String:
	if override_set != "":
		return override_set
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--art="):
			return a.substr(6)
	return str(_config().get_value("art", "active", "ink"))


static func _config() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		var err := _cfg.load(CONFIG_PATH)
		if err != OK:
			push_warning("ArtLibrary: %s missing, using greybox art" % CONFIG_PATH)
	return _cfg


static func _entry(key: String):
	var set_name := active_set()
	var cfg := _config()
	if cfg.has_section_key(set_name, key):
		return cfg.get_value(set_name, key)
	return ""


static func make_view(role: String) -> CharacterView:
	var e = _entry(role)
	var view: CharacterView = null
	if e is Dictionary:
		view = SheetView.new()
		view.setup(e)
	elif e is String and e.ends_with(".gd"):
		view = _new_from(e)
	elif e is String and e.ends_with(".tscn"):
		view = load(e).instantiate()
	elif e is String and e.ends_with(".json"):
		var strip := StripView.new()
		view = strip if strip.setup(e) else null
	if view == null:
		view = BlankView.new()
	view.name = "View"
	return view


static func make_level_art(level_id: String) -> LevelArt:
	var e = _entry("level_" + level_id)
	var art: LevelArt = null
	if e is String and e.ends_with(".gd"):
		art = _new_from(e)
	elif e is String and e.ends_with(".tscn"):
		art = load(e).instantiate()
	if art == null:
		art = LevelArt.new()
	art.name = "LevelArt"
	return art


## Full-screen art behind a menu screen (e.g. "title"). Always returns a Control.
static func make_screen_art(screen_id: String) -> Control:
	var e = _entry("screen_" + screen_id)
	var art: Control = null
	if e is String and e.ends_with(".gd"):
		art = _new_from(e) as Control
	elif e is String and e.ends_with(".tscn"):
		art = load(e).instantiate() as Control
	if art == null:
		var plain := ColorRect.new()
		plain.color = Color(0.2, 0.2, 0.22)
		art = plain
	art.name = "ScreenArt"
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art


## The UI Theme of the active set (key ui_theme), or null when the set has none.
## Menus and the HUD keep their built-in look when this returns null.
static func ui_theme() -> Theme:
	var e = _entry("ui_theme")
	if e is String and e != "" and ResourceLoader.exists(e):
		return load(e) as Theme
	return null


static func _new_from(path: String) -> Object:
	var script := load(path) as Script
	if script == null or not script.can_instantiate():
		push_error("ArtLibrary: cannot use %s, falling back to greybox" % path)
		return null
	return script.new()

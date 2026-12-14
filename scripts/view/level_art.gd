class_name LevelArt
extends Node2D

## The only way gameplay talks to a level's art (backgrounds, props, mood).
## Chosen per level in data/art_set.cfg; replaceable without touching arena.gd.
##
##   build(arena, layout)   - dress the level; layout gives gameplay positions
##                            (ground_y, torii_x, villager_x, boss_x, ...)
##   set_mood(name, amount) - "dim" darkens the world (villager's death)
##   make_pickup(id, pos)   - the visual for a pickup the gameplay spawns

var _mood: CanvasModulate


func build(arena: Node2D, _layout: Dictionary) -> void:
	_mood = CanvasModulate.new()
	_mood.name = "Mood"
	_mood.color = Color.WHITE
	arena.add_child(_mood)
	if get_script() == LevelArt:
		# Greybox: just a floor, so the level stays readable with no art at all.
		var floor_rect := ColorRect.new()
		floor_rect.color = Color(0.45, 0.45, 0.48)
		floor_rect.position = Vector2(-600, float(_layout.get("ground_y", 366.0)))
		floor_rect.size = Vector2(4200, 800)
		floor_rect.z_index = -1
		arena.add_child(floor_rect)


func set_mood(mood: String, amount: float, seconds: float = 1.2) -> void:
	if mood == "dim" and _mood:
		var c := Color(1.0 - amount * 0.7, 1.0 - amount * 0.75, 1.0 - amount * 0.7)
		_mood.create_tween().tween_property(_mood, "color", c, seconds)


func make_pickup(_id: String, pos: Vector2) -> Node2D:
	var root := Node2D.new()
	root.global_position = pos
	var blade := ColorRect.new()
	blade.color = Color(0.85, 0.86, 0.9)
	blade.size = Vector2(56, 4)
	blade.position = Vector2(-28, -2)
	root.add_child(blade)
	return root

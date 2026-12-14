extends LevelArt

## The earlier slate/pixel dressing of the Torii Path, kept as the "classic" art set.

func build(arena: Node2D, layout: Dictionary) -> void:
	super.build(arena, layout)
	LevelDressing.build(arena, layout["ground_y"], layout["torii_x"])


func make_pickup(id: String, pos: Vector2) -> Node2D:
	if id == "ashen_blade":
		return LevelDressing.make_blade_pickup(pos)
	return super.make_pickup(id, pos)

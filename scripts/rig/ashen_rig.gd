class_name AshenRig
extends FoeRig

## The Ashen Blade: a tall swordsman in pale ash-grey robes with a long white mane
## and a tattered grey sash. Bigger, lighter and longer-bladed than the shades.

var _mane := PackedVector2Array()


func _init() -> void:
	S = 1.6
	HAORI = Color(0.7, 0.69, 0.67)
	HAORI_SOFT = Color(0.8, 0.79, 0.77)
	HAKAMA = Color(0.2, 0.2, 0.21)
	HAKAMA_BACK = Color(0.13, 0.13, 0.14)
	BACK_LIMB = Color(0.5, 0.49, 0.48)
	OBI = Color(0.62, 0.12, 0.1)
	LACQUER = Color(0.14, 0.14, 0.14)
	SKIN = Color(0.9, 0.89, 0.86)
	SKIN_SHADE = Color(0.66, 0.65, 0.62)
	HAIR = Color(0.93, 0.93, 0.92)
	BLADE = 40.0
	has_back_sword = false
	has_scarf = false


func _draw_head() -> void:
	var head: Vector2 = _j["head"]
	var ha: float = _j["head_a"]
	_at(head, ha)
	# Long mane falling down the back, swinging with the hair spring.
	var sway := _hair * 0.35
	for k in 4:
		var y0 := -7.5 + k * 3.0
		var root := Vector2(-4.0 - k * 0.6, y0)
		var mid := root + Vector2(-5.0 - sway * 0.3, 8.0 + k)
		var tip := mid + Vector2(-4.0 - sway * 0.6, 9.0 - k * 1.5)
		_tube(PackedVector2Array([root, mid, tip]), [2.8, 2.0, 0.3], HAIR.darkened(0.04 * k))
	# Face: older, gaunt, a thin moustache.
	_blob(PackedVector2Array([
		Vector2(-5, -5), Vector2(-1, -8.2), Vector2(4.5, -7.2), Vector2(7.0, -3.4), Vector2(7.2, -0.6),
		Vector2(8.2, 2.0), Vector2(7.0, 3.0), Vector2(6.8, 5.4), Vector2(4.0, 7.8), Vector2(0.6, 7.6),
		Vector2(-2.8, 5.0), Vector2(-5.8, 1.6),
	]), SKIN, 3)
	_blob(PackedVector2Array([Vector2(-6.6, 3.0), Vector2(-8.0, -2.0), Vector2(-5.8, -7.2), Vector2(-0.6, -9.6),
		Vector2(5.0, -8.6), Vector2(7.2, -5.6), Vector2(3.0, -6.0), Vector2(0.0, -4.4), Vector2(-2.6, -1.6), Vector2(-4.0, 2.6)]), HAIR, 3)
	if not _ink:
		draw_line(Vector2(4.2, -3.4), Vector2(7.0, -2.4), Color(0.2, 0.2, 0.2), 0.9, true)
		draw_line(Vector2(4.8, -0.8), Vector2(6.8, -0.4), Color(0.08, 0.07, 0.07), 0.9, true)
		draw_circle(Vector2(6.0, -0.6), 0.6, Color(0.75, 0.12, 0.1))
		draw_polyline(PackedVector2Array([Vector2(4.4, 3.4), Vector2(6.4, 3.8), Vector2(8.0, 5.6)]), HAIR.darkened(0.3), 0.8, true)
		draw_polyline(PackedVector2Array([Vector2(-1.0, 1.0), Vector2(0.4, 4.0)]), SKIN_SHADE, 0.6, true)

class_name ShadeRig
extends FoeRig

## Path Shade: a masked ashigaru in a ragged black coat and a jingasa hat.
## Drawn in ink, darker than the hero; the only colour is the glow of its eyes.


func _init() -> void:
	S = 1.25
	HAORI = Color(0.08, 0.08, 0.09)
	HAORI_SOFT = Color(0.14, 0.14, 0.15)
	HAKAMA = Color(0.3, 0.3, 0.31)
	HAKAMA_BACK = Color(0.2, 0.2, 0.21)
	BACK_LIMB = Color(0.12, 0.12, 0.13)
	OBI = Color(0.42, 0.4, 0.38)
	SKIN = Color(0.86, 0.85, 0.82)
	SKIN_SHADE = Color(0.6, 0.59, 0.57)
	STEEL = Color(0.8, 0.8, 0.82)
	has_scarf = false
	has_back_sword = false
	has_sode = false
	BLADE = 30.0


func _draw_head() -> void:
	var head: Vector2 = _j["head"]
	_at(head, _j["head_a"])
	# Hood and neck cloth under the hat.
	_blob(PackedVector2Array([Vector2(-7, -3), Vector2(0, -7), Vector2(6.5, -3), Vector2(7.0, 4.0),
		Vector2(3.0, 8.5), Vector2(-4.5, 8.0), Vector2(-8.0, 3.0)]), HAORI_SOFT, 3)
	# Pale wooden mask with slit eyes.
	_blob(PackedVector2Array([Vector2(1.5, -4.5), Vector2(6.0, -3.6), Vector2(7.6, 0.5), Vector2(6.6, 5.0),
		Vector2(3.0, 6.2), Vector2(1.0, 2.0)]), SKIN, 3)
	if not _ink:
		var glow := Color(0.95, 0.2, 0.15)
		draw_line(Vector2(4.2, -0.8), Vector2(7.0, -0.2), glow, 1.1, true)
		draw_circle(Vector2(6.0, -0.4), 0.9, Color(1.0, 0.55, 0.4))
		draw_line(Vector2(4.0, 3.4), Vector2(6.4, 3.2), Color(0.25, 0.24, 0.24), 0.6, true)
	# Jingasa: wide, shallow conical hat.
	_blob(PackedVector2Array([Vector2(-13.0, -3.6), Vector2(-2.0, -10.5), Vector2(1.5, -11.0),
		Vector2(13.0, -3.8), Vector2(12.0, -2.4), Vector2(-12.0, -2.2)]), Color(0.16, 0.16, 0.17), 3)
	_line(Vector2(-10.0, -3.6), Vector2(11.0, -3.8), Color(0.32, 0.32, 0.33), 0.6)
	_disc(Vector2(0.0, -10.6), 1.1, RED_DARK)

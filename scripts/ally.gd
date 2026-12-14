extends Node2D

## The villager: gameplay only (health, death). Art comes from the active art set.

signal died

@export var max_health: float = 30.0

var health: float
var is_dead: bool = false
var sprite: CharacterView

@onready var label: Label = $Label


func _ready() -> void:
	health = max_health
	label.text = "Villager"
	label.position = Vector2(-40, -96)
	var old := get_node_or_null("Sprite2D")
	if old:
		old.queue_free()
	sprite = ArtLibrary.make_view("villager")
	sprite.z_index = 1
	add_child(sprite)
	sprite.play(&"idle")


func take_damage(amount: float) -> void:
	if is_dead:
		return
	health = maxf(0.0, health - amount)
	sprite.cue(&"hurt")
	if health <= 0.0:
		_die()


func _die() -> void:
	is_dead = true
	label.text = ""
	SFX.play("ally_death")
	sprite.play(&"dead", true)
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_callback(func (): died.emit())


func play_death_cinematic() -> void:
	take_damage(999.0)

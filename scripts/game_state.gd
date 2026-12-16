extends Node

## Autoload: choice flags, ending resolution and the game title the credits reveal.

signal title_changed(new_title: String)

const BASE_TITLE := "The Man Who"

## Every ending: title shown in credits, title colour, kanji splash, and the lines
## played before the title morph. Rename an ending by editing its "title" here.
const ENDINGS := {
	"kept_his_word": {
		"title": "The Man Who Kept His Word",
		"kanji": "誓",
		"color": Color(0.86, 0.78, 0.52),
		"lines": [
			"You walked the path with a blade...",
			"You held it back when it mattered.",
			"She lives. He lives. Your word held.",
		],
	},
	"lost_it_all": {
		"title": "The Man Who Lost It All",
		"kanji": "失",
		"color": Color(0.82, 0.26, 0.22),
		"lines": [
			"You walked the path with a blade...",
			"But those you vowed to protect...",
			"...are gone.",
		],
	},
	"became_the_blade": {
		"title": "The Man Who Became the Blade",
		"kanji": "刃",
		"color": Color(0.62, 0.66, 0.78),
		"lines": [
			"You took his life, then his sword.",
			"It was lighter than you feared.",
			"Now the path walks behind you.",
		],
	},
	"walked_away": {
		"title": "The Man Who Walked Away",
		"kanji": "去",
		"color": Color(0.7, 0.72, 0.68),
		"lines": [
			"The blade lay in the ash. You left it there.",
			"The villager watched you go.",
			"No one on the path remembers your name.",
		],
	},
}

const PARRY_MASTER_LINE := "Not one strike reached you without your leave."
const PARRY_MASTER_THRESHOLD := 6

## Choice flags recorded during a run.
var flags: Dictionary = {}
var current_ending: String = ""
var resolved_title: String = BASE_TITLE
var duel_won: bool = false


func _ready() -> void:
	reset_run()


func reset_run() -> void:
	flags = {
		"saved_villager": false,
		"villager_resolved": false,
		"boss_executed": false,
		"spared_boss": false,
		"took_blade": false,
		"boss_parries": 0,
	}
	current_ending = ""
	resolved_title = BASE_TITLE
	duel_won = false
	title_changed.emit(resolved_title)


func record_choice(id: String, value) -> void:
	flags[id] = value


func get_flag(id: String, default = false):
	return flags.get(id, default)


func is_parry_master() -> bool:
	return int(flags.get("boss_parries", 0)) >= PARRY_MASTER_THRESHOLD


## Map the recorded flags to an ending id. Rules are checked top to bottom.
func resolve_ending() -> String:
	if flags.get("took_blade", false):
		return "became_the_blade"
	if not flags.get("saved_villager", false):
		return "lost_it_all"
	if flags.get("spared_boss", false):
		return "kept_his_word"
	return "walked_away"


func finish_run() -> void:
	set_ending(resolve_ending())
	go_to_credits()


func set_ending(ending_id: String) -> void:
	current_ending = ending_id
	if ENDINGS.has(ending_id):
		resolved_title = ENDINGS[ending_id]["title"]
	else:
		resolved_title = BASE_TITLE
	title_changed.emit(resolved_title)


func ending_data() -> Dictionary:
	return ENDINGS.get(current_ending, ENDINGS["lost_it_all"])


func go_to_credits() -> void:
	get_tree().change_scene_to_file("res://scenes/credits.tscn")


func go_to_arena() -> void:
	reset_run()
	get_tree().change_scene_to_file("res://scenes/arena.tscn")


## New game: the Ridge tutorial first, which leads on to the Torii Path.
func go_to_ridge() -> void:
	reset_run()
	get_tree().change_scene_to_file("res://scenes/ridge.tscn")


func go_to_sandbox() -> void:
	reset_run()
	get_tree().change_scene_to_file("res://scenes/sandbox.tscn")


func go_to_title() -> void:
	get_tree().change_scene_to_file("res://scenes/title.tscn")

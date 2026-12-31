@tool
class_name EstatePreview
extends Node3D
## Shows the house in a scene of your own, as an earlier version of this project did with my_things.tscn. Models can go straight into
## lodge.tscn now. Nothing of what this shows is saved, and in the running game it takes itself away.

const GAME := "res://lodge.tscn"
const HOUSE := "res://house/house.tscn"


func _ready() -> void:
	if Engine.is_editor_hint():
		add_child((load(HOUSE) as PackedScene).instantiate(), false, INTERNAL_MODE_BACK)
	elif get_tree().current_scene == owner:
		get_tree().change_scene_to_file.call_deferred(GAME)      # this scene was started by itself: run the whole game, which loads it
	else:
		queue_free()

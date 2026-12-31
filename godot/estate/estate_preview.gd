@tool
class_name EstatePreview
extends Node3D
## Shows the estate in a scene of your own, to place things in, as an earlier version of this project did with my_things.tscn.
## Things can now be placed in main.tscn itself. Nothing of what this shows is saved, and in the running game it takes itself away.

const MAIN := "res://main.tscn"


func _ready() -> void:
	if Engine.is_editor_hint():
		_build.call_deferred()
	elif get_tree().current_scene == owner:
		# this scene was started by itself: run the whole game instead, which loads it
		get_tree().change_scene_to_file.call_deferred(MAIN)
	else:
		queue_free()


func _build() -> void:
	var main := (load(MAIN) as PackedScene).instantiate()
	var manor := main.get_node_or_null("Manor")
	if manor != null:
		main.remove_child(manor)
		add_child(manor, false, INTERNAL_MODE_BACK)
	main.free()

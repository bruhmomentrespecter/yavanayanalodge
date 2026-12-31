extends Node3D
## main.tscn is the old scene. The game is lodge.tscn now; main.tscn is only kept so that you can copy your own models out of it.


func _ready() -> void:
	push_warning("This is the old scene. The game is in lodge.tscn.")
	get_tree().change_scene_to_file.call_deferred("res://lodge.tscn")

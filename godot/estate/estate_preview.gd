@tool
class_name EstatePreview
extends Node3D
## Shows the estate in the editor's 3D view, to place things in. It is only for looking at: nothing of it is saved with the scene,
## and in the running game it takes itself away, since the game builds the real one.


func _ready() -> void:
	if Engine.is_editor_hint():
		_build.call_deferred()
	elif get_tree().current_scene == owner:
		# this scene was started by itself: run the whole game instead, which loads it
		get_tree().change_scene_to_file.call_deferred("res://main.tscn")
	else:
		queue_free()


func _build() -> void:
	var estate := EstateScene.new()
	estate.light_version = true
	add_child(estate)
	var trouble := estate.build()
	if trouble != "":
		push_warning("The estate cannot be shown yet: %s. Let the import finish, then close this scene and open it again." % trouble)
		return
	estate.set_hour("day", "off")
	estate.light_ordinary(EstateScene.v3(estate.map.room("entrance").at))
	estate.environment.fog_enabled = false
	for pane: MeshInstance3D in [estate.pool, estate.wall_mirror]:
		(pane.material_override as ShaderMaterial).set_shader_parameter("mirror_on", 0.0)
	# floors to snap to: Page Down in the editor
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(estate.map.floor_faces())
	shape.backface_collision = true
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.add_child(holder)
	add_child(body)

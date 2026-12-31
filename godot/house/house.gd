extends Node3D
## The house and its garden. Everything in it is an ordinary node below this one: move it, turn it, copy it, delete it.
## This script only sets the light for the time and weather, and hides the lower level while nobody can see it.

const Hour := preload("res://house/hour.gd")
const Room := preload("res://house/room.gd")
const FIGURE := "res://figure/figure.glb"

@export var light_map: Texture2D
@export var walls: Image
@export var environment: Environment
@export var sun: DirectionalLight3D
@export var pool: MeshInstance3D
@export var mirror: MeshInstance3D
@export var above: Node3D
@export var below: Node3D
## Water, mist and what else only belongs outdoors.
@export var outdoors: Node3D

var map: EstateMap
var hour: Hour

var _deep := false
var _reflected := Vector3.ZERO


## Physics has to have run once, or the floor is not there yet.
func setup(phone: bool) -> void:
	var rooms: Array[Room] = []
	for node in get_tree().get_nodes_in_group(&"rooms"):
		rooms.append(node as Room)
	map = EstateMap.new(light_map.get_image(), walls, get_world_3d().direct_space_state, rooms)
	if phone:
		for node in get_tree().get_nodes_in_group(&"pc_only"):
			node.free()
	_put_own_figure()


func set_hour(time: String, weather: String) -> void:
	hour = load("res://house/hours/%s_%s.tres" % [weather, time]) as Hour
	hour.show()
	environment.fog_light_color = Hour.paint(hour.horizon)
	# the light was measured for a film curve that starts 1/0.6 brighter; Godot's starts 1.8 brighter
	environment.tonemap_exposure = hour.exposure / 0.6 / 1.8
	_set_sun()


## Shows only what can be seen from there: the lower level lies out of sight of the rest.
func look_from(at: Vector3) -> void:
	var lower := map.in_lower(at)
	above.visible = not (lower and at.z < -0.6)
	outdoors.visible = above.visible
	below.visible = lower or (at.y < -1.0 and at.z > 8.0 and at.x > -3.0 and at.x < 10.0)
	if _deep != (lower and at.z < 5.0):
		_deep = not _deep
		_set_sun()


func is_deep() -> bool:
	return _deep


## Soft light for things with Godot's ordinary materials, such as models of your own, to match the room they are in.
func light_ordinary(at: Vector3) -> void:
	var roofed := map.under_roof(at.x, at.z) or _deep
	var day := 0.0 if _deep else map.daylight(at.x, at.z)
	var light := hour.sky * (0.3 + 0.6 * day) + hour.lantern * (0.22 if roofed else 0.0)
	environment.ambient_light_color = Hour.paint(light)
	# metal shows only what it reflects, so the room's light is reflected too; redrawn only when it has really changed
	if light.distance_to(_reflected) > 0.06 * light.length():
		_reflected = light
		(environment.sky.sky_material as ShaderMaterial).set_shader_parameter(&"room_light", light)
	sun.light_energy = 0.0 if roofed else 0.35 * hour.sun.x


func _set_sun() -> void:
	RenderingServer.global_shader_parameter_set(&"sun_light", Vector3.ZERO if _deep else hour.sun)


## Your own model in figure/figure.glb, if there is one, takes the place of the bowing figure in the garden living room.
func _put_own_figure() -> void:
	var stand_in := find_child("Bowing figure", true, false) as MeshInstance3D
	if stand_in == null or not ResourceLoader.exists(FIGURE):
		return
	var scene := load(FIGURE) as PackedScene
	if scene != null:
		stand_in.mesh = null
		var own := scene.instantiate()
		stand_in.add_child(own)
		if own is Node3D:
			(own as Node3D).transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, -0.01, -0.01))

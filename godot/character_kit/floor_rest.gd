class_name FloorRest
extends Node
## The manor has no collision shapes, so a physical body would fall for ever. This keeps props still, and lets one that was dropped
## fall straight down to the walkable floor and stand there. Nothing knows how high a table is: things put down there go to the floor.

const PULL := 9.8
const FASTEST := 12.0
const DEEPEST := 4.0

var _map: EstateMap
var _falling: Dictionary = {}   # body -> {speed, to}


func setup(map: EstateMap) -> void:
	_map = map


func hold(body: Node3D) -> void:
	_falling.erase(body)
	if body is RigidBody3D:
		(body as RigidBody3D).freeze = true


## level: the floor to use where nobody can walk, such as between furniture.
func drop(body: Node3D, level: float) -> void:
	hold(body)
	# upright, but turned as it was in the hand
	var size := body.global_basis.get_scale()
	body.global_basis = Basis(Vector3.UP, body.global_basis.orthonormalized().get_euler().y).scaled(size)
	var below := body.global_position.y - _lowest(body)
	_falling[body] = {speed = 0.0, to = _floor_below(body.global_position.x, body.global_position.z, body.global_position.y - below, level) + below}


func _physics_process(delta: float) -> void:
	for key: Variant in _falling.keys():
		if not is_instance_valid(key):
			_falling.erase(key)
			continue
		var body: Node3D = key
		var fall: Dictionary = _falling[body]
		fall.speed = minf(fall.speed + PULL * delta, FASTEST)
		body.global_position.y = maxf(body.global_position.y - fall.speed * delta, fall.to)
		if body.global_position.y <= fall.to:
			_falling.erase(body)


func _floor_below(x: float, z: float, y: float, level: float) -> float:
	var down := 0.0
	while down < DEEPEST:
		var ground := _map.floor_at(x, z, y - down, 0.3)
		if not is_nan(ground):
			return ground
		down += 0.25
	return level


## Height of the lowest point that can be seen.
func _lowest(body: Node3D) -> float:
	var low := INF
	var parts := body.find_children("*", "MeshInstance3D", true, false)
	if body is MeshInstance3D:
		parts.append(body)
	for node in parts:
		var part := node as MeshInstance3D
		var box := part.global_transform * part.get_aabb()
		low = minf(low, box.position.y)
	return low if low < INF else body.global_position.y

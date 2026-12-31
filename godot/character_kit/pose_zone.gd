class_name PoseZone
extends Area3D
## A place with a pose: a chair, a ledge, a wall to lean on. Give it Marker3D children: one for each place where a character's origin
## goes, facing as the character should (its +Z is the front of a model that looks along +Z), and more for hands and feet if wanted.

## The pose at every anchor.
@export var pose := ""
## Other poses for some anchors: anchor name -> pose.
@export var poses: Dictionary = {}
## Limb name in the preset -> marker name.
@export var limbs: Dictionary = {}

var _taken: Dictionary = {}   # anchor -> who


func _ready() -> void:
	# not something that the player's aim should stop at
	collision_layer = 0
	collision_mask = 0


func marker(title: String) -> Marker3D:
	return find_child(title, true, false) as Marker3D


## The anchor of that name, or the nearest free one. Null if there is none.
func take(who: Node3D, title := "") -> Marker3D:
	var best: Marker3D = null
	for node in find_children("*", "Marker3D", true, false):
		var anchor := node as Marker3D
		if limbs.values().has(str(anchor.name)) or (title != "" and anchor.name != title):
			continue
		if is_instance_valid(_taken.get(anchor)) and _taken[anchor] != who:
			continue
		if best == null or anchor.global_position.distance_to(who.global_position) < best.global_position.distance_to(who.global_position):
			best = anchor
	if best != null:
		leave(who)
		_taken[best] = who
	return best


func leave(who: Node3D) -> void:
	for anchor: Marker3D in _taken.keys():
		if _taken[anchor] == who:
			_taken.erase(anchor)


func pose_at(anchor: Marker3D) -> String:
	return str(poses.get(str(anchor.name), pose))

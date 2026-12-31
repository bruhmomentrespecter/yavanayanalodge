class_name OwnModels
extends RefCounted
## Makes the models that you placed yourself solid: nobody can walk where they stand.
## People and animals (all with a skeleton) stay open, and so does what hangs, lies flat like a rug, or is as big as a room.
## To walk through some other model, add it to the group "walk_through" (Node tab, Groups).

const OPEN := &"walk_through"
const FLAT := 0.15           # lower than this one steps over it
const OVERHEAD := 1.8        # parts that start higher than this are out of the way
const NEAR_FLOOR := 0.6      # a model stands on a floor if it is no further from it than this
const ROOM_SIZED := 8.0


static func make_solid(root: Node, map: EstateMap) -> void:
	# the parts of each model, for a table may be made of a top and four legs
	var models := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part is EstateThing or part.owner == null or part.mesh == null or not part.is_visible_in_tree():
			continue
		var model := _model_of(part)
		if not _is_open(part, model):
			models.get_or_add(model, []).append(_corners(part))
	for model: Node in models:
		_take_ground(models[model], map)


## A placed .blend or .glb owns its parts; what was put together in a scene stands by itself.
static func _model_of(part: Node) -> Node:
	var file := part.owner.scene_file_path.get_extension()
	return part if file == "tscn" or file == "scn" else part.owner


static func _is_open(part: Node, model: Node) -> bool:
	if model is Skeleton3D or not model.find_children("*", "Skeleton3D", true, false).is_empty():
		return true
	var node := part
	while node != null:
		if node.is_in_group(OPEN) or node is Skeleton3D or node is RigidBody3D or node is CharacterBody3D:
			return true
		node = node.get_parent()
	return false


## The corners of the box around a part, in the world.
static func _corners(part: MeshInstance3D) -> PackedVector3Array:
	var box := part.get_aabb()
	var corners := PackedVector3Array()
	for i in 8:
		corners.append(part.global_transform * box.get_endpoint(i))
	return corners


static func _take_ground(parts: Array, map: EstateMap) -> void:
	var foot := INF
	for corners: PackedVector3Array in parts:
		for corner in corners:
			foot = minf(foot, corner.y)
	for corners: PackedVector3Array in parts:
		var low := corners[0]
		var high := corners[0]
		var flat := PackedVector2Array()
		for corner in corners:
			low = low.min(corner)
			high = high.max(corner)
			flat.append(Vector2(corner.x, corner.z))
		if high.y - foot < FLAT or low.y - foot > OVERHEAD or maxf(high.x - low.x, high.z - low.z) > ROOM_SIZED:
			continue
		# its outline from above, cut into pieces of four corners
		var edge := Geometry2D.convex_hull(flat)
		var last := edge.size() - 1
		var quads := PackedVector2Array()
		for i in range(1, last, 2):
			quads.append_array(PackedVector2Array([edge[0], edge[i], edge[mini(i + 1, last)], edge[mini(i + 2, last)]]))
		map.take_ground(quads, foot, NEAR_FLOOR)

extends RefCounted
## Gives collision to whatever you put into the scene, so that the player bumps into it without any set-up.
## Something that has collision of its own already keeps it. Characters (anything with a skeleton) stay open.
## To walk through some other thing, add it to the group "walk_through" (Node tab, Groups).

const OPEN := &"walk_through"


static func make_solid(root: Node, house: Node) -> void:
	for node in root.find_children("*", "CSGShape3D", true, false):
		var block := node as CSGShape3D
		if block.is_root_shape() and block.is_visible_in_tree() and not _is_open(block):
			block.use_collision = true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if (house.is_ancestor_of(part) and part.mesh != null and part.mesh.resource_path.begins_with("res://house/")) or part.owner == null or part.mesh == null or not part.is_visible_in_tree() or _is_open(part):
			continue
		root.add_child(_body_of(part))


## Its own triangles, already in their place and size, as physics does not like bodies that are scaled.
static func _body_of(part: MeshInstance3D) -> StaticBody3D:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(part.global_transform * part.mesh.get_faces())
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.name = part.name + " collision"
	body.add_child(holder)
	return body


static func _is_open(part: Node) -> bool:
	# the parts of a placed .blend or .glb belong to its first node
	var model := part
	if part.owner != null and not part.owner.scene_file_path.get_extension() in ["tscn", "scn"]:
		model = part.owner
	if not model.find_children("*", "Skeleton3D", true, false).is_empty() or not model.find_children("*", "CollisionShape3D", true, false).is_empty():
		return true
	var node := part
	while node != null:
		if node.is_in_group(OPEN) or node is Skeleton3D or node is CollisionObject3D:
			return true
		node = node.get_parent()
	return false


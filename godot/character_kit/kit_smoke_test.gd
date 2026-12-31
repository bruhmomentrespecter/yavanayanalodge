class_name KitSmokeTest
extends Node3D
## A jointed figure of boxes, a prop and a pose zone in front of the player, made here and set up by the template preset.
## Tick Kit Test on the Main node to see it. The steps are in README.md.

const TEMPLATE := "res://character_kit/templates/npc_preset_template.json"
const BONES := {
	"PLACEHOLDER_ROOT": ["", Vector3(0, 0.0, 0)],
	"PLACEHOLDER_BONE_01": ["PLACEHOLDER_ROOT", Vector3(0, 1.05, 0)],
	"PLACEHOLDER_BONE_02": ["PLACEHOLDER_BONE_01", Vector3(0, 0.42, 0)],
	"PLACEHOLDER_UPPER_01": ["PLACEHOLDER_BONE_01", Vector3(-0.22, 0.28, 0)],
	"PLACEHOLDER_LOWER_01": ["PLACEHOLDER_UPPER_01", Vector3(0, -0.28, 0)],
	"PLACEHOLDER_HAND_01": ["PLACEHOLDER_LOWER_01", Vector3(0, -0.27, 0)],
	"PLACEHOLDER_CHAIN_01": ["PLACEHOLDER_BONE_01", Vector3(0.3, 0.3, 0.05)],
	"PLACEHOLDER_CHAIN_02": ["PLACEHOLDER_CHAIN_01", Vector3(0, -0.12, 0)],
	"PLACEHOLDER_CHAIN_03": ["PLACEHOLDER_CHAIN_02", Vector3(0, -0.12, 0)],
	"PLACEHOLDER_CHAIN_04": ["PLACEHOLDER_CHAIN_03", Vector3(0, -0.12, 0)],
}

var agent: NPCKitAgent
var zone: PoseZone

var _in_zone := false


func setup(walker: Walker, map: EstateMap) -> void:
	# this node stands before the player and looks back
	var ahead := Vector3(-sin(walker.yaw), 0.0, -cos(walker.yaw))
	var at := walker.at + ahead * 1.25
	var ground := map.floor_at(at.x, at.z, at.y)
	at.y = walker.at.y if is_nan(ground) else ground
	global_transform = Transform3D(Basis(Vector3.UP, walker.yaw), at)
	_add_figure()
	_add_prop()
	_add_zone()


func _add_figure() -> void:
	var model := Node3D.new()
	model.name = "TestFigure"
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	model.add_child(skeleton)
	for title: String in BONES:
		var bone := skeleton.add_bone(title)
		if BONES[title][0] != "":
			skeleton.set_bone_parent(bone, skeleton.find_bone(BONES[title][0]))
		skeleton.set_bone_rest(bone, Transform3D(Basis.IDENTITY, BONES[title][1]))
	skeleton.reset_bone_poses()
	add_child(model)
	var cloth := Color(0.3, 0.36, 0.42)
	_box(skeleton, "PLACEHOLDER_ROOT", Vector3(0.26, 0.95, 0.18), Vector3(0, 0.5, 0), cloth.darkened(0.3))
	_box(skeleton, "PLACEHOLDER_BONE_01", Vector3(0.36, 0.42, 0.2), Vector3(0, 0.15, 0), cloth)
	_box(skeleton, "PLACEHOLDER_BONE_02", Vector3(0.18, 0.22, 0.2), Vector3(0, 0.1, 0), Color(0.6, 0.55, 0.5))
	_box(skeleton, "PLACEHOLDER_UPPER_01", Vector3(0.08, 0.28, 0.08), Vector3(0, -0.14, 0), cloth.lightened(0.2))
	_box(skeleton, "PLACEHOLDER_LOWER_01", Vector3(0.07, 0.27, 0.07), Vector3(0, -0.135, 0), cloth.lightened(0.35))
	_box(skeleton, "PLACEHOLDER_HAND_01", Vector3(0.08, 0.12, 0.04), Vector3(0, -0.06, 0), Color(0.6, 0.55, 0.5))
	for i in range(1, 5):
		_box(skeleton, "PLACEHOLDER_CHAIN_0%d" % i, Vector3(0.035, 0.11, 0.035), Vector3(0, -0.06, 0), Color(0.7, 0.5, 0.2))
	var knob := MeshInstance3D.new()
	knob.name = "Knob"
	knob.mesh = _knob_mesh()
	_attach(skeleton, "PLACEHOLDER_BONE_01", knob, Vector3(0, 0.18, 0.13))
	_add_clips(model)
	agent = NPCKitAgent.new()
	agent.name = "NPCKitAgent"
	agent.preset_file = TEMPLATE
	model.add_child(agent)
	_label("2 knob: look at it, click, turn right\n3 hand: click to hold it\n4 chain: V, then walk into it", Vector3(0, 1.95, 0))


func _add_prop() -> void:
	var stand := _mesh(BoxMesh.new(), Vector3(0.22, 0.9, 0.22), Color(0.25, 0.2, 0.16))
	stand.position = Vector3(-0.65, 0.45, 0.45)
	add_child(stand)
	var prop := RigidBody3D.new()
	prop.name = "TestProp"
	prop.add_child(_mesh(BoxMesh.new(), Vector3(0.12, 0.12, 0.12), Color(0.65, 0.25, 0.2)))
	prop.add_child(_collision(0.06))
	var thing := Interactable.new()
	thing.carry = true
	thing.add_child(_collision(0.1))
	prop.add_child(thing)
	prop.position = Vector3(-0.65, 0.96, 0.45)
	add_child(prop)
	_label("1 prop: click to take, click again to drop", Vector3(-0.65, 1.25, 0.45))


func _add_zone() -> void:
	zone = PoseZone.new()
	zone.name = "TestZone"
	zone.pose = "PLACEHOLDER_POSE_B"
	zone.position = Vector3(0, 0, -0.5)
	var anchor := Marker3D.new()
	anchor.name = "PLACEHOLDER_ANCHOR_01"
	zone.add_child(anchor)
	var rest := Marker3D.new()
	rest.name = "PLACEHOLDER_LIMB_ANCHOR_01"
	rest.position = Vector3(-0.3, 1.0, 0.3)
	zone.add_child(rest)
	zone.limbs = {"PLACEHOLDER_LIMB_01": "PLACEHOLDER_LIMB_ANCHOR_01"}
	add_child(zone)
	var button := Interactable.new()
	button.reaches = false
	button.add_child(_collision(0.09))
	button.add_child(_mesh(SphereMesh.new(), Vector3.ONE * 0.1, Color(0.2, 0.5, 0.3)))
	button.position = Vector3(-1.2, 1.1, 0.3)
	add_child(button)
	button.used.connect(func(_hand: HandReach) -> void:
		if _in_zone:
			agent.leave_zone()
			_in_zone = false
		else:
			_in_zone = agent.enter_zone(zone))
	_label("5 zone: click", Vector3(-1.2, 1.3, 0.3))


## A ball with three shapes: longer to the side, flatter, taller.
func _knob_mesh() -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 0.06
	ball.height = 0.12
	ball.radial_segments = 24
	ball.rings = 12
	var whole := ball.get_mesh_arrays()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_INDEX]:
		arrays[kind] = whole[kind]
	var shapes: Array[Array] = []
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for i in 3:
		mesh.add_blend_shape("PLACEHOLDER_MORPH_0%d" % (i + 1))
		var points: PackedVector3Array = (whole[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		for k in points.size():
			var p := points[k]
			if i == 0 and p.x > 0.0:
				p.x += 0.18 * p.x / 0.06
			elif i == 1 and p.z > 0.0:
				p.z *= 0.2
			elif i == 2:
				p.y *= 1.6
			points[k] = p
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = points
		shape[Mesh.ARRAY_NORMAL] = whole[Mesh.ARRAY_NORMAL]
		shapes.append(shape)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
	mesh.surface_set_material(0, _paint(Color(0.55, 0.3, 0.55)))
	return mesh


func _add_clips(model: Node3D) -> void:
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	var library := AnimationLibrary.new()
	library.add_animation("PLACEHOLDER_CLIP_A", _clip("PLACEHOLDER_BONE_01", Vector3.FORWARD, -2.0, 2.0, 3.0))
	library.add_animation("PLACEHOLDER_CLIP_B", _clip("PLACEHOLDER_BONE_01", Vector3.RIGHT, 10.0, 14.0, 3.0))
	library.add_animation("PLACEHOLDER_CLIP_C", _clip("PLACEHOLDER_BONE_02", Vector3.UP, -25.0, 25.0, 1.6))
	library.add_animation("PLACEHOLDER_CLIP_BREATH", _clip("PLACEHOLDER_BONE_01", Vector3.RIGHT, 0.0, 1.5, 4.0))
	player.add_animation_library("", library)
	model.add_child(player)


func _clip(bone: String, axis: Vector3, low: float, high: float, seconds: float) -> Animation:
	var clip := Animation.new()
	clip.length = seconds
	clip.loop_mode = Animation.LOOP_LINEAR
	var track := clip.add_track(Animation.TYPE_ROTATION_3D)
	clip.track_set_path(track, NodePath("Skeleton3D:" + bone))
	for i in 5:
		clip.rotation_track_insert_key(track, seconds * i / 4.0, Quaternion(axis, deg_to_rad(lerpf(low, high, 0.5 - 0.5 * cos(TAU * i / 4.0)))))
	return clip


func _box(skeleton: Skeleton3D, bone: String, size: Vector3, offset: Vector3, colour: Color) -> void:
	_attach(skeleton, bone, _mesh(BoxMesh.new(), size, colour), offset)


func _attach(skeleton: Skeleton3D, bone: String, node: Node3D, offset: Vector3) -> void:
	var holder := BoneAttachment3D.new()
	skeleton.add_child(holder)
	holder.bone_name = bone
	node.position = offset
	holder.add_child(node)


func _mesh(shape: PrimitiveMesh, size: Vector3, colour: Color) -> MeshInstance3D:
	shape.material = _paint(colour)
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.scale = size
	return node


func _paint(colour: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	return paint


func _collision(radius: float) -> CollisionShape3D:
	var ball := SphereShape3D.new()
	ball.radius = radius
	var shape := CollisionShape3D.new()
	shape.shape = ball
	return shape


func _label(text: String, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 28
	label.pixel_size = 0.0015
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = at
	add_child(label)

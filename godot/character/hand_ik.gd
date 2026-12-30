class_name HandIK
extends HandReach
## The hand of a skeleton, moved by a TwoBoneIK3D (Godot 4.6 or later). Makes the nodes it needs under the skeleton.
## The built-in IK places the wrist; this works out where the wrist has to be for the palm to meet the target.

@export var skeleton: Skeleton3D
@export var upper_bone := ""
@export var lower_bone := ""
@export var hand_bone := ""
## The palm in the hand bone's own space.
@export var palm_offset := Vector3.ZERO
@export var palm_turn := Quaternion.IDENTITY
## Which way the elbow goes, in the skeleton's space. Must not be straight along the arm.
@export var elbow := Vector3(0, -0.5, -1)

var ok := false
var ik: TwoBoneIK3D
var turn: HandTurn

var _upper := -1
var _wrist_goal: Marker3D
var _pole: Marker3D


func _ready() -> void:
	if skeleton == null:
		return
	if body == null:
		body = skeleton
	_upper = BoneNames.find(skeleton, upper_bone)
	var lower := BoneNames.find(skeleton, lower_bone)
	var hand := BoneNames.find(skeleton, hand_bone)
	ok = BoneNames.chain(skeleton, upper_bone, lower_bone).size() > 1 and BoneNames.chain(skeleton, lower_bone, hand_bone).size() > 1
	if not ok:
		push_warning("HandIK: no arm %s, %s, %s" % [upper_bone, lower_bone, hand_bone])
		return
	_wrist_goal = _marker("HandIKTarget")
	_pole = _marker("HandIKPole")

	var socket := BoneAttachment3D.new()
	skeleton.add_child(socket)
	socket.bone_name = skeleton.get_bone_name(hand)
	palm = Marker3D.new()
	palm.name = "Palm"
	palm.transform = Transform3D(Basis(palm_turn), palm_offset)
	socket.add_child(palm)

	ik = TwoBoneIK3D.new()
	ik.name = "%s_IK" % name
	ik.active = false
	skeleton.add_child(ik)
	ik.setting_count = 1
	ik.set_root_bone_name(0, skeleton.get_bone_name(_upper))
	ik.set_middle_bone_name(0, skeleton.get_bone_name(lower))
	ik.set_end_bone_name(0, skeleton.get_bone_name(hand))
	ik.set_target_node(0, ik.get_path_to(_wrist_goal))
	ik.set_pole_node(0, ik.get_path_to(_pole))
	# which side of the forearm looks at the pole, in the forearm's own space at rest
	var forearm := skeleton.get_bone_global_rest(lower)
	var along := forearm.basis.inverse() * (skeleton.get_bone_global_rest(hand).origin - forearm.origin)
	var look := (forearm.basis.inverse() * elbow).slide(along.normalized())
	ik.set_pole_direction(0, SkeletonModifier3D.SECONDARY_DIRECTION_CUSTOM)
	ik.set_pole_direction_vector(0, look.normalized())

	turn = HandTurn.new()
	turn.name = "%s_Turn" % name
	turn.bone = hand
	turn.active = false
	skeleton.add_child(turn)
	CharacterRig.sort_modifiers(skeleton)

	var points: Array[Vector3] = [skeleton.get_bone_global_rest(_upper).origin, forearm.origin, skeleton.get_bone_global_rest(hand).origin]
	length = (points[0].distance_to(points[1]) + points[1].distance_to(points[2]) + palm_offset.length()) * _scale()


func origin() -> Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(_upper).origin) if ok else super()


func reach(to: Node3D, carry := false, match_turn := true) -> bool:
	return ok and super(to, carry, match_turn)


func _process(delta: float) -> void:
	if not ok:
		return
	arrive()   # the palm is where last frame's modifiers put it
	advance(delta)
	ik.active = influence > 0.0
	ik.influence = influence
	turn.active = ik.active and (turning or state == State.FREE)
	turn.influence = influence
	if not ik.active:
		return
	var hand_turn := goal_turn * palm.quaternion.inverse()
	turn.goal = hand_turn
	_wrist_goal.global_transform = Transform3D(Basis(hand_turn), goal - hand_turn * (palm_offset * _scale()))
	_pole.global_position = origin() + skeleton.global_basis.get_rotation_quaternion() * elbow.normalized() * length


func _scale() -> float:
	return skeleton.global_basis.get_scale().x


func _marker(title: String) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = title
	marker.top_level = true
	add_child(marker)
	return marker

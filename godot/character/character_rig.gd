class_name CharacterRig
extends Node3D
## One imported character. Finds the skeleton, meshes and animation player of the model below it, and adds the systems
## in the order they have to run: hands -> springs -> correctives.

## What to search for skeleton, meshes and player. Empty: this node.
@export var model: Node
@export var skeleton: Skeleton3D
@export var player: AnimationPlayer

var meshes: Array[MeshInstance3D] = []
var morphs: MorphDriver
var poses: PoseMachine


func _ready() -> void:
	if model == null:
		model = self
	if skeleton == null:
		skeleton = _first("Skeleton3D") as Skeleton3D
	if player == null:
		player = _first("AnimationPlayer") as AnimationPlayer
	if skeleton == null:
		push_warning("CharacterRig: no Skeleton3D below %s" % model.name)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node as MeshInstance3D)
	morphs = MorphDriver.new()
	morphs.name = "MorphDriver"
	morphs.meshes = meshes
	morphs.skeleton = skeleton
	add_child(morphs)
	if player != null:
		poses = PoseMachine.new()
		poses.name = "PoseMachine"
		poses.player = player
		add_child(poses)


func add_hand(side: StringName, upper: String, lower: String, hand: String, palm_offset := Vector3.ZERO) -> HandIK:
	var ik := HandIK.new()
	ik.name = "HandIK_%s" % side
	ik.side = side
	ik.skeleton = skeleton
	ik.body = self
	ik.upper_bone = upper
	ik.lower_bone = lower
	ik.hand_bone = hand
	ik.palm_offset = palm_offset
	add_child(ik)
	return ik


func add_springs(chains: Array[SpringChain]) -> SecondarySpring:
	var springs := SecondarySpring.new()
	springs.name = "SecondarySpring"
	springs.chains = chains
	skeleton.add_child(springs)
	sort_modifiers(skeleton)
	return springs


func add_correctives(rules: Array[Dictionary] = []) -> CorrectiveMorphs:
	var correctives := CorrectiveMorphs.new()
	correctives.name = "CorrectiveMorphs"
	correctives.rules = rules
	correctives.morphs = morphs
	correctives.source = model
	skeleton.add_child(correctives)
	sort_modifiers(skeleton)
	return correctives


## A socket on a bone: put props, markers or cameras under it.
func add_socket(bone: String, offset := Vector3.ZERO) -> Node3D:
	var index := BoneNames.find(skeleton, bone)
	if index < 0:
		return null
	var attachment := BoneAttachment3D.new()
	skeleton.add_child(attachment)
	attachment.bone_name = skeleton.get_bone_name(index)
	var socket := Node3D.new()
	socket.position = offset
	attachment.add_child(socket)
	return socket


## Modifiers run in the order of the tree, so springs go after hands and correctives after everything.
static func sort_modifiers(on: Skeleton3D) -> void:
	var last: Array[Node] = []
	for child in on.get_children():
		if child is SecondarySpring:
			last.append(child)
	for child in on.get_children():
		if child is SpringLimit:
			last.append(child)
	for child in on.get_children():
		if child is CorrectiveMorphs:
			last.append(child)
	for child in last:
		on.move_child(child, -1)


func _first(type: String) -> Node:
	var found := model.find_children("*", type, true, false)
	return found[0] if not found.is_empty() else null

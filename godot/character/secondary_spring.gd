class_name SecondarySpring
extends SpringBoneSimulator3D
## Loose bone chains that swing: hair, cloth, straps, tails, things hung from a belt. A child of the Skeleton3D.
## Only turns are written, so a chain's root always stays on the bone it hangs from.

const AWAY := Vector3(0, -1000, 0)   # where a ball touches nothing

@export var chains: Array[SpringChain] = []
## Metres per second, in the world.
@export var wind := Vector3.ZERO
## How much the wind comes and goes, m/s.
@export var gust := 0.0

var _time := 0.0
var _limit: SpringLimit
var _roots := PackedInt32Array()
var _external: Array[Dictionary] = []


func _ready() -> void:
	configure()


## Call again after changing chains.
func configure() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var limits := {}
	var ready_chains: Array = []
	for chain in chains:
		var bones := BoneNames.chain(skeleton, chain.root_bone, chain.end_bone)
		if chain.anchor and bones.size() > 0:
			bones.remove_at(0)   # the simulator turns its root bone too, so an anchored chain starts one bone further down
		if bones.is_empty():
			push_warning("SecondarySpring: no such chain: %s" % chain.root_bone)
			continue
		ready_chains.append([chain, bones])
	setting_count = ready_chains.size()
	_roots.clear()
	for i in ready_chains.size():
		var chain: SpringChain = ready_chains[i][0]
		var bones: PackedInt32Array = ready_chains[i][1]
		var last := bones[bones.size() - 1]
		_roots.append(bones[0])
		set_root_bone_name(i, skeleton.get_bone_name(bones[0]))
		set_end_bone_name(i, skeleton.get_bone_name(last))
		# the last bone has no next one to say where it ends: it goes on as the one before did
		set_extend_end_bone(i, true)
		set_end_bone_direction(i, BONE_DIRECTION_FROM_PARENT)
		set_end_bone_length(i, maxf(skeleton.get_bone_rest(last).origin.length(), 0.01))
		set_stiffness(i, chain.stiffness)
		set_drag(i, chain.drag)
		set_gravity(i, chain.gravity)
		set_gravity_direction(i, Vector3.DOWN)
		set_radius(i, chain.radius)
		set_enable_all_child_collisions(i, true)
		var centre := BoneNames.find(skeleton, chain.centre_bone)
		if centre >= 0:
			set_center_from(i, CENTER_FROM_BONE)
			set_center_bone_name(i, skeleton.get_bone_name(centre))
		else:
			set_center_from(i, CENTER_FROM_WORLD_ORIGIN)
		if chain.limit < 180.0:
			for bone in bones:
				limits[bone] = deg_to_rad(chain.limit)
	reset()
	if is_instance_valid(_limit):
		_limit.queue_free()
		_limit = null
	if not limits.is_empty():
		_add_limit.call_deferred(skeleton, limits)


## A ball the chains slide over. For a capsule use SpringBoneCollisionCapsule3D in the same way.
func add_ball(bone: String, ball_radius: float, offset := Vector3.ZERO) -> SpringBoneCollisionSphere3D:
	var skeleton := get_skeleton()
	var index := BoneNames.find(skeleton, bone)
	if index < 0:
		return null
	var ball := SpringBoneCollisionSphere3D.new()
	add_child(ball)
	ball.bone_name = skeleton.get_bone_name(index)
	ball.position_offset = offset
	ball.radius = ball_radius
	return ball


## A ball that follows a node outside this skeleton, such as somebody else's hand. It counts only while that node is visible and
## within reach (metres) of a chain's first bone. It goes away with the node.
func add_external_ball(node: Node3D, ball_radius: float, reach := 1.5) -> SpringBoneCollisionSphere3D:
	var ball := SpringBoneCollisionSphere3D.new()
	add_child(ball)      # without a bone it stays where it is put
	ball.top_level = true
	ball.radius = ball_radius
	ball.global_position = AWAY
	_external.append({node = node, ball = ball, reach = reach})
	return ball


func _process(delta: float) -> void:
	_move_external()
	_time += delta * 1.3
	var strength := wind.length()
	external_force = wind.normalized() * maxf(0.0, strength + gust * MorphInput.wander(_time)) if strength > 0.0 else Vector3.ZERO


func _move_external() -> void:
	var skeleton := get_skeleton()
	for i in range(_external.size() - 1, -1, -1):
		var info := _external[i]
		if not is_instance_valid(info.ball):
			_external.remove_at(i)
			continue
		if not is_instance_valid(info.node):
			info.ball.queue_free()
			_external.remove_at(i)
			continue
		var node: Node3D = info.node
		var ball: SpringBoneCollisionSphere3D = info.ball
		var near := false
		if skeleton != null and node.is_visible_in_tree():
			for root in _roots:
				near = near or skeleton.to_global(skeleton.get_bone_global_pose(root).origin).distance_to(node.global_position) < info.reach
		ball.global_position = node.global_position if near else AWAY


func _add_limit(skeleton: Skeleton3D, limits: Dictionary) -> void:
	_limit = SpringLimit.new()
	_limit.limits = limits
	skeleton.add_child(_limit)
	CharacterRig.sort_modifiers(skeleton)

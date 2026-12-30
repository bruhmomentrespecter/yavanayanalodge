class_name SecondarySpring
extends SpringBoneSimulator3D
## Loose bone chains that swing: hair, cloth, straps, tails, things hung from a belt. A child of the Skeleton3D.
## Only turns are written, so a chain's root always stays on the bone it hangs from.

@export var chains: Array[SpringChain] = []
## Metres per second, in the world.
@export var wind := Vector3.ZERO
## How much the wind comes and goes, m/s.
@export var gust := 0.0

var _time := 0.0
var _limit: SpringLimit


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
	for i in ready_chains.size():
		var chain: SpringChain = ready_chains[i][0]
		var bones: PackedInt32Array = ready_chains[i][1]
		var last := bones[bones.size() - 1]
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


func _process(delta: float) -> void:
	_time += delta * 1.3
	var strength := wind.length()
	external_force = wind.normalized() * maxf(0.0, strength + gust * MorphInput.wander(_time)) if strength > 0.0 else Vector3.ZERO


func _add_limit(skeleton: Skeleton3D, limits: Dictionary) -> void:
	_limit = SpringLimit.new()
	_limit.limits = limits
	skeleton.add_child(_limit)
	CharacterRig.sort_modifiers(skeleton)

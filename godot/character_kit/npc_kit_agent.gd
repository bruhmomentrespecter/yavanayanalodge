class_name NPCKitAgent
extends Node3D
## Gives an imported character all the systems of res://character/, as a preset says. Add it below the model, choose a preset, done.

signal entered(zone: PoseZone)
signal left(zone: PoseZone)

## A .json or .tres file. See character_kit/templates/.
@export_file("*.json", "*.tres") var preset_file := ""
## Or a preset made here. It goes before the file.
@export var preset: NPCKitPreset
## Where the character is from the start, if anywhere.
@export var zone: PoseZone
@export var zone_anchor := ""

var model: Node3D
var rig: CharacterRig
var springs: SecondarySpring
var correctives: CorrectiveMorphs
var reactions: KitReactions
var points: Dictionary = {}   # id -> BodyInteractionPoint
var limbs: Dictionary = {}    # name -> HandIK

var _home := Transform3D.IDENTITY
var _in: PoseZone
var _at: Marker3D
var _settled := false
var _before := ""
var _moving: Tween


func _ready() -> void:
	add_to_group(KitData.AGENTS)
	model = self
	if find_children("*", "Skeleton3D", true, false).is_empty() and get_parent() is Node3D:
		model = get_parent() as Node3D
	if preset == null and preset_file != "":
		preset = NPCKitPreset.load_from(preset_file)
	if preset == null:
		push_warning("NPCKitAgent below %s: choose a preset" % model.name)
		return
	rig = CharacterRig.new()
	rig.name = "Rig"
	rig.model = model
	add_child(rig)
	if rig.skeleton == null:
		return
	var size := rig.skeleton.global_basis.get_scale()
	if size.distance_to(Vector3.ONE) > 0.01:
		push_warning("NPCKitAgent: the skeleton of %s has scale %s, and spring bones need 1. Set the scale in the model's import settings instead" % [model.name, size])
	_add_poses()
	_add_limbs()
	_add_springs()
	if not preset.correctives.is_empty() or not CorrectiveMorphs.rules_below(model).is_empty():
		correctives = rig.add_correctives(preset.correctives)
	for config in preset.points:
		var point := BodyInteractionPoint.mount(rig, config, reactions, limbs)
		if point != null:
			points[config.id] = point
			point.ended.connect(_hold_on)
	CharacterRig.sort_modifiers(rig.skeleton)
	for hand in get_tree().get_nodes_in_group(KitData.HANDS):
		add_player_hand(hand as Node3D)
	if zone != null:
		enter_zone.call_deferred(zone, zone_anchor, 0.0)


## Called by PlayerKit: the character's chains give way to this hand.
func add_player_hand(hand: Node3D) -> void:
	if springs != null and hand != null and preset.hand_ball > 0.0:
		springs.add_external_ball(hand, preset.hand_ball)


## Goes to an anchor of the zone, takes its pose and puts the limbs where the zone says. False if there is no free anchor of that name.
func enter_zone(to: PoseZone, anchor := "", seconds := 0.6) -> bool:
	var place := to.take(self, anchor)
	if place == null:
		return false
	if _in == null:
		_home = model.global_transform
		_before = rig.poses.current if rig != null and rig.poses != null else ""
	else:
		_let_limbs_go()
		if _in != to:
			_in.leave(self)
	_in = to
	_at = place
	_settled = false
	_go_pose(to.pose_at(place))
	var there := Transform3D(Basis(place.global_basis.get_rotation_quaternion()).scaled(model.global_basis.get_scale()), place.global_position)
	_move(there, seconds, func() -> void:
		_settled = true
		_hold_on()
		entered.emit(to))
	return true


## Back to where the character was, and to the pose it had.
func leave_zone(seconds := 0.6) -> void:
	if _in == null:
		return
	var was := _in
	_let_limbs_go()
	_in.leave(self)
	_in = null
	_at = null
	_settled = false
	_go_pose(_before)
	_move(_home, seconds, func() -> void: left.emit(was))


func _go_pose(state: String) -> void:
	if state == "" or rig == null or rig.poses == null:
		return
	if not rig.poses.go(state):
		push_warning("NPCKitAgent: no pose called %s" % state)


func _move(to: Transform3D, seconds: float, then: Callable) -> void:
	if _moving != null:
		_moving.kill()
	if seconds <= 0.0:
		model.global_transform = to
		if springs != null:
			springs.reset()
		then.call()
		return
	_moving = create_tween()
	var from := model.global_transform
	_moving.tween_method(func(share: float) -> void: model.global_transform = from.interpolate_with(to, smoothstep(0.0, 1.0, share)), 0.0, 1.0, seconds)
	_moving.tween_callback(then)


## The limbs go to the zone's markers, also again after a clasp has borrowed one.
func _hold_on() -> void:
	if _in == null or not _settled:
		return
	for limb: String in _in.limbs:
		var hand := limbs.get(limb) as HandReach
		var marker := _in.marker(str(_in.limbs[limb]))
		if hand == null or marker == null:
			push_warning("NPCKitAgent: cannot put %s at %s" % [limb, _in.limbs[limb]])
		elif hand.state == HandReach.State.FREE and not hand.reach(marker):
			push_warning("NPCKitAgent: %s is too far from %s" % [limb, marker.name])


func _let_limbs_go() -> void:
	for limb: String in _in.limbs:
		var hand := limbs.get(limb) as HandReach
		if hand != null and hand.target != null and hand.target == _in.marker(str(_in.limbs[limb])):
			hand.release()


func _add_poses() -> void:
	reactions = KitReactions.new()
	reactions.name = "Reactions"
	reactions.skeleton = rig.skeleton
	reactions.poses = rig.poses
	reactions.breath = preset.breath
	add_child(reactions)
	if not preset.breathing.is_empty():
		var breathing := Breathing.new()
		breathing.name = "Breathing"
		breathing.bones = KitData.names(preset.breathing.get("bones"))
		breathing.degrees = float(preset.breathing.get("degrees", 1.0))
		breathing.per_minute = float(preset.breathing.get("per_minute", 14.0))
		breathing.axis = KitData.vector(preset.breathing.get("axis"), Vector3.RIGHT)
		rig.skeleton.add_child(breathing)
		rig.skeleton.move_child(breathing, 0)
	if rig.poses == null:
		if not preset.states.is_empty():
			push_warning("NPCKitAgent: %s has no AnimationPlayer, so no poses" % model.name)
		return
	var states := preset.states.duplicate()
	for state: String in states:
		var clip := str(states[state].get("clip", ""))
		if clip != "" and not rig.player.has_animation(clip):
			push_warning("NPCKitAgent: %s has no animation called %s" % [model.name, clip])
	var extra: Array = [preset.breath]
	for config in preset.points:
		extra.append_array([config.reaction.get("override", {}), config.reaction.get("breath", {})])
	for info: Dictionary in extra:
		if not info.is_empty() and not rig.player.has_animation(str(info.get("clip", ""))):
			push_warning("NPCKitAgent: %s has no animation called %s" % [model.name, info.get("clip", "")])
	# a reaction may name a clip instead of a state
	for config in preset.points:
		var pose := str(config.reaction.get("pose", ""))
		if pose != "" and not states.has(pose) and rig.player.has_animation(pose):
			states[pose] = {clip = pose}
	if states.is_empty() or (preset.start_state == "" and preset.states.is_empty()):
		# without this the model would stand in its rest pose
		var first := str(rig.player.autoplay)
		for listed in rig.player.get_animation_list():
			var title := str(listed)
			if first == "" and title != "RESET" and not title.begins_with(PoseMachine.PLACEHOLDER + "/"):
				first = title
		var all := {"default": {clip = first}}
		all.merge(states)
		states = all
	rig.player.stop()
	rig.poses.define(states)
	var start := preset.start_state if states.has(preset.start_state) else str(states.keys()[0])
	rig.poses.go(start)


func _add_limbs() -> void:
	for info in preset.limbs:
		var title := str(info.get("name", ""))
		var hand := HandIK.new()
		hand.name = "HandIK_" + title.validate_node_name()
		hand.side = title
		hand.skeleton = rig.skeleton
		hand.body = rig
		hand.upper_bone = str(info.get("upper", ""))
		hand.lower_bone = str(info.get("lower", ""))
		hand.hand_bone = str(info.get("end", ""))
		hand.palm_offset = KitData.vector(info.get("palm"))
		hand.elbow = KitData.vector(info.get("elbow"), hand.elbow)
		rig.add_child(hand)
		if hand.ok:
			limbs[title] = hand


func _add_springs() -> void:
	if preset.springs.is_empty():
		return
	var chains: Array[SpringChain] = []
	for info in preset.springs:
		var chain := SpringChain.new()
		chain.root_bone = str(info.get("root", ""))
		var settings := info.duplicate()
		settings.erase("root")
		KitData.fill(chain, settings, "spring " + chain.root_bone)
		chains.append(chain)
	springs = rig.add_springs(chains)
	springs.wind = preset.wind
	springs.gust = preset.gust
	for info in preset.spring_balls:
		if springs.add_ball(str(info.get("bone", "")), float(info.get("radius", 0.1)), KitData.vector(info.get("offset"))) == null:
			push_warning("NPCKitAgent: no bone called %s for a spring ball" % info.get("bone", ""))

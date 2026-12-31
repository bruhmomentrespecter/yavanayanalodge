class_name BodyInteractionPoint
extends Interactable
## An Interactable on a bone. What it does while a hand has it comes from an InteractionPointConfig.
##
##     var point := BodyInteractionPoint.mount(rig, config)
##
## The hand is locked to the grip, so its palm cannot show where the player wants to go. That is what _lead is for: the place
## where the hand would be if it only followed the player's body and view. Pulling and pressing are measured there, and the grip,
## with the hand on it, goes along as far as the part gives way.

signal began(hand: HandReach)
signal ended

const AWAY := Vector3(0, -1000, 0)

var config: InteractionPointConfig
var rig: CharacterRig
## Where poses, overrides and breath go; may be null.
var reactions: KitReactions
## This character's own hand for a clasp; may be null.
var limb: HandReach
## The hand that has it now.
var holder: HandReach

var _held := false
var _fade := 0.0
var _source := ""
var _keep := Vector3.ZERO      # the grip in the space of the holder's body, from when it was taken
var _lead := Marker3D.new()
var _near := Marker3D.new()    # the player's nearest hand
var _is_near := false
var _pull: MorphPull
var _pull_by := Vector3.ZERO
var _press := 0.0
var _pressing := false
var _clasp: HandClasp
var _driven: Array[int] = []   # which of config.morphs are being driven for this hold


## Null if the character has no such bone. arms: the character's hands by name, for a clasp.
static func mount(on: CharacterRig, with: InteractionPointConfig, reacts: KitReactions = null, arms := {}) -> BodyInteractionPoint:
	if on.skeleton == null or BoneNames.find(on.skeleton, with.bone) < 0:
		push_warning("BodyInteractionPoint %s: no bone called %s" % [with.id, with.bone])
		return null
	var point := BodyInteractionPoint.new()
	point.config = with
	point.rig = on
	point.reactions = reacts
	if not with.clasp.is_empty():
		point.limb = arms.get(str(with.clasp.get("limb", ""))) as HandReach
		if point.limb == null:
			push_warning("BodyInteractionPoint %s: no limb called %s, so no clasp" % [with.id, with.clasp.get("limb", "")])
	var socket := on.add_socket(with.bone, with.offset)
	socket.rotation_degrees = with.turn
	socket.add_child(point)
	return point


func _ready() -> void:
	process_priority = -20      # before clasps and hands
	name = "Point_" + config.id.validate_node_name()
	_source = "%s#%d" % [config.id, get_instance_id()]
	var ball := SphereShape3D.new()
	ball.radius = config.radius
	var holds := CollisionShape3D.new()
	holds.shape = ball
	add_child(holds)
	for marker: Marker3D in [_lead, _near]:
		marker.top_level = true
		add_child(marker)
		marker.global_position = AWAY
	enabled = config.enabled
	side = config.side
	carry = config.carry
	match_turn = config.match_turn
	reaches = config.reaches and limb == null
	grip = Marker3D.new()
	add_child(grip)
	if limb != null:
		_add_clasp()
	if not config.pull.is_empty():
		_add_pull()
	for i in config.morphs.size():
		if _is_always(i):
			_drive(i)
	used.connect(_on_used)
	held.connect(_begin)
	let_go.connect(func(_hand: HandReach) -> void:
		_finish()
		if carry:
			transform = Transform3D.IDENTITY)   # back on its bone


func is_held() -> bool:
	return _held


func _exit_tree() -> void:
	_finish()
	if is_queued_for_deletion() and is_instance_valid(rig):
		# otherwise the driver would go on asking a point that is gone
		for i in config.morphs.size():
			rig.morphs.clear(str(config.morphs[i].get("morph", "")), _source_of(i))
		rig.morphs.clear(str(config.pull.get("morph", "")), StringName(_source + "#pull"))
		rig.morphs.clear(str(config.press.get("morph", "")), StringName(_source + "#press"))


func _process(delta: float) -> void:
	if _clasp != null:
		if _clasp.is_held() and not _held:
			_begin(_clasp.first)
		elif not _clasp.on and _held:
			_finish()
	if _held and not is_instance_valid(holder):
		_finish()
	_fade = move_toward(_fade, 1.0 if _held else 0.0, delta / maxf(config.fade, 0.01))
	_find_near()
	if _held:
		_lead.global_position = holder.palm.global_position if _clasp != null else holder.body.global_transform.orthonormalized() * _keep
	elif _is_near:
		_lead.global_position = _near.global_position
	if _pull != null:
		_pull_by = KitData.vector(config.pull.get("to")) * _pull.value
	_do_press(delta)
	if _fade == 0.0 and not _held:
		for i in _driven:
			rig.morphs.clear(str(config.morphs[i].get("morph", "")), _source_of(i))
		_driven.clear()


func _begin(hand: HandReach) -> void:
	if _held:
		return
	holder = hand
	_held = true
	_keep = hand.body.global_transform.orthonormalized().affine_inverse() * grip.global_position
	_lead.global_position = grip.global_position
	if _pull != null:
		_pull.grab(_lead)
	for i in config.morphs.size():
		if not _is_always(i) and not _driven.has(i) and _drive(i):
			_driven.append(i)
	if reactions != null and not config.reaction.is_empty():
		reactions.push(self, config.reaction)
	began.emit(hand)


func _finish() -> void:
	if not _held:
		return
	_held = false
	holder = null
	if _pull != null:
		_pull.release(NAN if config.pull.get("stays", true) else 0.0)
	if is_instance_valid(reactions):
		reactions.pop(self)
	ended.emit()


func _on_used(hand: HandReach) -> void:
	if _clasp == null or hand == null or _clasp.on:
		return
	_clasp.first = hand
	_clasp.second = limb
	_clasp.start()


func _add_clasp() -> void:
	_clasp = HandClasp.new()
	_clasp.lead = float(config.clasp.get("lead", 0.5))
	_clasp.drop = float(config.clasp.get("drop", 0.3))
	_clasp.shake = float(config.clasp.get("shake", 0.0))
	add_child(_clasp)


func _add_pull() -> void:
	var morph := str(config.pull.get("morph", ""))
	var end := Marker3D.new()
	end.position = KitData.vector(config.pull.get("to"))
	add_child(end)
	_pull = MorphPull.new(self, end)
	_pull.rate = float(config.pull.get("rate", 6.0))
	_pull.settle = bool(config.pull.get("settle", true))
	if not rig.morphs.drive(morph, _pull.input, Vector2(0, 1), Vector2(0, 1), 0.0, StringName(_source + "#pull")):
		_pull = null


func _do_press(delta: float) -> void:
	grip.position = _pull_by
	if config.press.is_empty():
		return
	var axis := KitData.vector(config.press.get("axis"), Vector3.FORWARD).normalized()
	var depth := maxf(float(config.press.get("depth", 0.05)), 0.001)
	var goal := 0.0
	if _held:
		goal = clampf((to_local(_lead.global_position) - _pull_by).dot(axis) / depth, 0.0, 1.0)
	_press = lerpf(_press, goal, 1.0 - exp(-float(config.press.get("rate", 10.0)) * delta))
	grip.position += axis * depth * _press
	var morph := str(config.press.get("morph", ""))
	var source := StringName(_source + "#press")
	if _press > 0.002:
		_pressing = rig.morphs.set_value(morph, _press * float(config.press.get("weight", 1.0)), source)
	elif _pressing:
		_press = 0.0
		_pressing = false
		rig.morphs.clear(morph, source)


func _is_always(i: int) -> bool:
	return str(config.morphs[i].get("when", "held")) == "always"


func _source_of(i: int) -> StringName:
	return StringName("%s#%d" % [_source, i])


## The fade is multiplied in here, so that a shape comes and goes softly whatever drives it.
func _drive(i: int) -> bool:
	var info := config.morphs[i]
	var input := _input_of(info)
	if not input.is_valid():
		return false
	var from := KitData.pair(info.get("from"), Vector2(0.15, 0.02) if str(info.input) == "distance" else Vector2(0, 1))
	var to := KitData.pair(info.get("to"))
	var low := minf(0.0, minf(to.x, to.y))
	var high := maxf(0.0, maxf(to.x, to.y))
	if from.x == from.y or low == high:
		push_warning("BodyInteractionPoint %s: from and to need two different numbers" % config.id)
		return false
	var always := _is_always(i)
	var weight := func(delta: float) -> float:
		var share := clampf(inverse_lerp(from.x, from.y, float(input.call(delta))), 0.0, 1.0)
		return lerpf(to.x, to.y, share) * (1.0 if always else _fade)
	return rig.morphs.drive(str(info.get("morph", "")), weight, Vector2(low, high), Vector2(low, high), float(info.get("rate", 0.0)), _source_of(i))


func _input_of(info: Dictionary) -> Callable:
	match str(info.get("input", "")):
		"distance":
			return MorphInput.distance(_near, self)
		"progress":
			var end := Marker3D.new()
			end.position = KitData.vector(info.get("path"), Vector3(0, 0, 0.1))
			add_child(end)
			return MorphInput.progress(_lead, self, end)
		"effort":
			return MorphInput.effort(_lead, float(info.get("gain", 0.25)), float(info.get("decay", 0.1)), float(info.get("still", 0.1)), float(info.get("full", 2.0)))
		"flutter":
			var strength := float(info.get("strength", 1.0))
			return MorphInput.flutter(func() -> float: return strength, float(info.get("speed", 3.0)), float(info.get("seed", 0.0)))
	push_warning("BodyInteractionPoint %s: no input called %s" % [config.id, info.get("input", "")])
	return Callable()


func _find_near() -> void:
	var best := INF
	for node in get_tree().get_nodes_in_group(KitData.HANDS):
		var hand := node as Node3D
		if hand != null and hand.is_visible_in_tree() and hand.global_position.distance_to(global_position) < best:
			best = hand.global_position.distance_to(global_position)
			_near.global_position = hand.global_position
	_is_near = best < INF
	if not _is_near:
		_near.global_position = AWAY

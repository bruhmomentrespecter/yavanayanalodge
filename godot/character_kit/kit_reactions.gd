class_name KitReactions
extends Node
## What a character does while its points are held. Several may ask at once: the last one counts, and when it ends the one before does.
## When nobody asks, the pose, the overridden bones and the breath are as they were.

const RATE := 4.0      # shares per second

var poses: PoseMachine
var skeleton: Skeleton3D
## The breath without any reaction: {clip, amount}
var breath: Dictionary = {}

var _asked: Array[Dictionary] = []   # {who, what}
var _base := ""
var _posed := ""
var _over: Dictionary = {}
var _over_mix := 0.0
var _breath: Dictionary = {}
var _breath_mix := 0.0


func push(who: Object, what: Dictionary) -> void:
	pop(who)
	_asked.append({who = who, what = what})
	_pose()


func pop(who: Object) -> void:
	for i in range(_asked.size() - 1, -1, -1):
		if not is_instance_valid(_asked[i].who) or _asked[i].who == who:
			_asked.remove_at(i)
	_pose()


func _process(delta: float) -> void:
	if poses == null:
		return
	var over: Dictionary = _last("override", {})
	_over_mix = _mix(_over, over, _over_mix, delta)
	if _over_mix == 0.0 and _over != over and poses.player.has_animation(str(over.get("clip", ""))):
		_over = over
		poses.set_override(str(over.clip), KitData.names(over.get("bones")), skeleton, 0.0)
	poses.set("parameters/Override/blend_amount", _over_mix)
	var air: Dictionary = _last("breath", breath)
	_breath_mix = _mix(_breath, air, _breath_mix, delta)
	if _breath_mix == 0.0 and _breath != air and poses.player.has_animation(str(air.get("clip", ""))):
		_breath = air
		poses.set_breath(str(air.clip), 0.0)
	poses.set("parameters/Breath/add_amount", _breath_mix)


## Towards the amount that is asked for; down to nothing first if it is another clip.
func _mix(now: Dictionary, wanted: Dictionary, at: float, delta: float) -> float:
	var same: bool = not now.is_empty() and str(now.get("clip", "")) == str(wanted.get("clip", "")) and now.get("bones") == wanted.get("bones")
	return move_toward(at, float(wanted.get("amount", 1.0)) if same else 0.0, RATE * delta)


func _last(key: String, otherwise: Variant) -> Variant:
	for i in range(_asked.size() - 1, -1, -1):
		if _asked[i].what.has(key):
			return _asked[i].what[key]
	return otherwise


func _pose() -> void:
	if poses == null:
		return
	var wanted := str(_last("pose", ""))
	if wanted == _posed:
		return
	if _posed == "":
		_base = poses.current
	if wanted != "":
		if not poses.go(wanted):
			push_warning("KitReactions: no pose called %s" % wanted)
			return
	elif _base != "" and poses.current == _posed:   # unless something else has chosen a pose since
		poses.go(_base)
	_posed = wanted

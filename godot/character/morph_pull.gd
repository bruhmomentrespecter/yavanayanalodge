class_name MorphPull
extends RefCounted
## A part that a hand pulls between two places and that stays where it is left: a hood, a curtain, a lid.
##
##     var hood := MorphPull.new(hood_up, hood_down)
##     rig.morphs.drive("Hood_Down", hood.input)
##     hood.grab(hand.palm) ... hood.release()
##
## start and end are nodes on the bone that carries the part. The pull counts from where the hand took hold, so it never jumps.

var value := 0.0
var rate := 6.0
## On release go on to the nearer end; false leaves it part way.
var settle := true

var _start: Node3D
var _end: Node3D
var _hand: Node3D
var _offset := 0.0
var _goal := 0.0


func _init(start: Node3D, end: Node3D, from_value := 0.0) -> void:
	_start = start
	_end = end
	value = from_value
	_goal = from_value


func grab(hand: Node3D) -> void:
	_hand = hand
	_offset = value - MorphInput.along(hand, _start, _end)


## home: go on to this place, 0 to 1, whatever settle says.
func release(home := NAN) -> void:
	_hand = null
	if not is_nan(home):
		_goal = home
	elif settle:
		_goal = 1.0 if value >= 0.5 else 0.0


func input(delta: float) -> float:
	var held := is_instance_valid(_hand)
	if held:
		_goal = clampf(MorphInput.along(_hand, _start, _end) + _offset, 0.0, 1.0)
	value = lerpf(value, _goal, 1.0 - exp(-rate * (3.0 if held else 1.0) * delta))
	return value

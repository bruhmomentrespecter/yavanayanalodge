class_name HandReach
extends Node3D
## What HandIK and FloatingHand share: FREE -> REACHING -> HELD -> FREE. Letting go, or a target that gets too far away, eases back.

signal locked(target: Node3D)
signal released(target: Node3D)

enum State { FREE, REACHING, HELD }

@export var side: StringName
## Seconds to get there.
@export var time := 0.45
## Metres from the target that count as there.
@export var lock_distance := 0.03
## How far away a target may be to start reaching. 0: the length of the arm.
@export var reach_range := 0.0
## How much further than that it may get before the hand lets go.
@export var slack := 1.25

var state := State.FREE
var target: Node3D
## The point that meets the target. Sockets, props and other hands can use it as a target too.
var palm: Node3D
## The space the hand goes home in: the character, or the camera.
var body: Node3D
var length := 0.7
var weight := 0.0
var influence := 0.0
var goal := Vector3.ZERO
var goal_turn := Quaternion.IDENTITY
var turning := true

var _far := 0.0
var _carry := false
var _carried: Node3D
var _home: Node
var _was_frozen := false
var _keep := Transform3D.IDENTITY   # the last goal in the body's space, while the hand goes back
var _from := Transform3D.IDENTITY   # where the goal was when the hand changed its mind on the way
var _change := 1.0


## Where the reach is measured from: a shoulder or the eyes.
func origin() -> Vector3:
	return body.global_position


## carry: on arrival the target goes with the hand. match_turn: the palm also takes the target's turn. False if it is too far.
func reach(to: Node3D, carry := false, match_turn := true) -> bool:
	var most := reach_range if reach_range > 0.0 else length
	if palm == null or to == null or to.global_position.distance_to(origin()) > most:
		return false
	if state != State.FREE:
		release()
	_change = 0.0 if weight > 0.0 else 1.0
	_from = Transform3D(Basis(goal_turn), goal)
	target = to
	_far = most * slack
	_carry = carry
	turning = match_turn
	state = State.REACHING
	return true


func release() -> void:
	if state == State.FREE:
		return
	var was: Variant = target   # it may have been freed, and a typed variable would refuse that
	if is_instance_valid(_carried):
		_carried.reparent(_home if is_instance_valid(_home) else get_tree().current_scene)
		if _carried is RigidBody3D:
			(_carried as RigidBody3D).freeze = _was_frozen
	elif _carried == null:
		_stow()
	_carried = null
	state = State.FREE
	target = null
	released.emit(was if is_instance_valid(was) else null)


## Before the hand is placed: how strongly to go, and where to.
func advance(delta: float) -> void:
	var step := delta / maxf(time, 0.001)
	if state != State.FREE and not is_instance_valid(target):
		release()
	if target != null and _carried == null and target.global_position.distance_to(origin()) > _far:
		release()
	var going := target != null and _carried == null
	weight = clampf(weight + (step if going else -step), 0.0, 1.0)
	if going:
		_change = minf(_change + step, 1.0)
		goal = target.global_position
		goal_turn = _turn_of(target if turning else palm)
		if _change < 1.0:
			var k := smoothstep(0.0, 1.0, _change)
			goal = _from.origin.lerp(goal, k)
			goal_turn = _from.basis.get_rotation_quaternion().slerp(goal_turn, k)
	elif weight > 0.0:
		var home := body.global_transform.orthonormalized() * _keep
		goal = home.origin
		goal_turn = home.basis.get_rotation_quaternion()
	influence = smoothstep(0.0, 1.0, weight)


## After the hand is placed: has it arrived?
func arrive() -> void:
	if state != State.REACHING or weight < 1.0 or _change < 1.0:
		return
	if palm.global_position.distance_to(target.global_position) > lock_distance:
		return
	state = State.HELD
	if _carry:
		_stow()
		_carried = target
		_home = target.get_parent()
		if target is RigidBody3D:
			_was_frozen = (target as RigidBody3D).freeze
			(target as RigidBody3D).freeze = true
		target.reparent(palm)
	locked.emit(target)


func _stow() -> void:
	_keep = body.global_transform.orthonormalized().affine_inverse() * Transform3D(Basis(goal_turn), goal)


static func _turn_of(node: Node3D) -> Quaternion:
	return node.global_basis.get_rotation_quaternion()

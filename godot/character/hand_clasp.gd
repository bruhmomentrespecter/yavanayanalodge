class_name HandClasp
extends Node3D
## Two hands that meet: a handshake, holding hands, passing something on. Both go to one shared point.
##
##     clasp.first = player_rig_right_hand; clasp.second = npc_right_hand; clasp.start()

@export var first: HandReach
@export var second: HandReach
## 0 meets at the first, 1 at the second.
@export_range(0.0, 1.0) var lead := 0.5
## Metres below the shoulders.
@export var drop := 0.3
## Metres up and down while held.
@export var shake := 0.0
@export var shakes_per_second := 2.2
## How the second palm faces the first.
@export var second_turn := Quaternion(0, 1, 0, 0)

var on := false

var _other: Marker3D
var _time := 0.0


func _ready() -> void:
	process_priority = -10   # before the hands
	top_level = true
	_other = Marker3D.new()
	_other.quaternion = second_turn
	add_child(_other)


func is_held() -> bool:
	return on and first.state == HandReach.State.HELD and second.state == HandReach.State.HELD


func start() -> bool:
	_place(0.0)
	if not first.reach(self):
		return false
	if not second.reach(_other):
		first.release()
		return false
	on = true
	return true


func stop() -> void:
	if not on:
		return
	on = false
	if first.target == self:
		first.release()
	if second.target == _other:
		second.release()


func _process(delta: float) -> void:
	if not on:
		return
	if first.target != self or second.target != _other:
		stop()
	else:
		_place(delta)


func _place(delta: float) -> void:
	var a := first.origin()
	var b := second.origin()
	_time = _time + delta if is_held() else 0.0
	var at := a.lerp(b, lead)
	at.y += sin(_time * shakes_per_second * TAU) * shake * minf(1.0, _time * 2.0) - drop
	global_transform = Transform3D(Basis(Vector3.UP, atan2(b.x - a.x, b.z - a.z)), at)

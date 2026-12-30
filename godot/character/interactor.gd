class_name Interactor
extends ShapeCast3D
## First-person interaction: finds the Interactable in front and sends a hand to it. Make it a child of the Camera3D.
## A ShapeCast3D with a small ball forgives a slightly wrong aim, and a wall in front hides what is behind it.

signal focus_changed(thing: Interactable)

@export var left: HandReach
@export var right: HandReach
@export var reach_distance := 1.4
@export var aim_radius := 0.1

var focus: Interactable

var _busy: Dictionary = {}   # hand -> Interactable


func _ready() -> void:
	var ball := SphereShape3D.new()
	ball.radius = aim_radius
	shape = ball
	target_position = Vector3(0, 0, -reach_distance)
	collide_with_areas = true
	for hand: HandReach in [left, right]:
		if hand != null:
			hand.locked.connect(_on_locked.bind(hand))
			hand.released.connect(_on_released.bind(hand))


func _physics_process(_delta: float) -> void:
	var found: Interactable = null
	for i in get_collision_count():
		var thing := get_collider(i) as Interactable
		if thing != null and thing.enabled and not _busy.values().has(thing):
			found = thing
			break
	if found != focus:
		if is_instance_valid(focus):
			focus.focused.emit(false)
		focus = found
		if focus != null:
			focus.focused.emit(true)
		focus_changed.emit(focus)


## Uses what is in focus. True if something began.
func use(side: StringName = &"") -> bool:
	if not is_instance_valid(focus):
		return false
	var thing := focus
	var to := thing.target()
	var hand := hand_for(to, side if side != &"" else thing.side)
	if thing.reaches:
		if hand == null or not hand.reach(to, thing.carry, thing.match_turn):
			return false
		_busy[hand] = thing
	thing.used.emit(hand)
	return true


func release(side: StringName = &"") -> void:
	for hand: HandReach in [left, right]:
		if hand != null and (side == &"" or hand.side == side):
			hand.release()


## The free hand nearest to a node; side picks one.
func hand_for(node: Node3D, side: StringName = &"") -> HandReach:
	var best: HandReach = null
	for hand: HandReach in [left, right]:
		if hand == null or hand.palm == null or hand.state != HandReach.State.FREE or (side != &"" and hand.side != side):
			continue
		if best == null or hand.palm.global_position.distance_to(node.global_position) < best.palm.global_position.distance_to(node.global_position):
			best = hand
	return best


func _on_locked(_target: Node3D, hand: HandReach) -> void:
	if _busy.has(hand):
		_busy[hand].held.emit(hand)


func _on_released(_target: Node3D, hand: HandReach) -> void:
	if _busy.has(hand):
		var thing: Interactable = _busy[hand]
		_busy.erase(hand)
		if is_instance_valid(thing):
			thing.let_go.emit(hand)

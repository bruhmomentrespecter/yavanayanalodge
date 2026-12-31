class_name Interactor
extends ShapeCast3D
## First-person interaction: finds the Interactable in front and sends a hand to it. Make it a child of the Camera3D.
## A ShapeCast3D with a small ball forgives a slightly wrong aim, and a wall in front hides what is behind it.

signal focus_changed(thing: Interactable)
## The hand has it, or had it and let it go.
signal taken(thing: Interactable)
signal dropped(thing: Interactable)

@export var left: HandReach
@export var right: HandReach
@export var reach_distance := 1.4
@export var aim_radius := 0.1

var focus: Interactable
## Optional: Callable(thing: Interactable) -> bool, false for what is out of reach, such as behind a wall without a collision shape.
var allowed := Callable()

var _busy: Dictionary = {}   # hand -> Interactable
var _has: Dictionary = {}    # hands that have arrived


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
	var least := INF
	for i in get_collision_count():
		var thing := _thing_of(get_collider(i))
		if thing == null or not thing.enabled or _busy.values().has(thing) or (allowed.is_valid() and not allowed.call(thing)):
			continue
		var off := to_local(thing.global_position)
		var beside := Vector2(off.x, off.y).length()   # of several, the one closest to the line of sight
		if beside < least:
			least = beside
			found = thing
	if not is_instance_valid(focus):
		focus = null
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
		_ignore(thing, true)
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
		_has[hand] = true
		if is_instance_valid(_busy[hand]):
			_busy[hand].held.emit(hand)
			taken.emit(_busy[hand])


func _on_released(_target: Node3D, hand: HandReach) -> void:
	if _busy.has(hand):
		var was: Variant = _busy[hand]   # it may have been freed, and a typed variable would refuse that
		var had := _has.erase(hand)
		_busy.erase(hand)
		if is_instance_valid(was):
			var thing: Interactable = was
			_ignore(thing, false)
			thing.let_go.emit(hand)
			if had:
				dropped.emit(thing)


## A thing in the hand must not hide what is behind it.
func _ignore(thing: Interactable, on: bool) -> void:
	for part: Node in [thing, thing.target()]:
		if part is CollisionObject3D:
			if on:
				add_exception(part as CollisionObject3D)
			else:
				remove_exception(part as CollisionObject3D)


## The ball may meet the prop's own body before the Interactable in it.
static func _thing_of(hit: Object) -> Interactable:
	if hit is Interactable:
		return hit as Interactable
	if hit is Node:
		for child in (hit as Node).get_children():
			if child is Interactable:
				return child as Interactable
	return null

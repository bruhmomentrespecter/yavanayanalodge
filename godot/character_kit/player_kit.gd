class_name PlayerKit
extends Node
## The player's two hands. main.gd adds it once the walker stands in the estate.
## Only while the mouse is locked: left and right button use, or let go with, that hand. G uses the nearer hand, R lets go with both,
## V holds both hands out in front, to brush against things.

signal note(text: String)

const REACH := 1.3
const REST := Vector3(0.25, -0.25, -0.45)
const OUT := Vector3(0.13, -0.12, -0.62)
## Hand models of your own; without them there is a simple stand-in.
const MODELS := {&"left": "res://my_things/hand_left.glb", &"right": "res://my_things/hand_right.glb"}

var interactor := Interactor.new()
var hands: Dictionary = {}   # side -> FloatingHand
var floor_rest := FloorRest.new()
var out := false

var _walker: Walker
var _map: EstateMap


func setup(walker: Walker, map: EstateMap) -> void:
	_walker = walker
	_map = map
	add_child(floor_rest)
	floor_rest.setup(map)
	for side: StringName in MODELS:
		hands[side] = _hand(side)
	interactor.left = hands[&"left"]
	interactor.right = hands[&"right"]
	interactor.reach_distance = REACH
	interactor.allowed = _in_the_open
	interactor.focus_changed.connect(_on_focus)
	interactor.taken.connect(func(thing: Interactable) -> void:
		if thing.carry:
			floor_rest.hold(thing.target()))
	interactor.dropped.connect(func(thing: Interactable) -> void:
		if thing.carry and not thing is BodyInteractionPoint:
			floor_rest.drop(thing.target(), _walker.at.y))
	walker.camera.add_child(interactor)
	for hand: FloatingHand in hands.values():
		get_tree().call_group(KitData.AGENTS, "add_player_hand", hand)
	# whatever can be carried stays where it was put until somebody takes it
	for node in get_tree().root.find_children("*", "Area3D", true, false):
		var thing := node as Interactable
		if thing != null and thing.carry:
			floor_rest.hold(thing.target())


## Uses what is in view, or lets go. side may be empty. True if something happened.
func act(side: StringName) -> bool:
	if side != &"" and hands[side].state != HandReach.State.FREE:
		hands[side].release()
		return true
	if interactor.focus != null:
		if interactor.use(side):
			return true
		note.emit("Too far away, or no free hand")
		return true
	if side == &"":
		return let_go()
	return false


func let_go() -> bool:
	var had := false
	for hand: FloatingHand in hands.values():
		had = had or hand.state != HandReach.State.FREE
	interactor.release()
	return had


func _process(delta: float) -> void:
	for side: StringName in hands:
		var hand: FloatingHand = hands[side]
		hand.rest_position = hand.rest_position.lerp(_rest(side), 1.0 - exp(-8.0 * delta))
		hand.visible = out or hand.weight > 0.0 or hand.state != HandReach.State.FREE


func _unhandled_input(event: InputEvent) -> void:
	if _walker == null or _walker.busy:
		return
	var done := false
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var click := event as InputEventMouseButton
		if not click.pressed or not _walker.is_locked():
			return
		if click.button_index == MOUSE_BUTTON_LEFT:
			done = act(&"left")
		elif click.button_index == MOUSE_BUTTON_RIGHT:
			done = act(&"right")
	elif event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		match key.physical_keycode:
			KEY_G:
				done = act(&"")
			KEY_R:
				done = let_go()
			KEY_V:
				out = not out
				done = true
	if done:
		get_viewport().set_input_as_handled()


func _hand(side: StringName) -> FloatingHand:
	var hand := FloatingHand.new()
	hand.name = "Hand_%s" % side
	hand.side = side
	hand.reach_range = REACH
	hand.rest_position = _rest(side)
	hand.visible = false
	hand.add_child(_look(side))
	_walker.camera.add_child(hand)
	hand.add_to_group(KitData.HANDS)
	return hand


func _rest(side: StringName) -> Vector3:
	var place := OUT if out else REST
	return Vector3(-place.x, place.y, place.z) if side == &"left" else place


func _look(side: StringName) -> Node3D:
	if ResourceLoader.exists(MODELS[side]):
		var scene := load(MODELS[side]) as PackedScene
		if scene != null:
			var own := scene.instantiate() as Node3D
			if own != null:
				return own
	var shape := CapsuleMesh.new()
	shape.radius = 0.035
	shape.height = 0.16
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.62, 0.6, 0.58)
	shape.material = skin
	var stand_in := MeshInstance3D.new()
	stand_in.mesh = shape
	stand_in.rotation.x = PI / 2.0
	stand_in.position.z = 0.05
	return stand_in


## No wall between, as far as the plan knows. On the lower level the plan has only its rooms.
func _in_the_open(thing: Interactable) -> bool:
	var here := _walker.at
	var there := thing.global_position
	var lower := _map.in_lower(here)
	if lower:
		var one := _map.lower_cell(here)
		var other := _map.lower_cell(there)
		return one == other or one == -1 or other == -1
	return _map.in_view(Vector2(here.x, here.z), Vector2(there.x, there.z)) and not _map.floor_between(here, there)


func _on_focus(thing: Interactable) -> void:
	if thing != null:
		note.emit("Left or right click: use that hand   G: nearer hand   R: let go")

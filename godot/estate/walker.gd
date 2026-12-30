class_name Walker
extends Node3D
## First-person walking by touch or keyboard, on the walking grid that was exported with the estate.

const EYE := 1.62
const SPEED := 3.1
const RUN := 5.4
const BLOCKED := -32768

var camera := Camera3D.new()
var stick := TouchStick.new()

var _grid: Dictionary = {}
var _heights: PackedByteArray
var _at := Vector3.ZERO
var _move := Vector2.ZERO
var _yaw := 0.0
var _pitch := 0.0
var _look := -1      # the finger that looks


func setup(data: Dictionary) -> void:
	_grid = data.walk
	_heights = Marshalls.base64_to_raw(_grid.mm)
	_at = Vector3(data.start.x, data.start.y, data.start.z)
	_yaw = data.start.yaw
	_pitch = data.start.pitch
	camera.fov = 66.0
	camera.near = 0.08
	camera.far = 200.0
	add_child(camera)
	_place()


## Height of the floor, or NAN where one cannot stand.
func floor_at(x: float, z: float) -> float:
	var i := roundi((x - float(_grid.x)) / float(_grid.cell))
	var j := roundi((z - float(_grid.z)) / float(_grid.cell))
	if i < 0 or j < 0 or i >= int(_grid.w) or j >= int(_grid.h):
		return NAN
	var h := _heights.decode_s16((j * int(_grid.w) + i) * 2)
	return NAN if h == BLOCKED else h / 1000.0


func _ready() -> void:
	camera.current = true


func _process(delta: float) -> void:
	var wish := stick.value
	wish.x += _key(KEY_D, KEY_RIGHT) - _key(KEY_A, KEY_LEFT)
	wish.y += _key(KEY_S, KEY_DOWN) - _key(KEY_W, KEY_UP)
	wish = wish.limit_length(1.0) * (RUN if Input.is_physical_key_pressed(KEY_SHIFT) else SPEED)
	_move = _move.lerp(wish.rotated(-_yaw), 1.0 - exp(-9.0 * delta))
	var steps := maxi(1, ceili(_move.length() * delta / 0.08))
	for i in steps:
		_step(_move * delta / steps)
	var ground := floor_at(_at.x, _at.z)
	if not is_nan(ground):
		_at.y = lerpf(_at.y, ground, 1.0 - exp(-12.0 * delta))
	_place()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			if touch.index == _look:
				_look = -1
			stick.lift(touch.index)
		elif touch.position.x < get_viewport().get_visible_rect().size.x * 0.5 and stick.is_free():
			stick.press(touch.index, touch.position)
		elif _look < 0:
			_look = touch.index
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _look:
			_turn(drag.relative, 0.0052)
		else:
			stick.drag(drag.index, drag.position)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_turn(motion.relative, 0.0036)


func _turn(by: Vector2, rate: float) -> void:
	_yaw -= by.x * rate
	_pitch = clampf(_pitch - by.y * rate, -1.45, 1.45)


## Goes on, or slides along what is in the way.
func _step(by: Vector2) -> void:
	for way: Vector2 in [by, Vector2(by.x, 0.0), Vector2(0.0, by.y)]:
		if way.is_zero_approx():
			continue
		var ground := floor_at(_at.x + way.x, _at.z + way.y)
		if not is_nan(ground) and absf(ground - _at.y) < 1.05:
			_at.x += way.x
			_at.z += way.y
			return


func _place() -> void:
	camera.transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, 0.0)), _at + Vector3.UP * EYE)


func _key(one: Key, other: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(one) or Input.is_physical_key_pressed(other) else 0.0

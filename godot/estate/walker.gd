class_name Walker
extends Node3D
## First-person walking by touch, keyboard and mouse, by the web page's rules.
## The hands of the interface are elsewhere: see hud.gd.

signal seat_changed(near: bool, sitting: bool)
signal stance_changed
signal lock_changed(locked: bool)
## A short tap or click on the world, at this point of the screen.
signal tapped(where: Vector2, by_mouse: bool)

const EYE := 1.62
const EYE_LOW := 0.9
const EYE_SITTING := 0.76
const SPEED := 3.1
const RUN := 5.4
const CREEP := 1.7
const ZOOM := 2.4

var camera := Camera3D.new()
var stick := TouchStick.new()
var at := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var low := false
var closer := false
var busy := false          # someone is being spoken to: the feet stay put
var taken: Array = []      # seats with somebody on them
## Says whether something of the menu lies under a finger.
var covered := func(_where: Vector2) -> bool: return false

var _map: EstateMap
var _seats: Array = []
var _move := Vector2.ZERO
var _eye := EYE
var _zoom := 1.0
var _bob := 0.0
var _look := -1            # the finger that looks
var _tap := Vector2.ZERO   # where it went down, and when
var _tap_time := 0
var _seat: Dictionary = {}
var _stood := Vector3.ZERO
var _turn := 0.0           # time left for turning towards the view from a seat
var _near: Dictionary = {}
var _wait := 0


func setup(map: EstateMap, seats: Array) -> void:
	_map = map
	_seats = seats
	camera.near = 0.08
	camera.far = 900.0
	camera.set_cull_mask_value(2, true)
	add_child(camera)


func place(room: Dictionary) -> void:
	_seat = {}
	_eye = EYE
	low = false
	closer = false
	_move = Vector2.ZERO
	at = _nearest_floor(Vector3(room.at[0], room.at[1], room.at[2]))
	yaw = room.at[3]
	pitch = room.at[4]
	stance_changed.emit()
	_put_camera()


func toggle_seat() -> void:
	if not _seat.is_empty():
		_stand()
	elif not _near.is_empty():
		low = false
		_seat = _near
		_stood = at
		_turn = 1.0
		_move = Vector2.ZERO
		stance_changed.emit()


## Someone else has the seat now.
func leave_taken_seat() -> void:
	if taken.has(_seat):
		_stand()


func toggle_low() -> void:
	low = not low
	if low:
		_stand()
	stance_changed.emit()


func toggle_zoom() -> void:
	closer = not closer
	stance_changed.emit()


func lock_mouse(on: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	lock_changed.emit(on)


func is_locked() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	camera.current = true


func _process(delta: float) -> void:
	if _map == null:
		return
	delta = minf(delta, 0.05)
	var wish := stick.value
	if not busy:
		wish.x += _key(KEY_D) - _key(KEY_A)
		wish.y += maxf(_key(KEY_S), _key(KEY_DOWN)) - maxf(_key(KEY_W), _key(KEY_UP))
		yaw += (maxf(_key(KEY_LEFT), _key(KEY_Q)) - maxf(_key(KEY_RIGHT), _key(KEY_E))) * 1.9 * delta
	if not _seat.is_empty() and wish.length() > 0.35:
		_stand()
	if _seat.is_empty():
		_walk(wish.limit_length(1.0), delta)
	else:
		_sit(delta)
	_zoom = lerpf(_zoom, ZOOM if closer else 1.0, 1.0 - exp(-9.0 * delta))
	_put_camera()
	_wait -= 1
	if _wait <= 0:
		_wait = 6
		_look_for_seat()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			if touch.index == _look:
				_look = -1
				_tap_up(touch.position, false)
			stick.lift(touch.index)
		elif covered.call(touch.position):
			pass
		elif touch.position.x < get_viewport().get_visible_rect().size.x * 0.5 and stick.is_free():
			stick.press(touch.index, touch.position)
		elif _look < 0:
			_look = touch.index
			_tap_down(touch.position)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _look:
			_turn_by(drag.relative, 0.0052)
		else:
			stick.drag(drag.index, drag.position)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var click := event as InputEventMouseButton
		if click.pressed:
			get_window().grab_focus()   # so that the keys come here too, also inside the editor's Game tab
		if click.button_index != MOUSE_BUTTON_LEFT:
			return
		if not click.pressed:
			if not is_locked():
				_tap_up(click.position, true)
		elif is_locked():
			tapped.emit(get_viewport().get_visible_rect().size / 2.0, true)
		else:
			_tap_down(click.position)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var motion := event as InputEventMouseMotion
		if is_locked():
			_turn_by(motion.relative, 0.0021)
		elif motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_turn_by(motion.relative, 0.0036)


func _tap_down(where: Vector2) -> void:
	_tap = where
	_tap_time = Time.get_ticks_msec()


func _tap_up(where: Vector2, by_mouse: bool) -> void:
	if Time.get_ticks_msec() - _tap_time < 350 and where.distance_to(_tap) < 9.0:
		tapped.emit(where, by_mouse)


func _walk(wish: Vector2, delta: float) -> void:
	var wading := at.y < -0.5 and at.y > -2.0 and at.x > -6.6 and at.x < 1.8 and at.z < -5.9 and at.z > -14.3
	var speed := CREEP if low else (RUN if Input.is_physical_key_pressed(KEY_SHIFT) else SPEED)
	_move = _move.lerp(wish.rotated(-yaw) * speed * (0.5 if wading else 1.0), 1.0 - exp(-9.0 * delta))
	var pace := _move.length()
	if pace > 0.02:
		var steps := maxi(1, ceili(pace * delta / 0.08))
		for i in steps:
			_step(_move * delta / steps)
	var ground := _map.floor_at(at.x, at.z, at.y)
	if not is_nan(ground):
		at.y = lerpf(at.y, ground, 1.0 - exp(-9.0 * delta))
	_eye = lerpf(_eye, EYE_LOW if low else EYE, 1.0 - exp(-7.0 * delta))
	if pace > 0.3:
		_bob += delta * pace * 2.6


## Goes on, or slides along what is in the way.
func _step(by: Vector2) -> void:
	for way: Vector2 in [by, Vector2(by.x, 0.0), Vector2(0.0, by.y), by.rotated(0.7) * 0.6, by.rotated(-0.7) * 0.6, by.rotated(1.2) * 0.6, by.rotated(-1.2) * 0.6]:
		if way.length() > 0.00001 and not is_nan(_map.floor_at(at.x + way.x, at.z + way.y, at.y)):
			at.x += way.x
			at.z += way.y
			return


func _sit(delta: float) -> void:
	var g := 1.0 - exp(-5.0 * delta)
	var to := EstateScene.v3(_seat.at)
	at = at.lerp(to, g)
	_eye = lerpf(_eye, EYE_SITTING, g)
	if _turn > 0.0:
		_turn -= delta
		var view := EstateScene.v3(_seat.to) - to
		yaw = lerp_angle(yaw, atan2(-view.x, -view.z), g)
		pitch = lerpf(pitch, atan2(view.y - EYE_SITTING, Vector2(view.x, view.z).length()), g)


func _stand() -> void:
	if not _seat.is_empty():
		at = _stood
		_seat = {}


func _look_for_seat() -> void:
	var best: Dictionary = {}
	var least := 1.75
	var lower := _map.in_lower(at)
	for seat: Dictionary in _seats:
		if absf(float(seat.at[0]) - at.x) > least or absf(float(seat.at[2]) - at.z) > least or absf(float(seat.at[1]) - at.y) > 1.0 or bool(seat.den) != lower or taken.has(seat):
			continue
		var spot := EstateScene.v3(seat.at)
		var d := Vector2(spot.x - at.x, spot.z - at.z).length()
		if d < least and (_map.lower_cell(spot) == _map.lower_cell(at) if lower else _map.in_view(Vector2(at.x, at.z), Vector2(spot.x, spot.z))):
			least = d
			best = seat
	_near = best
	seat_changed.emit(not _near.is_empty(), not _seat.is_empty())


## The place itself, or the closest one to it with room for the feet.
func _nearest_floor(to: Vector3) -> Vector3:
	for ring in 16:
		for i in maxi(1, ring * 6):
			var p := Vector2(to.x, to.z) + Vector2.from_angle(TAU * i / maxi(1, ring * 6)) * ring * 0.1
			var ground := _map.floor_at(p.x, p.y, to.y)
			if not is_nan(ground):
				return Vector3(p.x, ground, p.y)
	return to


func _turn_by(by: Vector2, rate: float) -> void:
	_turn = 0.0
	yaw -= by.x * rate / _zoom
	pitch = clampf(pitch - by.y * rate / _zoom, -1.45, 1.45)


func _put_camera() -> void:
	var bob := sin(_bob) * 0.018 * minf(1.0, _move.length() / 2.0)
	camera.transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), at + Vector3.UP * (_eye + bob))
	var screen := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16, 9)
	var shape := screen.x / screen.y
	var wide := 78.0 if shape < 1.0 else (58.0 if shape > 1.9 else 66.0)
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(wide) / 2.0) / _zoom))


func _key(key: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(key) else 0.0

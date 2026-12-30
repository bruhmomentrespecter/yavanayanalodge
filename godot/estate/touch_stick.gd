class_name TouchStick
extends Control
## A thumb stick that appears where the thumb goes down.

const REACH := 70.0

var value := Vector2.ZERO

var _finger := -1
var _centre := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func is_free() -> bool:
	return _finger < 0


func press(finger: int, at: Vector2) -> void:
	_finger = finger
	_centre = at
	drag(finger, at)


func drag(finger: int, at: Vector2) -> void:
	if finger != _finger:
		return
	var pull := ((at - _centre) / REACH).limit_length(1.0)
	value = pull.normalized() * maxf(0.0, (pull.length() - 0.12) / 0.88)
	queue_redraw()


func lift(finger: int) -> void:
	if finger == _finger:
		_finger = -1
		value = Vector2.ZERO
		queue_redraw()


func _draw() -> void:
	if _finger < 0:
		return
	draw_circle(_centre, REACH, Color(1, 1, 1, 0.12))
	draw_circle(_centre + value * REACH * 0.7, REACH * 0.4, Color(1, 1, 1, 0.35))

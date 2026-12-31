class_name FloorPlan
extends Control
## The plan of the house, north at the top. Tap a room to go there.

const Room := preload("res://house/room.gd")

signal picked(room: Room)

const VIEW := Rect2(-19.0, -15.2, 38.0, 31.6)      # metres

var rooms: Array[Room] = []
var here: Room
var at := Vector3.ZERO
var yaw := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(300, 250)


func _draw() -> void:
	var paper := Color("cdbf9f")
	var ink := Color("1d1512")
	for r in rooms:
		if not r.on_plan:
			continue
		var fill := Color("d8492f") if r == here else (paper if r.number > 0 else Color("7d7564"))
		for q in r.areas:
			_box(q, fill, ink)
		if r.number == 1:
			_box(Rect2(-6.6, -14.3, 8.4, 8.4), Color("24464b"), ink)
	var font := get_theme_default_font()
	for r in rooms:
		if r.number > 0 and r.on_plan and not r.areas.is_empty():
			var q := r.areas[0]
			var middle := _to_plan(q.get_center() + Vector2(0.0, (5.0 if r.number == 1 else 0.0)))
			draw_string(font, middle + Vector2(-12, 6), str(r.number), HORIZONTAL_ALIGNMENT_CENTER, 24, 16, Color.WHITE if r == here else ink)
	var me := _to_plan(Vector2(clampf(at.x, -18.0, 18.0), clampf(at.z, -14.0, 15.0)))
	var shape := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -12), Vector2(8, 8), Vector2(0, 4), Vector2(-8, 8)]:
		shape.append(me + p.rotated(-yaw))
	draw_colored_polygon(shape, Color.WHITE)
	shape.append(shape[0])
	draw_polyline(shape, Color("d8492f"), 2.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = event.position / _scale() + VIEW.position
		for i in range(rooms.size() - 1, -1, -1):
			var r := rooms[i]
			if not r.on_plan:
				continue
			for q in r.areas:
				if q.has_point(p):
					accept_event()
					picked.emit(r)
					return


func _box(q: Rect2, fill: Color, line: Color) -> void:
	var from := _to_plan(q.position)
	var box := Rect2(from, _to_plan(q.end) - from)
	draw_rect(box, fill)
	draw_rect(box, line, false, 2.0)


func _scale() -> float:
	return minf(size.x / VIEW.size.x, size.y / VIEW.size.y)


func _to_plan(p: Vector2) -> Vector2:
	return (p - VIEW.position) * _scale()

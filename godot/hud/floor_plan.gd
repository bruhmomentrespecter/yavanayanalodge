class_name FloorPlan
extends Control
## The plan of the house, north at the top. Tap a room to go there.

signal picked(room: Dictionary)

const VIEW := Rect2(-19.0, -15.2, 38.0, 31.6)      # metres

var rooms: Array = []
var here: Dictionary = {}
var at := Vector3.ZERO
var yaw := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(300, 250)


func _draw() -> void:
	var paper := Color("cdbf9f")
	var ink := Color("1d1512")
	for r: Dictionary in rooms:
		if r.off:
			continue
		var fill := Color("d8492f") if is_same(r, here) else (paper if int(r.n) > 0 else Color("7d7564"))
		for q: Array in r.rects:
			_box(q, fill, ink)
		if int(r.n) == 1:
			_box([-6.6, 1.8, -14.3, -5.9], Color("24464b"), ink)
	var font := get_theme_default_font()
	for r: Dictionary in rooms:
		if int(r.n) > 0 and not r.off and not r.rects.is_empty():
			var q: Array = r.rects[0]
			var middle := _to_plan(Vector2((float(q[0]) + float(q[1])) / 2.0, (float(q[2]) + float(q[3])) / 2.0 + (5.0 if int(r.n) == 1 else 0.0)))
			draw_string(font, middle + Vector2(-12, 6), str(int(r.n)), HORIZONTAL_ALIGNMENT_CENTER, 24, 16, Color.WHITE if is_same(r, here) else ink)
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
			var r: Dictionary = rooms[i]
			if r.off:
				continue
			for q: Array in r.rects:
				if p.x >= q[0] and p.x <= q[1] and p.y >= q[2] and p.y <= q[3]:
					accept_event()
					picked.emit(r)
					return


func _box(q: Array, fill: Color, line: Color) -> void:
	var from := _to_plan(Vector2(q[0], q[2]))
	var box := Rect2(from, _to_plan(Vector2(q[1], q[3])) - from)
	draw_rect(box, fill)
	draw_rect(box, line, false, 2.0)


func _scale() -> float:
	return minf(size.x / VIEW.size.x, size.y / VIEW.size.y)


func _to_plan(p: Vector2) -> Vector2:
	return (p - VIEW.position) * _scale()

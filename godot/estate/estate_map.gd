@tool
class_name EstateMap
extends RefCounted
## Knows the plan: where one can stand and how high, what is under a roof, what blocks the view, and which room is where.

const BLOCKED := -32768
const SHOW_ROOM := Rect2(0.2, 0.0, 7.1, 8.5)      # x, z
const BACK_ROOM := Rect2(0.2, 8.5, 7.1, 3.35)    # behind its mirror, over the stairs down
const LOWEST := -13.2                              # the lower level's three galleries stand 3.2 m apart
const GALLERY := 3.2
const ROOM_FOR_ONE := 0.27
const STOREY := 1.9                               # a thing stops nobody on a floor further above or below it

var rooms: Array = []
var _walk: Dictionary
var _layers: Array[PackedByteArray] = []
var _bake: Dictionary
var _light: PackedByteArray
var _solid: PackedByteArray
var _hall := Vector2.ZERO


func _init(data: Dictionary, world: PackedByteArray) -> void:
	rooms = data.rooms
	_walk = data.walk
	for part: Array in _walk.layers:
		_layers.append(world.slice(int(part[0]), int(part[0]) + int(part[1])))
	_bake = data.bake
	_light = world.slice(int(_bake.rgba[0]), int(_bake.rgba[0]) + int(_bake.rgba[1]))
	_solid = world.slice(int(_bake.solid[0]), int(_bake.solid[0]) + int(_bake.solid[1]))
	_hall = Vector2(data.hall[0], data.hall[1])


## Height of the floor nearest to y, or NAN where one cannot stand.
func floor_at(x: float, z: float, y: float, most := 1.05) -> float:
	var i := roundi((x - float(_walk.x)) / float(_walk.cell))
	var j := roundi((z - float(_walk.z)) / float(_walk.cell))
	if i < 0 or j < 0 or i >= int(_walk.w) or j >= int(_walk.h):
		return NAN
	var at := (j * int(_walk.w) + i) * 2
	var best := NAN
	for layer in _layers:
		var h := layer.decode_s16(at)
		if h != BLOCKED and absf(h / 1000.0 - y) < most:
			best = h / 1000.0
			most = absf(best - y)
	return best


## Nobody can walk where a thing stands, nor closer to it than half a person's width. Corners in groups of four, x and z.
func take_ground(corners: PackedVector2Array, y: float, reach := STOREY) -> void:
	var cell := float(_walk.cell)
	var wide := int(_walk.w)
	for k in range(0, corners.size() - 3, 4):
		var quad := corners.slice(k, k + 4)
		var low := quad[0]
		var high := quad[0]
		for corner in quad:
			low = low.min(corner)
			high = high.max(corner)
		var from_i := maxi(0, floori((low.x - ROOM_FOR_ONE - float(_walk.x)) / cell))
		var to_i := mini(wide - 1, ceili((high.x + ROOM_FOR_ONE - float(_walk.x)) / cell))
		var from_j := maxi(0, floori((low.y - ROOM_FOR_ONE - float(_walk.z)) / cell))
		var to_j := mini(int(_walk.h) - 1, ceili((high.y + ROOM_FOR_ONE - float(_walk.z)) / cell))
		for n in _layers.size():
			var layer := _layers[n]
			for j in range(from_j, to_j + 1):
				for i in range(from_i, to_i + 1):
					var at := (j * wide + i) * 2
					var h := layer.decode_s16(at)
					if h != BLOCKED and absf(h / 1000.0 - y) < reach and _is_near(Vector2(float(_walk.x) + i * cell, float(_walk.z) + j * cell), quad):
						layer.encode_s16(at, BLOCKED)
			_layers[n] = layer


## The walkable floors as triangles, for whatever has to stand on them. Neighbours of one height are joined into strips.
func floor_faces() -> PackedVector3Array:
	var faces := PackedVector3Array()
	var cell := float(_walk.cell)
	var wide := int(_walk.w)
	for layer in _layers:
		for j in int(_walk.h):
			var z := float(_walk.z) + j * cell
			var from := 0
			var last := BLOCKED
			for i in wide + 1:
				var h := layer.decode_s16((j * wide + i) * 2) if i < wide else BLOCKED
				if h == last:
					continue
				if last != BLOCKED:
					var a := Vector3(float(_walk.x) + (from - 0.5) * cell, last / 1000.0, z - cell / 2.0)
					var b := Vector3(float(_walk.x) + (i - 0.5) * cell, last / 1000.0, z + cell / 2.0)
					var c := Vector3(b.x, a.y, a.z)
					var d := Vector3(a.x, a.y, b.z)
					faces.append_array(PackedVector3Array([a, c, b, a, b, d]))
				from = i
				last = h
	return faces


func light_image() -> Image:
	return Image.create_from_data(int(_bake.w), int(_bake.h), false, Image.FORMAT_RGBA8, _light.slice(0, int(_bake.w) * int(_bake.h) * 4))


func under_roof(x: float, z: float) -> bool:
	var k := _cell(x, z)
	return k >= 0 and _light[k * 4 + 2] > 0


## Share of the daylight that reaches a place, from 0 to 1.
func daylight(x: float, z: float) -> float:
	var k := _cell(x, z)
	return _light[k * 4] / 255.0 if k >= 0 else 1.0


## Whether no wall stands between two places.
func in_view(from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / 0.2)
	for i in range(1, steps):
		var p := from.lerp(to, float(i) / steps)
		var k := _cell(p.x, p.y)
		if k >= 0 and _solid[k] != 0:
			return false
	return true


func in_lower(at: Vector3) -> bool:
	return at.y < -2.1 and at.z < SHOW_ROOM.end.y


func in_show_room(at: Vector3) -> bool:
	var here := Vector2(at.x, at.z)
	return (at.y > -1.0 and SHOW_ROOM.has_point(here)) or (at.y > 0.0 and BACK_ROOM.has_point(here))


## Whether the floor of the back room lies between two places.
func floor_between(one: Vector3, other: Vector3) -> bool:
	if not BACK_ROOM.has_point(Vector2(one.x, one.z)) and not BACK_ROOM.has_point(Vector2(other.x, other.z)):
		return false
	return in_show_room(one) != in_show_room(other)


## On the lower level: x is the sector (0 to 11), y the distance outwards from the middle.
func sector(at: Vector3) -> Vector2:
	var d := Vector2(at.x, at.z) - _hall
	var k := posmod(roundi((d.angle() - PI / 2.0) / (PI / 6.0)), 12)
	return Vector2(k, d.dot(Vector2.from_angle(PI / 2.0 + k * PI / 6.0)))


## One number for each bedroom of the lower level, -1 for the open hall.
func lower_cell(at: Vector3) -> int:
	var s := sector(at)
	return -1 if s.y < 6.9 else int(s.x) + 12 * _gallery(at.y)


func room(id: String) -> Dictionary:
	for r: Dictionary in rooms:
		if r.id == id:
			return r
	return {}


func room_at(at: Vector3) -> Dictionary:
	if in_show_room(at):
		return room("show-room")
	if in_lower(at):
		var s := sector(at)
		if s.y > 6.9 and int(s.x) == 0 and at.y > -7.0:
			return room("lower-stairs")
		if s.y > 6.9 and int(s.x) != 3:
			return room("lower-room")
		return room("round-stage") if _gallery(at.y) == 0 and s.y < 5.0 else room("lower-galleries")
	for r: Dictionary in rooms:
		for q: Array in r.rects:
			if at.x >= q[0] and at.x <= q[1] and at.z >= float(q[2]) - (0.9 if int(r.n) == 1 else 0.0) and at.z <= q[3]:
				return r
	return room("garden")


func _is_near(p: Vector2, quad: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(p, quad):
		return true
	for i in 4:
		if Geometry2D.get_closest_point_to_segment(p, quad[i], quad[(i + 1) % 4]).distance_to(p) < ROOM_FOR_ONE:
			return true
	return false


func _gallery(y: float) -> int:
	return clampi(roundi((y - LOWEST) / GALLERY), 0, 2)


func _cell(x: float, z: float) -> int:
	var i := floori((x - float(_bake.x)) / float(_bake.cell))
	var j := floori((z - float(_bake.z)) / float(_bake.cell))
	return -1 if i < 0 or j < 0 or i >= int(_bake.w) or j >= int(_bake.h) else j * int(_bake.w) + i

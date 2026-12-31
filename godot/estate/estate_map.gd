class_name EstateMap
extends RefCounted
## Answers questions about the house: how high the floor is, what is under a roof, whether a wall is between two places, which room this is.

const Room := preload("res://house/room.gd")
const SHOW_ROOM := Rect2(0.2, 0.0, 7.1, 8.5)      # x, z
const BACK_ROOM := Rect2(0.2, 8.5, 7.1, 3.35)     # behind its mirror, over the stairs down
const LOWEST := -13.2                               # the lower level's three galleries stand 3.2 m apart
const GALLERY := 3.2
const HALL := Vector2(3.6, -9.2)                    # the middle of the lower level
const CORNER := Vector2(-30.0, -44.0)               # of the light map
const CELL := 0.25

var rooms: Array[Room] = []

var _light: Image      # red: share of daylight, blue: under a roof
var _walls: Image
var _space: PhysicsDirectSpaceState3D
var _person := CapsuleShape3D.new()


func _init(light: Image, walls: Image, space: PhysicsDirectSpaceState3D, places: Array[Room]) -> void:
	_light = light
	_walls = walls
	_space = space
	rooms = places
	_person.radius = 0.22
	_person.height = 1.2


## Height of whatever one would stand on, the closest to y, or NAN. It looks from a little above y down to a little below.
func floor_at(x: float, z: float, y: float, most := 1.05) -> float:
	var best := NAN
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, y + most, z), Vector3(x, y - most, z))
	for i in 8:
		var hit := _space.intersect_ray(ray)
		if hit.is_empty():
			break
		if not hit.collider is StaticBody3D:      # somebody, or a thing that can be carried
			ray.exclude = ray.exclude + [hit.rid]
			continue
		var point: Vector3 = hit.position
		var up: Vector3 = hit.normal
		if absf(up.y) > 0.5 and (is_nan(best) or absf(point.y - y) < absf(best - y)):
			best = point.y
		ray.from.y = point.y - 0.02
		if ray.from.y <= ray.to.y:
			break
	return best


## The same, but only where a person has room to stand.
func standing_at(x: float, z: float, y: float, most := 1.05) -> float:
	var ground := floor_at(x, z, y, most)
	if is_nan(ground):
		return NAN
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _person
	query.transform.origin = Vector3(x, ground + 0.3 + _person.height / 2.0, z)
	for hit in _space.intersect_shape(query, 8):
		if hit.collider is StaticBody3D:      # not the player, nor a thing that can be carried
			return NAN
	return ground


func under_roof(x: float, z: float) -> bool:
	var p := _pixel(x, z)
	return p.x >= 0 and _light.get_pixelv(p).b > 0.0


## Share of the daylight that reaches a place, from 0 to 1.
func daylight(x: float, z: float) -> float:
	var p := _pixel(x, z)
	return _light.get_pixelv(p).r if p.x >= 0 else 1.0


## Whether no wall stands between two places.
func in_view(from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / 0.2)
	for i in range(1, steps):
		var at := from.lerp(to, float(i) / steps)
		var p := _pixel(at.x, at.y)
		if p.x >= 0 and _walls.get_pixelv(p).r > 0.0:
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
	var d := Vector2(at.x, at.z) - HALL
	var k := posmod(roundi((d.angle() - PI / 2.0) / (PI / 6.0)), 12)
	return Vector2(k, d.dot(Vector2.from_angle(PI / 2.0 + k * PI / 6.0)))


## One number for each bedroom of the lower level, -1 for the open hall.
func lower_cell(at: Vector3) -> int:
	var s := sector(at)
	return -1 if s.y < 6.9 else int(s.x) + 12 * _gallery(at.y)


func room(title: String) -> Room:
	for r in rooms:
		if r.title() == title:
			return r
	return null


func room_at(at: Vector3) -> Room:
	if in_show_room(at):
		return room("Private show room")
	if in_lower(at):
		var s := sector(at)
		if s.y > 6.9 and int(s.x) == 0 and at.y > -7.0:
			return room("Stairs to the lower level")
		if s.y > 6.9 and int(s.x) != 3:
			return room("Lower bedroom")
		return room("Round stage") if _gallery(at.y) == 0 and s.y < 5.0 else room("Lower galleries")
	for r in rooms:
		if r.covers(at):
			return r
	return room("Garden glen")


func _gallery(y: float) -> int:
	return clampi(roundi((y - LOWEST) / GALLERY), 0, 2)


func _pixel(x: float, z: float) -> Vector2i:
	var p := Vector2i(((Vector2(x, z) - CORNER) / CELL).floor())
	return p if Rect2i(Vector2i.ZERO, _light.get_size()).has_point(p) else Vector2i(-1, -1)

class_name Folk
extends Node3D
## The characters: flat pictures that turn to face you and show the side you are looking at.
## Who they are, what they say and where they stand is in characters.json; README.md explains it.

const House := preload("res://house/house.gd")
const FOLDER := "res://folk/"
const CELL := 0.25
const GRID := Rect2i(0, 0, 192, 136)
const CORNER := Vector2(-19.0, -15.5)
const PACE := 0.75
const STRIDE := 0.36

## One character and where they are.
class Person:
	var info: Dictionary
	var kind: Dictionary
	var picture: MeshInstance3D
	var material: ShaderMaterial
	var shade: MeshInstance3D
	var at := Vector3.ZERO
	var lift := 0.0
	var facing := 0.0
	var path: PackedVector2Array = []
	var wait := 0.0
	var gone := 0.0

	func lies() -> bool:
		return bool(kind.get("flat", false))


var speaking: Person

var _estate: House
var _people: Array[Person] = []
var _ways := AStarGrid2D.new()
var _spots: Array = []      # for each room, the cells one can stand in


## Returns what went wrong, or nothing.
func setup(estate: House) -> String:
	_estate = estate
	var json := load(FOLDER + "characters.json") as JSON
	if json == null or not json.data is Dictionary:
		return "characters.json has a typing mistake"
	var sheet: Dictionary = json.data
	for info: Dictionary in sheet.characters:
		if not sheet.sprites.has(info.sprite):
			return "No sprite called " + str(info.sprite)
		var trouble := _add(info, sheet.sprites[info.sprite])
		if trouble != "":
			return trouble
	_map_floor()
	return ""


## Seats that a lying character takes up.
func seats_taken(seats: Array[Node3D]) -> Array[Node3D]:
	var taken: Array[Node3D] = []
	for seat in seats:
		for p in _people:
			if p.lies() and p.at.distance_to(seat.global_position) < 1.2 and Vector2(p.at.x - seat.global_position.x, p.at.z - seat.global_position.z).length() < 0.9:
				taken.append(seat)
				break
	return taken


## Whoever is close enough to talk to, or null.
func nearest(at: Vector3, yaw: float) -> Person:
	var best: Person = null
	var least := 9.0
	for p in _people:
		var d := Vector2(p.at.x - at.x, p.at.z - at.z)
		var away := d.length()
		if away > 2.3 or absf(p.at.y - at.y) > 1.3 or not _estate.map.in_view(Vector2(at.x, at.z), Vector2(p.at.x, p.at.z)):
			continue
		var aside := absf(angle_difference(yaw, atan2(-d.x, -d.y)))
		if away > 0.7 and aside > 1.15:
			continue
		if away + aside < least:
			least = away + aside
			best = p
	return best


## Whoever stands under a tap on the screen and is close enough to answer, or null.
func under_ray(from: Vector3, way: Vector3, at: Vector3) -> Person:
	var best: Person = null
	var least := INF
	for p in _people:
		if not p.picture.visible or absf(p.at.y - at.y) > 1.3 or Vector2(p.at.x - at.x, p.at.z - at.z).length() > 4.0:
			continue
		if not _estate.map.in_view(Vector2(at.x, at.z), Vector2(p.at.x, p.at.z)):
			continue
		var inward := p.picture.global_transform.affine_inverse()
		var start := inward * from
		var along := inward.basis * way
		if absf(along.z) < 0.0001:
			continue
		var t := -start.z / along.z
		var hit := start + along * t
		var box := p.picture.get_aabb()
		if t > 0.0 and t < least and hit.x > box.position.x and hit.x < box.end.x and hit.y > box.position.y and hit.y < box.end.y:
			least = t
			best = p
	return best


func hush() -> void:
	if speaking != null:
		speaking.wait = 1.5
		speaking = null


func update(at: Vector3, eye: Vector3, delta: float) -> void:
	for p in _people:
		_live(p, at, delta)
		_show(p, eye)


func _add(info: Dictionary, kind: Dictionary) -> String:
	var texture := load(FOLDER + str(kind.image)) as Texture2D
	if texture == null:
		return str(kind.image) + " did not load"
	var p := Person.new()
	p.info = info
	p.kind = kind
	p.lift = float(info.get("height_above_floor", 0.0))
	p.facing = deg_to_rad(float(info.get("facing", 0.0)))
	p.wait = 1.0 + randf() * 4.0
	var floor_y := _estate.map.floor_at(info.at[0], info.at[1], 0.0, 2.0)
	p.at = Vector3(info.at[0], 0.0 if is_nan(floor_y) else floor_y, info.at[1])
	var tall := float(kind.get("metres", 2.0))
	var quad := QuadMesh.new()
	quad.size = Vector2(tall * (texture.get_width() / float(kind.get("directions", 1))) / (texture.get_height() / float(kind.get("rows", 1))), tall)
	if not p.lies():
		quad.center_offset = Vector3(0.0, tall / 2.0, 0.0)
	p.material = (load("res://house/materials/sprite.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	p.material.set_shader_parameter("sheet", texture)
	p.material.set_shader_parameter("lying", 1.0 if p.lies() else 0.0)
	p.picture = _node(quad, p.material)
	var flat := PlaneMesh.new()
	flat.size = Vector2(0.9, 1.9) if p.lies() else Vector2(0.75, 0.75)
	p.shade = _node(flat, load("res://house/materials/foot_shadow.tres") as ShaderMaterial)
	_people.append(p)
	return ""


func _node(mesh: Mesh, material: ShaderMaterial) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	add_child(node)
	return node


func _live(p: Person, at: Vector3, delta: float) -> void:
	var d := Vector2(at.x - p.at.x, at.z - p.at.z)
	var met := speaking == p or (not p.lies() and d.length() < 1.25 and absf(at.y - p.at.y) < 1.0)
	var turn := NAN
	if bool(p.info.get("wander", false)):
		if met:
			turn = atan2(d.x, d.y)
		elif not p.path.is_empty():
			var to := p.path[0] - Vector2(p.at.x, p.at.z)
			var stride := PACE * delta
			turn = atan2(to.x, to.y)
			p.gone += stride
			if to.length() <= stride:
				p.path.remove_at(0)
				if p.path.is_empty():
					p.wait = 3.0 + randf() * 9.0
					p.gone = 0.0
			else:
				to = to.normalized() * stride
				p.at.x += to.x
				p.at.z += to.y
		else:
			p.wait -= delta
			if p.wait < 0.0 and not _spots.is_empty():
				var room: Array = _spots.pick_random()
				p.path = _route(Vector2(p.at.x, p.at.z), room.pick_random())
				p.wait = 2.0
		var ground := _estate.map.floor_at(p.at.x, p.at.z, p.at.y, 0.6)
		if not is_nan(ground):
			p.at.y = lerpf(p.at.y, ground, 1.0 - exp(-9.0 * delta))
	elif speaking == p and not p.lies():
		turn = atan2(d.x, d.y)
	if not is_nan(turn):
		p.facing = lerp_angle(p.facing, turn, 1.0 - exp(-6.0 * delta))


func _show(p: Person, eye: Vector3) -> void:
	var d := eye - p.at
	var away := Vector2(d.x, d.z).length()
	var toward := atan2(d.x, d.z)
	var columns := int(p.kind.get("directions", 1))
	var rows := int(p.kind.get("rows", 1))
	var column := posmod(roundi((toward - p.facing) / (TAU / columns)), columns)
	var row := 0
	if rows > 1 and not p.path.is_empty() and p.gone > 0.0 and speaking != p:
		row = 1 + int(p.gone / STRIDE) % (rows - 1)
	p.material.set_shader_parameter("part", Vector4(float(column) / columns, float(row) / rows, 1.0 / columns, 1.0 / rows))
	var up := p.lift + (0.12 if p.lies() else 0.0)
	p.picture.position = p.at + Vector3.UP * up
	p.picture.rotation = Vector3(-atan2(d.y - up, away) if p.lies() else 0.0, toward, 0.0)
	p.picture.visible = away > 0.42
	p.shade.position = p.at + Vector3.UP * (p.lift + 0.012)
	p.shade.rotation.y = p.facing


## Where feet can go indoors, in squares of 25 cm.
func _map_floor() -> void:
	var rects: Array = [[-1, [4.6, 7.6, -2.9, 0.0]]]
	for i in _estate.map.rooms.size():
		var r := _estate.map.rooms[i]
		if r.number > 0 and not r.private:
			for q in r.areas:
				rects.append([i, [q.position.x, q.end.x, q.position.y, q.end.y]])
	var heights := {}
	var by_room := {}
	for j in GRID.size.y:
		for i in GRID.size.x:
			var at := _at(Vector2i(i, j))
			var inside := false
			var room := -1
			for pair: Array in rects:
				var q: Array = pair[1]
				if at.x < float(q[0]) - 0.3 or at.x > float(q[1]) + 0.3 or at.y < float(q[2]) - 0.3 or at.y > float(q[3]) + 0.3:
					continue
				inside = true
				if at.x > q[0] and at.x < q[1] and at.y > q[2] and at.y < q[3]:
					room = pair[0]
			if not inside or (at.x > 0.2 and at.x < 7.3 and at.y > 0.0 and at.y < 11.9):
				continue
			var y := _estate.map.standing_at(at.x, at.y, -0.2, 1.3)
			if is_nan(y) or (y < -0.05 and at.y < -5.0 and at.x > -9.6 and at.x < 4.8) or _in_the_way(at):
				continue
			heights[Vector2i(i, j)] = y
			if room >= 0:
				if not by_room.has(room):
					by_room[room] = []
				by_room[room].append(Vector2i(i, j))
	_ways.region = GRID
	_ways.cell_size = Vector2.ONE
	_ways.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_ways.update()
	for j in GRID.size.y:
		for i in GRID.size.x:
			var here := Vector2i(i, j)
			var shut := not heights.has(here)
			if not shut:
				for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					if heights.has(here + side) and absf(float(heights[here + side]) - float(heights[here])) >= 0.3:
						shut = true
			_ways.set_point_solid(here, shut)
	_spots = by_room.values()


func _in_the_way(at: Vector2) -> bool:
	for p in _people:
		if p.lies():
			var along := Vector2(sin(p.facing), cos(p.facing))
			var d := at - Vector2(p.at.x, p.at.z)
			if (d - along * clampf(d.dot(along), -0.95, 0.95)).length() < 0.42:
				return true
	return false


func _at(cell: Vector2i) -> Vector2:
	return CORNER + (Vector2(cell) + Vector2(0.5, 0.5)) * CELL


func _route(from: Vector2, goal: Vector2i) -> PackedVector2Array:
	var start := Vector2i(((from - CORNER) / CELL).floor())
	if not GRID.has_point(start) or _ways.is_point_solid(goal):
		return PackedVector2Array()
	if _ways.is_point_solid(start):
		var found := false
		for r: int in [1, 2, 3]:
			for x in range(-r, r + 1):
				for y in range(-r, r + 1):
					var c := start + Vector2i(x, y)
					if not found and GRID.has_point(c) and not _ways.is_point_solid(c):
						start = c
						found = true
			if found:
				break
		if not found:
			return PackedVector2Array()
	var cells := _ways.get_id_path(start, goal)
	# then pull the string tight
	var path := PackedVector2Array()
	var i := 0
	while i < cells.size() - 1:
		var j := mini(cells.size() - 1, i + 40)
		while j > i + 1 and not _straight(_at(cells[i]), _at(cells[j])):
			j -= 1
		path.append(_at(cells[j]))
		i = j
	return path


func _straight(from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / 0.12)
	for i in range(1, steps):
		if _ways.is_point_solid(Vector2i(((from.lerp(to, float(i) / steps) - CORNER) / CELL).floor())):
			return false
	return true

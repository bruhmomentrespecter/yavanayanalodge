@tool
class_name EstateScene
extends Node3D
## The house and its garden. Every thing in it is a node of its own below this one; what is not a thing, such as water, sky and mist,
## is added here. In the editor it shows the estate by day; in the game main.gd calls build().

## Your own model, if there is one, takes the place of the bowing figure in the garden living room.
const FIGURE := "res://figure/figure.glb"
const FIGURE_SHAPE := &"bowing_figure"
const COLLISION := "res://estate/house_collision.tres"
const FIGURE_AT := Vector3(0.0, -0.01, -0.01)
## Water, mirrors, steam and rain are on this layer, which the mirror cameras do not see.
const UNMIRRORED := 2
const GLOBALS := {
	"ground_light": "ground", "sun_disc": "sun_disc", "sky_light": "sky", "lamp": "lamp", "zenith": "zenith", "horizon": "horizon", "far_hills": "far",
	"day_in": "day_in", "lamp_k": "lamp_k", "day_k": "day_k", "sky_k": "sky_k", "night": "night", "wetness": "wet", "ripples": "ripples",
}

## The lighter estate, made for phones. The other has sharper pictures, more plants and rounder shapes.
var light_version := OS.has_feature("mobile")
var data: Dictionary = {}
var map: EstateMap
var environment := Environment.new()
var pool: MeshInstance3D
var wall_mirror: MeshInstance3D
## The light of the present hour and weather, as in estate.json.
var hour: Dictionary = {}

var _library: EstateLibrary
var _above: Node3D              # the house and garden, and what is added to them
var _below: Node3D              # the lower level
var _extras := Node3D.new()
var _solids: StaticBody3D
var _sun := DirectionalLight3D.new()
var _deep := false
var _folded := false


func _enter_tree() -> void:
	if not Engine.is_editor_hint() or _folded:
		return
	_folded = true      # a tidy Scene list to begin with
	for group in find_children("*", "Node3D", true, false):
		if group.get_class() == "Node3D" and group.get_child_count() > 0:
			group.set_display_folded(true)


func _ready() -> void:
	if Engine.is_editor_hint():
		_show_in_editor.call_deferred()


## Returns what went wrong, or nothing.
func build() -> String:
	_library = EstateLibrary.shared
	if _library == null or _library.trouble != "" or _library.light_version != light_version:
		_library = EstateLibrary.new(light_version)
	if _library.trouble != "":
		return _library.trouble
	EstateLibrary.shared = _library
	data = _library.data
	map = _library.map
	_above = get_node_or_null("House and garden") as Node3D
	_below = get_node_or_null("Lower level") as Node3D
	add_child(_extras, false, INTERNAL_MODE_BACK)
	if not _add_house_collision():
		return "estate/house_collision.tres is missing or was not imported"
	_dress_things()
	_add_water()
	_add_puffs("steam", "steam", 3, {})
	_add_puffs("fog", "fogbank", 2, {})
	_add_puffs("mist", "fogbank", 2, {"drift": Vector2(1.6, 0.25), "size": Vector2(5.0, 3.5), "fade": Vector2(4.0, 13.0), "most": 0.8})
	_add_puffs("leaves", "leaves", 0, {})
	_add_sky()
	if not Engine.is_editor_hint():
		_library.let_go()
		EstateLibrary.shared = null
	return ""


func set_hour(time: String, weather: String) -> void:
	hour = data.light[weather + " " + time]
	for key: String in GLOBALS:
		var value: Variant = hour[GLOBALS[key]]
		if value is Array:
			value = v3(value)
		RenderingServer.global_shader_parameter_set(key, value)
	for i in _library.materials.size():
		var info: Dictionary = data.mats[i]
		var peak := float(info.peak)
		if info.has("at"):
			_library.materials[i].set_shader_parameter("tint", v3(info.at[time]) * peak)
		elif info.has("shine"):
			_library.materials[i].set_shader_parameter("tint", v3(info.color) * peak)
			_library.materials[i].set_shader_parameter("emissive", v3(info.shine[time]))
	environment.fog_light_color = linear(hour.horizon)
	# the web page's film curve starts 1/0.6 brighter; Godot's starts 1.8 brighter
	environment.tonemap_exposure = float(hour.exposure) / 0.6 / 1.8
	_set_sun()


## Shows only what can be seen from there: the lower level lies out of sight of the rest.
func look_from(at: Vector3) -> void:
	var lower := map.in_lower(at)
	_extras.visible = not (lower and at.z < -0.6)
	if _above != null:
		_above.visible = _extras.visible
	if _below != null:
		_below.visible = lower or (at.y < -1.0 and at.z > 8.0 and at.x > -3.0 and at.x < 10.0)
	if _deep != (lower and at.z < 5.0):
		_deep = not _deep
		_set_sun()


func is_deep() -> bool:
	return _deep


## Light for things with Godot's ordinary materials, such as models of your own. The estate itself does not use it.
func light_ordinary(at: Vector3) -> void:
	var roofed := map.under_roof(at.x, at.z) or _deep
	var day := 0.0 if _deep else map.daylight(at.x, at.z)
	var ambient := v3(hour.sky) * (0.3 + 0.6 * day) + v3(hour.lamp) * (0.22 if roofed else 0.0)
	environment.ambient_light_color = linear([ambient.x, ambient.y, ambient.z])
	_sun.light_energy = 0.0 if roofed else 0.35 * float(hour.sun[0])


static func v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## Colours in estate.json are linear; a Color property is not.
static func linear(a: Array) -> Color:
	return Color(a[0], a[1], a[2]).linear_to_srgb()


func shader(title: String) -> ShaderMaterial:
	return _library.shader(title)


func give_light(material: ShaderMaterial) -> void:
	_library.give_light(material)


## Gives every thing its shape, and gathers what goes with them: the ground they take up, seats and lamps.
func _dress_things() -> void:
	var in_game := not Engine.is_editor_hint()
	var seats: Array = data.seats.duplicate()
	var lamps: Array = data.lamps.filter(func(lamp: Dictionary) -> bool: return not lamp.own)
	var plenty := {}
	var root: Node = self
	if owner != null:
		root = owner
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var thing := node as EstateThing
		if thing == null:
			continue
		if in_game and (not thing.is_visible_in_tree() or (light_version and thing.full_version_only) or not _library.has(thing.shape)):
			continue
		if in_game and _library.is_plenty(thing.shape) and thing.is_plain():
			var key := [thing.get_parent(), thing.shape, floori(thing.global_position.x / 16.0), floori(thing.global_position.z / 16.0)]
			plenty.get_or_add(key, []).append(thing)
		else:
			thing.dress(_library)
		if in_game:
			map.take_ground(thing.ground(), thing.global_position.y)
			_make_solid(thing)
			_note(thing, seats, lamps)
	for key: Array in plenty:
		_draw_together(key[0], key[1], plenty[key])
	if in_game:
		data.seats = seats
		data.lamps = lamps
		_put_own_figure()


func _note(thing: EstateThing, seats: Array, lamps: Array) -> void:
	var place := thing.global_transform
	for i in range(0, thing.seats.size() - 1, 2):
		var at := place * thing.seats[i]
		var to := place * thing.seats[i + 1]
		seats.append({"at": [at.x, at.y, at.z], "to": [to.x, to.y, to.z], "den": map.in_lower(at)})
	for i in mini(thing.lamps.size(), thing.lamps_at.size()):
		var lamp: Dictionary = data.lamps[thing.lamps[i]].duplicate()
		var at := place * thing.lamps_at[i]
		if at.distance_to(v3(lamp.at)) > 0.1:      # it was moved, perhaps to another room
			lamp.at = [at.x, at.y, at.z]
			lamp.den = map.in_lower(at)
			if int(lamp.cell) != -1:
				lamp.cell = map.lower_cell(at)
		lamps.append(lamp)


## Ferns, stones and the like: hundreds of the same, which the game draws in bunches. Their own nodes stay empty.
func _draw_together(parent: Node3D, shape: StringName, things: Array) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = _library.mesh(shape)
	many.instance_count = things.size()
	var home := parent.global_transform.affine_inverse()
	for i in things.size():
		var thing: EstateThing = things[i]
		many.set_instance_transform(i, home * thing.global_transform)
		many.set_instance_color(i, thing.tint)
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	parent.add_child(node, false, INTERNAL_MODE_BACK)


## The estate by day in the editor's 3D view. Nothing that is added here is saved with the scene.
func _show_in_editor() -> void:
	var trouble := build()
	if trouble != "":
		push_warning("The estate cannot be shown yet: %s. Let the import finish, then close this scene and open it again." % trouble)
		return
	set_hour("day", "off")
	light_ordinary(v3(map.room("entrance").at))
	environment.fog_enabled = false
	for pane: MeshInstance3D in [pool, wall_mirror]:
		(pane.material_override as ShaderMaterial).set_shader_parameter("mirror_on", 0.0)


## Floors, stairs and walls, as an ordinary collision shape. In the editor things snap to it with Page Down.
func _add_house_collision() -> bool:
	var shape := load(COLLISION) as Shape3D
	if shape == null:
		return false
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.name = "House collision"
	body.top_level = true
	body.add_child(holder)
	add_child(body, false, INTERNAL_MODE_BACK)
	return true


## A thing of the house is as solid as the ground it takes up, from its foot to its top.
func _make_solid(thing: EstateThing) -> void:
	if thing.blocks.size() < 4:
		return
	if _solids == null:
		_solids = StaticBody3D.new()
		_solids.name = "Furniture collision"
		_solids.top_level = true
		add_child(_solids, false, INTERNAL_MODE_BACK)
	var box := _library.mesh(thing.shape, thing.tint).get_aabb()
	for k in range(0, thing.blocks.size() - 3, 4):
		var corners := PackedVector3Array()
		for corner in thing.blocks.slice(k, k + 4):
			corners.append(thing.global_transform * Vector3(corner.x, box.position.y, corner.y))
			corners.append(thing.global_transform * Vector3(corner.x, box.end.y, corner.y))
		var shape := ConvexPolygonShape3D.new()
		shape.points = corners
		var holder := CollisionShape3D.new()
		holder.shape = shape
		_solids.add_child(holder)


func _set_sun() -> void:
	RenderingServer.global_shader_parameter_set("sun_light", Vector3.ZERO if _deep else v3(hour.sun))


func _add_water() -> void:
	for info: Dictionary in data.waters:
		var disc := CylinderMesh.new()
		disc.top_radius = 1.0
		disc.bottom_radius = 1.0
		disc.height = 0.02
		disc.radial_segments = 48
		var water := MeshInstance3D.new()
		water.mesh = disc
		water.scale = Vector3(info.size[0], 1.0, info.size[1])
		water.position = v3(info.at)
		water.material_override = shader("pond")
		_extras.add_child(water)
	pool = _pane("Pool", data.pool, "pool")
	pool.rotation.x = -PI / 2.0
	wall_mirror = _pane("WallMirror", data.mirror, "wall_mirror")
	wall_mirror.rotation.y = PI


func _pane(title: String, info: Dictionary, file: String) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(info.size[0], info.size[1])
	var pane := MeshInstance3D.new()
	pane.name = title
	pane.mesh = quad
	pane.position = v3(info.at)
	pane.material_override = shader(file)
	pane.layers = UNMIRRORED
	_extras.add_child(pane)
	return pane


## Clouds of soft pictures that always face you: x, y, z and a number that tells one from another.
func _add_puffs(title: String, file: String, priority: int, values: Dictionary) -> void:
	var points: Array = data.points[title]
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = QuadMesh.new()
	many.instance_count = points.size()
	for i in points.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(points[i][0], points[i][1], points[i][2])))
		many.set_instance_custom_data(i, Color(points[i][3], 0.0, 0.0, 0.0))
	var material := shader(file)
	material.render_priority = priority
	for key: String in values:
		material.set_shader_parameter(key, values[key])
	var node := MultiMeshInstance3D.new()
	node.name = title.capitalize()
	node.multimesh = many
	node.material_override = material
	node.layers = UNMIRRORED
	node.custom_aabb = AABB(Vector3(-90, -30, -90), Vector3(180, 60, 180))
	_extras.add_child(node)


func _add_sky() -> void:
	var material := shader("sky")
	material.set_shader_parameter("photo", _library.texture(data.sky))
	material.set_shader_parameter("sun_dir", v3(data.sun_dir))
	var sky := Sky.new()
	sky.sky_material = material
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 8.0
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_curve = 1.0
	environment.fog_density = 1.0
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world, false, INTERNAL_MODE_BACK)
	_sun.basis = Basis.looking_at(-v3(data.sun_dir))
	add_child(_sun, false, INTERNAL_MODE_BACK)


func _put_own_figure() -> void:
	if not ResourceLoader.exists(FIGURE):
		return
	var scene := load(FIGURE) as PackedScene
	if scene == null:
		return
	var root: Node = self
	if owner != null:
		root = owner
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var thing := node as EstateThing
		if thing != null and thing.shape == FIGURE_SHAPE:
			thing.mesh = null
			var own := scene.instantiate()
			thing.add_child(own)
			if own is Node3D:
				(own as Node3D).transform = Transform3D(Basis(Vector3.UP, PI), FIGURE_AT)

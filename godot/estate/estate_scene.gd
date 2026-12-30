@tool
class_name EstateScene
extends Node3D
## Puts the exported estate together: geometry from world.bin, materials and light from estate.json.
## tools/export-godot.cjs writes both.

const FOLDER := "res://estate/"
const SHADERS := FOLDER + "shaders/"
## Your own model, if there is one, takes the place of the bowing figure in the garden living room.
const FIGURE := "res://figure/figure.glb"
const FIGURE_AT := Vector3(13.0, 0.0, -6.86)
## Water, mirrors, steam and rain are on this layer, which the mirror cameras do not see.
const UNMIRRORED := 2
const PRIORITY := {"haze": 1, "curtain": 1, "falls": 2, "fire": 2, "beam": 2}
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

var _world := FOLDER + "world/"
var _raw: PackedByteArray
var _materials: Array[ShaderMaterial] = []
var _pieces: Array[ArrayMesh] = []
var _above := Node3D.new()
var _below := Node3D.new()      # the lower level
var _figure := Node3D.new()
var _bake: ImageTexture
var _sun := DirectionalLight3D.new()
var _deep := false


## Returns what went wrong, or nothing.
func build() -> String:
	if not light_version and FileAccess.file_exists(FOLDER + "world_pc/world.bin"):
		_world = FOLDER + "world_pc/"
	var json := load(_world + "estate.json") as JSON
	var packed := FileAccess.get_file_as_bytes(_world + "world.bin")
	if json == null or packed.is_empty():
		return "estate/world is missing or was not imported"
	data = json.data
	_raw = packed.decompress(int(data.size), FileAccess.COMPRESSION_GZIP)
	if _raw.size() != int(data.size):
		return "world.bin could not be unpacked"
	map = EstateMap.new(data, _raw)
	_bake = ImageTexture.create_from_image(map.light_image())
	_above.name = "Above"
	_below.name = "Below"
	_figure.name = "Figure"
	add_child(_above)
	add_child(_below)
	_above.add_child(_figure)
	for info: Dictionary in data.mats:
		_materials.append(_material(info))
	for piece: Dictionary in data.pieces:
		_add_piece(piece)
	for crowd: Dictionary in data.crowds:
		_add_crowd(crowd)
	_raw = PackedByteArray()
	_add_water()
	_add_puffs("steam", "steam", 3, {})
	_add_puffs("fog", "fogbank", 2, {})
	_add_puffs("mist", "fogbank", 2, {"drift": Vector2(1.6, 0.25), "size": Vector2(5.0, 3.5), "fade": Vector2(4.0, 13.0), "most": 0.8})
	_add_puffs("leaves", "leaves", 0, {})
	_add_sky()
	_add_own_figure()
	return ""


func set_hour(time: String, weather: String) -> void:
	hour = data.light[weather + " " + time]
	for key: String in GLOBALS:
		var value: Variant = hour[GLOBALS[key]]
		if value is Array:
			value = v3(value)
		RenderingServer.global_shader_parameter_set(key, value)
	for i in _materials.size():
		var info: Dictionary = data.mats[i]
		var peak: float = float(info.peak) * float(info.get("tintPeak", 1.0))
		if info.has("at"):
			_materials[i].set_shader_parameter("tint", v3(info.at[time]) * peak)
		elif info.has("shine"):
			_materials[i].set_shader_parameter("tint", v3(info.color) * peak)
			_materials[i].set_shader_parameter("emissive", v3(info.shine[time]))
	environment.fog_light_color = linear(hour.horizon)
	# the web page's film curve starts 1/0.6 brighter; Godot's starts 1.8 brighter
	environment.tonemap_exposure = float(hour.exposure) / 0.6 / 1.8
	_set_sun()


## Shows only what can be seen from there: the lower level lies out of sight of the rest.
func look_from(at: Vector3) -> void:
	var lower := map.in_lower(at)
	_above.visible = not (lower and at.z < -0.6)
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
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + title + ".gdshader") as Shader
	return material


## What light.gdshaderinc needs, whatever the time.
func give_light(material: ShaderMaterial) -> void:
	var bake: Dictionary = data.bake
	material.set_shader_parameter("bake", _bake)
	material.set_shader_parameter("bake_rect", Vector4(bake.x, bake.z, bake.w * bake.cell, bake.h * bake.cell))
	material.set_shader_parameter("sun_dir", v3(data.sun_dir))
	material.set_shader_parameter("shrine", v3(data.shrine))


func _set_sun() -> void:
	RenderingServer.global_shader_parameter_set("sun_light", Vector3.ZERO if _deep else v3(hour.sun))


func _material(info: Dictionary) -> ShaderMaterial:
	var kind: String = info.kind
	if kind != "lit" and kind != "glow":
		var drawn := shader(kind)
		drawn.render_priority = int(PRIORITY.get(kind, 0))
		for key: String in info.p:
			drawn.set_shader_parameter(key, float(info.p[key]))
		return drawn
	var file := "glow"
	if kind == "lit":
		file = "book" if info.book else ("cutout" if float(info.alpha) > 0.0 else ("double" if info.double else "solid"))
	var material := shader(file)
	if info.map != "":
		material.set_shader_parameter("albedo_map", _texture(info.map))
	if kind == "glow":
		material.set_shader_parameter("flame", 1.0 if info.flame else 0.0)
		material.set_shader_parameter("neon", float(info.neon))
		return material
	give_light(material)
	if info.normal != "":
		material.set_shader_parameter("normal_map", _texture(info.normal))
		material.set_shader_parameter("normal_scale", float(info.normalScale))
	if info.emissiveMap != "":
		material.set_shader_parameter("emissive_map", _texture(info.emissiveMap))
	material.set_shader_parameter("bump", float(info.get("bump", 0.0)))
	material.set_shader_parameter("cut", float(info.alpha))
	material.set_shader_parameter("metal", float(info.metal))
	material.set_shader_parameter("rough", float(info.rough))
	material.set_shader_parameter("gloss", 1.0 if info.env else 0.0)
	for flag: String in ["wet", "moss", "sway", "leaf"]:
		material.set_shader_parameter(flag, 1.0 if info[flag] else 0.0)
	return material


func _texture(file: String) -> Texture2D:
	return load(_world + "tex/" + file) as Texture2D


func _part(where: Array) -> PackedByteArray:
	return _raw.slice(int(where[0]), int(where[0]) + int(where[1]))


func _add_piece(piece: Dictionary) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _part(piece.v).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = _part(piece.n).to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = _part(piece.t).to_vector2_array()
	arrays[Mesh.ARRAY_COLOR] = _part(piece.c).to_color_array()
	arrays[Mesh.ARRAY_INDEX] = _part(piece.i).to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_pieces.append(mesh)
	if piece.has("only"):   # used by a crowd
		return
	var node := MeshInstance3D.new()
	node.mesh = mesh
	_place(node, piece, _figure if piece.has("figure") else null)


func _add_crowd(crowd: Dictionary) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = _pieces[int(crowd.piece)]
	many.instance_count = int(crowd.count)
	many.buffer = _part(crowd.b).to_float32_array()
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	_place(node, crowd)


func _place(node: GeometryInstance3D, info: Dictionary, parent: Node3D = null) -> void:
	node.material_override = _materials[int(info.m)]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if parent == null:
		parent = _below if info.den else _above
	parent.add_child(node)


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
		_above.add_child(water)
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
	_above.add_child(pane)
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
	_above.add_child(node)


func _add_sky() -> void:
	var material := shader("sky")
	material.set_shader_parameter("photo", _texture(data.sky))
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
	add_child(world)
	_sun.basis = Basis.looking_at(-v3(data.sun_dir))
	add_child(_sun)


func _add_own_figure() -> void:
	if not ResourceLoader.exists(FIGURE):
		return
	var scene := load(FIGURE) as PackedScene
	if scene == null:
		return
	for old in _figure.get_children():
		old.queue_free()
	var own := scene.instantiate()
	_figure.add_child(own)
	if own is Node3D:
		(own as Node3D).transform = Transform3D(Basis(Vector3.UP, PI), FIGURE_AT)

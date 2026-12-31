@tool
class_name EstateLibrary
extends RefCounted
## The shapes and surfaces of the estate, as tools/export-godot.cjs wrote them. Each is made once and shared by all things that use it.

const FOLDER := "res://estate/"
const SHADERS := FOLDER + "shaders/"
const PRIORITY := {"haze": 1, "curtain": 1, "falls": 2, "fire": 2, "beam": 2}

## The one that is in use. Null until the manor has loaded it.
static var shared: EstateLibrary

## What went wrong, or nothing.
var trouble := ""
var light_version := false
var data: Dictionary = {}
var map: EstateMap
var materials: Array[ShaderMaterial] = []

var _world := FOLDER + "world/"
var _raw: PackedByteArray
var _bake: ImageTexture
var _meshes := {}
var _crowds := {}


func _init(light: bool) -> void:
	light_version = light
	if not light and FileAccess.file_exists(FOLDER + "world_pc/world.bin"):
		_world = FOLDER + "world_pc/"
	var json := load(_world + "estate.json") as JSON
	var packed := FileAccess.get_file_as_bytes(_world + "world.bin")
	if json == null or packed.is_empty():
		trouble = "estate/world is missing or was not imported"
		return
	data = (json.data as Dictionary).duplicate()
	_raw = packed.decompress(int(data.size), FileAccess.COMPRESSION_GZIP)
	if _raw.size() != int(data.size):
		trouble = "world.bin could not be unpacked"
		return
	map = EstateMap.new(data, _raw)
	_bake = ImageTexture.create_from_image(map.light_image())
	for info: Dictionary in data.mats:
		materials.append(_material(info))


func has(shape: StringName) -> bool:
	return data.shapes.has(String(shape))


## Whether there are so many of it that the game had better draw them in one go.
func is_plenty(shape: StringName) -> bool:
	return _shape(shape).has("many")


## The shape in its colour. A shape with a part that comes in several colours, such as leaves, changes only that part.
func mesh(shape: StringName, tint := Color.WHITE) -> ArrayMesh:
	var key := String(shape) + tint.to_html(false)
	if not _meshes.has(key):
		var info := _shape(shape)
		var made := ArrayMesh.new()
		var part := int(info.get("tint", -1))
		for i in (info.s as Array).size():
			_add_surface(made, info.s[i], tint if part < 0 or part == i else Color.WHITE)
		_meshes[key] = made
	return _meshes[key]


## Many small pieces inside one thing, such as the books of a bookcase or the leaves of a wood.
func crowds(shape: StringName) -> Array:
	if not _crowds.has(shape):
		var made: Array[MultiMesh] = []
		for info: Dictionary in _shape(shape).get("crowds", []):
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_colors = true
			many.mesh = mesh(info.of)
			many.instance_count = int(info.count)
			many.buffer = _part(info.b).to_float32_array()
			made.append(many)
		_crowds[shape] = made
	return _crowds[shape]


## Once every shape is made, the packed numbers are not needed any more.
func let_go() -> void:
	_raw = PackedByteArray()


func texture(file: String) -> Texture2D:
	return load(_world + "tex/" + file) as Texture2D


func shader(title: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + title + ".gdshader") as Shader
	return material


## What light.gdshaderinc needs, whatever the time.
func give_light(material: ShaderMaterial) -> void:
	var bake: Dictionary = data.bake
	material.set_shader_parameter("bake", _bake)
	material.set_shader_parameter("bake_rect", Vector4(bake.x, bake.z, bake.w * bake.cell, bake.h * bake.cell))
	material.set_shader_parameter("sun_dir", EstateScene.v3(data.sun_dir))
	material.set_shader_parameter("shrine", EstateScene.v3(data.shrine))


func _shape(shape: StringName) -> Dictionary:
	var info: Dictionary = data.shapes[String(shape)]
	if info.has("like"):
		return data.shapes[info.like]
	return info


func _add_surface(to: ArrayMesh, info: Dictionary, tint: Color) -> void:
	var colors := _part(info.c).to_color_array()
	if tint != Color.WHITE:
		for i in colors.size():
			colors[i] = Color(colors[i].r * tint.r, colors[i].g * tint.g, colors[i].b * tint.b, colors[i].a)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _part(info.v).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = _part(info.n).to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = _part(info.t).to_vector2_array()
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _part(info.i).to_int32_array()
	to.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	to.surface_set_material(to.get_surface_count() - 1, materials[int(info.m)])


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
		material.set_shader_parameter("albedo_map", texture(info.map))
	if kind == "glow":
		material.set_shader_parameter("flame", 1.0 if info.flame else 0.0)
		material.set_shader_parameter("neon", float(info.neon))
		return material
	give_light(material)
	if info.normal != "":
		material.set_shader_parameter("normal_map", texture(info.normal))
		material.set_shader_parameter("normal_scale", float(info.normalScale))
	if info.emissiveMap != "":
		material.set_shader_parameter("emissive_map", texture(info.emissiveMap))
	material.set_shader_parameter("bump", float(info.get("bump", 0.0)))
	material.set_shader_parameter("cut", float(info.alpha))
	material.set_shader_parameter("metal", float(info.metal))
	material.set_shader_parameter("rough", float(info.rough))
	material.set_shader_parameter("gloss", 1.0 if info.env else 0.0)
	for flag: String in ["wet", "moss", "sway", "leaf"]:
		material.set_shader_parameter(flag, 1.0 if info[flag] else 0.0)
	return material


func _part(where: Array) -> PackedByteArray:
	return _raw.slice(int(where[0]), int(where[0]) + int(where[1]))

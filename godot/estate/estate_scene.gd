class_name EstateScene
extends Node3D
## Puts the exported part of the estate together: geometry from bathhouse.glb, materials and light from estate.json.
## tools/export-godot.cjs writes both.

const FOLDER := "res://estate/"
## The pool itself is on this layer, which the mirror camera does not see.
const POOL_LAYER := 2

var data: Dictionary = {}
var environment := Environment.new()
var pool: MeshInstance3D
var pool_material: ShaderMaterial

var _materials: Array[ShaderMaterial] = []
var _low: Array = []        # the same materials for what reaches below the water; null where there is none
var _lit: Array[ShaderMaterial] = []
var _sky := ShaderMaterial.new()
var _timed: Array[ShaderMaterial] = []
var _bake: ImageTexture


func build() -> bool:
	var json := load(FOLDER + "estate.json") as JSON
	var scene := load(FOLDER + "bathhouse.glb") as PackedScene
	if json == null or scene == null:
		return false
	data = json.data
	var bake: Dictionary = data.bake
	_bake = ImageTexture.create_from_image(Image.create_from_data(int(bake.w), int(bake.h), false, Image.FORMAT_RGBA8, Marshalls.base64_to_raw(bake.rgba)))
	for info: Dictionary in data.mats:
		_materials.append(_material(info, false))
		_low.append(null)
	var model := scene.instantiate()
	add_child(model)
	for node in model.find_children("m*", "MeshInstance3D", true, false):
		_dress(node as MeshInstance3D)
	_add_water()
	_add_steam()
	_add_sky()
	return true


func set_time(time: String) -> void:
	var t: Dictionary = data.times[time]
	for material in _lit:
		material.set_shader_parameter("sky_light", _v(t.sky))
		material.set_shader_parameter("ground_light", _v(t.ground))
		material.set_shader_parameter("sun_light", _v(t.sun))
		material.set_shader_parameter("lamp", _v(t.lamp))
		material.set_shader_parameter("day_in", float(t.day_in))
		material.set_shader_parameter("horizon", _v(t.hor))
	for material in _timed:
		material.set_shader_parameter("lamp_k", float(t.lamp_k))
		material.set_shader_parameter("day_k", float(t.day_k))
		material.set_shader_parameter("zenith", _v(t.top))
		material.set_shader_parameter("horizon", _v(t.hor))
		material.set_shader_parameter("plain", _v(t.hor) * 0.25)
	for i in _materials.size():
		var info: Dictionary = data.mats[i]
		for material: ShaderMaterial in [_materials[i], _low[i]]:
			if material == null:
				continue
			if info.has("at"):
				material.set_shader_parameter("tint", _v(info.at[time]) * float(info.peak))
			if info.has("shine"):
				material.set_shader_parameter("emissive", _v(info.shine[time]))
	environment.fog_light_color = _linear(t.hor)
	environment.fog_depth_begin = float(t.fog[0])
	environment.fog_depth_end = float(t.fog[1])
	# the web page's film curve starts 1/0.6 brighter; Godot's starts 1.8 brighter
	environment.tonemap_exposure = float(t.exposure) / 0.6 / 1.8


func _dress(mesh: MeshInstance3D) -> void:
	var id := int(String(mesh.name).trim_prefix("m").get_slice("_", 0))
	if id >= _materials.size():
		return
	mesh.lod_bias = 4.0
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if String(mesh.name).ends_with("_low") and data.mats[id].kind == "lit":
		if _low[id] == null:
			_low[id] = _material(data.mats[id], true)
		mesh.material_override = _low[id]
	else:
		mesh.material_override = _materials[id]


func _material(info: Dictionary, low: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	var kind: String = info.kind
	var file := kind
	if kind == "lit":
		file = "cutout" if info.alpha > 0.0 else ("double" if info.double else "solid")
		if low and file != "cutout":
			file += "_low"
	material.shader = load(FOLDER + file + ".gdshader") as Shader
	if kind == "falls":
		material.set_shader_parameter("offset", float(info.offset))
		material.render_priority = 1
		_timed.append(material)
		return material
	material.set_shader_parameter("tint", _v(info.color) * float(info.peak))
	if info.map != "":
		material.set_shader_parameter("albedo_map", _texture(info.map))
	if kind == "glow":
		return material
	_light(material)
	if info.normal != "":
		material.set_shader_parameter("normal_map", _texture(info.normal))
		material.set_shader_parameter("normal_scale", float(info.normalScale))
	if info.emissiveMap != "":
		material.set_shader_parameter("emissive_map", _texture(info.emissiveMap))
	material.set_shader_parameter("cut", float(info.alpha))
	material.set_shader_parameter("metal", float(info.metal))
	for flag: String in ["wet", "moss", "sway", "leaf"]:
		material.set_shader_parameter(flag, 1.0 if info[flag] else 0.0)
	return material


## What estate_light.gdshaderinc needs, whatever the time.
func _light(material: ShaderMaterial) -> void:
	var bake: Dictionary = data.bake
	material.set_shader_parameter("bake", _bake)
	material.set_shader_parameter("bake_rect", Vector4(bake.x, bake.z, bake.w * bake.cell, bake.h * bake.cell))
	material.set_shader_parameter("sun_dir", _v(data.sun_dir))
	material.set_shader_parameter("shrine", Vector3(data.shrine[0], data.shrine[2], data.shrine[1]))
	material.set_shader_parameter("water_y", float(data.water))
	_lit.append(material)


func _texture(file: String) -> Texture2D:
	var texture := load(FOLDER + "tex/" + file) as Texture2D
	if texture != null and OS.has_feature("editor"):
		var image := texture.get_image()
		if image != null and not image.has_mipmaps():
			push_warning("%s was imported without mipmaps: distant surfaces will shimmer" % file)
	return texture


func _add_water() -> void:
	pool_material = _water("pool", data.pool, PlaneMesh.new())
	pool = get_node("pool") as MeshInstance3D
	(pool.mesh as PlaneMesh).size = Vector2(data.pool.size[0], data.pool.size[1])
	pool.layers = POOL_LAYER
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 48
	_water("pond", data.pond, disc)
	(get_node("pond") as MeshInstance3D).scale = Vector3(data.pond.size[0], 1.0, data.pond.size[1])


func _water(title: String, info: Dictionary, shape: Mesh) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(FOLDER + title + ".gdshader") as Shader
	_timed.append(material)
	var water := MeshInstance3D.new()
	water.name = title
	water.mesh = shape
	water.material_override = material
	water.position = _v(info.at)
	add_child(water)
	return material


func _add_steam() -> void:
	var puffs := MultiMesh.new()
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.use_custom_data = true
	puffs.mesh = QuadMesh.new()
	puffs.instance_count = 18
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for i in puffs.instance_count:
		var at := Vector3(random.randf_range(-6.2, 1.4), 0.0, random.randf_range(-14.0, -6.4))
		if i % 3 == 0:   # more of it where the water falls
			at = Vector3(random.randf_range(-3.5, -1.3), 0.0, random.randf_range(-7.0, -6.2))
		puffs.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		puffs.set_instance_custom_data(i, Color(random.randf(), 0.0, 0.0))
	var material := ShaderMaterial.new()
	material.shader = load(FOLDER + "steam.gdshader") as Shader
	material.render_priority = 2
	_timed.append(material)
	var steam := MultiMeshInstance3D.new()
	steam.multimesh = puffs
	steam.material_override = material
	steam.layers = POOL_LAYER   # not in the mirror: it would cost a lot there and hardly show
	steam.custom_aabb = AABB(Vector3(-9, -1, -17), Vector3(13, 5, 13))
	add_child(steam)


func _add_sky() -> void:
	_sky.shader = load(FOLDER + "sky.gdshader") as Shader
	_timed.append(_sky)
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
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


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## Colours in estate.json are linear; a Color property is not.
static func _linear(a: Array) -> Color:
	return Color(a[0], a[1], a[2]).linear_to_srgb()

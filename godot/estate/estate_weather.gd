class_name EstateWeather
extends Node3D
## Rain, the splashes it makes, its sound, and how far one sees.


var muted := false
var splashes := 90 if OS.has_feature("mobile") else 220

var _estate: EstateScene
var _streaks := MultiMeshInstance3D.new()
var _splashes := MultiMeshInstance3D.new()
var _rain: ShaderMaterial
var _fallen := 0.0
var _ages: Array[float] = []
var _open := AudioStreamPlayer.new()     # rain in the open, dulled indoors
var _wood := AudioStreamPlayer.new()     # rain on a wooden roof
var _dull := AudioEffectLowPassFilter.new()
var _loud: Array[float] = [0.0, 0.0]


func setup(estate: EstateScene) -> void:
	_estate = estate
	_rain = estate.shader("rain")
	estate.give_light(_rain)
	var drops := 2600 if OS.has_feature("mobile") else 6500
	_fill(_streaks, _rain, drops)
	for i in drops:
		_streaks.multimesh.set_instance_custom_data(i, Color(randf(), randf(), randf(), randf()))
	_fill(_splashes, estate.shader("splash"), splashes)
	for i in splashes:
		_ages.append(1.0)
		_splashes.multimesh.set_instance_custom_data(i, Color(1.0, 1.0, 0.0, 0.0))
	var bus := AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, "OpenRain")
	AudioServer.set_bus_send(bus, "Master")
	AudioServer.add_bus_effect(bus, _dull)
	_dull.cutoff_hz = 16000.0
	_sound(_open, "rain_open", "OpenRain")
	_sound(_wood, "rain_wood", "Master")


## Call after the estate's own set_hour.
func refresh() -> void:
	var hour := _estate.hour
	var share: float = hour.rain
	_streaks.multimesh.visible_instance_count = roundi(share * _streaks.multimesh.instance_count)
	_rain.set_shader_parameter("len", float(hour.len))
	_rain.set_shader_parameter("strength", float(hour.alpha))
	_rain.set_shader_parameter("slant", Vector2(1.0, 0.4) * float(hour.wind) / float(hour.fall))
	for player: AudioStreamPlayer in [_open, _wood]:
		if share > 0.0 and player.stream != null and not player.playing:
			player.play(randf() * 5.0)
	_far(1.0, Vector3.ZERO, true)


func update(at: Vector3, eye: Vector3, yaw: float, delta: float) -> void:
	_far(minf(1.0, delta * 3.0), at, false)
	_mix(at, delta)
	var share: float = _estate.hour.rain
	var wet := share > 0.0 and not _estate.map.in_lower(at)
	_streaks.visible = wet
	_splashes.visible = wet and float(_estate.hour.volume) > 0.3
	if not wet:
		return
	_fallen += delta * float(_estate.hour.fall)
	_rain.set_shader_parameter("fallen", _fallen)
	_rain.set_shader_parameter("eye", eye)
	if _splashes.visible:
		_splash(at, yaw, share, delta)


## Mist stays outside, and the lower level has none.
func _far(share: float, at: Vector3, at_once: bool) -> void:
	var near: float = _estate.hour.fog[0]
	var far: float = _estate.hour.fog[1]
	if not at_once:
		if _estate.is_deep():
			near = 400.0
			far = 900.0
			share = 1.0
		elif _estate.map.in_show_room(at):
			near = 14.0
			far = 175.0
		elif float(_estate.hour.rain) > 0.0 and _estate.map.under_roof(at.x, at.z):
			near += 9.0
	var environment := _estate.environment
	environment.fog_depth_begin = lerpf(environment.fog_depth_begin, near, share)
	environment.fog_depth_end = lerpf(environment.fog_depth_end, far, share)


func _splash(at: Vector3, yaw: float, share: float, delta: float) -> void:
	var many := _splashes.multimesh
	for i in splashes:
		if _ages[i] < 1.0:
			_ages[i] = minf(1.0, _ages[i] + delta * 4.5)
			many.set_instance_custom_data(i, Color(_ages[i], 0.6 + 0.8 * fposmod(i * 0.618, 1.0), 0.0, 0.0))
			continue
		if randf() > delta * 9.0 * share:
			continue
		var turn := yaw + PI + (randf() - 0.5) * 2.4
		var away := 1.0 + 9.0 * sqrt(randf())
		var x := at.x + sin(turn) * away
		var z := at.z + cos(turn) * away
		var y := -0.7 if pow((x + 2.6) / 8.2, 2.0) + pow((z + 27.0) / 4.9, 2.0) < 1.0 else _estate.map.floor_at(x, z, at.y, 1.5)
		var shrine: Array = _estate.data.shrine
		if is_nan(y) or z > 11.4 or _estate.map.under_roof(x, z) or (absf(x - float(shrine[0])) < 1.45 and absf(z - float(shrine[2])) < 1.4):
			continue
		_ages[i] = 0.0
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x, y + 0.03, z)))


func _mix(at: Vector3, delta: float) -> void:
	var lower := _estate.map.in_lower(at)
	var roof := lower or _estate.map.under_roof(at.x, at.z)
	var staged := _estate.map.in_show_room(at)
	var day := 0.0 if lower else _estate.map.daylight(at.x, at.z)
	var volume := 0.0 if muted else 0.8 * float(_estate.hour.volume)
	var open := 0.12 if lower else (0.2 if staged else (0.22 + 0.6 * day if roof else 1.0))
	var wood := 0.0 if lower else (0.12 if staged else (0.95 - 0.45 * day if roof else 0.0))
	var tone := 260.0 if lower else (420.0 if staged else (900.0 + 9000.0 * day * day if roof else 16000.0))
	var k := 1.0 - exp(-delta / 0.35)
	_loud[0] = lerpf(_loud[0], open * volume, k)
	_loud[1] = lerpf(_loud[1], wood * volume, k)
	_open.volume_db = linear_to_db(maxf(_loud[0], 0.0001))
	_wood.volume_db = linear_to_db(maxf(_loud[1], 0.0001))
	_dull.cutoff_hz = lerpf(_dull.cutoff_hz, tone, k)
	if volume == 0.0 and _loud[0] < 0.001 and _loud[1] < 0.001 and _open.playing and float(_estate.hour.rain) == 0.0:
		_open.stop()
		_wood.stop()


func _fill(node: MultiMeshInstance3D, material: ShaderMaterial, count: int) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = QuadMesh.new()
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	material.render_priority = 3
	node.multimesh = many
	node.material_override = material
	node.layers = EstateScene.UNMIRRORED
	node.custom_aabb = AABB(Vector3(-200, -60, -200), Vector3(400, 120, 400))
	node.visible = false
	add_child(node)


func _sound(player: AudioStreamPlayer, file: String, bus: String) -> void:
	var stream := load("res://estate/sound/" + file + ".mp3") as AudioStreamMP3
	if stream != null:
		stream.loop = true
		stream.loop_offset = 0.2
	player.stream = stream
	player.bus = bus
	player.volume_db = -80.0
	add_child(player)

class_name EstateWeather
extends Node3D
## Rain, the splashes it makes, its sound, and how far one sees.

const House := preload("res://house/house.gd")
const SHRINE := Vector2(-2.6, -36.1)

var muted := false
var splashes := 220

var _estate: House
var _drops := 0
var _fallen := 0.0
var _ages: Array[float] = []
var _dull: AudioEffectLowPassFilter
var _loud: Array[float] = [0.0, 0.0]

@onready var _streaks: MultiMeshInstance3D = $Rain
@onready var _splashes: MultiMeshInstance3D = $Splashes
@onready var _rain: ShaderMaterial = _streaks.material_override
@onready var _open: AudioStreamPlayer = $"Rain in the open"
@onready var _wood: AudioStreamPlayer = $"Rain on the roof"


func setup(estate: House, phone: bool) -> void:
	_estate = estate
	_drops = 2600 if phone else _streaks.multimesh.instance_count
	splashes = 90 if phone else _splashes.multimesh.instance_count
	_ages.resize(splashes)
	_ages.fill(1.0)
	for player: AudioStreamPlayer in [_open, _wood]:
		var sound := player.stream as AudioStreamMP3
		if sound != null:
			sound.loop = true
			sound.loop_offset = 0.2
	_dull = AudioServer.get_bus_effect(AudioServer.get_bus_index(&"OpenRain"), 0) as AudioEffectLowPassFilter


## Call after the estate's own set_hour.
func refresh() -> void:
	var hour := _estate.hour
	var share: float = hour.rain
	_streaks.multimesh.visible_instance_count = roundi(share * _drops)
	_rain.set_shader_parameter("len", hour.drop_length)
	_rain.set_shader_parameter("strength", hour.drop_strength)
	_rain.set_shader_parameter("slant", Vector2(1.0, 0.4) * hour.wind / hour.drop_speed)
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
	_splashes.visible = wet and _estate.hour.volume > 0.3
	if not wet:
		return
	_fallen += delta * _estate.hour.drop_speed
	_rain.set_shader_parameter("fallen", _fallen)
	_rain.set_shader_parameter("eye", eye)
	if _splashes.visible:
		_splash(at, yaw, share, delta)


## Mist stays outside, and the lower level has none.
func _far(share: float, at: Vector3, at_once: bool) -> void:
	var near: float = _estate.hour.mist_from
	var far: float = _estate.hour.mist_to
	if not at_once:
		if _estate.is_deep():
			near = 400.0
			far = 900.0
			share = 1.0
		elif _estate.map.in_show_room(at):
			near = 14.0
			far = 175.0
		elif _estate.hour.rain > 0.0 and _estate.map.under_roof(at.x, at.z):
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
		if is_nan(y) or z > 11.4 or _estate.map.under_roof(x, z) or (absf(x - SHRINE.x) < 1.45 and absf(z - SHRINE.y) < 1.4):
			continue
		_ages[i] = 0.0
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x, y + 0.03, z)))


func _mix(at: Vector3, delta: float) -> void:
	var lower := _estate.map.in_lower(at)
	var roof := lower or _estate.map.under_roof(at.x, at.z)
	var staged := _estate.map.in_show_room(at)
	var day := 0.0 if lower else _estate.map.daylight(at.x, at.z)
	var volume := 0.0 if muted else 0.8 * _estate.hour.volume
	var open := 0.12 if lower else (0.2 if staged else (0.22 + 0.6 * day if roof else 1.0))
	var wood := 0.0 if lower else (0.12 if staged else (0.95 - 0.45 * day if roof else 0.0))
	var tone := 260.0 if lower else (420.0 if staged else (900.0 + 9000.0 * day * day if roof else 16000.0))
	var k := 1.0 - exp(-delta / 0.35)
	_loud[0] = lerpf(_loud[0], open * volume, k)
	_loud[1] = lerpf(_loud[1], wood * volume, k)
	_open.volume_db = linear_to_db(maxf(_loud[0], 0.0001))
	_wood.volume_db = linear_to_db(maxf(_loud[1], 0.0001))
	_dull.cutoff_hz = lerpf(_dull.cutoff_hz, tone, k)
	if volume == 0.0 and _loud[0] < 0.001 and _loud[1] < 0.001 and _open.playing and _estate.hour.rain == 0.0:
		_open.stop()
		_wood.stop()

class_name NearLamps
extends Node
## The two lamps that matter most where you stand, or four on a PC, shine on what is round them; as you walk they fade over to the next.

const REACH := 13.0
const NAMES := ["spot_a", "spot_b", "spot_c", "spot_d"]

var _estate: EstateScene
var _lamps: Array = []
var _count := 2
var _held: Array = [{}, {}, {}, {}]
var _strength: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wanted: Array[bool] = [false, false, false, false]
var _wait := 0
var _time := 0.0


func setup(estate: EstateScene) -> void:
	_estate = estate
	_lamps = estate.data.lamps
	_count = 2 if estate.light_version else 4


## After a jump to another room there is nothing to fade from.
func forget() -> void:
	_held = [{}, {}, {}, {}]
	_strength = [0.0, 0.0, 0.0, 0.0]
	_wait = 0


func update(at: Vector3, delta: float) -> void:
	_time += delta
	_wait -= 1
	if _wait <= 0:
		_wait = 8
		_choose(at)
	var flicker := 0.94 + 0.07 * sin(_time * 13.0) + 0.05 * sin(_time * 7.3 + 1.0)
	for i in _count:
		_strength[i] = lerpf(_strength[i], 1.0 if _wanted[i] else 0.0, 1.0 - exp(-5.0 * delta))
		var color := Vector3.ZERO
		var lamp: Dictionary = _held[i]
		if not lamp.is_empty():
			color = EstateScene.v3(lamp.c) * _strength[i] * float(lamp.i) * float(_estate.hour.lamp_k) * 3.2 * (flicker * 1.3 if lamp.fire else 1.0)
		RenderingServer.global_shader_parameter_set(NAMES[i] + "_color", color)


func _choose(at: Vector3) -> void:
	var lower := _estate.map.in_lower(at)
	var here := Vector2(at.x, at.z)
	var cell := _estate.map.lower_cell(at) if lower else -1
	var best: Array = []
	for lamp: Dictionary in _lamps:
		if bool(lamp.den) != lower:
			continue
		var place := EstateScene.v3(lamp.at)
		var d := Vector3(place.x - at.x, place.y - at.y - 1.5 if lower else 0.0, place.z - at.z).length() / sqrt(float(lamp.i))
		if d < REACH:
			best.append([d, lamp])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var chosen: Array = []
	for pair: Array in best:
		var lamp: Dictionary = pair[1]
		if (int(lamp.cell) == -1 or int(lamp.cell) == cell) if lower else (_estate.map.in_view(here, Vector2(lamp.at[0], lamp.at[2])) and not _estate.map.floor_between(at, EstateScene.v3(lamp.at))):
			chosen.append(lamp)
			if chosen.size() == _count:
				break
	for i in _count:
		_wanted[i] = not _held[i].is_empty() and chosen.any(func(l: Dictionary) -> bool: return is_same(l, _held[i]))
	for lamp: Dictionary in chosen:
		if _held.any(func(l: Dictionary) -> bool: return is_same(l, lamp)):
			continue
		for i in _count:
			if not _wanted[i] and _strength[i] < 0.02:
				_held[i] = lamp
				_wanted[i] = true
				RenderingServer.global_shader_parameter_set(NAMES[i], EstateScene.v3(lamp.at) - Vector3(0.0, 0.1, 0.0))
				break

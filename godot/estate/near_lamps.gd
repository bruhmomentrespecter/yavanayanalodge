class_name NearLamps
extends Node
## Every lantern has a lamp of its own, an OmniLight3D in the group "lamps", which is out while you are elsewhere: only the two that matter
## most where you stand are lit, or four on a PC, and as you walk they fade over to the next. A lamp that is not in the group is always lit.

const REACH := 13.0
const House := preload("res://house/house.gd")

var _estate: House
var _lamps: Array[Lamp] = []
var _count := 2
var _held: Array[Lamp] = [null, null, null, null]
var _strength: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wanted: Array[bool] = [false, false, false, false]
var _wait := 0
var _time := 0.0


class Lamp:
	var light: OmniLight3D
	var at := Vector3.ZERO
	var strength := 1.0
	var lower := false
	var cell := -1
	var fire := false


func setup(estate: House, count: int) -> void:
	_estate = estate
	_count = count
	for node in get_tree().get_nodes_in_group(&"lamps"):
		var lamp := Lamp.new()
		lamp.light = node as OmniLight3D
		if lamp.light == null:
			continue
		lamp.at = lamp.light.global_position
		lamp.strength = lamp.light.light_energy
		lamp.fire = lamp.light.is_in_group(&"fires")
		lamp.lower = lamp.light.get_meta(&"lower", estate.map.in_lower(lamp.at))
		lamp.cell = lamp.light.get_meta(&"cell", estate.map.lower_cell(lamp.at) if lamp.lower else -1)
		lamp.light.visible = false
		_lamps.append(lamp)


## After a jump to another room there is nothing to fade from.
func forget() -> void:
	for lamp in _lamps:
		lamp.light.visible = false
	_held = [null, null, null, null]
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
		var lamp := _held[i]
		if lamp != null and is_instance_valid(lamp.light):
			lamp.light.light_energy = _strength[i] * lamp.strength * _estate.hour.lamps * (flicker * 1.3 if lamp.fire else 1.0)
			lamp.light.visible = _strength[i] > 0.004


func _choose(at: Vector3) -> void:
	var lower := _estate.map.in_lower(at)
	var here := Vector2(at.x, at.z)
	var cell := _estate.map.lower_cell(at) if lower else -1
	var best: Array = []
	for lamp in _lamps:
		if lamp.lower != lower or not is_instance_valid(lamp.light):
			continue
		var place := lamp.at
		var d := Vector3(place.x - at.x, place.y - at.y - 1.5 if lower else 0.0, place.z - at.z).length() / sqrt(lamp.strength / 1.0186)
		if d < REACH:
			best.append([d, lamp])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var chosen: Array[Lamp] = []
	for pair: Array in best:
		var lamp: Lamp = pair[1]
		if (lamp.cell == -1 or lamp.cell == cell) if lower else (_estate.map.in_view(here, Vector2(lamp.at.x, lamp.at.z)) and not _estate.map.floor_between(at, lamp.at)):
			chosen.append(lamp)
			if chosen.size() == _count:
				break
	for i in _count:
		_wanted[i] = _held[i] != null and chosen.has(_held[i])
	for lamp in chosen:
		if _held.has(lamp):
			continue
		for i in _count:
			if not _wanted[i] and _strength[i] < 0.02:
				if _held[i] != null and is_instance_valid(_held[i].light):
					_held[i].light.visible = false
				_held[i] = lamp
				_strength[i] = 0.0
				_wanted[i] = true
				break

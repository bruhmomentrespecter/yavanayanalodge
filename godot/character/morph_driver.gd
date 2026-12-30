class_name MorphDriver
extends Node
## Drives blend shapes by name on every mesh that has them. Several sources may drive one shape: they add up, held within its
## limits, so that a hand and the wind can share a shape. A shape nobody drives is left to the animations.

@export var meshes: Array[MeshInstance3D] = []
## If set, shapes are written once more after the skeleton's modifiers, so that correctives are not a frame late.
@export var skeleton: Skeleton3D

var _shapes: Dictionary = {}   # tidy name -> {name, at: [[mesh, index]], parts: {source: float}, low, high, live}
var _drivers: Dictionary = {}  # "shape|source" -> Dictionary
var _missing: Dictionary = {}


func _ready() -> void:
	for mesh in meshes:
		if mesh.mesh == null:
			continue
		for i in mesh.get_blend_shape_count():
			var shape := _shape_name(mesh.mesh, i)
			var key := BoneNames.tidy(shape)
			if not _shapes.has(key):
				_shapes[key] = {name = shape, at = [], parts = {}, low = 0.0, high = 1.0, live = false}
			_shapes[key].at.append([mesh, i])
	if skeleton != null:
		skeleton.skeleton_updated.connect(_write)


func names() -> PackedStringArray:
	var out := PackedStringArray()
	for shape: Dictionary in _shapes.values():
		out.append(shape.name)
	return out


func has_shape(shape: String) -> bool:
	return _shapes.has(BoneNames.tidy(shape))


## From a slider, an animation or any other call. False if there is no such shape.
func set_value(shape: String, value: float, source: StringName = &"main") -> bool:
	var found := _find(shape)
	if found.is_empty():
		return false
	found.parts[source] = value if is_finite(value) else 0.0
	return true


func get_value(shape: String) -> float:
	var found: Dictionary = _shapes.get(BoneNames.tidy(shape), {})
	return found.at[0][0].get_blend_shape_value(found.at[0][1]) if not found.is_empty() else 0.0


func set_limits(shape: String, low: float, high: float) -> void:
	var found := _find(shape)
	if not found.is_empty():
		found.low = low
		found.high = high


## Takes a source away. With none left the shape goes to 0 and is free again.
func clear(shape: String, source: StringName = &"main") -> void:
	var key := BoneNames.tidy(shape)
	_drivers.erase("%s|%s" % [key, source])
	if _shapes.has(key):
		_shapes[key].parts.erase(source)


## input is called with delta each frame and gives a number: see MorphInput. from..to carries it to a weight
## (from.x may be the larger, for "nearer is more"); rate (1/s) makes it follow softly.
func drive(shape: String, input: Callable, from := Vector2(0, 1), to := Vector2(0, 1), rate := 0.0, source: StringName = &"main") -> bool:
	if _find(shape).is_empty():
		return false
	_drivers["%s|%s" % [BoneNames.tidy(shape), source]] = {shape = shape, input = input, from = from, to = to, rate = rate, source = source, value = NAN}
	return true


func _process(delta: float) -> void:
	for d: Dictionary in _drivers.values():
		var share: float = clampf(inverse_lerp(d.from.x, d.from.y, float(d.input.call(delta))), 0.0, 1.0)
		var goal: float = lerpf(d.to.x, d.to.y, share)
		d.value = goal if is_nan(d.value) or d.rate <= 0.0 else lerpf(d.value, goal, 1.0 - exp(-d.rate * delta))
		set_value(d.shape, d.value, d.source)
	_write()


func _write() -> void:
	for shape: Dictionary in _shapes.values():
		if shape.parts.is_empty() and not shape.live:
			continue
		var sum := 0.0
		for value: float in shape.parts.values():
			sum += value
		var weight := clampf(sum, shape.low, shape.high)
		for spot: Array in shape.at:
			if is_instance_valid(spot[0]):
				spot[0].set_blend_shape_value(spot[1], weight)
		shape.live = not shape.parts.is_empty()


func _find(shape: String) -> Dictionary:
	var found: Dictionary = _shapes.get(BoneNames.tidy(shape), {})
	if found.is_empty() and not _missing.has(shape):
		_missing[shape] = true
		push_warning("MorphDriver: no blend shape called %s" % shape)
	return found


static func _shape_name(mesh: Mesh, index: int) -> String:
	return String((mesh as ArrayMesh).get_blend_shape_name(index)) if mesh is ArrayMesh else ""

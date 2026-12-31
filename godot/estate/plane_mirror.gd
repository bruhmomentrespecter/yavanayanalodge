class_name PlaneMirror
extends SubViewport
## Draws the estate once more as a flat mirror sees it, just for that mirror. Rests while the mirror is out of sight.
## The picture's near edge lies in the mirror itself, so nothing behind or below it gets in the way.

const House := preload("res://house/house.gd")

var on := true
## Where you have to be for the mirror to matter.
var reach := AABB()

var _estate: House
var _pane: MeshInstance3D
var _eye: Camera3D
var _camera := Camera3D.new()
var _own: Environment
var _odd := false


func setup(estate: House, pane: MeshInstance3D, eye: Camera3D, area: AABB, pixels: int) -> void:
	_estate = estate
	_pane = pane
	_eye = eye
	reach = area
	var shape := (pane.mesh as QuadMesh).size
	size = Vector2i(pixels, roundi(pixels * shape.y / shape.x))
	msaa_3d = Viewport.MSAA_DISABLED
	positional_shadow_atlas_size = 0
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera.cull_mask = 1
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	# the picture is toned once, with the rest of the screen, so not here
	_own = estate.environment.duplicate() as Environment
	_own.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_own.tonemap_exposure = 1.0
	_own.glow_enabled = false
	_camera.environment = _own
	add_child(_camera)
	(pane.material_override as ShaderMaterial).set_shader_parameter("mirror", get_texture())
	set_on(true)


func _ready() -> void:
	_camera.current = true


func set_on(value: bool) -> void:
	on = value
	(_pane.material_override as ShaderMaterial).set_shader_parameter("mirror_on", 1.0 if on else 0.0)


func _process(_delta: float) -> void:
	if _eye == null:
		return
	_odd = not _odd
	var place := _pane.global_transform
	var away := (_eye.global_position - place.origin).dot(place.basis.z)
	if not on or not _odd or away < 0.03 or not reach.has_point(_eye.global_position) or not _pane.is_visible_in_tree() or not _in_sight():
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_own.fog_light_color = _estate.environment.fog_light_color
	_own.fog_depth_begin = _estate.environment.fog_depth_begin
	_own.fog_depth_end = _estate.environment.fog_depth_end
	_own.ambient_light_color = _estate.environment.ambient_light_color
	# from behind the mirror, looking straight out through it
	var from := _eye.global_position - place.basis.z * 2.0 * away
	_camera.global_transform = Transform3D(Basis(-place.basis.x, place.basis.y, -place.basis.z), from)
	var middle := place.origin - from
	_camera.set_frustum((_pane.mesh as QuadMesh).size.y, Vector2(middle.dot(-place.basis.x), middle.dot(place.basis.y)), away, 120.0 + away)
	# every second frame is enough
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _in_sight() -> bool:
	var box := _pane.global_transform * _pane.get_aabb()
	for plane in _eye.get_frustum():
		var outside := true
		for i in 8:
			if not plane.is_point_over(box.get_endpoint(i)):
				outside = false
				break
		if outside:
			return false
	return true

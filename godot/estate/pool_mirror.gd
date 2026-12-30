class_name PoolMirror
extends SubViewport
## Draws the room once more from below the water, small, for the pool's reflection. Rests while the pool is out of sight.

## Share of the screen's width and height.
const SIZE := 0.4

var on := true

var _estate: EstateScene
var _eye: Camera3D
var _camera := Camera3D.new()
var _own := Environment.new()
var _odd := false


func setup(estate: EstateScene, eye: Camera3D) -> void:
	_estate = estate
	_eye = eye
	msaa_3d = Viewport.MSAA_DISABLED
	positional_shadow_atlas_size = 0
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera.cull_mask = 1
	add_child(_camera)
	estate.pool_material.set_shader_parameter("mirror", get_texture())


func _ready() -> void:
	# the picture is toned once, with the rest of the screen, so not here
	_own = _estate.environment.duplicate() as Environment
	_own.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_own.tonemap_exposure = 1.0
	_camera.environment = _own
	_camera.current = true
	get_tree().root.size_changed.connect(_fit)
	_fit()


func set_on(value: bool) -> void:
	on = value
	_estate.pool_material.set_shader_parameter("mirror_on", 1.0 if on else 0.0)
	if not on:
		render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(_delta: float) -> void:
	if not on or _eye == null:
		return
	_odd = not _odd
	var seen := _in_sight()
	# every second frame is enough for moving water
	render_target_update_mode = SubViewport.UPDATE_ONCE if seen and _odd else SubViewport.UPDATE_DISABLED
	if not seen or not _odd:
		return
	_own.fog_light_color = _estate.environment.fog_light_color
	_own.fog_depth_begin = _estate.environment.fog_depth_begin
	_own.fog_depth_end = _estate.environment.fog_depth_end
	var water: float = _estate.data.water
	var from := _eye.global_transform
	# up is turned round so that the axes stay right-handed; the pool's shader turns the picture back
	var axes := Basis(_flip(from.basis.x), -_flip(from.basis.y), _flip(from.basis.z))
	_camera.global_transform = Transform3D(axes, Vector3(from.origin.x, 2.0 * water - from.origin.y, from.origin.z))
	_camera.fov = _eye.fov
	_camera.near = _eye.near
	_camera.far = 90.0


static func _flip(v: Vector3) -> Vector3:
	return Vector3(v.x, -v.y, v.z)


func _in_sight() -> bool:
	var box := _estate.pool.global_transform * _estate.pool.get_aabb()
	for plane in _eye.get_frustum():
		var outside := true
		for i in 8:
			if not plane.is_point_over(box.get_endpoint(i)):
				outside = false
				break
		if outside:
			return false
	return true


func _fit() -> void:
	size = Vector2i((Vector2(get_tree().root.size) * SIZE).max(Vector2(64, 64)))

extends Resource
## The light of one time of day in one kind of weather. The twelve of them are in house/hours.
## Colours here are light, not paint: x, y, z are red, green, blue, and may be above 1.

@export_group("Light")
@export var sky := Vector3.ONE
@export var ground := Vector3.ONE
@export var sun := Vector3.ONE
## The sun's disc in the sky.
@export var sun_disc := Vector3.ONE
## The warm glow of all lanterns together.
@export var lantern := Vector3.ONE
@export var daylight_indoors := 1.0
## How strongly the nearest lamps shine.
@export var lamps := 1.0
@export var exposure := 1.0

@export_group("Sky and distance")
@export var zenith := Vector3.ZERO
@export var horizon := Vector3.ZERO
@export var far_hills := Vector3.ZERO
@export var night := 0.0
@export var haze_strength := 1.0
@export var reflected_sky := 1.0
## Where the mist begins and where it hides everything, in metres.
@export var mist_from := 14.0
@export var mist_to := 175.0

@export_group("Rain")
@export_range(0.0, 1.0) var rain := 0.0
@export var wetness := 0.0
@export var ripples := 0.0
@export var volume := 0.0
@export var drop_length := 0.3
@export var drop_speed := 1.0
@export var drop_strength := 0.0
@export var wind := 0.0

@export_group("Glowing things")
## Materials that change with the hour, and their colour.
@export var tints: Dictionary[ShaderMaterial, Vector3] = {}
@export var shines: Dictionary[ShaderMaterial, Vector3] = {}


func show() -> void:
	var values := {
		&"sky_light": sky, &"ground_light": ground, &"sun_disc": sun_disc, &"lamp": lantern, &"day_in": daylight_indoors, &"lamp_k": lamps,
		&"zenith": zenith, &"horizon": horizon, &"far_hills": far_hills, &"night": night, &"day_k": haze_strength, &"sky_k": reflected_sky,
		&"wetness": wetness, &"ripples": ripples,
	}
	for key: StringName in values:
		RenderingServer.global_shader_parameter_set(key, values[key])
	for material in tints:
		material.set_shader_parameter(&"tint", tints[material])
	for material in shines:
		material.set_shader_parameter(&"emissive", shines[material])


## Light as a colour, which Godot keeps in another form.
static func paint(light: Vector3) -> Color:
	return Color(light.x, light.y, light.z).linear_to_srgb()

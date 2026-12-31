class_name NPCKitPreset
extends Resource
## Everything an NPCKitAgent sets up on one character. Write it as JSON (see templates/) or make it in the Inspector and save it as .tres.

## For PoseMachine.define(): {name = {clip, loop, fade, next}}. Empty: the model's first animation.
@export var states: Dictionary = {}
@export var start_state := ""
## An additive clip over all poses: {clip, amount}
@export var breath: Dictionary = {}
## Without such a clip: {bones, degrees, per_minute, axis}
@export var breathing: Dictionary = {}
## Hands, or feet: {name, upper, lower, end, palm = [x, y, z], elbow = [x, y, z]}. "left" and "right" are ordinary names here.
@export var limbs: Array[Dictionary] = []
## {root, and any setting of SpringChain}
@export var springs: Array[Dictionary] = []
## What the character's own chains slide over: {bone, radius, offset = [x, y, z]}
@export var spring_balls: Array[Dictionary] = []
@export var wind := Vector3.ZERO
@export var gust := 0.0
## Radius of the ball with which the player's hands push the chains. 0: they do not.
@export var hand_ball := 0.05
## Rules as in CorrectiveMorphs; those in the file are read as well.
@export var correctives: Array[Dictionary] = []
@export var points: Array[InteractionPointConfig] = []


static func load_from(path: String) -> NPCKitPreset:
	if path.get_extension().to_lower() != "json":
		var made := load(path) as NPCKitPreset
		if made == null:
			push_warning("NPCKitPreset: %s is not a preset" % path.get_file())
		return made
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		push_warning("NPCKitPreset: %s, line %d: %s" % [path.get_file(), json.get_error_line() + 1, json.get_error_message()])
		return null
	if not json.data is Dictionary:
		push_warning("NPCKitPreset: %s has to be one { } block" % path.get_file())
		return null
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> NPCKitPreset:
	var preset := NPCKitPreset.new()
	var plain := data.duplicate()
	var list: Variant = plain.get("points", [])
	plain.erase("points")
	KitData.fill(preset, plain, "the preset")
	if list is Array:
		for one: Variant in list:
			if one is Dictionary:
				preset.points.append(InteractionPointConfig.from_dict(one))
	return preset

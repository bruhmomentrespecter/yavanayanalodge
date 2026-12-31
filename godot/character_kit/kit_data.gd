class_name KitData
extends RefCounted
## Names that the kit's parts share, and help with reading presets.
## Turns plain data, as JSON has it, into the values that Godot wants.


## Groups: the player's hands, and the characters that an NPCKitAgent runs.
const HANDS := &"kit_hands"
const AGENTS := &"kit_agents"


## Sets the properties of an object from a dictionary. Keys that start with _ are remarks. A key it does not know gives one message.
static func fill(target: Object, data: Dictionary, what: String) -> void:
	for key: String in data:
		if key.begins_with("_"):
			continue
		if not key in target:
			push_warning("Character kit: %s has no setting called %s" % [what, key])
			continue
		var now: Variant = target.get(key)
		var value: Variant = data[key]
		if now is Vector3:
			target.set(key, vector(value, now))
		elif now is Array and value is Array:
			(now as Array).assign(value)
		elif now is StringName:
			target.set(key, StringName(str(value)))
		elif now is int and value is float:   # JSON knows only one kind of number
			target.set(key, int(value))
		elif now is String:
			target.set(key, str(value))
		elif typeof(now) == typeof(value) or (now is float and value is int):
			target.set(key, value)
		else:
			push_warning("Character kit: %s: %s is of the wrong kind" % [what, key])


static func vector(value: Variant, otherwise := Vector3.ZERO) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and (value as Array).size() == 3:
		return Vector3(value[0], value[1], value[2])
	return otherwise


static func pair(value: Variant, otherwise := Vector2(0, 1)) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and (value as Array).size() == 2:
		return Vector2(value[0], value[1])
	return otherwise


static func names(value: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if value is Array or value is PackedStringArray:
		for one: Variant in value:
			out.append(str(one))
	return out

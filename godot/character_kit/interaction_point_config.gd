class_name InteractionPointConfig
extends Resource
## What one BodyInteractionPoint does. All parts are optional and go together in any combination; an empty dictionary leaves a part out.
## Distances are metres in the space of the bone, turned by "turn".

@export var id := "point"
@export var enabled := true

@export_group("Place")
@export var bone := ""
@export var offset := Vector3.ZERO
## Degrees.
@export var turn := Vector3.ZERO
## Size of the ball that the player has to look at.
@export var radius := 0.08

@export_group("Grip")
## "left", "right", or empty for the nearer free hand.
@export var side: StringName
@export var match_turn := true
## The hand goes there. False: only the signal used, unless there is a clasp.
@export var reaches := true
## The point itself comes off and goes with the hand.
@export var carry := false

@export_group("What happens")
## Seconds in which effects come and go.
@export var fade := 0.3
## A part that is pulled along a line: {morph, to = [x, y, z] from the point, rate, settle, stays}
@export var pull: Dictionary = {}
## The hand presses in: {morph, axis = [x, y, z], depth, weight, rate}
@export var press: Dictionary = {}
## Shapes that follow a movement: {morph, input = distance | progress | effort | flutter, when = held | always, from = [a, b], to = [a, b], rate}
## and for each input: distance none; progress path = [x, y, z]; effort gain, decay, still, full; flutter strength, speed, seed
@export var morphs: Array[Dictionary] = []
## Holds hands instead of the grip: {limb, lead, drop, shake}
@export var clasp: Dictionary = {}
## While held: {pose, override = {clip, bones, amount}, breath = {clip, amount}}
@export var reaction: Dictionary = {}


static func from_dict(data: Dictionary) -> InteractionPointConfig:
	var config := InteractionPointConfig.new()
	KitData.fill(config, data, "point " + str(data.get("id", "")))
	return config

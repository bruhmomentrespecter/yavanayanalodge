class_name SpringChain
extends Resource
## One loose chain for SecondarySpring.

@export var root_bone := ""
## Empty: down to the first fork.
@export var end_bone := ""
## Pulls back to the pose.
@export var stiffness := 1.0
## Kills speed, 0..1.
@export_range(0.0, 1.0) var drag := 0.4
## A speed, not an acceleration.
@export var gravity := 0.0
@export var radius := 0.02
## Also keeps the root's turn as the pose has it: for a root whose skin is shared with the body.
@export var anchor := false
## A bone whose own movement the chain does not feel. Empty: the world, so walking makes the chain trail.
@export var centre_bone := ""
## The most a joint bends away from rest, in degrees. 180: no limit.
@export_range(0.0, 180.0) var limit := 180.0


static func make(root: String, settings := {}) -> SpringChain:
	var chain := SpringChain.new()
	chain.root_bone = root
	for key: String in settings:
		chain.set(key, settings[key])
	return chain

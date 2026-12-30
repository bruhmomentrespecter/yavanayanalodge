class_name Interactable
extends Area3D
## Something the player can look at and use. Needs a CollisionShape3D. What happens is up to whoever listens.

signal focused(on: bool)
signal used(hand: HandReach)
signal held(hand: HandReach)
signal let_go(hand: HandReach)

@export var enabled := true
## Where the hand goes; empty: this node. On a character use a palm or a socket.
@export var grip: Node3D
## "left", "right", or empty for the nearer free hand.
@export var side: StringName
## The thing goes with the hand.
@export var carry := false
## What to carry; empty: the parent if it is a RigidBody3D, else this node.
@export var body: Node3D
@export var match_turn := true
## False: only emits used, for things that start something of their own, such as a HandClasp.
@export var reaches := true


func target() -> Node3D:
	if carry:
		if body != null:
			return body
		return get_parent() as Node3D if get_parent() is RigidBody3D else self
	return grip if grip != null else self

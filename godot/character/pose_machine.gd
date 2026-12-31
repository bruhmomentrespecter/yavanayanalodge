class_name PoseMachine
extends AnimationTree
## Base poses, one at a time, cross-faded. Builds its own tree:
##     States (state machine) -> Speed -> Breath (added on top) -> Override (takes over some bones) -> output
## A state without a clip is a placeholder: it can be entered and holds the rest pose until set_clip() gives it one.
##
##     poses.define({idle = {clip = "Idle"}, walk = {clip = "Walk"}, sit = {clip = "SitDown", loop = false, next = "sitting"}, sitting = {}})
##     poses.go("walk")

const PLACEHOLDER := "placeholder"

@export var player: AnimationPlayer
## Seconds for a state that does not say its own.
@export var default_fade := 0.25

var current := ""

var _states := AnimationNodeStateMachine.new()
var _breath := AnimationNodeAnimation.new()
var _override := AnimationNodeAnimation.new()
var _override_mix := AnimationNodeBlend2.new()
var _library := AnimationLibrary.new()
var _filtered: Array[NodePath] = []   # what the present override takes over


func _ready() -> void:
	if player == null:
		return
	_library.add_animation("empty", Animation.new())
	player.add_animation_library(PLACEHOLDER, _library)
	anim_player = get_path_to(player)   # after the library is there: the tree takes over the player's libraries now
	_breath.animation = PLACEHOLDER + "/empty"
	_override.animation = PLACEHOLDER + "/empty"
	_override_mix.filter_enabled = true
	var tree := AnimationNodeBlendTree.new()
	tree.add_node("States", _states)
	tree.add_node("Speed", AnimationNodeTimeScale.new())
	tree.add_node("BreathClip", _breath)
	tree.add_node("Breath", AnimationNodeAdd2.new())
	tree.add_node("OverrideClip", _override)
	tree.add_node("Override", _override_mix)
	tree.connect_node("Speed", 0, "States")
	tree.connect_node("Breath", 0, "Speed")
	tree.connect_node("Breath", 1, "BreathClip")
	tree.connect_node("Override", 0, "Breath")
	tree.connect_node("Override", 1, "OverrideClip")
	tree.connect_node("output", 0, "Override")
	tree_root = tree
	active = true


## {state: {clip, loop, fade, next}}. Call it once, with all states.
func define(states: Dictionary) -> void:
	for state: String in states:
		_states.add_node(state, AnimationNodeAnimation.new())
		var info: Dictionary = states[state]
		if not set_clip(state, info.get("clip", ""), info.get("loop", true)):
			(_states.get_node(state) as AnimationNodeAnimation).animation = PLACEHOLDER + "/empty"
	for from: String in states:
		for to: String in states:
			if from == to:
				continue
			var change := AnimationNodeStateMachineTransition.new()
			change.xfade_time = states[to].get("fade", default_fade)
			if states[from].get("next", "") == to:
				change.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
				change.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
			_states.add_transition(from, to, change)


## The real animation, when it exists. False if the player has no such clip.
func set_clip(state: String, clip: String, loop := true) -> bool:
	if clip.is_empty() or not player.has_animation(clip) or not _states.has_node(state):
		return false
	player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	(_states.get_node(state) as AnimationNodeAnimation).animation = clip
	return true


func go(state: String) -> bool:
	if not _states.has_node(state):
		return false
	var playback := get("parameters/States/playback") as AnimationNodeStateMachinePlayback
	if current.is_empty():
		playback.start(state)
	elif playback.get_current_node() != state:
		playback.travel(state)
	current = state
	return true


func set_speed(scale: float) -> void:
	set("parameters/Speed/scale", scale)


## An additive clip on top of any state, such as breathing. For a figure without one use the Breathing modifier.
func set_breath(clip: String, amount := 1.0) -> void:
	if player.has_animation(clip):
		_breath.animation = clip
	set("parameters/Breath/add_amount", amount)


## A clip that takes over the bones named and those below them, over whatever state is active. Set amount to 0 to give them back.
func set_override(clip: String, bones: PackedStringArray, skeleton: Skeleton3D, amount := 1.0) -> void:
	if player.has_animation(clip):
		for path in _filtered:
			_override_mix.set_filter_path(path, false)
		_filtered.clear()
		_override.animation = clip
		var chosen := PackedInt32Array()
		for bone in bones:
			chosen.append(BoneNames.find(skeleton, bone))
		var animation := player.get_animation(clip)
		for track in animation.get_track_count():
			var path := animation.track_get_path(track)
			var at := skeleton.find_bone(path.get_concatenated_subnames())
			var inside := false
			while at >= 0 and not inside:
				inside = chosen.has(at)
				at = skeleton.get_bone_parent(at)
			_override_mix.set_filter_path(path, inside)
			if inside:
				_filtered.append(path)
	set("parameters/Override/blend_amount", amount)

class_name MyAnimations
extends Node
## Brings the animated models of your own scene to life. A model's first animation starts by itself and repeats, unless you chose one with
## Autoplay in the editor or steer the model with an AnimationTree. N plays the next one of the model nearest to you, M stops it or lets it go on.

const REACH := 12.0
const STILL := &"RESET"      # Godot's own name for the pose at rest

var _players: Array[AnimationPlayer] = []


func setup(things: Node) -> void:
	var steered := {}
	for tree: AnimationTree in things.find_children("*", "AnimationTree", true, false):
		var player := tree.get_node_or_null(tree.anim_player)
		if tree.active and player != null:
			steered[player] = true
	for player: AnimationPlayer in things.find_children("*", "AnimationPlayer", true, false):
		if steered.has(player) or _names(player).is_empty():
			continue
		_players.append(player)
		if player.autoplay == "" and not player.is_playing():
			_start(player, _names(player)[0])


## What to tell once everything is there.
func summary() -> String:
	if _players.is_empty():
		return ""
	return "%d animated in my_things. Near one: N next animation, M stop" % _players.size()


## Plays the next animation of the nearest model, and says which.
func next(at: Vector3) -> String:
	var player := _nearest(at)
	if player == null:
		return "No animated model near you"
	var names := _names(player)
	var i := (names.find(player.assigned_animation) + 1) % names.size()
	_start(player, names[i])
	return "%s: %s (%d of %d)" % [_title(player), names[i], i + 1, names.size()]


func stop_or_go(at: Vector3) -> String:
	var player := _nearest(at)
	if player == null:
		return "No animated model near you"
	if player.is_playing():
		player.pause()
		return _title(player) + ": stopped"
	player.play()
	return _title(player) + ": going on"


func _start(player: AnimationPlayer, title: String) -> void:
	var animation := player.get_animation(title)
	if animation.loop_mode == Animation.LOOP_NONE:
		animation.loop_mode = Animation.LOOP_LINEAR
	player.play(title, 0.25)


func _names(player: AnimationPlayer) -> Array[String]:
	var names: Array[String] = []
	for title in player.get_animation_list():
		if title != STILL:
			names.append(title)
	return names


func _nearest(at: Vector3) -> AnimationPlayer:
	var best: AnimationPlayer = null
	var least := REACH
	for player in _players:
		var model := _model(player)
		if model != null and model.global_position.distance_to(at) < least:
			least = model.global_position.distance_to(at)
			best = player
	return best


func _model(player: AnimationPlayer) -> Node3D:
	return player.get_parent() as Node3D


func _title(player: AnimationPlayer) -> String:
	return str(player.get_parent().name)

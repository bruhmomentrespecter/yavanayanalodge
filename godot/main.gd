extends Node3D
## The phone trial: the bathhouse, its pool and the garden in front of it.
## Left thumb walks, right thumb looks. On a PC: WASD or arrows, Shift to run, drag to look.

const TIMES: Array[String] = ["day", "dusk", "night"]

var estate := EstateScene.new()
var walker := Walker.new()
var mirror := PoolMirror.new()

var _stats := Label.new()
var _time := 0
var _sharp := 0
var _wait := 0.0


func _ready() -> void:
	add_child(estate)
	if not estate.build():
		_say("The estate did not load. Let Godot finish importing, then press F5 again.")
		return
	walker.setup(estate.data)
	add_child(walker)
	mirror.setup(estate, walker.camera)
	add_child(mirror)
	estate.set_time(TIMES[0])
	_make_buttons()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or estate.data.is_empty():
		return
	_wait = 0.5
	_stats.text = "%d fps   %dk triangles   %d draws" % [
		Engine.get_frames_per_second(),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))]


func _make_buttons() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(walker.stick)
	var bar := HBoxContainer.new()
	bar.position = Vector2(48, 20)
	bar.add_theme_constant_override("separation", 12)
	layer.add_child(bar)
	_button(bar, "Time of day", func() -> void:
		_time = (_time + 1) % TIMES.size()
		estate.set_time(TIMES[_time]))
	_button(bar, "Reflection", func() -> void: mirror.set_on(not mirror.on))
	_button(bar, "Sharpness", func() -> void:
		_sharp = (_sharp + 1) % 3
		get_viewport().scaling_3d_scale = [1.0, 0.75, 0.5][_sharp])
	bar.add_child(_stats)


func _button(bar: HBoxContainer, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(120, 52)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	bar.add_child(button)


func _say(text: String) -> void:
	push_error(text)
	var layer := CanvasLayer.new()
	add_child(layer)
	var label := Label.new()
	label.text = text
	label.position = Vector2(48, 48)
	layer.add_child(label)

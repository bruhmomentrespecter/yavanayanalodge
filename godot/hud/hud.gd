class_name Hud
extends CanvasLayer
## Everything on the screen: the name of the room, the menu, the buttons for the thumbs, and what people say.

const Room := preload("res://house/room.gd")

signal room_picked(room: Room)
signal time_picked(time: String)
signal weather_picked(weather: String)
signal mute_pressed
signal folk_pressed
signal reflection_pressed
signal sharpness_pressed
signal glow_pressed
signal sit_pressed
signal zoom_pressed
signal crouch_pressed
signal talk_pressed
signal lock_pressed
signal talk_ended

const INK := Color("f4ead8")
const WOOD := Color("1d1512")
const RED := Color("d8492f")

var plan := FloorPlan.new()
var talking := false

var _where := Label.new()
var _stats := Label.new()
var _menu := PanelContainer.new()
var _open: Button
var _sit: Button
var _zoom: Button
var _crouch: Button
var _talk: Button
var _lock: Button
var _say := PanelContainer.new()
var _name := Label.new()
var _line := Label.new()
var _picks := HBoxContainer.new()
var _fade := ColorRect.new()
var _message := Label.new()
var _groups := {}          # name of a set of buttons: {choice: button}
var _toggles := {}
var _root := Control.new()
var _choices: Array = []
var _pick_buttons: Array[Button] = []
var _hint := Label.new()
var _hint_tween: Tween
var _touch := false


func _init() -> void:
	_root.theme = _look()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_fade.color = Color("0c0908")
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.add_theme_font_size_override("font_size", 28)
	_message.text = "Lighting the lanterns"
	_fade.add_child(_message)
	_root.add_child(_fade)


## Once the estate is there.
func build(rooms: Array[Room], stick: TouchStick) -> void:
	_root.add_child(stick)
	_root.move_child(stick, 0)
	var title := VBoxContainer.new()
	title.position = Vector2(40, 16)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_where.add_theme_font_size_override("font_size", 28)
	_stats.add_theme_font_size_override("font_size", 14)
	for label: Label in [_where, _stats]:
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		title.add_child(label)
	_root.add_child(title)
	_open = _button("Rooms", func() -> void: show_menu(not _menu.visible))
	_pin(_open, Control.PRESET_TOP_RIGHT, Vector2(-150, 16), Vector2(120, 50))
	_build_menu(rooms)
	_touch = DisplayServer.is_touchscreen_available()
	_sit = _button("Sit down", func() -> void: sit_pressed.emit())
	_pin(_sit, Control.PRESET_BOTTOM_RIGHT, Vector2(-190, -140), Vector2(150, 60))
	_talk = _button("Talk" if _touch else "Talk (T)", func() -> void: talk_pressed.emit())
	_pin(_talk, Control.PRESET_BOTTOM_RIGHT, Vector2(-190, -210), Vector2(150, 60))
	_zoom = _button("Zoom", func() -> void: zoom_pressed.emit())
	_pin(_zoom, Control.PRESET_BOTTOM_LEFT, Vector2(300, -160), Vector2(90, 60))
	_crouch = _button("Crouch", func() -> void: crouch_pressed.emit())
	_pin(_crouch, Control.PRESET_BOTTOM_LEFT, Vector2(300, -90), Vector2(90, 60))
	_lock = _button("Lock mouse to look", func() -> void: lock_pressed.emit())
	_pin(_lock, Control.PRESET_BOTTOM_RIGHT, Vector2(-230, -66), Vector2(190, 46))
	_lock.visible = not _touch
	_sit.visible = false
	_talk.visible = false
	_build_talk()
	_hint.text = "Left thumb walks, right thumb looks" if _touch else "Click to look with the mouse, Esc to let go. WASD to walk, 0 to 9 to jump, Tab for the menu"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_pin(_hint, Control.PRESET_CENTER_BOTTOM, Vector2(-420, -100), Vector2(840, 30))
	_root.move_child(_fade, -1)


## Tells how to walk, for a little while.
func show_hint(more: String) -> void:
	_fade_hint(9.0)
	if more != "":
		_hint_tween.tween_callback(show_note.bind(more, 9.0))


func show_note(text: String, time := 4.0) -> void:
	_hint.text = text
	_fade_hint(time)


func _fade_hint(time: float) -> void:
	if _hint_tween != null:
		_hint_tween.kill()
	_hint.modulate.a = 1.0
	_hint_tween = create_tween()
	_hint_tween.tween_interval(time)
	_hint_tween.tween_property(_hint, "modulate:a", 0.0, 0.6)


func reveal() -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", 0.0, 0.28)
	tween.tween_callback(func() -> void:
		_fade.visible = false
		_message.text = "")


## Darkens, does the thing, and lightens again.
func through_dark(action: Callable) -> void:
	_fade.visible = true
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", 1.0, 0.2)
	tween.tween_callback(action)
	tween.tween_interval(0.05)
	tween.tween_callback(reveal)


func fail(text: String) -> void:
	push_error(text)
	_message.text = text
	_fade.visible = true
	_fade.modulate.a = 1.0


func show_menu(on: bool) -> void:
	_menu.visible = on
	_open.text = "Close" if on else "Rooms"


func set_room(room: Room) -> void:
	_where.text = (str(room.number) + "  " if room.number > 0 else "") + room.title()
	plan.here = room
	_mark("room", room.title())


func set_here(at: Vector3, yaw: float) -> void:
	if _menu.visible:
		plan.at = at
		plan.yaw = yaw
		plan.queue_redraw()


func set_stats(text: String) -> void:
	_stats.text = text


func set_choice(group: String, choice: String) -> void:
	_mark(group, choice)


func set_toggle(title: String, text: String, on: bool) -> void:
	var button: Button = _toggles[title]
	button.text = text
	button.set_pressed_no_signal(on)


func set_stance(low: bool, closer: bool) -> void:
	_colour(_crouch, low)
	_colour(_zoom, closer)


func set_seat(near: bool, sitting: bool) -> void:
	_sit.visible = (near or sitting) and not talking
	_sit.text = ("Stand up" if sitting else "Sit down") + ("" if _touch else " (F)")


func set_talk(near: bool) -> void:
	_talk.visible = near and not talking


func set_lock(on: bool) -> void:
	_lock.text = "Esc to release" if on else "Lock mouse to look"


func speak(info: Dictionary) -> void:
	talking = true
	_choices = info.get("choices", [])
	_name.text = str(info.name)
	_line.text = str(info.get("greeting", ""))
	_pick_buttons.clear()
	for old in _picks.get_children():
		old.queue_free()
	for i in _choices.size():
		var button := _button(str(_choices[i].label), choose.bind(i))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 50
		_picks.add_child(button)
		_pick_buttons.append(button)
	_say.visible = true
	_sit.visible = false
	_talk.visible = false
	show_menu(false)


func choose(i: int) -> void:
	if talking and i < _choices.size():
		_line.text = str(_choices[i].text)
		for j in _pick_buttons.size():
			_colour(_pick_buttons[j], j == i)


func hush() -> void:
	if talking:
		talking = false
		_say.visible = false
		talk_ended.emit()


## Whether a button or a panel lies there.
func covers(where: Vector2) -> bool:
	for part: Control in [_open, _menu, _sit, _talk, _zoom, _crouch, _lock, _say, _fade]:
		if part.is_visible_in_tree() and part.get_global_rect().has_point(where):
			return true
	return false


## The first finger works buttons by itself. This is for a second one, while the first is walking.
func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed or touch.index == 0 or _open == null:
		return
	for button: Button in [_open, _sit, _talk, _zoom, _crouch]:
		if button.is_visible_in_tree() and button.get_global_rect().has_point(touch.position):
			button.pressed.emit()
			get_viewport().set_input_as_handled()
			return


func _build_menu(rooms: Array[Room]) -> void:
	_pin(_menu, Control.PRESET_TOP_RIGHT, Vector2(-390, 76), Vector2(360, 560))
	_menu.anchor_bottom = 1.0
	_menu.offset_bottom = -20.0
	_menu.visible = false
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	plan.rooms = rooms
	plan.picked.connect(func(room: Room) -> void: room_picked.emit(room))
	list.add_child(plan)
	_row(list, "time", {"day": "Day", "dusk": "Dusk", "night": "Night"}, func(t: String) -> void: time_picked.emit(t))
	_row(list, "weather", {"off": "No rain", "misty": "Misty", "light": "Light", "heavy": "Heavy"}, func(w: String) -> void: weather_picked.emit(w))
	_toggle(list, "mute", "Rain sound: on", func() -> void: mute_pressed.emit())
	_toggle(list, "folk", "Characters: off", func() -> void: folk_pressed.emit())
	_toggle(list, "reflection", "Reflections: on", func() -> void: reflection_pressed.emit())
	_toggle(list, "sharpness", "Sharpness: full", func() -> void: sharpness_pressed.emit())
	_toggle(list, "glow", "Glow round lights: off", func() -> void: glow_pressed.emit())
	_groups["room"] = {}
	for r in rooms:
		var button := _button((str(r.number) if r.number > 0 else "·") + "   " + r.title(), func() -> void: room_picked.emit(r))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 46
		_groups["room"][r.title()] = button
		list.add_child(button)


func _build_talk() -> void:
	_pin(_say, Control.PRESET_CENTER_BOTTOM, Vector2(-260, -230), Vector2(520, 200))
	_say.visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_say.add_child(box)
	var head := HBoxContainer.new()
	_name.add_theme_font_size_override("font_size", 24)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_name)
	var leave := _button("×", hush)
	leave.custom_minimum_size = Vector2(46, 46)
	head.add_child(leave)
	box.add_child(head)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size = Vector2(480, 60)
	box.add_child(_line)
	_picks.add_theme_constant_override("separation", 8)
	box.add_child(_picks)


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button


func _pin(control: Control, corner: Control.LayoutPreset, at: Vector2, extent: Vector2) -> void:
	_root.add_child(control)
	control.set_anchors_preset(corner)
	control.offset_left = at.x
	control.offset_top = at.y
	control.offset_right = at.x + extent.x
	control.offset_bottom = at.y + extent.y


func _row(list: VBoxContainer, group: String, choices: Dictionary, action: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_groups[group] = {}
	for choice: String in choices:
		var button := _button(choices[choice], action.bind(choice))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 46
		_groups[group][choice] = button
		row.add_child(button)
	list.add_child(row)


func _toggle(list: VBoxContainer, title: String, text: String, action: Callable) -> void:
	var button := _button(text, action)
	button.custom_minimum_size.y = 46
	_toggles[title] = button
	list.add_child(button)


func _mark(group: String, choice: String) -> void:
	for key: String in _groups[group]:
		_colour(_groups[group][key], key == choice)


func _colour(button: Button, on: bool) -> void:
	if on:
		button.add_theme_stylebox_override("normal", _box(RED))
		button.add_theme_stylebox_override("hover", _box(RED.lightened(0.1)))
	else:
		button.remove_theme_stylebox_override("normal")
		button.remove_theme_stylebox_override("hover")


func _look() -> Theme:
	var look := Theme.new()
	look.default_font_size = 18
	look.set_color("font_color", "Button", INK)
	look.set_color("font_hover_color", "Button", INK)
	look.set_color("font_color", "Label", INK)
	look.set_stylebox("normal", "Button", _box(Color(WOOD, 0.88)))
	look.set_stylebox("hover", "Button", _box(Color("3a2c26")))
	look.set_stylebox("pressed", "Button", _box(RED))
	look.set_stylebox("panel", "PanelContainer", _box(Color(WOOD, 0.94), 14.0))
	return look


func _box(colour: Color, margin := 10.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(4)
	box.set_content_margin_all(margin)
	return box

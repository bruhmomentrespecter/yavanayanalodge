extends Node3D
## The estate: puts the house, the walker, the weather, the people and the menu together.
## This script sits on the first node of lodge.tscn. The house is house/house.tscn; models of your own go into lodge.tscn.
## Left thumb walks, right thumb looks. On a PC: WASD, drag to look, Shift runs, Space jumps, F sits, C crouches, Z zooms, T talks, 0 to 9 jump, Tab opens the menu.

const House := preload("res://house/house.gd")
const Room := preload("res://house/room.gd")
const Solid := preload("res://estate/own_models.gd")
## A scene of your own from an earlier version of this project, if there is one, is still shown.
const MINE := "res://my_things/my_things.tscn"

## Shows the lighter house that a phone gets: fewer plants, rougher shapes far away, two lit lamps. Tick it to see that one on a PC.
@export var phone_version := false
## Puts a jointed test figure and a prop in front of the start, to try the character kit: see character_kit/README.md.
@export var kit_test := false

var folk: Folk
var kit: PlayerKit
var mirrors: Array[PlaneMirror] = []

var _time := "day"
var _sky := "off"
var _sharp := 0
var _chosen := false       # the sharpness was set by hand: leave it
var _slow := 0.0
var _room: Room
var _seats: Array[Node3D] = []
var _wait := 0.0
var _running := false

@onready var estate: House = $House
@onready var walker: Walker = $Player
@onready var weather: EstateWeather = $Weather
@onready var lamps: NearLamps = $Lamps
@onready var hud: Hud = $Hud
@onready var animations: MyAnimations = $"Model animations"


func _ready() -> void:
	# let the first picture through before the long work, and give the floors time to become solid
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	var phone := phone_version or OS.has_feature("mobile")
	if phone:
		get_viewport().mesh_lod_threshold = 2.5
	estate.setup(phone)
	_add_my_things()
	for node in get_tree().get_nodes_in_group(&"seats"):
		_seats.append(node as Node3D)
	lamps.setup(estate, 2 if phone else 4)
	weather.setup(estate, phone)
	var pixels := 512 if OS.has_feature("mobile") else 1024
	_add_mirror(estate.pool, AABB(Vector3(-17, -1, -36), Vector3(29, 12, 46)), pixels)
	_add_mirror(estate.mirror, AABB(Vector3(0.2, -1, -3), Vector3(7.1, 4, 11.3)), pixels)
	hud.build(estate.map.rooms, walker.stick)
	_connect()
	_set_hour(_time, _sky)
	walker.setup(estate.map, _seats)
	if kit_test:
		var test := KitSmokeTest.new()
		add_child(test)
		test.setup(walker, estate.map)
	kit = PlayerKit.new()
	add_child(kit)
	kit.note.connect(hud.show_note)
	kit.setup(walker, estate.map)
	_running = true
	hud.reveal()
	hud.show_hint(animations.summary())
	if not OS.has_feature("mobile"):
		_toggle_glow()


func _process(delta: float) -> void:
	if not _running:
		return
	delta = minf(delta, 0.05)
	var at := walker.at
	estate.look_from(at)
	lamps.update(at, delta)
	weather.update(at, walker.camera.global_position, walker.yaw, delta)
	if folk != null and folk.visible:
		folk.update(at, walker.camera.global_position, delta)
		if folk.speaking != null and folk.speaking.at.distance_to(at) > 3.7:
			hud.hush()
		hud.set_talk(folk.nearest(at, walker.yaw) != null)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.25
	estate.light_ordinary(at)
	_ease(0.25)
	if not OS.has_feature("mobile") and not get_window().has_focus():
		hud.show_note("The keyboard is not in the game: click here", 0.6)
	var room := estate.map.room_at(at)
	if room != _room:
		_room = room
		hud.set_room(room)
	hud.set_here(at, walker.yaw)
	hud.set_stats("%d fps   %dk triangles   %d draws" % [
		Engine.get_frames_per_second(),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not _running:
		return
	var code := key.physical_keycode
	if code >= KEY_0 and code <= KEY_9:
		var number := int(code - KEY_0)
		if hud.talking and number > 0:
			hud.choose(number - 1)
			return
		for room in estate.map.rooms:
			if room.number == (10 if number == 0 else number):
				_go(room)
				return
	match code:
		KEY_F:
			walker.toggle_seat()
		KEY_SPACE:
			walker.jump()
		KEY_C:
			walker.toggle_low()
		KEY_Z:
			walker.toggle_zoom()
		KEY_T:
			if hud.talking:
				hud.hush()
			else:
				_talk()
		KEY_N:
			hud.show_note(animations.next(walker.at))
		KEY_M:
			hud.show_note(animations.stop_or_go(walker.at))
		KEY_TAB:
			walker.lock_mouse(false)
			hud.show_menu(true)
		KEY_ESCAPE:
			walker.lock_mouse(false)
			hud.show_menu(false)
			hud.hush()


func _add_my_things() -> void:
	if ResourceLoader.exists(MINE):
		var scene := load(MINE) as PackedScene
		if scene != null:
			add_child(scene.instantiate())
	Solid.make_solid(self, estate)
	animations.setup(self)


func _connect() -> void:
	hud.room_picked.connect(_go)
	hud.time_picked.connect(func(time: String) -> void: _set_hour(time, _sky))
	hud.weather_picked.connect(func(sky: String) -> void: _set_hour(_time, sky))
	hud.mute_pressed.connect(func() -> void:
		weather.muted = not weather.muted
		hud.set_toggle("mute", "Rain sound: " + ("off" if weather.muted else "on"), false))
	hud.folk_pressed.connect(_toggle_folk)
	hud.reflection_pressed.connect(func() -> void:
		for mirror in mirrors:
			mirror.set_on(not mirror.on)
		hud.set_toggle("reflection", "Reflections: " + ("on" if mirrors[0].on else "off"), false))
	hud.sharpness_pressed.connect(func() -> void:
		_chosen = true
		_set_sharp((_sharp + 1) % 3))
	hud.glow_pressed.connect(_toggle_glow)
	walker.tapped.connect(_tapped)
	hud.sit_pressed.connect(walker.toggle_seat)
	hud.zoom_pressed.connect(walker.toggle_zoom)
	hud.crouch_pressed.connect(walker.toggle_low)
	hud.talk_pressed.connect(_talk)
	hud.talk_ended.connect(func() -> void:
		walker.busy = false
		folk.hush())
	hud.lock_pressed.connect(func() -> void: walker.lock_mouse(not walker.is_locked()))
	walker.covered = hud.covers
	walker.lock_changed.connect(hud.set_lock)
	walker.seat_changed.connect(hud.set_seat)
	walker.stance_changed.connect(func() -> void: hud.set_stance(walker.low, walker.closer))


func _add_mirror(pane: MeshInstance3D, area: AABB, pixels: int) -> void:
	var mirror := PlaneMirror.new()
	mirror.setup(estate, pane, walker.camera, area, pixels)
	add_child(mirror)
	mirrors.append(mirror)


func _set_hour(time: String, sky: String) -> void:
	_time = time
	_sky = sky
	estate.set_hour(time, sky)
	weather.refresh()
	estate.environment.glow_intensity = 0.25 if time == "day" else 0.45
	hud.set_choice("time", time)
	hud.set_choice("weather", sky)


func _toggle_glow() -> void:
	var on := not estate.environment.glow_enabled
	estate.environment.glow_enabled = on
	estate.environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	estate.environment.glow_hdr_threshold = 1.05
	hud.set_toggle("glow", "Glow round lights: " + ("on" if on else "off"), false)


## A click talks to whoever stands there, else it locks the mouse for looking.
func _tapped(where: Vector2, by_mouse: bool) -> void:
	if hud.talking:
		return
	var person: Folk.Person = null
	if folk != null and folk.visible:
		person = folk.under_ray(walker.camera.project_ray_origin(where), walker.camera.project_ray_normal(where), walker.at)
	if person != null:
		_speak_to(person)
	elif by_mouse and not walker.is_locked():
		hud.show_menu(false)
		walker.lock_mouse(true)


func _set_sharp(step_down: int) -> void:
	_sharp = step_down
	get_viewport().scaling_3d_scale = [1.0, 0.75, 0.5][_sharp]
	hud.set_toggle("sharpness", "Sharpness: " + ["full", "three quarters", "half"][_sharp], false)


## A device that stays slow gets a picture that is easier to draw.
func _ease(passed: float) -> void:
	_slow = _slow + passed if Engine.get_frames_per_second() < 30.0 and get_window().has_focus() else 0.0
	if _slow > 5.0 and not _chosen and _sharp < 2:
		_slow = 0.0
		_set_sharp(_sharp + 1)


func _go(room: Room) -> void:
	hud.hush()
	hud.show_menu(false)
	hud.through_dark(func() -> void:
		walker.place(room.global_position, room.rotation.y, room.rotation.x)
		lamps.forget())


func _talk() -> void:
	if folk == null or not folk.visible or hud.talking:
		return
	_speak_to(folk.nearest(walker.at, walker.yaw))


func _speak_to(person: Folk.Person) -> void:
	if person == null:
		return
	folk.speaking = person
	walker.busy = true
	walker.lock_mouse(false)
	hud.speak(person.info)


func _toggle_folk() -> void:
	if folk == null:
		folk = Folk.new()
		add_child(folk)
		var trouble := folk.setup(estate)
		if trouble != "":
			folk.queue_free()
			folk = null
			hud.set_toggle("folk", trouble, false)
			return
	else:
		hud.hush()
		folk.visible = not folk.visible
	walker.taken = folk.seats_taken(_seats) if folk.visible else ([] as Array[Node3D])
	walker.leave_taken_seat()
	hud.set_talk(false)
	hud.set_toggle("folk", "Characters: " + ("on" if folk.visible else "off"), false)

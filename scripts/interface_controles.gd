extends Control

signal settings_requested

var moving := Vector2.ZERO
var jump_requested := false
var crouching := false
var sprinting := false
var opacity := 0.90
var energy := 100.0
var action_buttons: Array[Button] = []
var look := Vector2.ZERO
var firing := false
var move_id := -1
var aim_id := -1
var fire_id := -1
var move_origin := Vector2.ZERO
var sensitivity := 1.0
var hud_scale := 1.0
var margin := 0.08
var vertical := 0.18
var stats := ""
var health := 0.0
var zone := 47.0
var alive_stats := ""
var zone_warning := ""
var map_position := Vector2.ZERO
var aim_point := Vector2.ZERO
var menu: Button
var mouse_aim := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu = Button.new()
	menu.text = "⚙"
	menu.custom_minimum_size = Vector2(50, 42)
	add_child(menu)
	menu.pressed.connect(func(): settings_requested.emit())
	for title in ["Pular", "Agachar", "Correr"]:
		var action := Button.new()
		action.text = title
		action.focus_mode = Control.FOCUS_NONE
		add_child(action)
		action_buttons.append(action)
	action_buttons[0].pressed.connect(func(): jump_requested = true)
	action_buttons[1].toggle_mode = true
	action_buttons[1].toggled.connect(func(active): crouching = active)
	action_buttons[2].toggle_mode = true
	action_buttons[2].toggled.connect(func(active): sprinting = active)
	resized.connect(layout)
	layout()

func layout() -> void:
	menu.position = Vector2(size.x - 70, 16)
	menu.size = Vector2(50, 42)
	for index in range(action_buttons.size()):
		var action := action_buttons[index]
		action.position = Vector2(size.x - 95, size.y * 0.40 + index * 42)
		action.size = Vector2(80, 36)

func reset_controls() -> void:
	moving = Vector2.ZERO
	jump_requested = false
	action_buttons[1].button_pressed = false
	action_buttons[2].button_pressed = false
	look = Vector2.ZERO
	firing = false
	move_id = -1
	aim_id = -1
	fire_id = -1
	mouse_aim = false

func pad_center() -> Vector2:
	return Vector2(size.x * margin + 24, size.y * (1.0 - vertical))

func fire_center() -> Vector2:
	return Vector2(size.x * (1.0 - margin) - 24, size.y * (1.0 - vertical))

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not menu.visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed and not over_button(event.position):
			if fire_id < 0 and event.position.distance_to(fire_center()) < 50 * hud_scale:
				fire_id = event.index
				firing = true
			elif move_id < 0 and event.position.x < size.x * 0.42 and event.position.y > size.y * 0.36:
				move_id = event.index
				move_origin = event.position
			elif aim_id < 0 and event.position.x >= size.x * 0.42:
				aim_id = event.index
		elif not event.pressed:
			if event.index == move_id:
				move_id = -1
				moving = Vector2.ZERO
			if event.index == aim_id:
				aim_id = -1
			if event.index == fire_id:
				fire_id = -1
				firing = false
	if event is InputEventScreenDrag:
		if event.index == move_id:
			moving = ((event.position - move_origin) / (52.0 * hud_scale)).limit_length()
		if event.index == aim_id or event.index == fire_id:
			look += event.relative * sensitivity
	if event is InputEventMouseButton and not DisplayServer.is_touchscreen_available():
		if event.button_index == MOUSE_BUTTON_RIGHT:
			mouse_aim = event.pressed
		if event.button_index == MOUSE_BUTTON_LEFT:
			firing = event.pressed and not over_button(event.position)
	if event is InputEventMouseMotion and mouse_aim:
		look += event.relative * sensitivity

func over_button(point: Vector2) -> bool:
	if menu.get_global_rect().has_point(point):
		return true
	for action in action_buttons:
		if action.get_global_rect().has_point(point):
			return true
	return false

func _draw() -> void:
	var ink := Color("#fcf3df")
	var shadow := Color("#142731")
	shadow.a = opacity
	var gold := Color("#f4bf69")
	var pad := move_origin if move_id >= 0 else pad_center()
	draw_circle(pad, 48 * hud_scale, shadow)
	draw_arc(pad, 48 * hud_scale, 0, TAU, 40, Color("#ffffff60"), 2, true)
	draw_circle(pad + moving * 34 * hud_scale, 18 * hud_scale, Color("#a8d6ca"))
	draw_circle(fire_center(), 38 * hud_scale, Color("#d58e53dd") if firing else shadow)
	draw_arc(fire_center(), 38 * hud_scale, 0, TAU, 40, gold, 2, true)
	draw_string(ThemeDB.fallback_font, fire_center() + Vector2(-25, 5), "DISPARO", HORIZONTAL_ALIGNMENT_CENTER, 50, 11, ink)
	draw_string(ThemeDB.fallback_font, Vector2(size.x * 0.5 - 135, 47), alive_stats, HORIZONTAL_ALIGNMENT_CENTER, 270, 19, ink)
	if not zone_warning.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(size.x * 0.5 - 135, 72), zone_warning, HORIZONTAL_ALIGNMENT_CENTER, 270, 15, gold)
	var reticle := aim_point
	draw_line(reticle - Vector2(11, 0), reticle + Vector2(11, 0), ink, 2, true)
	draw_line(reticle - Vector2(0, 11), reticle + Vector2(0, 11), ink, 2, true)
	draw_rect(Rect2(16, 16, 258, 56), shadow)
	draw_string(ThemeDB.fallback_font, Vector2(27, 40), stats, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
	draw_rect(Rect2(27, 50, 236, 10), Color("#42515c"))
	draw_rect(Rect2(27, 50, clampf(health, 0.0, 100.0) * 2.36, 10), Color("#6dd1a4"))
	draw_rect(Rect2(27, 63, clampf(energy, 0.0, 100.0) * 2.36, 4), gold)
	var radar := Vector2(size.x - 49, 105)
	draw_circle(radar, 33, shadow)
	draw_arc(radar, zone / 49.0 * 29.0, 0, TAU, 40, gold, 2, true)
	draw_circle(radar + map_position / 49.0 * 29.0, 3.5, ink)

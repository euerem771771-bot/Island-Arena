extends Node3D

const Map = preload("res://scripts/mapa.gd")
const Actor = preload("res://scripts/jogador.gd")
const Orbit = preload("res://scripts/camera_terceira_pessoa.gd")
const Hud = preload("res://scripts/interface_controles.gd")
const LOGO = preload("res://file_000000006794820e9954f84c90e0d05a.png")
const SERVER := "wss://island-arena-771.onrender.com/play"
const OPTIONS := "user://island_arena.cfg"
const GOLD := Color("#f4bd6c")
const INK := Color("#fff4df")
const MUTED := Color("#a9c5c4")
const COLORS := ["#eaa455", "#5dbab1", "#df7e7e", "#9c9cdb", "#c9b65b", "#59a8d8", "#87bc7a", "#e493b9"]

var world: Node3D
var camera: Camera3D
var hud: Control
var lobby: Control
var settings: PanelContainer
var screen_status: Label
var players_list: Label
var room_name: Label
var lobby_action: Button
var copy_button: Button
var leave_button: Button
var create_button: Button
var join_button: Button
var nickname: LineEdit
var room_input: LineEdit
var session := WebSocketPeer.new()
var pending := {}
var peer_id := ""
var code := ""
var state := {}
var phase := "home"
var actors := {}
var loot := {}
var ring: MeshInstance3D
var preview: Node3D
var preview_time := 0.0
var input_time := 0.0
var connect_time := 0.0
var config := ConfigFile.new()
var online_url := SERVER

func _ready() -> void:
	config.load(OPTIONS)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--server="):
			online_url = argument.trim_prefix("--server=")
	world = Map.new()
	add_child(world)
	camera = Orbit.new()
	add_child(camera)
	camera.cover = JSON.parse_string(FileAccess.get_file_as_string("res://arena/island.json")).cover
	camera.current = true
	camera.fov = 67
	camera.far = 200
	preview = Actor.new()
	add_child(preview)
	preview.position = Vector3(6.85, 0, 11.2)
	preview.build(GOLD, "")
	preview.badge.hide()
	create_ui()
	ring = MeshInstance3D.new()
	add_child(ring)
	ring.hide()
	set_phase("home")
	apply_config()

func flat(color: Color, radius: int = 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style

func theme_for_ui() -> Theme:
	var ui_theme := Theme.new()
	ui_theme.default_font_size = 17
	ui_theme.set_color("font_color", "Label", INK)
	ui_theme.set_color("font_color", "Button", INK)
	ui_theme.set_color("font_disabled_color", "Button", MUTED.darkened(0.42))
	ui_theme.set_stylebox("normal", "Button", flat(Color("#20434a")))
	ui_theme.set_stylebox("hover", "Button", flat(Color("#326568")))
	ui_theme.set_stylebox("pressed", "Button", flat(Color("#386f68")))
	ui_theme.set_stylebox("disabled", "Button", flat(Color("#25383d")))
	ui_theme.set_stylebox("normal", "LineEdit", flat(Color("#20333c")))
	return ui_theme

func label(parent: Control, content: String, font_size: int, color: Color = INK) -> Label:
	var line := Label.new()
	line.text = content
	line.add_theme_font_size_override("font_size", font_size)
	line.add_theme_color_override("font_color", color)
	parent.add_child(line)
	return line

func button(parent: Control, title: String, action: Callable, primary: bool = false) -> Button:
	var item := Button.new()
	item.text = title
	item.custom_minimum_size.y = 42
	parent.add_child(item)
	item.pressed.connect(action)
	if primary:
		item.add_theme_stylebox_override("normal", flat(Color("#9a592c")))
		item.add_theme_stylebox_override("hover", flat(Color("#b16c37")))
	return item

func field(parent: Control, hint: String, character_limit: int) -> LineEdit:
	var input := LineEdit.new()
	input.placeholder_text = hint
	input.max_length = character_limit
	input.custom_minimum_size.y = 42
	parent.add_child(input)
	return input

func create_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme_for_ui()
	lobby = Control.new()
	root.add_child(lobby)
	lobby.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#101e2a60")
	lobby.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", flat(Color("#142934f5"), 18))
	lobby.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	panel.position.x = 26
	panel.offset_top = -251
	panel.offset_bottom = 251
	panel.custom_minimum_size.x = 362
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	stack.add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 13)
	stack.add_child(head)
	var logo := TextureRect.new()
	logo.texture = LOGO
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(64, 64)
	head.add_child(logo)
	var titles := VBoxContainer.new()
	head.add_child(titles)
	label(titles, "ISLAND ARENA", 31)
	label(titles, "BATTLE ROYALE  ·  ATÉ 8 JOGADORES", 12, GOLD)
	room_name = label(stack, "Sala privada", 21)
	nickname = field(stack, "Seu apelido", 20)
	nickname.text = str(config.get_value("player", "name", ""))
	create_button = button(stack, "Criar sala privada", func(): connect_action("create"), true)
	var entry := HBoxContainer.new()
	stack.add_child(entry)
	room_input = field(entry, "Código do convite", 8)
	room_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_input.text_submitted.connect(func(_value): connect_action("join"))
	join_button = button(entry, "Entrar", func(): connect_action("join"))
	players_list = label(stack, "", 15)
	players_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	players_list.custom_minimum_size.x = 310
	copy_button = button(stack, "Copiar código do convite", copy_invite)
	lobby_action = button(stack, "Iniciar partida", lobby_command, true)
	leave_button = button(stack, "Sair da sala", func(): send({"type": "leave"}))
	screen_status = label(stack, "", 15, MUTED)
	screen_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	screen_status.custom_minimum_size = Vector2(310, 45)
	button(stack, "Configurações", open_settings)
	var caption := label(lobby, "BAÍA DO FAROL", 26, INK)
	caption.position = Vector2(415, 27)
	var subtitle := label(lobby, "SALAS PRIVADAS  /  SOBREVIVÊNCIA SOLO", 13, GOLD)
	subtitle.position = Vector2(416, 64)
	hud = Hud.new()
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.settings_requested.connect(open_settings)
	settings = PanelContainer.new()
	root.add_child(settings)
	settings.add_theme_stylebox_override("panel", flat(Color("#172e39"), 18))
	settings.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	settings.offset_left = -205
	settings.offset_right = 205
	settings.offset_top = -211
	settings.offset_bottom = 211
	var options := VBoxContainer.new()
	options.add_theme_constant_override("separation", 4)
	settings.add_child(options)
	label(options, "Configurações", 25)
	label(options, "Gráficos", 14, GOLD)
	var quality := OptionButton.new()
	for preset in ["Leve", "Equilibrado", "Alto"]:
		quality.add_item(preset)
	options.add_child(quality)
	quality.select(clampi(int(config.get_value("settings", "quality", 1)), 0, 2))
	quality.item_selected.connect(func(index): save_setting("quality", index))
	slider(options, "Sensibilidade da câmera", "sensitivity", 0.4, 2.2, 1.0)
	slider(options, "Tamanho do HUD", "scale", 0.65, 1.35, 1.0)
	slider(options, "Margem lateral dos controles", "margin", 0.05, 0.23, 0.08)
	slider(options, "Altura dos controles", "vertical", 0.13, 0.42, 0.18)
	button(options, "Fechar", close_settings, true)
	settings.hide()

func slider(parent: Control, title: String, key: String, minimum: float, maximum: float, initial: float) -> void:
	label(parent, title, 14, GOLD)
	var item := HSlider.new()
	item.min_value = minimum
	item.max_value = maximum
	item.step = 0.01
	item.value = float(config.get_value("settings", key, initial))
	item.custom_minimum_size.y = 25
	parent.add_child(item)
	item.value_changed.connect(func(value): save_setting(key, value))

func save_setting(key: String, value: Variant) -> void:
	config.set_value("settings", key, value)
	config.save(OPTIONS)
	apply_config()

func apply_config() -> void:
	world.quality(clampi(int(config.get_value("settings", "quality", 1)), 0, 2))
	hud.sensitivity = float(config.get_value("settings", "sensitivity", 1.0))
	hud.hud_scale = float(config.get_value("settings", "scale", 1.0))
	hud.margin = float(config.get_value("settings", "margin", 0.08))
	hud.vertical = float(config.get_value("settings", "vertical", 0.18))

func open_settings() -> void:
	hud.reset_controls()
	settings.show()
	lobby.hide()
	hud.menu.hide()

func close_settings() -> void:
	settings.hide()
	hud.menu.show()
	lobby.visible = phase != "match"

func set_phase(next: String) -> void:
	phase = next
	var playing := phase == "match"
	var home := phase == "home"
	hud.reset_controls()
	hud.visible = playing
	lobby.visible = not playing and not settings.visible
	preview.visible = not playing
	ring.visible = playing
	for actor in actors.values():
		actor.queue_free()
	actors.clear()
	for item in loot.values():
		item.queue_free()
	loot.clear()
	room_name.text = "Salas privadas" if home else "Sala  " + code
	nickname.visible = home
	create_button.visible = home
	room_input.get_parent().visible = home
	room_input.release_focus()
	nickname.release_focus()
	players_list.visible = not home
	copy_button.visible = phase == "lobby"
	lobby_action.visible = not home
	leave_button.visible = not home
	screen_status.text = "Crie uma sala ou use o código de um amigo." if home else ""
	if playing:
		camera.pitch = 0.19
		for player in state.players:
			if player.id == peer_id:
				camera.yaw = float(player.yaw)

func copy_invite() -> void:
	DisplayServer.clipboard_set(code)
	screen_status.text = "Código copiado. Envie aos seus amigos: " + code

func lobby_command() -> void:
	send({"type": "rematch" if phase == "result" else "start"})

func connect_action(operation: String) -> void:
	if not pending.is_empty():
		return
	var join_code := room_input.text.strip_edges().to_upper()
	if operation == "join" and join_code.length() != 8:
		screen_status.text = "Digite os 8 caracteres do convite."
		return
	var name := nickname.text.strip_edges()
	config.set_value("player", "name", name)
	config.save(OPTIONS)
	pending = {"type": operation, "code": join_code, "name": name}
	if session.get_ready_state() == WebSocketPeer.STATE_OPEN:
		flush_action()
		return
	screen_status.text = "Conectando ao servidor…"
	connect_time = 0.0
	session = WebSocketPeer.new()
	var result := session.connect_to_url(online_url)
	if result != OK:
		pending.clear()
		screen_status.text = "Não foi possível abrir a conexão."

func send(message: Dictionary) -> void:
	if session.get_ready_state() == WebSocketPeer.STATE_OPEN:
		session.send_text(JSON.stringify(message))

func flush_action() -> void:
	if not pending.is_empty():
		send(pending)
		pending.clear()

func poll_connection(delta: float) -> void:
	session.poll()
	match session.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			flush_action()
			while session.get_available_packet_count() > 0:
				var message: Variant = JSON.parse_string(session.get_packet().get_string_from_utf8())
				if message is Dictionary:
					receive(message)
		WebSocketPeer.STATE_CONNECTING:
			connect_time += delta
			if connect_time > 45:
				session = WebSocketPeer.new()
				pending.clear()
				screen_status.text = "Servidor indisponível. Tente novamente."
		WebSocketPeer.STATE_CLOSED:
			if not pending.is_empty() or phase != "home":
				pending.clear()
				peer_id = ""
				code = ""
				set_phase("home")
				screen_status.text = "Conexão encerrada. Tente novamente."

func receive(message: Dictionary) -> void:
	match str(message.get("type", "")):
		"error":
			screen_status.text = str(message.text)
		"joined":
			peer_id = str(message.id)
			code = str(message.code)
			set_phase("lobby")
		"left":
			peer_id = ""
			code = ""
			state.clear()
			set_phase("home")
		"state":
			if message.code != code:
				return
			state = message
			if phase != state.phase:
				set_phase(str(state.phase))
			if phase == "match":
				update_world()
			else:
				update_lobby()

func update_lobby() -> void:
	var names: PackedStringArray = []
	for player in state.players:
		names.append(str(player.name) + (" ★" if player.id == state.host else ""))
	players_list.text = "%d/8  •  %s" % [names.size(), ", ".join(names)]
	lobby_action.disabled = state.host != peer_id or (phase == "lobby" and names.size() < 2)
	lobby_action.text = "Nova partida" if phase == "result" else "Iniciar partida"
	if phase == "result":
		var winner := str(state.get("winner", ""))
		screen_status.text = "Vitória de %s" % winner if not winner.is_empty() else "Sem sobreviventes"
	elif screen_status.text.is_empty():
		screen_status.text = "Envie o código aos amigos." if state.host == peer_id else "Aguardando o anfitrião."

func update_world() -> void:
	var present := {}
	var alive := 0
	for player in state.players:
		var id := str(player.id)
		present[id] = true
		var at := Vector3(player.x, 0, player.z)
		if not actors.has(id):
			var actor: Node3D = Actor.new()
			add_child(actor)
			actor.position = at
			actor.build(Color(COLORS[id.hash() % COLORS.size()]), str(player.name))
			actor.badge.visible = id != peer_id
			actors[id] = actor
		var actor: Node3D = actors[id]
		actor.target = at
		actor.heading = float(player.yaw) if id != peer_id else camera.yaw
		actor.walking = bool(player.moving)
		actor.visible = int(player.hp) > 0
		if actor.visible:
			alive += 1
		if float(player.shot) > actor.shot_stamp:
			actor.shot_stamp = float(player.shot)
			actor.flash_time = 0.11
		if id == peer_id:
			hud.health = float(player.hp)
			hud.map_position = Vector2(at.x, at.z)
			hud.stats = "PV %d   •   Carga %d   •   +%d" % [player.hp, player.ammo, player.score]
	for id in actors.keys():
		if not present.has(id):
			actors[id].queue_free()
			actors.erase(id)
	hud.zone = float(state.radius)
	hud.alive_stats = "%d/%d sobreviventes" % [alive, state.players.size()]
	hud.zone_warning = ""
	if hud.health <= 0:
		hud.zone_warning = "Espectador"
	elif hud.map_position.length() > hud.zone:
		hud.zone_warning = "Volte para a zona segura!"
	elif float(state.elapsed) < 15:
		hud.zone_warning = "A zona fecha em %ds" % ceili(15.0 - float(state.elapsed))
	var remaining := {}
	for item in state.loot:
		var id := int(item.id)
		remaining[id] = true
		if not loot.has(id):
			var tint := Color("#7bffc4") if item.kind == "heal" else Color("#ffc370")
			var orb := SphereMesh.new()
			orb.radius = 0.30
			orb.height = 0.6
			orb.radial_segments = 8
			orb.rings = 4
			loot[id] = world.mesh(self, orb, Vector3(item.x, 0.42, item.z), tint)
	for id in loot.keys():
		if not remaining.has(id):
			loot[id].queue_free()
			loot.erase(id)
	if ring.mesh == null:
		create_ring()
	ring.scale = Vector3(hud.zone, 1, hud.zone)

func create_ring() -> void:
	var geometry := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#ffd172")
	geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
	for index in range(97):
		var angle := float(index) * TAU / 96.0
		var edge := Vector3(sin(angle), 0, cos(angle))
		geometry.surface_add_vertex(edge * 0.995 + Vector3.UP * 0.045)
		geometry.surface_add_vertex(edge * 1.005 + Vector3.UP * 0.045)
	geometry.surface_end()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.mesh = geometry

func desktop_movement() -> Vector2:
	var horizontal := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var vertical := float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	return Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down") + Vector2(horizontal, vertical)

func _process(delta: float) -> void:
	poll_connection(delta)
	if phase != "match":
		preview_time += delta
		camera.position = Vector3(1.7 + sin(preview_time * 0.45) * 0.5, 2.5, 15.3)
		camera.look_at(Vector3(5.55, 1.18, 10))
		preview.rotation.y = -0.75 + sin(preview_time * 0.6) * 0.23
		return
	if not settings.visible:
		camera.yaw = wrapf(camera.yaw - hud.look.x * 0.006, -PI, PI)
		camera.pitch = clampf(camera.pitch + hud.look.y * 0.005, -0.14, 1.06)
	hud.look = Vector2.ZERO
	for actor in actors.values():
		actor.update_actor(delta)
	var self_actor: Node3D = actors.get(peer_id)
	if self_actor != null:
		if not self_actor.visible:
			for actor in actors.values():
				if actor.visible:
					self_actor = actor
					break
		camera.orbit(self_actor.position)
		hud.aim_point = camera.unproject_position(self_actor.position + Vector3.UP * 1.24 + camera.forward() * 18)
	hud.queue_redraw()
	input_time += delta
	if input_time >= 0.05:
		input_time = 0.0
		var control: Vector2 = Vector2.ZERO if settings.visible else (hud.moving + desktop_movement()).limit_length()
		var direction: Vector3 = camera.forward()
		var movement := direction.cross(Vector3.UP) * control.x - direction * control.y
		send({"type": "input", "x": movement.x, "z": movement.z, "yaw": camera.yaw,
			"fire": not settings.visible and (hud.firing or Input.is_physical_key_pressed(KEY_SPACE))})

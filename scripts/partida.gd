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
var password: LineEdit
var mode_picker: OptionButton
var outfit_picker: OptionButton
var shot_sound: AudioStreamWAV
var hit_audio := AudioStreamPlayer.new()
var hit_sounds := {}
var aim_enemies: Array = []
const AIM_KEYS := ["aim_general", "aim_standard", "aim_red_dot", "aim_2x", "aim_4x", "aim_precision", "aim_glance"]
const AIM_LABELS := ["Geral", "Mira padrão", "Ponto vermelho", "Mira 2×", "Mira 4×", "Mira de precisão", "Olhadinha"]
const AIM_DEFAULTS := [100, 90, 75, 60, 42, 30, 100]
var arsenal: Array
var shop: PanelContainer
var shop_status: Label
var shop_items: OptionButton
var last_hit := 0
var hit_target := ""
var show_armory := false
var credits := 450
const OUTFITS := [Color("#eaa455"), Color("#52afae"), Color("#ad86cd")]
var queue_actions: HBoxContainer
var return_button: Button
var resume_token := ""
var resuming := false
const MODES := ["solo", "dupla", "squad", "contra"]
const FPS_OPTIONS := [30, 60, 90, 120]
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
var preview_platform: MeshInstance3D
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
	var island: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://arena/island.json"))
	camera.set_map(island.cover, island.buildings)
	arsenal = island.arsenal
	camera.current = true
	camera.fov = 67
	camera.far = 200
	preview = Actor.new()
	add_child(preview)
	preview.position = Vector3(6.85, 0, 11.2)
	preview.build(OUTFITS[clampi(int(config.get_value("player", "outfit", 0)), 0, 2)], "")
	shot_sound = build_shot_sound()
	add_child(hit_audio)
	hit_sounds = {"head": build_hit_sound(920.0), "chest": build_hit_sound(570.0), "limb": build_hit_sound(330.0)}
	Input.use_accumulated_input = false
	preview.badge.hide()
	preview_platform = world.disc(self, preview.position + Vector3.DOWN * 0.025, 0.95, 0.055, Color("#416e73"), 24)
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
	label(titles, "BAÍA DO FAROL  /  ARSENAL", 12, GOLD)
	room_name = label(stack, "Sala privada", 21)
	var profile_row := HBoxContainer.new()
	stack.add_child(profile_row)
	nickname = field(profile_row, "Seu apelido", 20)
	nickname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outfit_picker = OptionButton.new()
	for outfit in ["Dourado", "Maré", "Orquídea"]:
		outfit_picker.add_item(outfit)
	profile_row.add_child(outfit_picker)
	outfit_picker.select(clampi(int(config.get_value("player", "outfit", 0)), 0, 2))
	outfit_picker.item_selected.connect(func(index):
		preview.set_uniform(OUTFITS[index])
		config.set_value("player", "outfit", index)
		config.save(OPTIONS))
	nickname.text = str(config.get_value("player", "name", ""))
	var modes_row := HBoxContainer.new()
	stack.add_child(modes_row)
	mode_picker = OptionButton.new()
	mode_picker.custom_minimum_size.x = 140
	for title in ["BR Solo", "BR Dupla", "BR Squad", "Contra Squad"]:
		mode_picker.add_item(title)
	modes_row.add_child(mode_picker)
	create_button = button(modes_row, "Criar sala", func(): connect_action("create"), true)
	queue_actions = HBoxContainer.new()
	stack.add_child(queue_actions)
	button(queue_actions, "Buscar partida", func(): connect_action("queue"), true)
	button(queue_actions, "Treinamento", func(): connect_action("training"))
	var entry := HBoxContainer.new()
	stack.add_child(entry)
	room_input = field(entry, "Código do convite", 8)
	room_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_input.text_submitted.connect(func(_value): connect_action("join"))
	join_button = button(entry, "Entrar", func(): connect_action("join"))
	password = field(stack, "Senha da sala (opcional)", 32)
	password.secret = true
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
	var subtitle := label(lobby, "SOBREVIVÊNCIA  /  BAÍA DO FAROL", 13, GOLD)
	subtitle.position = Vector2(416, 64)
	hud = Hud.new()
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.settings_requested.connect(open_settings)
	hud.kit_requested.connect(func(): send({"type": "heal"}))
	var training_armory := Button.new()
	training_armory.text = "Arsenal"
	training_armory.position = Vector2(20, 88)
	hud.add_child(training_armory)
	training_armory.pressed.connect(func(): show_armory = not show_armory)
	training_armory.hide()
	hud.set_meta("armory", training_armory)
	shop = PanelContainer.new()
	root.add_child(shop)
	shop.add_theme_stylebox_override("panel", flat(Color("#192a36f8"), 14))
	shop.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	shop.offset_left = -179
	shop.offset_right = 179
	shop.offset_top = -110
	var shelves := VBoxContainer.new()
	shop.add_child(shelves)
	label(shelves, "ARSENAL · BAÍA DO FAROL", 21, GOLD)
	shop_status = label(shelves, "", 15)
	shop_items = OptionButton.new()
	for item in arsenal:
		shop_items.add_item("%s   ·   %d cr" % [item[0], item[1]])
	shelves.add_child(shop_items)
	button(shelves, "Equipar", func(): send({"type": "buy", "weapon": shop_items.selected}), true)
	button(shelves, "Fechar", func(): show_armory = false)
	shop.hide()
	settings = PanelContainer.new()
	root.add_child(settings)
	settings.add_theme_stylebox_override("panel", flat(Color("#172e39"), 18))
	settings.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	settings.offset_left = -205
	settings.offset_right = 205
	settings.offset_top = -254
	settings.offset_bottom = 254
	var options := VBoxContainer.new()
	options.add_theme_constant_override("separation", 4)
	var scroll := ScrollContainer.new()
	settings.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(options)
	label(options, "Configurações", 25)
	label(options, "Gráficos", 14, GOLD)
	var quality := OptionButton.new()
	for preset in ["Suave", "Padrão", "Alto", "Ultra"]:
		quality.add_item(preset)
	options.add_child(quality)
	quality.select(clampi(int(config.get_value("settings", "quality", 1)), 0, 3))
	quality.item_selected.connect(func(index): save_setting("quality", index))
	label(options, "Sensibilidade", 16, GOLD)
	for index in range(AIM_KEYS.size()):
		slider(options, AIM_LABELS[index], AIM_KEYS[index], 0, 200, aim_value(index), 1)
	slider(options, "Campo de visão", "fov", 50, 95, 67, 1)
	slider(options, "Tamanho do HUD", "scale", 0.65, 1.35, 1.0)
	slider(options, "Margem lateral dos controles", "margin", 0.05, 0.23, 0.08)
	slider(options, "Altura dos controles", "vertical", 0.13, 0.42, 0.18)
	slider(options, "Volume dos efeitos", "volume", 0.0, 1.0, 0.55)
	slider(options, "Assistência de mira", "assist", 0.0, 1.0, 0.45)
	slider(options, "Opacidade dos controles", "opacity", 0.30, 1.0, 0.9)
	label(options, "Limite de FPS", 14, GOLD)
	var fps := OptionButton.new()
	for target in FPS_OPTIONS:
		fps.add_item("%d FPS" % target)
	options.add_child(fps)
	fps.select(maxi(0, FPS_OPTIONS.find(config.get_value("settings", "fps", 60))))
	fps.item_selected.connect(func(index): save_setting("fps", FPS_OPTIONS[index]))
	return_button = button(options, "Sair da partida", func():
		close_settings()
		send({"type": "leave"}))
	button(options, "Fechar", close_settings, true)
	settings.hide()

func slider(parent: Control, title: String, key: String, minimum: float, maximum: float, initial: float, increment: float = 0.01) -> void:
	var caption := label(parent, title, 14, GOLD)
	var item := HSlider.new()
	item.min_value = minimum
	item.max_value = maximum
	item.step = increment
	item.value = float(config.get_value("settings", key, initial))
	item.custom_minimum_size.y = 25
	parent.add_child(item)
	if increment == 1:
		caption.text = "%s  %d" % [title, item.value]
	item.value_changed.connect(func(value):
		if increment == 1:
			caption.text = "%s  %d" % [title, value]
		save_setting(key, value))

func save_setting(key: String, value: Variant) -> void:
	config.set_value("settings", key, value)
	config.save(OPTIONS)
	apply_config()

func apply_config() -> void:
	var display_limit := int(roundf(DisplayServer.screen_get_refresh_rate()))
	var requested := int(config.get_value("settings", "fps", 60))
	Engine.max_fps = mini(requested, display_limit) if display_limit >= 30 else requested
	hud.opacity = float(config.get_value("settings", "opacity", 0.90))
	world.quality(clampi(int(config.get_value("settings", "quality", 1)), 0, 3))
	camera.fov_base = clampf(float(config.get_value("settings", "fov", 67)), 50, 95)
	hud.hud_scale = float(config.get_value("settings", "scale", 1.0))
	hud.margin = float(config.get_value("settings", "margin", 0.08))
	hud.vertical = float(config.get_value("settings", "vertical", 0.18))
	hud.layout()

func open_settings() -> void:
	hud.reset_controls()
	return_button.visible = phase == "match"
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
	camera.initialized = false
	show_armory = playing and float(state.get("prep", 0)) > 0
	shop.hide()
	last_hit = 0
	hud.hit_time = 0.0
	hud.heal_time = 0.0
	var home := phase == "home"
	hud.reset_controls()
	hud.visible = playing
	lobby.visible = not playing and not settings.visible
	preview.visible = not playing
	preview_platform.visible = not playing
	if not playing:
		world.houses.show()
	ring.visible = playing
	for actor in actors.values():
		actor.queue_free()
	actors.clear()
	for item in loot.values():
		item.queue_free()
	loot.clear()
	room_name.text = "Salas privadas" if home else "Sala  " + code
	nickname.get_parent().visible = home
	create_button.get_parent().visible = home
	queue_actions.visible = home
	password.visible = home
	room_input.get_parent().visible = home
	room_input.release_focus()
	nickname.release_focus()
	players_list.visible = not home
	copy_button.visible = phase == "lobby"
	lobby_action.visible = not home
	lobby_action.disabled = true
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
	pending = {"type": operation, "code": join_code, "name": name, "protocol": 3,
		"mode": MODES[mode_picker.selected], "password": password.text, "outfit": outfit_picker.selected}
	if session.get_ready_state() == WebSocketPeer.STATE_OPEN:
		flush_action()
		return
	open_connection()

func open_connection() -> void:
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
			if not resume_token.is_empty() and not resuming:
				resuming = true
				pending = {"type": "resume", "token": resume_token}
				open_connection()
				return
			if not pending.is_empty() or phase != "home" or resuming:
				resume_token = ""
				resuming = false
				pending.clear()
				peer_id = ""
				code = ""
				set_phase("home")
				screen_status.text = "Conexão encerrada. Tente novamente."

func receive(message: Dictionary) -> void:
	match str(message.get("type", "")):
		"error":
			if resuming:
				resume_token = ""
				resuming = false
				peer_id = ""
				code = ""
				set_phase("home")
			screen_status.text = str(message.text)
		"joined":
			resuming = false
			resume_token = str(message.get("token", ""))
			peer_id = str(message.id)
			code = str(message.code)
			set_phase("lobby")
		"left":
			resume_token = ""
			peer_id = ""
			code = ""
			state.clear()
			set_phase("home")
		"state":
			if message.code != code:
				return
			var previous_prep := float(state.get("prep", 0))
			var previous_round := int(state.get("round", 0))
			state = message
			if phase != state.phase or (phase == "match" and previous_round != int(state.get("round", 0))):
				set_phase(str(state.phase))
			if phase == "match":
				if previous_prep > 0 and float(state.get("prep", 0)) <= 0:
					show_armory = false
				update_world()
			else:
				update_lobby()

func update_lobby() -> void:
	var names: PackedStringArray = []
	for player in state.players:
		var status := " ★" if player.id == state.host else ""
		if not player.get("connected", true):
			status += " (reconectando)"
		names.append(str(player.name) + status)
	players_list.text = "%d/8  •  %s" % [names.size(), ", ".join(names)]
	var public_queue := bool(state.get("publicQueue", false))
	room_name.text = "Fila pública" if public_queue else "Sala  " + code
	copy_button.visible = phase == "lobby" and not public_queue
	lobby_action.visible = not public_queue
	var connected := 0
	for player in state.players:
		if player.get("connected", true):
			connected += 1
	lobby_action.disabled = state.host != peer_id or (phase == "lobby" and connected < 2)
	lobby_action.text = "Nova partida" if phase == "result" else "Iniciar partida"
	if phase == "result":
		var winner := str(state.get("winner", ""))
		screen_status.text = "Vitória de %s" % winner if not winner.is_empty() else ("Empate" if state.get("mode", "") == "contra" else "Sem sobreviventes")
	elif public_queue:
		screen_status.text = "Aguardando 8 jogadores para começar."
	elif screen_status.text.is_empty():
		screen_status.text = "Envie o código aos amigos." if state.host == peer_id else "Aguardando o anfitrião."

func update_world() -> void:
	var mode := str(state.get("mode", "solo"))
	world.houses.visible = mode != "contra"
	camera.inside_contra = mode == "contra"
	hud.get_meta("armory").visible = mode == "training" or float(state.get("prep", 0)) > 0
	var hit: Dictionary = state.get("hit", {})
	if not hit.is_empty() and int(hit.id) != last_hit:
		last_hit = int(hit.id)
		hit_target = str(hit.target)
		hud.hit_text = str(hit.damage)
		hud.hit_region = str(hit.get("region", "head" if hit.get("head", false) else "chest"))
		var volume := float(config.get_value("settings", "volume", 0.55))
		if volume > 0 and hit_sounds.has(hud.hit_region):
			hit_audio.stream = hit_sounds[hud.hit_region]
			hit_audio.volume_db = linear_to_db(volume) - 5.0
			hit_audio.play()
		hud.hit_time = 0.8
	aim_enemies.clear()
	var present := {}
	var alive := 0
	var my_team := -1
	var team_mode := str(state.get("mode", "solo")) in ["dupla", "squad", "contra"]
	for player in state.players:
		if player.id == peer_id:
			my_team = int(player.get("team", -1))
			break
	for player in state.players:
		var id := str(player.id)
		present[id] = true
		var at := Vector3(player.x, float(player.get("y", 0)), player.z)
		if not actors.has(id):
			var actor: Node3D = Actor.new()
			add_child(actor)
			actor.position = at
			var tint := Color(COLORS[id.hash() % COLORS.size()])
			if player.has("outfit"):
				tint = OUTFITS[clampi(int(player.outfit), 0, 2)]
			actor.build(tint, str(player.name))
			actor.shot_audio = AudioStreamPlayer3D.new()
			actor.shot_audio.stream = shot_sound
			actor.shot_audio.max_distance = 35
			actor.add_child(actor.shot_audio)
			actor.badge.visible = id != peer_id
			if team_mode:
				var same_team := int(player.get("team", -2)) == my_team
				actor.badge.modulate = Color("#80e8d5") if same_team else Color("#ffd6a5")
				actor.badge.text = "%s [%d]" % [player.name, int(player.get("team", 0)) + 1]
			actors[id] = actor
		var actor: Node3D = actors[id]
		actor.target = at
		actor.heading = float(player.yaw) if id != peer_id else camera.yaw
		actor.walking = bool(player.get("moving", false))
		actor.sprinting = bool(player.get("sprint", false))
		actor.equip(int(player.get("weapon", 0)))
		actor.healing = float(player.get("healTime", 0)) > 0
		actor.crouching = bool(player.get("crouch", false))
		actor.stance_target = float(player.get("stance", 0.7 if actor.crouching else 1.0))
		actor.leg_target = float(player.get("legAngle", 0.0))
		if id != peer_id and int(player.hp) > 0 and int(player.get("team", -1)) != my_team:
			aim_enemies.append(actor)
		actor.visible = int(player.hp) > 0
		if actor.visible:
			alive += 1
		if float(player.shot) > actor.shot_stamp:
			actor.shot_stamp = float(player.shot)
			actor.flash_time = 0.11
			var volume := float(config.get_value("settings", "volume", 0.55))
			if volume > 0.0:
				actor.shot_audio.volume_db = linear_to_db(volume)
				actor.shot_audio.play()
		if id == peer_id:
			hud.health = float(player.hp)
			hud.energy = float(player.get("energy", 100))
			hud.map_position = Vector2(at.x, at.z)
			var selected: int = int(player.get("weapon", 0))
			credits = int(player.get("credits", 450))
			hud.heal_time = float(player.get("healTime", 0))
			hud.action_buttons[4].text = "Kit ×%d" % int(player.get("kits", 0))
			hud.stats = "%s  •  PV %d  •  %d" % [arsenal[selected][0], player.hp, player.ammo]
	for id in actors.keys():
		if not present.has(id):
			actors[id].queue_free()
			actors.erase(id)
	hud.zone = float(state.radius)
	hud.alive_stats = "%d/%d sobreviventes" % [alive, state.players.size()]
	hud.zone_warning = ""
	if float(state.get("prep", 0)) > 0.0:
		hud.zone_warning = "Partida começa em %ds" % ceili(float(state.prep))
	elif hud.health <= 0:
		hud.zone_warning = "Espectador"
	elif hud.map_position.length() > hud.zone:
		hud.zone_warning = "Volte para a zona segura!"
	elif state.get("mode", "") == "training":
		hud.zone_warning = "Treinamento · alvos reaparecem"
	elif state.get("mode", "") == "contra":
		var points: Array = state.get("roundScores", [0, 0])
		hud.alive_stats = "Rodada %d  •  %d × %d" % [state.get("round", 1), points[0], points[1]]
		if state.get("intermission", false):
			var round_winner := int(state.get("roundWinner", -1))
			hud.zone_warning = "Rodada empatada" if round_winner < 0 else "Rodada da equipe %d" % (round_winner + 1)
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

func aim_value(index: int) -> float:
	var base := float(AIM_DEFAULTS[index])
	if index == 0:
		base = clampf(float(config.get_value("settings", "sensitivity", 1.0)) * 100.0, 0.0, 200.0)
	return clampf(float(config.get_value("settings", AIM_KEYS[index], base)), 0.0, 200.0)

func build_hit_sound(frequency: float) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 16000
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	data.resize(1600)
	for index in range(800):
		var t := float(index) / 16000.0
		var value := sin(TAU * frequency * t) * exp(-74.0 * t) * minf(1.0, t * 1400.0)
		data.encode_s16(index * 2, int(value * 18500))
	stream.data = data
	return stream

func build_shot_sound() -> AudioStreamWAV:
	var effect := AudioStreamWAV.new()
	effect.mix_rate = 22050
	effect.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	data.resize(2640)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8132
	for index in range(1320):
		var t := float(index) / 22050.0
		var wave := sin(TAU * (530.0 * t - 2900.0 * t * t))
		var value := (wave * 0.35 + rng.randf_range(-0.28, 0.28)) * exp(-64.0 * t)
		data.encode_s16(index * 2, int(value * 32767))
	effect.data = data
	return effect

func create_ring() -> void:
	var geometry := TorusMesh.new()
	geometry.inner_radius = 0.994
	geometry.outer_radius = 1.006
	geometry.rings = 64
	geometry.ring_segments = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#ffd172")
	geometry.material = material
	ring.position.y = 0.05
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
		camera.look_at(Vector3(5.94, 1.15, 10.2))
		camera.fov = lerpf(camera.fov, 61.0, minf(1.0, delta * 5.0))
		preview.rotation.y = -0.75 + sin(preview_time * 0.6) * 0.23
		return
	var prep_time := float(state.get("prep", 0))
	var training: bool = state.get("mode", "") == "training"
	shop.visible = show_armory and not settings.visible and (training or prep_time > 0)
	if shop.visible:
		shop_status.text = "Treinamento · escolha sua arma" if training else "%d s   ·   %d créditos restantes" % [ceili(prep_time), credits]
	var self_actor: Node3D = actors.get(peer_id)
	var glance: bool = hud.glance_id >= 0 or Input.is_physical_key_pressed(KEY_ALT)
	camera.free_look = glance
	if not settings.visible and not shop.visible:
		if glance:
			var motion: Vector2 = hud.glance_motion + hud.look
			camera.aim_input(motion, aim_value(6) / 100.0, 1.0, true)
		else:
			var profile: int = hud.lens + 1 if hud.lens > 0 else (1 if hud.firing or Input.is_physical_key_pressed(KEY_SPACE) else 0)
			var targets: Array[Vector3] = []
			var strength := float(config.get_value("settings", "assist", 0.45))
			var amount: Vector2 = hud.look
			var origin := Vector3.ZERO
			if strength > 0 and self_actor != null and self_actor.visible and amount != Vector2.ZERO:
				origin = self_actor.position + Vector3.UP * 1.31 * self_actor.scale.y
				for enemy in aim_enemies:
					targets.append(enemy.position + Vector3.UP * 1.13 * enemy.scale.y)
			var gain := aim_value(profile) / 100.0
			var zoom_gain: float = [1.0, 0.80, 0.57, 0.37, 0.27][hud.lens]
			var chunks := clampi(ceili(amount.length() / 8.0), 1, 24) if not targets.is_empty() else 1
			for _index in range(chunks):
				camera.aim_input(amount / chunks, gain * zoom_gain, camera.assist_gain(origin, targets, strength), false)
	hud.look = Vector2.ZERO
	hud.glance_motion = Vector2.ZERO
	for actor in actors.values():
		actor.update_actor(delta)
	if self_actor != null:
		if not self_actor.visible:
			for actor in actors.values():
				if actor.visible:
					self_actor = actor
					break
		camera.lens = hud.lens
		camera.orbit(self_actor.position, delta, self_actor.scale.y)
		var crosshair: Vector3 = camera.tracked + Vector3.UP * 1.31 * camera.stance + camera.aim_vector() * 35
		hud.aim_point = hud.size / 2.0 if glance else camera.unproject_position(crosshair)
	hud.hit_time = maxf(0.0, hud.hit_time - delta)
	if hud.hit_time > 0.0 and actors.has(hit_target):
		var marker: Vector3 = actors[hit_target].position + Vector3.UP * 2.2
		hud.hit_position = hud.aim_point if camera.is_position_behind(marker) else camera.unproject_position(marker)
	hud.queue_redraw()
	input_time += delta
	if input_time >= 0.05:
		input_time = fmod(input_time, 0.05)
		var blocked_input := settings.visible or shop.visible
		var control: Vector2 = Vector2.ZERO if blocked_input else (hud.moving + desktop_movement()).limit_length()
		var direction: Vector3 = camera.forward()
		var movement := direction.cross(Vector3.UP) * control.x - direction * control.y
		send({"type": "input", "x": movement.x, "z": movement.z, "yaw": camera.yaw, "pitch": camera.shoot_pitch(),
			"fire": not blocked_input and not glance and (hud.firing or Input.is_physical_key_pressed(KEY_SPACE)),
			"jump": not blocked_input and (hud.jump_requested or Input.is_physical_key_pressed(KEY_E)),
			"crouch": not blocked_input and (hud.crouching or Input.is_physical_key_pressed(KEY_CTRL)),
			"sprint": not blocked_input and (hud.sprinting or Input.is_physical_key_pressed(KEY_SHIFT))})
		hud.jump_requested = false

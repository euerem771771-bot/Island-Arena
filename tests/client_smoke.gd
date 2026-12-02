extends SceneTree

func _initialize() -> void:
	call_deferred("exercise")

func wait_for(predicate: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 18000
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await process_frame
	push_error("Timeout: " + description)
	quit(1)
	return false

func exercise() -> void:
	var home: PackedScene = load("res://main.tscn")
	var host := home.instantiate()
	var guest := home.instantiate()
	root.add_child(host)
	root.add_child(guest)
	host.nickname.text = "Aurora"
	guest.nickname.text = "Farol"
	host.password.text = "farol"
	host.create_button.pressed.emit()
	if not await wait_for(func(): return host.code.length() == 8, "create"):
		return
	guest.room_input.text = host.code
	guest.password.text = "farol"
	guest.join_button.pressed.emit()
	if not await wait_for(func(): return host.state.get("players", []).size() == 2 and not host.lobby_action.disabled, "join"):
		return
	host.lobby_action.pressed.emit()
	if not await wait_for(func(): return host.actors.size() == 2 and guest.actors.size() == 2, "start"):
		return
	if not await wait_for(func(): return float(host.state.get("prep", 12)) <= 0.0, "armory countdown"):
		return
	var old_socket: WebSocketPeer = guest.session
	guest.session.close()
	if not await wait_for(func(): return guest.session != old_socket and guest.actors.size() == 2, "reconnect"):
		return
	host.hud.action_buttons[0].pressed.emit()
	if not await wait_for(func(): return host.actors[host.peer_id].target.y > 0.1, "jump"):
		return
	var before: float = host.actors[host.peer_id].target.z
	var joystick := InputEventScreenTouch.new()
	joystick.index = 2
	joystick.position = host.hud.pad_center()
	joystick.pressed = true
	host.hud._input(joystick)
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = joystick.position - Vector2(0, 75)
	host.hud._input(drag)
	if not await wait_for(func(): return host.actors[host.peer_id].target.z < before - 2.0, "touch movement"):
		return
	var touch := InputEventScreenTouch.new()
	touch.index = 3
	touch.position = Vector2(host.hud.size.x * 0.7, host.hud.size.y * 0.4)
	touch.pressed = true
	host.hud._input(touch)
	var original_yaw: float = host.camera.yaw
	drag.index = 3
	drag.relative = Vector2(160, 20)
	host.hud._input(drag)
	if not await wait_for(func(): return absf(angle_difference(original_yaw, host.camera.yaw)) > 0.8, "touch camera"):
		return
	host.open_settings()
	host.save_setting("quality", 0)
	host.save_setting("scale", 0.85)
	host.save_setting("fov", 80)
	host.save_setting("aim_4x", 147)
	var saved := ConfigFile.new()
	saved.load("user://island_arena.cfg")
	if not is_equal_approx(host.camera.fov_base, 80.0) or int(saved.get_value("settings", "aim_4x", 0)) != 147:
		push_error("Aim and FOV values were not saved")
		quit(1)
		return
	if host.world.vegetation.visible or not is_equal_approx(host.hud.hud_scale, 0.85):
		push_error("Settings were not applied")
		quit(1)
		return
	host.close_settings()
	guest.send({"type": "leave"})
	if not await wait_for(func(): return host.phase == "result", "winner"):
		return
	if host.screen_status.text != "Vitória de Aurora":
		push_error("Winner was not shown")
		quit(1)
		return
	guest.connect_action("training")
	if not await wait_for(func(): return guest.phase == "match" and guest.actors.size() == 4, "training"):
		return
	print("PASS: two Godot 4.3 clients, room flow, 3D actors, touch movement and camera, settings and result.")
	quit()

extends SceneTree

const Orbit = preload("res://scripts/camera_terceira_pessoa.gd")
const Hud = preload("res://scripts/interface_controles.gd")

func _initialize() -> void:
	call_deferred("exercise")

func verify(ok: bool, description: String) -> bool:
	if not ok:
		push_error(description)
		quit(1)
	return ok

func exercise() -> void:
	var camera := Orbit.new()
	root.add_child(camera)
	var origin := Vector3(0, 1.31, 0)
	var target := Vector3(0, 1.31, 8)
	if not verify(camera.assist_gain(origin, [target], 1.0) < 0.55, "Visible target slows manual aim"):
		return
	if not verify(camera.assist_gain(origin, [target], 0.0) == 1.0, "Off preserves the original input"):
		return
	camera.set_map([], [[0, 1.4, 4, 2, 3, 0.25], [0, 1.4, -2, 3, 3, 0.25]])
	if not verify(camera.assist_gain(origin, [target], 1.0) == 1.0, "Wall blocks assistance"):
		return
	camera.orbit(Vector3.ZERO, 0.016, 1.0)
	if not verify(camera.position.z > -1.9, "Orbit stays on the near side of the wall"):
		return
	camera.lens = 3
	for _i in range(60):
		camera.orbit(Vector3.ZERO, 1.0 / 60.0, 1.0)
	if not verify(camera.fov < 25.0, "4x zoom narrows the FOV"):
		return
	camera.yaw = 0.0
	for _i in range(30):
		camera.aim_input(Vector2(4, 0), 1.0, 1.0, false)
	var yaw_30 := camera.yaw
	camera.yaw = 0.0
	for _i in range(120):
		camera.aim_input(Vector2(1, 0), 1.0, 1.0, false)
	if not verify(is_equal_approx(yaw_30, camera.yaw), "Equal drag at 30 and 120 input batches"):
		return
	camera.aim_input(Vector2(200, 30), 1.0, 1.0, true)
	if not verify(is_equal_approx(yaw_30, camera.yaw) and absf(camera.free_yaw) > 1.0, "Glance is independent of aim"):
		return
	var hud := Hud.new()
	root.add_child(hud)
	hud.size = Vector2(960, 540)
	hud.layout()
	press(hud, 0, hud.pad_center())
	press(hud, 1, hud.fire_center())
	press(hud, 2, Vector2(710, 140))
	if not verify(hud.move_id == 0 and hud.fire_id == 1 and hud.aim_id == 2 and hud.firing, "Movement, fire and aim use separate touches"):
		return
	print("PASS: aim slowdown, occlusion, camera wall collision, zoom, drag scaling, free look and multitouch")
	quit()

func press(hud: Control, id: int, at: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = at
	event.pressed = true
	hud._input(event)

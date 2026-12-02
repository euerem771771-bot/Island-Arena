extends Node3D

var target := Vector3.ZERO
var heading := 0.0
var walking := false
var sprinting := false
var crouching := false
var step := 0.0
var legs: Array[Node3D] = []
var flash: MeshInstance3D
var badge: Label3D
var shot_stamp := 0.0
var flash_time := 0.0
var shot_audio: AudioStreamPlayer3D
var uniform: StandardMaterial3D
var trim: StandardMaterial3D
var rig := Node3D.new()
var weapon_root := Node3D.new()
var equipped := -1
var healing := false
var heal_motion := 0.0

func build(tint: Color, nickname: String) -> void:
	add_child(rig)
	var dark := Color("#242f3a")
	var skin := Color("#bd805d")
	uniform = StandardMaterial3D.new()
	uniform.albedo_color = tint
	trim = StandardMaterial3D.new()
	trim.albedo_color = tint.darkened(0.22)
	(rounded(rig, Vector3(0, 1.11, 0), Vector3(0.58, 0.62, 0.33), tint).mesh as PrimitiveMesh).material = uniform
	piece(rig, Vector3(0, 0.82, 0), Vector3(0.43, 0.09, 0.31), dark)
	rounded(rig, Vector3(0, 1.12, -0.22), Vector3(0.44, 0.51, 0.26), dark)
	rounded(rig, Vector3(0, 1.58, 0), Vector3(0.30, 0.34, 0.29), skin)
	rounded(rig, Vector3(0, 1.71, -0.03), Vector3(0.32, 0.19, 0.30), dark)
	piece(rig, Vector3(0, 1.61, 0.12), Vector3(0.27, 0.06, 0.08), Color("#f0bd76"))
	for side in [-1, 1]:
		var leg := Node3D.new()
		rig.add_child(leg)
		leg.position = Vector3(0.13 * side, 0.80, 0)
		legs.append(leg)
		rounded(leg, Vector3(0, -0.31, 0), Vector3(0.24, 0.69, 0.25), dark.lightened(0.16))
		piece(leg, Vector3(0, -0.72, 0.07), Vector3(0.19, 0.15, 0.29), dark)
		var sleeve := rounded(rig, Vector3(0.30 * side, 1.19, 0.07), Vector3(0.19, 0.32, 0.19), tint.darkened(0.22))
		(sleeve.mesh as PrimitiveMesh).material = trim
		sleeve.rotation.x = -0.37
		rounded(rig, Vector3(0.28 * side, 1.08, 0.26), Vector3(0.15, 0.35, 0.16), skin).rotation.x = PI / 2.0
		piece(rig, Vector3(0.15 * side, 1.25, 0.14), Vector3(0.045, 0.23, 0.04), dark)
	rig.add_child(weapon_root)
	weapon_root.position = Vector3(0.19, 1.08, 0.36)
	equip(0)
	badge = Label3D.new()
	badge.text = nickname
	badge.position.y = 2.1
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.font_size = 32
	badge.outline_size = 8
	badge.pixel_size = 0.007
	add_child(badge)

func piece(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	instance.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	shape.material = material
	parent.add_child(instance)
	instance.position = at
	return instance

func rounded(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radial_segments = 10
	shape.rings = 5
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	shape.material = material
	instance.mesh = shape
	parent.add_child(instance)
	instance.position = at
	instance.scale = size
	return instance

func set_uniform(tint: Color) -> void:
	uniform.albedo_color = tint
	trim.albedo_color = tint.darkened(0.22)

func equip(index: int) -> void:
	if index == equipped:
		return
	equipped = index
	for child in weapon_root.get_children():
		weapon_root.remove_child(child)
		child.queue_free()
	var length: float = [0.37, 0.42, 0.31, 0.57, 0.67, 0.48, 0.54, 0.86, 0.33, 0.72, 0.52][clampi(index, 0, 10)]
	var frame := Color("#2b424c")
	var metal := Color("#93a7ab")
	var grip := Color("#42312c")
	piece(weapon_root, Vector3(0, 0, 0.10), Vector3(0.12, 0.13, 0.28), frame)
	piece(weapon_root, Vector3(0, -0.085, 0.105), Vector3(0.065, 0.17, 0.09), grip).rotation.x = -0.20
	var barrel := CylinderMesh.new()
	barrel.height = length
	barrel.top_radius = 0.025 if index not in [6, 10] else 0.042
	barrel.bottom_radius = barrel.top_radius
	barrel.radial_segments = 8
	var finish := StandardMaterial3D.new()
	finish.albedo_color = metal
	barrel.material = finish
	var tube := MeshInstance3D.new()
	tube.mesh = barrel
	weapon_root.add_child(tube)
	tube.position.z = length / 2.0
	tube.rotation.x = PI / 2.0
	if index in [3, 4, 7, 9]:
		piece(weapon_root, Vector3(0, 0.10, 0.10), Vector3(0.055, 0.06, 0.14), grip)
	if index != 2:
		piece(weapon_root, Vector3(0, -0.025, -0.11), Vector3(0.075, 0.08, 0.20), grip)
	flash = rounded(weapon_root, Vector3(0, 0, length + 0.07), Vector3(0.13, 0.13, 0.22), Color("#fff073"))
	flash.hide()

func update_actor(delta: float) -> void:
	position = position.lerp(target, 1.0 - exp(-18.0 * delta))
	rotation.y = lerp_angle(rotation.y, heading, 1.0 - exp(-19.0 * delta))
	if walking:
		step += delta * (20.0 if sprinting else 12.0)
	scale.y = lerpf(scale.y, 0.70 if crouching else 1.0, minf(delta * 12, 1.0))
	legs[0].rotation.x = lerpf(legs[0].rotation.x, sin(step) * 0.56 if walking else 0.0, minf(delta * 14, 1.0))
	legs[1].rotation.x = -legs[0].rotation.x
	flash_time = maxf(0.0, flash_time - delta)
	flash.visible = flash_time > 0.0
	heal_motion += delta * 12.0
	weapon_root.rotation.x = lerpf(weapon_root.rotation.x, (0.9 + sin(heal_motion) * 0.14) if healing else 0.0, minf(1.0, delta * 12.0))
	rig.rotation.x = lerpf(rig.rotation.x, 0.13 if healing else 0.0, minf(1.0, delta * 10.0))

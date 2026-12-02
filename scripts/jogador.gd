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

func build(tint: Color, nickname: String) -> void:
	var dark := Color("#242f3a")
	var skin := Color("#bd805d")
	uniform = StandardMaterial3D.new()
	uniform.albedo_color = tint
	trim = StandardMaterial3D.new()
	trim.albedo_color = tint.darkened(0.22)
	(rounded(self, Vector3(0, 1.11, 0), Vector3(0.58, 0.62, 0.33), tint).mesh as PrimitiveMesh).material = uniform
	piece(self, Vector3(0, 0.82, 0), Vector3(0.43, 0.09, 0.31), dark)
	rounded(self, Vector3(0, 1.12, -0.22), Vector3(0.44, 0.51, 0.26), dark)
	rounded(self, Vector3(0, 1.58, 0), Vector3(0.30, 0.34, 0.29), skin)
	rounded(self, Vector3(0, 1.71, -0.03), Vector3(0.32, 0.19, 0.30), dark)
	piece(self, Vector3(0, 1.61, 0.12), Vector3(0.27, 0.06, 0.08), Color("#f0bd76"))
	for side in [-1, 1]:
		var leg := Node3D.new()
		add_child(leg)
		leg.position = Vector3(0.13 * side, 0.80, 0)
		legs.append(leg)
		rounded(leg, Vector3(0, -0.31, 0), Vector3(0.24, 0.69, 0.25), dark.lightened(0.16))
		piece(leg, Vector3(0, -0.72, 0.07), Vector3(0.19, 0.15, 0.29), dark)
		var sleeve := rounded(self, Vector3(0.30 * side, 1.19, 0.07), Vector3(0.19, 0.32, 0.19), tint.darkened(0.22))
		(sleeve.mesh as PrimitiveMesh).material = trim
		sleeve.rotation.x = -0.37
		rounded(self, Vector3(0.28 * side, 1.08, 0.26), Vector3(0.15, 0.35, 0.16), skin).rotation.x = PI / 2.0
		piece(self, Vector3(0.15 * side, 1.25, 0.14), Vector3(0.045, 0.23, 0.04), dark)
	piece(self, Vector3(0.22, 1.11, 0.46), Vector3(0.17, 0.17, 0.51), Color("#213944"))
	piece(self, Vector3(0.22, 1.13, 0.71), Vector3(0.12, 0.11, 0.22), Color("#fa9c53"))
	flash = piece(self, Vector3(0.22, 1.13, 0.94), Vector3(0.18, 0.15, 0.26), Color("#fff073"))
	flash.hide()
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

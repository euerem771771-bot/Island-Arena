extends Node3D

var target := Vector3.ZERO
var heading := 0.0
var walking := false
var step := 0.0
var legs: Array[Node3D] = []
var flash: MeshInstance3D
var badge: Label3D
var shot_stamp := 0.0
var flash_time := 0.0

func build(tint: Color, nickname: String) -> void:
	var dark := Color("#242f3a")
	var skin := Color("#bd805d")
	piece(self, Vector3(0, 1.07, 0), Vector3(0.60, 0.65, 0.36), tint)
	piece(self, Vector3(0, 0.80, 0), Vector3(0.59, 0.13, 0.39), dark)
	piece(self, Vector3(0, 1.10, -0.24), Vector3(0.46, 0.51, 0.21), dark)
	piece(self, Vector3(0, 1.54, 0.01), Vector3(0.34, 0.33, 0.33), skin)
	piece(self, Vector3(0, 1.73, 0), Vector3(0.40, 0.20, 0.4), dark)
	piece(self, Vector3(0, 1.57, 0.16), Vector3(0.33, 0.10, 0.08), Color("#fac776"))
	for side in [-1, 1]:
		var leg := Node3D.new()
		add_child(leg)
		leg.position = Vector3(0.17 * side, 0.76, 0)
		legs.append(leg)
		piece(leg, Vector3(0, -0.31, 0), Vector3(0.23, 0.67, 0.26), dark.lightened(0.16))
		piece(leg, Vector3(0, -0.66, 0.08), Vector3(0.25, 0.16, 0.36), dark)
		piece(self, Vector3(0.37 * side, 1.08, 0.14), Vector3(0.17, 0.19, 0.45), tint.darkened(0.20))
		piece(self, Vector3(0.36 * side, 1.07, 0.39), Vector3(0.16, 0.15, 0.16), skin)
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

func update_actor(delta: float) -> void:
	position = position.lerp(target, 1.0 - exp(-18.0 * delta))
	rotation.y = lerp_angle(rotation.y, heading, 1.0 - exp(-19.0 * delta))
	if walking:
		step += delta * 15
	legs[0].rotation.x = lerpf(legs[0].rotation.x, sin(step) * 0.56 if walking else 0.0, minf(delta * 14, 1.0))
	legs[1].rotation.x = -legs[0].rotation.x
	flash_time = maxf(0.0, flash_time - delta)
	flash.visible = flash_time > 0.0

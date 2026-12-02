extends Camera3D
var alvo: Node3D
func _process(_delta):
 if is_instance_valid(alvo):
  position = alvo.position + Vector3(0,8,11)
  look_at(alvo.position)

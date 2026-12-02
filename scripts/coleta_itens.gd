extends Node3D
const Objetos = preload("res://scripts/criar_objetos.gd")
var itens: Array[Node3D] = []
var pontos := 0
var alvo: Node3D
func _ready():
 for i in range(24):
  var item = Node3D.new()
  add_child(item)
  item.position = Vector3(randf_range(-30,30),0.6,randf_range(-30,30))
  Objetos.mesh_box(item,Vector3(0.5,0.5,0.5),Color.GOLD)
  itens.append(item)
func _process(_delta):
 if not is_instance_valid(alvo):
  return
 for item in itens.duplicate():
  if alvo.position.distance_to(item.position) < 1.5:
   itens.erase(item)
   item.queue_free()
   pontos += 1

extends Node3D
const Objetos = preload("res://scripts/criar_objetos.gd")
func _ready():
 var light = DirectionalLight3D.new()
 light.rotation_degrees = Vector3(-55,-30,0)
 add_child(light)
 var ground = StaticBody3D.new()
 add_child(ground)
 ground.position.y = -0.5
 var hit = CollisionShape3D.new()
 var shape = BoxShape3D.new()
 shape.size = Vector3(80,1,80)
 hit.shape = shape
 ground.add_child(hit)
 Objetos.mesh_box(ground,shape.size,Color(0.28,0.48,0.25))
 for i in range(12):
  var tree = Node3D.new()
  add_child(tree)
  tree.position = Vector3(-32 + (i%6)*12,0, -27 if i<6 else 27)
  Objetos.mesh_box(tree,Vector3(0.5,3,0.5),Color.SADDLE_BROWN)
  var crown = Node3D.new()
  tree.add_child(crown)
  crown.position.y = 2.5
  Objetos.mesh_box(crown,Vector3(3,2,3),Color.FOREST_GREEN)

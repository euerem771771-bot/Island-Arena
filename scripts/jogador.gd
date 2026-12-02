extends CharacterBody3D
const Objetos = preload("res://scripts/criar_objetos.gd")
var direcao_toque := Vector2.ZERO
var velocidade := 7.0
func _ready():
 var hit = CollisionShape3D.new()
 hit.shape = CapsuleShape3D.new()
 add_child(hit)
 Objetos.mesh_box(self,Vector3(0.7,1.7,0.7),Color(0.2,0.5,0.9))
func _physics_process(delta):
 var d = (Input.get_vector("ui_left","ui_right","ui_up","ui_down") + direcao_toque).limit_length()
 velocity.x = d.x * velocidade
 velocity.z = d.y * velocidade
 velocity.y -= 18 * delta
 move_and_slide()
 position.x = clampf(position.x,-38,38)
 position.z = clampf(position.z,-38,38)

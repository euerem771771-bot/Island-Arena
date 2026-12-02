extends RefCounted
static func mesh_box(parent: Node3D, size: Vector3, color: Color):
 var m = MeshInstance3D.new()
 var box = BoxMesh.new()
 box.size = size
 m.mesh = box
 var mat = StandardMaterial3D.new()
 mat.albedo_color = color
 m.material_override = mat
 parent.add_child(m)

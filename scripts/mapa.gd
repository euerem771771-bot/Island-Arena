extends Node3D

const SAND := Color("#efd29c")
const GRASS := Color("#588d64")
const WOOD := Color("#8e5638")
const TEAL := Color("#268d83")
var sun: DirectionalLight3D
var environment: Environment
var vegetation: Node3D
var materials := {}
var houses := Node3D.new()

func _ready() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#cce9f8")
	environment.ambient_light_energy = 0.65
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#3989bd")
	sky_material.sky_horizon_color = Color("#ccecd9")
	sky_material.ground_horizon_color = Color("#9bdad7")
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.sky = sky
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = Color("#ffe0b0")
	sun.light_energy = 1.05
	add_child(sun)
	disc(self, Vector3(0, -0.55, 0), 155, 0.25, Color("#258d9c"), 64)
	disc(self, Vector3(0, -0.34, 0), 93, 0.18, Color("#67c4b8"), 64)
	disc(self, Vector3(0, -0.20, 0), 89, 0.24, SAND, 64)
	disc(self, Vector3(0, -0.07, 0), 83, 0.14, GRASS, 64)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://arena/island.json"))
	for cover in data.cover:
		structure(cover)
	add_child(houses)
	for part in data.buildings:
		var tone := Color("#d6af85")
		match str(part[6]):
			"roof": tone = TEAL
			"floor": tone = WOOD
			"step": tone = Color("#9a6948")
		box(houses, Vector3(part[0], part[1], part[2]), Vector3(part[3], part[4], part[5]), tone)
	vegetation = Node3D.new()
	add_child(vegetation)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21831
	for i in range(34):
		var angle := TAU * float(i) / 34.0
		var radius := rng.randf_range(73, 81)
		palm(Vector3(cos(angle) * radius, 0, sin(angle) * radius), angle)
	for i in range(95):
		var point := Vector3(rng.randf_range(-82, 82), 0.04, rng.randf_range(-82, 82))
		if point.length() < 83:
			var size := rng.randf_range(0.1, 0.35)
			var tint := Color("#76a574") if point.length() < 82 else Color("#fff0b6")
			box(vegetation, point, Vector3(size * 2.5, 0.07, size), tint).rotation.y = rng.randf() * TAU

func quality(level: int) -> void:
	sun.shadow_enabled = level >= 1
	vegetation.visible = level >= 1
	environment.fog_enabled = level >= 2
	sun.directional_shadow_max_distance = 72 if level == 3 else 38
	environment.fog_light_color = Color("#a8d9d4")
	environment.fog_density = 0.006

func mesh(parent: Node3D, geometry: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = geometry
	if not materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.88
		materials[color] = material
	if geometry is PrimitiveMesh:
		geometry.material = materials[color]
	parent.add_child(instance)
	instance.position = at
	return instance

func box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var geometry := BoxMesh.new()
	geometry.size = size
	return mesh(parent, geometry, at, color)

func disc(parent: Node3D, at: Vector3, radius: float, height: float, color: Color, sides: int) -> MeshInstance3D:
	var geometry := CylinderMesh.new()
	geometry.top_radius = radius
	geometry.bottom_radius = radius
	geometry.height = height
	geometry.radial_segments = sides
	return mesh(parent, geometry, at, color)

func structure(data: Array) -> void:
	var anchor := Node3D.new()
	add_child(anchor)
	anchor.position = Vector3(data[0], 0, data[1])
	var width := float(data[2])
	var height := float(data[3])
	var depth := float(data[4])
	match str(data[5]):
		"rock":
			var rock := SphereMesh.new()
			rock.radius = 0.5
			rock.height = 1
			rock.radial_segments = 7
			rock.rings = 4
			var boulder := mesh(anchor, rock, Vector3(0, height * 0.34, 0), Color("#657c73"))
			boulder.scale = Vector3(width, height * 1.35, depth)
		"crate":
			box(anchor, Vector3(0, height * 0.45, 0), Vector3(width, height * 0.9, depth), WOOD)
			for offset in [-0.37, 0.37]:
				box(anchor, Vector3(offset * width, height * 0.45, 0), Vector3(0.13, height * 0.93, depth + 0.05), Color("#d59b61"))
		_:
			var base := Color("#e8ae6c") if data[5] == "hut" else Color("#354d55")
			box(anchor, Vector3(0, height * 0.42, 0), Vector3(width, height * 0.84, depth), base)
			box(anchor, Vector3(0, height * 0.86, 0), Vector3(width + 0.5, 0.32, depth + 0.5), TEAL)
			box(anchor, Vector3(0, 0.26, 0), Vector3(width + 0.16, 0.5, depth + 0.16), Color("#413f37"))
			for side in [-1, 1]:
				box(anchor, Vector3(0, height * 0.51, side * (depth / 2 + 0.03)), Vector3(width * 0.57, 0.58, 0.09), Color("#1c3943"))
			if data[5] == "station":
				disc(anchor, Vector3(2, height, 0), 1.15, 0.65, Color("#dbb35d"), 12)
				disc(anchor, Vector3(2, height + 1.3, 0), 0.075, 2.3, Color("#e9d8ad"), 6)

func palm(at: Vector3, angle: float) -> void:
	var tree := Node3D.new()
	vegetation.add_child(tree)
	tree.position = at
	tree.rotation.y = angle
	var stem := disc(tree, Vector3(0, 2.1, 0), 0.17, 4.4, WOOD, 6)
	stem.rotation.z = -0.13
	for i in range(6):
		var branch := Node3D.new()
		tree.add_child(branch)
		branch.position = Vector3(0.28, 4.18, 0)
		branch.rotation.y = float(i) * TAU / 6.0
		var leaf := BoxMesh.new()
		leaf.size = Vector3(0.48, 0.09, 1.9)
		mesh(branch, leaf, Vector3(0, 0, 0.83), Color("#266a4c")).rotation.x = 0.26

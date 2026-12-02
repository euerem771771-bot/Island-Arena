extends Camera3D

var yaw := 0.0
var pitch := 0.19
var cover: Array = []
var buildings: Array = []
var scoped := false
var inside_contra := false
var last_distance := 4.6
var tracked := Vector3.ZERO
var initialized := false

func forward() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func shoot_pitch() -> float:
	return clampf(0.19 - pitch, -0.8, 0.85)

func aim_vector() -> Vector3:
	return forward() * cos(shoot_pitch()) + Vector3.UP * sin(shoot_pitch())

func orbit(at: Vector3, delta: float, crouch: bool) -> void:
	if not initialized or tracked.distance_to(at) > 12.0:
		tracked = at
		initialized = true
	tracked = tracked.lerp(at, 1.0 - exp(-21.0 * delta))
	var focus := tracked + Vector3.UP * (0.88 if crouch else 1.31)
	var back := (-forward() * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
	var desired := 2.3 if scoped else 4.6
	for index in range(1, 20):
		var distance := desired * float(index) / 19.0
		if obstructed(focus + back * distance):
			desired = maxf(0.45, distance - 0.36)
			break
	last_distance = minf(desired, lerpf(last_distance, desired, 1.0 - exp(-9.0 * delta)))
	position = focus + back * last_distance
	look_at(focus + aim_vector() * 18.0)
	fov = lerpf(fov, 44.0 if scoped else 67.0, 1.0 - exp(-14.0 * delta))

func obstructed(point: Vector3) -> bool:
	if point.y < 0.14:
		return true
	for b in cover:
		if absf(point.x - float(b[0])) < float(b[2]) / 2.0 + 0.15 and absf(point.z - float(b[1])) < float(b[4]) / 2.0 + 0.15 and point.y < float(b[3]) + 0.12:
			return true
	if not inside_contra:
		for b in buildings:
			if absf(point.x - float(b[0])) < float(b[3]) / 2.0 + 0.12 and absf(point.y - float(b[1])) < float(b[4]) / 2.0 + 0.10 and absf(point.z - float(b[2])) < float(b[5]) / 2.0 + 0.12:
				return true
	return false

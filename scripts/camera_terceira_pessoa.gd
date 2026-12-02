extends Camera3D

var yaw := 0.0
var pitch := 0.19
var cover: Array = []

func forward() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func orbit(at: Vector3) -> void:
	var focus := at + Vector3.UP * 1.24
	var setback := -forward() * (cos(pitch) * 4.8) + Vector3.UP * (sin(pitch) * 4.8)
	var distance := 1.0
	# The server and camera use the same obstacle footprints.
	for bounds in cover:
		for index in range(1, 14):
			var fraction := float(index) / 14.0
			var point := focus + setback * fraction
			if absf(point.x - float(bounds[0])) < float(bounds[2]) / 2.0 + 0.22 and absf(point.z - float(bounds[1])) < float(bounds[4]) / 2.0 + 0.22 and point.y < float(bounds[3]) + 0.2:
				distance = minf(distance, maxf(0.12, fraction - 0.08))
				break
	position = focus + setback * distance
	look_at(focus + forward() * 7.5)

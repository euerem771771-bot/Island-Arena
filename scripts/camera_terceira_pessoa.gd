extends Camera3D

const ZOOM := [1.0, 1.12, 2.0, 4.0, 6.0]
var yaw := 0.0
var pitch := 0.19
var lens := 0
var fov_base := 67.0
var free_yaw := 0.0
var free_pitch := 0.0
var free_look := false
var inside_contra := false
var last_distance := 4.6
var tracked := Vector3.ZERO
var initialized := false
var stance := 1.0
var fixed_boxes: Array[AABB] = []
var house_boxes: Array[AABB] = []

func set_map(cover: Array, buildings: Array) -> void:
	for b in cover:
		var dimensions := Vector3(b[2], b[3], b[4])
		fixed_boxes.append(AABB(Vector3(b[0], b[3] / 2.0, b[1]) - dimensions / 2.0, dimensions))
	for b in buildings:
		var dimensions := Vector3(b[3], b[4], b[5])
		house_boxes.append(AABB(Vector3(b[0], b[1], b[2]) - dimensions / 2.0, dimensions))

func forward() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func shoot_pitch() -> float:
	return clampf(0.19 - pitch, -0.8, 0.85)

func aim_vector() -> Vector3:
	return forward() * cos(shoot_pitch()) + Vector3.UP * sin(shoot_pitch())

func cast_distance(from: Vector3, to: Vector3, padding: float) -> float:
	var closest := from.distance_to(to)
	for group in [fixed_boxes, [] if inside_contra else house_boxes]:
		for shape: AABB in group:
			var box := shape.grow(padding)
			if shape.has_point(from):
				return 0.0
			if box.has_point(from):
				box = shape
			var contact: Variant = box.intersects_segment(from, to)
			if contact != null:
				closest = minf(closest, from.distance_to(contact))
	if to.y < 0.14 and from.y > 0.14:
		closest = minf(closest, from.distance_to(to) * (from.y - 0.14) / (from.y - to.y))
	return closest

func assist_gain(origin: Vector3, targets: Array, strength: float) -> float:
	if strength <= 0.0:
		return 1.0
	var forward_ray := aim_vector()
	var best := 0.0
	for target: Vector3 in targets:
		var relative := target - origin
		var distance := relative.length()
		if distance < 1.3 or distance > 62:
			continue
		var angle := forward_ray.angle_to(relative)
		var cone := maxf(0.018, atan2(0.65, distance))
		if angle < cone and cast_distance(origin, target, 0.0) >= distance - 0.05:
			best = maxf(best, 1.0 - smoothstep(0.0, cone, angle))
	return 1.0 - best * clampf(strength, 0.0, 1.0) * 0.52

func aim_input(motion: Vector2, gain: float, slowdown: float, glance: bool) -> void:
	if glance:
		free_yaw = wrapf(free_yaw - motion.x * 0.006 * gain, -PI, PI)
		free_pitch = clampf(free_pitch + motion.y * 0.005 * gain, -0.5, 0.55)
		return
	yaw = wrapf(yaw - motion.x * 0.006 * gain * slowdown, -PI, PI)
	pitch = clampf(pitch + motion.y * 0.005 * gain * slowdown, -0.66, 0.99)

func orbit(at: Vector3, delta: float, pose_scale: float) -> void:
	if not initialized or tracked.distance_to(at) > 12.0:
		tracked = at
		stance = pose_scale
		initialized = true
	tracked = tracked.lerp(at, 1.0 - exp(-24.0 * delta))
	stance = lerpf(stance, pose_scale, 1.0 - exp(-16.0 * delta))
	if not free_look:
		free_yaw = lerp_angle(free_yaw, 0.0, 1.0 - exp(-15.0 * delta))
		free_pitch = lerpf(free_pitch, 0.0, 1.0 - exp(-15.0 * delta))
	var focus := tracked + Vector3.UP * 1.31 * stance
	var heading := yaw + free_yaw
	var elevation := clampf(pitch + free_pitch, -0.75, 1.0)
	var heading_dir := Vector3(sin(heading), 0, cos(heading))
	var shoulder := heading_dir.cross(Vector3.UP) * (0.56 if lens == 0 else 0.28)
	var back := -heading_dir * cos(elevation) + Vector3.UP * sin(elevation)
	var offset := back * (4.6 if lens == 0 else 2.3) + shoulder
	var desired := offset.length()
	var allowed := cast_distance(focus, focus + offset, 0.14)
	if allowed < desired:
		desired = maxf(0.015, allowed - 0.10)
	last_distance = minf(desired, lerpf(last_distance, desired, 1.0 - exp(-10.0 * delta)))
	position = focus + offset.normalized() * last_distance
	var aim_pitch := clampf(0.19 - elevation, -0.8, 0.85)
	var aim_direction := heading_dir * cos(aim_pitch) + Vector3.UP * sin(aim_pitch)
	look_at(focus + aim_direction * 24.0)
	var target_fov := rad_to_deg(2.0 * atan(tan(deg_to_rad(fov_base) / 2.0) / ZOOM[lens]))
	fov = lerpf(fov, target_fov, 1.0 - exp(-16.0 * delta))

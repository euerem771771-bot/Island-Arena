'use strict';

function entry(origin, direction, center, half, range) {
  let near = 0;
  let far = range;
  for (let axis = 0; axis < 3; axis++) {
    const offset = center[axis] - origin[axis];
    if (Math.abs(direction[axis]) < 1e-9) {
      if (Math.abs(offset) > half[axis]) return Infinity;
      continue;
    }
    const a = (offset - half[axis]) / direction[axis];
    const b = (offset + half[axis]) / direction[axis];
    near = Math.max(near, Math.min(a, b));
    far = Math.min(far, Math.max(a, b));
    if (near > far) return Infinity;
  }
  return near;
}

function hitPlayer(origin, direction, target, range) {
  const yaw = target.yaw || 0;
  const scale = target.stance || (target.crouch ? 0.7 : 1);
  const leg = target.legAngle || 0;
  const c = Math.cos(yaw);
  const s = Math.sin(yaw);
  const x = origin[0] - target.x;
  const z = origin[2] - target.z;
  const local = [c * x - s * z, (origin[1] - target.y) / scale, s * x + c * z];
  const ray = [c * direction[0] - s * direction[2], direction[1] / scale, s * direction[0] + c * direction[2]];
  let distance = range;
  let region;
  function test(origin, direction, center, half, part) {
    const at = entry(origin, direction, center, half, distance);
    if (at < distance) {
      distance = at;
      region = part;
    }
  }
  test(local, ray, [0, 1.60, 0], [0.16, 0.20, 0.16], 'head');
  test(local, ray, [0, 1.13, 0], [0.275, 0.28, 0.18], 'chest');
  test(local, ray, [0, 0.84, 0], [0.23, 0.09, 0.16], 'limb');
  for (const side of [-1, 1]) {
    test(local, ray, [side * 0.30, 1.14, 0.15], [0.09, 0.17, 0.18], 'limb');
    const angle = side === -1 ? leg : -leg;
    const a = Math.cos(angle);
    const b = Math.sin(angle);
    const y = local[1] - 0.80;
    const localLeg = [local[0] - side * 0.13, a * y + b * local[2], -b * y + a * local[2]];
    const legRay = [ray[0], a * ray[1] + b * ray[2], -b * ray[1] + a * ray[2]];
    test(localLeg, legRay, [0, -0.36, 0.02], [0.11, 0.39, 0.14], 'limb');
  }
  return region ? { distance, region } : null;
}

module.exports = { entry, hitPlayer };

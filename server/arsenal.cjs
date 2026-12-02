'use strict';

const { entry, hitPlayer } = require('./hitboxes.cjs');
const island = require('../arena/island.json');
const blocks = island.buildings;
const radius = island.radius;
const prepSeconds = 12;
const kitSeconds = 1.7;

function intersects(x, y, z, padding, room) {
  if (Math.hypot(x, z) > radius + 2) return true;
  for (const [cx, cz, w, h, d] of island.cover) {
    if (y < h && Math.abs(x - cx) < w / 2 + padding && Math.abs(z - cz) < d / 2 + padding) return true;
  }
  if (room.mode === 'contra') return false;
  return blocks.some(([cx, cy, cz, w, h, d]) =>
    Math.abs(x - cx) < w / 2 + padding && Math.abs(y - cy) < h / 2 && Math.abs(z - cz) < d / 2 + padding);
}

function floorAt(x, z, limit, room) {
  let floor = 0;
  if (room.mode === 'contra') return floor;
  for (const [cx, cy, cz, w, h, d, kind] of blocks) {
    const top = cy + h / 2;
    if ((kind === 'step' || kind === 'floor') && top <= limit && Math.abs(x - cx) <= w / 2 && Math.abs(z - cz) <= d / 2) {
      floor = Math.max(floor, top);
    }
  }
  return floor;
}

function move(room, player, x, z, delta) {
  const currentFloor = floorAt(player.x, player.z, player.y + 0.08, room);
  const grounded = player.vy <= 0 && player.y <= currentFloor + 0.06;
  let nextY = player.y;
  for (const axis of ['x', 'z']) {
    const px = axis === 'x' ? x : player.x;
    const pz = axis === 'z' ? z : player.z;
    const floor = floorAt(px, pz, nextY + (grounded ? 0.29 : 0), room);
    const base = grounded ? Math.max(floor, nextY) : nextY;
    const head = base + (player.crouch ? 1.0 : 1.62);
    if (!intersects(px, base + 0.27, pz, 0.25, room) && !intersects(px, head, pz, 0.25, room)) {
      player[axis] = axis === 'x' ? x : z;
      nextY = base;
    }
  }
  if (grounded && player.jump && !player.crouch) player.vy = 6;
  const floor = floorAt(player.x, player.z, nextY + 0.10, room);
  let falling = Math.max(floor, nextY + player.vy * delta);
  if (player.vy > 0 && intersects(player.x, falling + 1.62, player.z, 0.18, room)) {
    falling = nextY;
    player.vy = 0;
  }
  player.vy = falling > floor + 0.01 ? player.vy - 22 * delta : 0;
  player.y = falling;
}

function fire(room, player, opponents, yaw) {
  const item = island.arsenal[player.weapon];
  const [, , body, delay, range, , multiplier] = item;
  player.nextShot = room.elapsed + delay;
  if (room.mode !== 'training') player.ammo--;
  const pitch = player.aimPitch;
  const origin = [player.x, player.y + 1.31 * (player.stance || (player.crouch ? 0.7 : 1)), player.z];
  const direction = [Math.sin(yaw) * Math.cos(pitch), Math.sin(pitch), Math.cos(yaw) * Math.cos(pitch)];
  let closest = range;
  if (direction[1] < 0) closest = Math.min(closest, -origin[1] / direction[1]);
  for (const [x, z, w, h, d] of island.cover) {
    closest = Math.min(closest, entry(origin, direction, [x, h / 2, z], [w / 2, h / 2, d / 2], closest));
  }
  if (room.mode !== 'contra') {
    for (const [x, y, z, w, h, d] of blocks) {
      closest = Math.min(closest, entry(origin, direction, [x, y, z], [w / 2, h / 2, d / 2], closest));
    }
  }
  let hit;
  let region;
  for (const target of opponents) {
    const result = hitPlayer(origin, direction, target, closest);
    if (!result) continue;
    closest = result.distance;
    region = result.region;
    hit = target;
  }
  if (!hit) return;
  const head = region === 'head';
  const damage = Math.round(body * (head ? multiplier : region === 'limb' ? 0.72 : 1));
  hit.hp = Math.max(0, hit.hp - damage);
  if (!hit.hp) {
    player.score++;
    if (hit.target) hit.hp = 100;
  }
  player.lastHit = { id: ++room.hitSequence, target: hit.id, damage, head, region };
}

function heal(player, delta) {
  if (player.healTime <= 0) return;
  if (player.fire || Math.hypot(player.mx, player.mz) > 0.1 || player.jump) {
    player.healTime = 0;
    return;
  }
  player.healTime = Math.max(0, player.healTime - delta);
  if (player.healTime < 1e-6) {
    player.healTime = 0;
    player.kits--;
    player.hp = Math.min(100, player.hp + 45);
  }
}

module.exports = { island, radius, prepSeconds, kitSeconds, floorAt, move, fire, heal };

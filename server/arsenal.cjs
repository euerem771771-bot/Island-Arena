'use strict';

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
  if (player.assist > 0) {
    let best = 0.018 * player.assist;
    for (const candidate of opponents) {
      const dx = candidate.x - player.x;
      const dz = candidate.z - player.z;
      const distance = Math.hypot(dx, dz);
      if (distance < 1 || distance > range || Math.abs(player.y - candidate.y) > 1.2) continue;
      const bearing = Math.atan2(dx, dz);
      const error = Math.abs(Math.atan2(Math.sin(bearing - player.yaw), Math.cos(bearing - player.yaw)));
      if (error < best) {
        best = error;
        yaw = bearing;
      }
    }
  }
  const start = player.y + (player.crouch ? 0.88 : 1.31);
  const dx = Math.sin(yaw) * Math.cos(pitch);
  const dz = Math.cos(yaw) * Math.cos(pitch);
  const dy = Math.sin(pitch);
  for (let distance = 0.35; distance <= range; distance += 0.20) {
    const x = player.x + dx * distance;
    const z = player.z + dz * distance;
    const y = start + dy * distance;
    if (y < 0 || intersects(x, y, z, 0, room)) break;
    for (const target of opponents) {
      const height = target.crouch ? 1.20 : 1.84;
      const hitHeight = y - target.y;
      if (hitHeight <= 0.10 || hitHeight > height || Math.hypot(x - target.x, z - target.z) > 0.61) continue;
      const head = hitHeight > height - 0.30;
      const damage = Math.round(body * (head ? multiplier : 1));
      target.hp = Math.max(0, target.hp - damage);
      if (!target.hp) {
        player.score++;
        if (target.target) target.hp = 100;
      }
      player.lastHit = { id: ++room.hitSequence, target: target.id, damage, head };
      return;
    }
  }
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

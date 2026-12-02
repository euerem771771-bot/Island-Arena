'use strict';

const assert = require('node:assert/strict');
const { test } = require('node:test');
const { move, fire, heal } = require('./arsenal.cjs');

test('house entrance, opening, staircase and walkable second floor', () => {
  const room = { mode: 'solo' };
  const player = { x: -44, y: 0, z: 36, vy: 0 };
  for (let i = 0; i < 10; i++) move(room, player, player.x, player.z - 0.158, 0.05);
  assert.ok(player.z < 34.5);
  for (let i = 0; i < 26; i++) move(room, player, player.x + 0.15, player.z, 0.05);
  for (let i = 0; i < 44; i++) move(room, player, player.x, player.z - 0.15, 0.05);
  assert.ok(player.y > 3);
  for (let i = 0; i < 18; i++) move(room, player, player.x - 0.15, player.z, 0.05);
  assert.ok(player.x < -42 && player.y > 3);

  const fromWindow = { x: -47.2, y: 0, z: 36, weapon: 0, aimPitch: 0, ammo: 10 };
  const target = { id: 'inside', x: -47.2, y: 0, z: 33, hp: 100 };
  fire({ mode: 'solo', elapsed: 0, hitSequence: 0 }, fromWindow, [target], Math.PI);
  assert.equal(target.hp, 75);
});

test('head and torso have separate server-calculated damage', () => {
  const room = { mode: 'solo', elapsed: 1, hitSequence: 0 };
  const player = { x: 55, y: 0, z: 0, weapon: 0, aimPitch: 0, ammo: 10, score: 0 };
  const target = { id: 'other', x: 55, y: 0, z: 10, hp: 100 };
  fire(room, player, [target], 0);
  assert.deepEqual(player.lastHit, { id: 1, target: 'other', damage: 25, head: false, region: 'chest' });
  player.aimPitch = 0.037;
  fire(room, player, [target], 0);
  assert.deepEqual(player.lastHit, { id: 2, target: 'other', damage: 45, head: true, region: 'head' });
});

test('medkit completes after 1.7 seconds and movement cancels without consuming it', () => {
  const player = { hp: 40, kits: 2, healTime: 1.7, mx: 0.4, mz: 0 };
  heal(player, 0.05);
  assert.equal(player.healTime, 0);
  assert.equal(player.kits, 2);
  player.healTime = 1.7;
  player.mx = 0;
  for (let i = 0; i < 33; i++) heal(player, 0.05);
  assert.equal(player.hp, 40);
  heal(player, 0.05);
  assert.equal(player.hp, 85);
  assert.equal(player.kits, 1);
});

test('collision distinguishes limbs, pose, foliage gaps and solid cover', () => {
  const { hitPlayer } = require('./hitboxes.cjs');
  const actor = { x: 0, y: 0, z: 5, stance: 1, yaw: 0 };
  assert.equal(hitPlayer([0.13, 0.45, 0], [0, 0, 1], actor, 10).region, 'limb');
  assert.equal(hitPlayer([0.49, 1.13, 0], [0, 0, 1], actor, 10), null);
  assert.equal(hitPlayer([0, 1.65, 0], [0, 0, 1], { ...actor, stance: 0.7 }, 10), null);
  assert.equal(hitPlayer([0, 1.65, 0], [0, 0, 1], { ...actor, y: 0.50 }, 10).region, 'chest');
  const room = { mode: 'solo', elapsed: 1, hitSequence: 0 };
  const shooter = { x: 0, y: 0, z: -7, weapon: 0, aimPitch: 0, ammo: 10, score: 0 };
  const target = { ...actor, id: 'behind-station', z: 7, hp: 100 };
  fire(room, shooter, [target], 0);
  assert.equal(target.hp, 100);
  const nearer = { ...actor, id: 'nearest', z: -5, hp: 100 };
  fire(room, shooter, [target, nearer], 0);
  assert.equal(nearer.hp, 75);
});

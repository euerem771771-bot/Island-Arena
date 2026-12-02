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
  assert.deepEqual(player.lastHit, { id: 1, target: 'other', damage: 25, head: false });
  player.aimPitch = 0.037;
  fire(room, player, [target], 0);
  assert.deepEqual(player.lastHit, { id: 2, target: 'other', damage: 45, head: true });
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

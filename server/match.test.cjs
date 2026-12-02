'use strict';

const assert = require('node:assert/strict');
const { once } = require('node:events');
const { spawn } = require('node:child_process');
const { test } = require('node:test');
const { WebSocket } = require('ws');

test('private room, eight-player match, movement, loot, damage and rematch', { timeout: 75000 }, async t => {
  let url = process.env.ARENA_WS;
  if (!url) {
    const server = spawn(process.execPath, ['index.cjs'], { env: { ...process.env, PORT: '18168' } });
    t.after(() => server.kill());
    await once(server.stdout, 'data');
    url = 'ws://127.0.0.1:18168/play';
  }

  async function connect() {
    const socket = new WebSocket(url, { handshakeTimeout: 45000 });
    t.after(() => socket.terminate());
    const messages = [];
    socket.on('message', raw => {
      messages.push(JSON.parse(raw));
      if (messages.length > 300) messages.shift();
    });
    await once(socket, 'open');
    return {
      send: message => socket.send(JSON.stringify(message)),
      close: () => socket.close(),
      async wait(predicate) {
        const deadline = Date.now() + 5500;
        while (Date.now() < deadline) {
          const found = messages.findIndex(predicate);
          if (found >= 0) return messages.splice(0, found + 1)[found];
          await new Promise(resolve => setTimeout(resolve, 20));
        }
        assert.fail('Expected message did not arrive');
      }
    };
  }

  const clients = await Promise.all(Array.from({ length: 9 }, connect));
  const [host, guest] = clients;
  host.send({ type: 'create', name: 'Aurora' });
  const room = await host.wait(msg => msg.type === 'joined');
  assert.match(room.code, /^[0-9A-F]{8}$/);
  host.send({ type: 'start' });
  await host.wait(msg => msg.type === 'error');
  guest.send({ type: 'join', code: 'INVALIDO' });
  await guest.wait(msg => msg.type === 'error');
  let guestId;
  for (let i = 1; i < 8; i++) {
    clients[i].send({ type: 'join', code: room.code.toLowerCase(), name: 'Tripulante ' + i });
    const joined = await clients[i].wait(msg => msg.type === 'joined');
    if (i === 1) guestId = joined.id;
  }
  clients[8].send({ type: 'join', code: room.code });
  assert.equal((await clients[8].wait(msg => msg.type === 'error')).text, 'Sala cheia.');
  guest.send({ type: 'start' });
  await guest.wait(msg => msg.phase === 'lobby' && msg.players.length === 8);
  host.send({ type: 'start' });
  const initial = await guest.wait(msg => msg.phase === 'match');
  assert.equal(initial.players.length, 8);
  assert.equal(initial.loot.length, 16);
  const hostState = state => state.players.find(player => player.id === room.id);
  for (let step = 0; step < 7; step++) {
    host.send({ type: 'input', x: 0, z: -1, yaw: Math.PI, fire: false });
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  host.send({ type: 'input', x: 0, z: 0, yaw: Math.PI, fire: false });
  const moved = await guest.wait(msg => msg.phase === 'match' && hostState(msg).ammo === 46);
  assert.ok(hostState(moved).z < hostState(initial).z);
  assert.equal(moved.loot.length, 15);

  for (let i = 2; i < 8; i++) clients[i].close();
  const duel = await host.wait(msg => msg.phase === 'match' && msg.players.length === 2);
  const a = hostState(duel);
  const b = duel.players.find(player => player.id === guestId);
  const yaw = Math.atan2(b.x - a.x, b.z - a.z);
  for (let step = 0; step < 10; step++) {
    host.send({ type: 'input', x: 0, z: 0, yaw, fire: true });
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  const result = await guest.wait(msg => msg.phase === 'result');
  assert.equal(result.winner, 'Aurora');
  assert.equal(hostState(result).score, 1);
  assert.equal(result.players.find(player => player.id === guestId).hp, 0);
  host.send({ type: 'rematch' });
  await guest.wait(msg => msg.phase === 'lobby' && msg.players.length === 2);
  host.send({ type: 'leave' });
  await guest.wait(msg => msg.phase === 'lobby' && msg.host === guestId);
});

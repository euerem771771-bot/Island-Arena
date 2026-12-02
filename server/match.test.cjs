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
  guest.send({ type: 'leave' });
  await guest.wait(msg => msg.type === 'left');
  host.send({ type: 'create', mode: 'dupla', password: 'baia', outfit: 1, protocol: 2 });
  const protectedRoom = await host.wait(msg => msg.type === 'joined');
  guest.send({ type: 'join', code: protectedRoom.code, password: 'errada' });
  assert.equal((await guest.wait(msg => msg.type === 'error')).text, 'Senha incorreta.');
  guest.send({ type: 'join', code: protectedRoom.code, password: 'baia', protocol: 2 });
  const teammate = await guest.wait(msg => msg.type === 'joined');
  host.send({ type: 'start' });
  const duo = await host.wait(msg => msg.phase === 'match' && msg.mode === 'dupla');
  assert.notEqual(duo.players[0].team, duo.players[1].team);
  assert.equal(duo.players.find(player => player.id === protectedRoom.id).outfit, 1);
  host.send({ type: 'input', z: -1, sprint: true, jump: true });
  await host.wait(msg => msg.phase === 'match' && msg.players.some(p => p.id === protectedRoom.id && p.y > 0 && p.energy < 100));
  guest.close();
  await host.wait(msg => msg.phase === 'match' && msg.players.some(p => p.id === teammate.id && !p.connected));
  const returning = await connect();
  returning.send({ type: 'resume', token: teammate.token });
  assert.equal((await returning.wait(msg => msg.type === 'joined')).id, teammate.id);
  const resumed = await returning.wait(msg => msg.phase === 'match');
  assert.equal(resumed.code, protectedRoom.code);
  returning.send({ type: 'leave' });
  await returning.wait(msg => msg.type === 'left');
  returning.send({ type: 'training', protocol: 2 });
  const training = await returning.wait(msg => msg.phase === 'match' && msg.mode === 'training');
  assert.equal(training.players.filter(p => p.id.startsWith('target-')).length, 3);
  returning.send({ type: 'leave' });

  const queue = await Promise.all(Array.from({ length: 8 }, connect));
  for (const client of queue) client.send({ type: 'queue', mode: 'squad', protocol: 2 });
  const parties = await Promise.all(queue.map(client => client.wait(msg => msg.phase === 'match')));
  assert.ok(parties.every(msg => msg.code === parties[0].code && msg.publicQueue));
  const sizes = parties[0].players.reduce((counts, member) => {
    counts[member.team] = (counts[member.team] || 0) + 1;
    return counts;
  }, {});
  assert.deepEqual(Object.values(sizes), [4, 4]);

  const challenger = await connect();
  const rival = await connect();
  challenger.send({ type: 'create', mode: 'contra' });
  const challenge = await challenger.wait(msg => msg.type === 'joined');
  rival.send({ type: 'join', code: challenge.code });
  const opponent = await rival.wait(msg => msg.type === 'joined');
  challenger.send({ type: 'start' });
  for (let round = 1; round <= 3; round++) {
    await challenger.wait(msg => msg.phase === 'match' && msg.round === round && !msg.intermission);
    challenger.send({ type: 'input', x: -1 });
    await challenger.wait(msg => msg.phase === 'match' && msg.players.find(p => p.id === challenge.id).x < -11.3);
    for (let i = 0; i < 9; i++) {
      challenger.send({ type: 'input', z: -1 });
      await new Promise(resolve => setTimeout(resolve, 100));
    }
    challenger.send({ type: 'input' });
    const firingPosition = await challenger.wait(msg => msg.phase === 'match' && msg.players.find(p => p.id === challenge.id).z < 13.7);
    const shooter = firingPosition.players.find(p => p.id === challenge.id);
    const target = firingPosition.players.find(p => p.id === opponent.id);
    const heading = Math.atan2(target.x - shooter.x, target.z - shooter.z);
    for (let i = 0; i < 10; i++) {
      challenger.send({ type: 'input', yaw: heading, fire: true });
      await new Promise(resolve => setTimeout(resolve, 100));
    }
    const scored = await challenger.wait(msg => msg.roundScores?.[0] === round);
    if (round < 3) assert.equal(scored.intermission, true);
    else assert.equal(scored.winner, 'Equipe 1');
  }

  const alpha = await connect();
  const beta = await connect();
  alpha.send({ type: 'create', protocol: 3 });
  const expanded = await alpha.wait(msg => msg.type === 'joined');
  beta.send({ type: 'join', code: expanded.code, protocol: 2 });
  assert.equal((await beta.wait(msg => msg.type === 'error')).text, 'Use a mesma versão do anfitrião.');
  beta.send({ type: 'join', code: expanded.code, protocol: 3 });
  await beta.wait(msg => msg.type === 'joined');
  alpha.send({ type: 'start' });
  const countdown = await alpha.wait(msg => msg.phase === 'match' && msg.prep > 0);
  assert.equal(countdown.radius, 83);
  assert.ok(countdown.players.every(player => Math.abs(player.z) > 70));
  assert.ok(countdown.players[0].z * countdown.players[1].z < 0);
  alpha.send({ type: 'buy', weapon: 7 });
  const equipped = await alpha.wait(msg => msg.phase === 'match' && msg.players[0].weapon === 7);
  assert.equal(equipped.players[0].credits, 0);
  assert.equal(equipped.players[0].ammo, 5);

});

'use strict';

const { createServer } = require('node:http');
const { randomBytes } = require('node:crypto');
const { WebSocket, WebSocketServer } = require('ws');
const island = require('../arena/island.json');

const capacity = 8;
const tickMs = 50;
const rooms = new Map();
const server = createServer((request, response) => {
  response.writeHead(request.url === '/health' ? 200 : 404, { 'Content-Type': 'application/json' });
  response.end(JSON.stringify(request.url === '/health' ? { ok: true, protocol: 1 } : { ok: false }));
});
const sockets = new WebSocketServer({ server, path: '/play', maxPayload: 2048, perMessageDeflate: false });
const limit = (number, min, max) => Math.max(min, Math.min(max, number));
const number = (value) => Number.isFinite(value) ? value : 0;
const send = (socket, data) => {
  if (socket.readyState === WebSocket.OPEN && socket.bufferedAmount < 65536) {
    socket.send(JSON.stringify(data));
  }
};

function leave(player) {
  const room = player.room;
  if (!room) return;
  room.players.delete(player.id);
  player.room = null;
  if (room.players.size === 0) rooms.delete(room.code);
  else if (room.host === player.id) room.host = room.players.keys().next().value;
}

function join(player, room, name) {
  leave(player);
  player.room = room;
  player.name = typeof name === 'string' ? name.trim().slice(0, 20) || 'Explorador' : 'Explorador';
  room.players.set(player.id, player);
  send(player.socket, { type: 'joined', id: player.id, code: room.code });
}

function start(room) {
  let index = 0;
  for (const player of room.players.values()) {
    const [x, z] = island.spawns[index++];
    Object.assign(player, {
      x, z, yaw: Math.atan2(-x, -z), hp: 100, ammo: 28, score: 0,
      mx: 0, mz: 0, fire: false, lastInput: 0, nextShot: 0, moving: false
    });
  }
  room.loot = island.loot.map(([x, z], id) => ({ id, x, z, kind: id % 2 ? 'heal' : 'ammo' }));
  room.elapsed = 0;
  room.radius = 47;
  room.phase = 'match';
}

function blocked(x, z) {
  return Math.hypot(x, z) > 49 || island.cover.some(([cx, cz, w, , d]) =>
    Math.abs(x - cx) < w / 2 + 0.4 && Math.abs(z - cz) < d / 2 + 0.4);
}

function shot(room, player) {
  if (!player.fire || player.ammo <= 0 || room.elapsed < player.nextShot) return;
  player.nextShot = room.elapsed + 0.24;
  player.ammo--;
  const dx = Math.sin(player.yaw);
  const dz = Math.cos(player.yaw);
  const opponents = [...room.players.values()].filter(other => other !== player && other.hp > 0);
  for (let distance = 0.5; distance <= 33; distance += 0.25) {
    const x = player.x + dx * distance;
    const z = player.z + dz * distance;
    if (blocked(x, z)) break;
    const hit = opponents.find(other => Math.hypot(x - other.x, z - other.z) < 0.85);
    if (!hit) continue;
    hit.hp = Math.max(0, hit.hp - 25);
    if (!hit.hp) player.score++;
    break;
  }
}

function advance(room, now) {
  const delta = tickMs / 1000;
  room.elapsed += delta;
  room.radius = Math.max(3, 47 - Math.max(0, room.elapsed - 15) * 0.48);
  for (const player of room.players.values()) {
    if (!player.hp) continue;
    if (now - player.lastInput > 500) Object.assign(player, { mx: 0, mz: 0, fire: false });
    const x = player.x + player.mx * 7.4 * delta;
    const z = player.z + player.mz * 7.4 * delta;
    const previousX = player.x;
    const previousZ = player.z;
    if (!blocked(x, player.z)) player.x = x;
    if (!blocked(player.x, z)) player.z = z;
    player.moving = player.x !== previousX || player.z !== previousZ;
    if (Math.hypot(player.x, player.z) > room.radius) player.hp = Math.max(0, player.hp - delta * 10);
    if (!player.hp) continue;
    room.loot = room.loot.filter(item => {
      if (Math.hypot(item.x - player.x, item.z - player.z) > 1.25) return true;
      if (item.kind === 'heal') {
        if (player.hp >= 100) return true;
        player.hp = Math.min(100, player.hp + 35);
      } else {
        if (player.ammo >= 60) return true;
        player.ammo = Math.min(60, player.ammo + 18);
      }
      return false;
    });
  }
  for (const player of room.players.values()) {
    if (player.hp) shot(room, player);
  }
  const alive = [...room.players.values()].filter(player => player.hp > 0);
  if (alive.length <= 1 || room.elapsed >= 150) {
    room.phase = 'result';
    const leader = alive.sort((a, b) => b.hp - a.hp || b.score - a.score)[0];
    room.winner = leader?.name ?? '';
  }
}

sockets.on('connection', socket => {
  if (sockets.clients.size > 512) {
    socket.close(1013, 'Servidor cheio');
    return;
  }
  const player = { id: randomBytes(6).toString('hex'), socket, room: null };
  let messageCount = 0;
  let rateWindow = Date.now();
  socket.alive = true;
  socket.on('pong', () => { socket.alive = true; });
  socket.on('error', () => socket.terminate());
  socket.on('close', () => leave(player));

  socket.on('message', raw => {
    const now = Date.now();
    if (now - rateWindow >= 1000) {
      rateWindow = now;
      messageCount = 0;
    }
    if (++messageCount > 80) return socket.close(1008);
    let message;
    try { message = JSON.parse(raw); } catch { return; }
    if (!message || typeof message !== 'object') return;
    const room = player.room;
    const error = (text) => send(socket, { type: 'error', text });

    switch (message.type) {
      case 'create': {
        if (room) return error('Saia da sala atual primeiro.');
        let code;
        do { code = randomBytes(4).toString('hex').toUpperCase(); } while (rooms.has(code));
        const created = { code, phase: 'lobby', host: player.id, players: new Map(), winner: '' };
        rooms.set(code, created);
        join(player, created, message.name);
        break;
      }
      case 'join': {
        if (room) return error('Saia da sala atual primeiro.');
        const target = typeof message.code === 'string' && rooms.get(message.code.trim().toUpperCase());
        if (!target) return error('Código de sala inválido.');
        if (target.phase !== 'lobby') return error('A partida já começou.');
        if (target.players.size >= capacity) return error('Sala cheia.');
        join(player, target, message.name);
        break;
      }
      case 'leave':
        leave(player);
        send(socket, { type: 'left' });
        break;
      case 'start':
        if (!room || room.host !== player.id || room.phase !== 'lobby') return;
        if (room.players.size < 2) return error('Convide pelo menos mais um jogador.');
        start(room);
        break;
      case 'rematch':
        if (!room || room.host !== player.id || room.phase !== 'result') return;
        room.phase = 'lobby';
        room.winner = '';
        break;
      case 'input': {
        if (!room || room.phase !== 'match' || !player.hp) return;
        const mx = number(message.x);
        const mz = number(message.z);
        const magnitude = Math.max(1, Math.hypot(mx, mz));
        player.mx = limit(mx / magnitude, -1, 1);
        player.mz = limit(mz / magnitude, -1, 1);
        player.yaw = limit(number(message.yaw), -Math.PI, Math.PI);
        player.fire = message.fire === true;
        player.lastInput = now;
        break;
      }
    }
  });
});

setInterval(() => {
  const now = Date.now();
  for (const room of rooms.values()) {
    if (room.phase === 'match') advance(room, now);
    const playing = room.phase !== 'lobby';
    const snapshot = {
      type: 'state', code: room.code, host: room.host, phase: room.phase,
      players: [...room.players.values()].map(player => ({
        id: player.id, name: player.name,
        ...(playing ? { x: player.x, z: player.z, yaw: player.yaw,
          hp: Math.ceil(player.hp), ammo: player.ammo, score: player.score,
          moving: player.hp > 0 && player.moving, shot: player.nextShot } : {})
      })),
      ...(playing ? { radius: room.radius, elapsed: room.elapsed, loot: room.loot, winner: room.winner } : {})
    };
    for (const player of room.players.values()) send(player.socket, snapshot);
  }
}, tickMs);

setInterval(() => {
  for (const socket of sockets.clients) {
    if (!socket.alive) socket.terminate();
    else {
      socket.alive = false;
      socket.ping();
    }
  }
}, 25000).unref();

server.listen(Number(process.env.PORT || 8080), '0.0.0.0', () => {
  console.log('Island Arena: HTTP e WebSocket prontos.');
});

'use strict';

const { createServer } = require('node:http');
const { randomBytes } = require('node:crypto');
const { WebSocket, WebSocketServer } = require('ws');
const Arsenal = require('./arsenal.cjs');
const { island } = Arsenal;

const capacity = 8;
const tickMs = 50;
const rooms = new Map();
const resumable = new Map();
const modes = Object.freeze({ solo: 1, dupla: 2, squad: 4, contra: 4 });
const reconnectMs = 30000;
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
  resumable.delete(player.token);
  room.players.delete(player.id);
  player.room = null;
  if (room.mode === 'training' || room.players.size === 0) rooms.delete(room.code);
  else if (room.host === player.id) room.host = room.players.keys().next().value;
}

function acknowledge(player) {
  send(player.socket, { type: 'joined', id: player.id, code: player.room.code, token: player.token });
}

function createRoom(mode, password = '', publicQueue = false, modern = false) {
  let code;
  do { code = randomBytes(4).toString('hex').toUpperCase(); } while (rooms.has(code));
  const room = { code, mode, password, publicQueue, modern, hitSequence: 0, phase: 'lobby', host: '', players: new Map(), winner: '' };
  rooms.set(code, room);
  return room;
}

function join(player, room, message) {
  const name = message.name;
  leave(player);
  player.room = room;
  player.name = typeof name === 'string' ? name.trim().slice(0, 20) || 'Explorador' : 'Explorador';
  player.outfit = Math.floor(limit(number(message.outfit), 0, 2));
  room.players.set(player.id, player);
  if (!room.host) room.host = player.id;
  if (message.protocol === 2 || message.protocol === 3) {
    player.token = randomBytes(24).toString('hex');
    resumable.set(player.token, player);
  }
  acknowledge(player);
}

function start(room) {
  room.round = 1;
  room.roundScores = [0, 0];
  prepareRound(room);
}

function prepareRound(room) {
  room.nextRound = 0;
  room.roundWinner = -1;
  let index = 0;
  const teamSize = modes[room.mode] || 1;
  const players = [...room.players.values()];
  const teamCount = Math.max(2, Math.ceil(players.length / teamSize));
  const slots = new Map();
  for (const player of players) {
    const team = room.round > 1 ? player.team : index % teamCount;
    const slot = slots.get(team) || 0;
    slots.set(team, slot + 1);
    let [x, z] = island.spawns[index++];
    if (room.mode === 'contra') {
      x = -8 + slot * 5;
      z = team === 0 ? 19 : -19;
    } else if (teamSize > 1) {
      [x, z] = island.spawns[Math.floor(team * capacity / teamCount)];
      const length = Math.hypot(x, z);
      const tangent = (slot - (teamSize - 1) / 2) * 2;
      [x, z] = [x * 1.07 - z / length * tangent, z * 1.07 + x / length * tangent];
    }
    if (room.modern && room.mode !== 'contra' && room.mode !== 'training') {
      const angle = team * Math.PI * 2 / (teamSize === 1 ? players.length : teamCount) + slot * 0.048;
      [x, z] = [Math.sin(angle) * 72, Math.cos(angle) * 72];
    }
    Object.assign(player, {
      weapon: 0, credits: 450, kits: 2, healTime: 0, aimPitch: 0, stance: 1, gait: 0, legAngle: 0, lastHit: null,
      x, z, team, y: 0, vy: 0, jump: false, crouch: false, sprint: false, assist: 0, energy: 100, yaw: Math.atan2(-x, -z), hp: 100, ammo: 28, score: 0,
      mx: 0, mz: 0, fire: false, lastInput: 0, nextShot: 0, moving: false
    });
  }
  room.loot = island.loot.map(([x, z], id) => ({ id, x, z, kind: id % 2 ? 'heal' : 'ammo' }));
  room.elapsed = 0;
  room.prep = room.modern && room.mode !== 'training' ? Arsenal.prepSeconds : 0;
  if (room.modern && room.mode !== 'contra') {
    island.kits.forEach(([x, z], index) => room.loot.push({ id: 100 + index, x, z, kind: 'heal' }));
  }
  room.radius = room.mode === 'contra' ? 36 : room.modern ? Arsenal.radius : 47;
  if (room.mode === 'contra') room.loot = [];
  if (room.mode === 'training') {
    for (const [i, [x, z]] of [[-4, 21], [5, 18], [9, 28]].entries()) {
      const target = { id: 'target-' + i, name: 'Alvo ' + (i + 1), x, z, y: 0, team: -1,
        hp: 100, yaw: 0, ammo: 0, score: 0, energy: 0, nextShot: 0, target: true };
      room.players.set(target.id, target);
    }
  }
  room.phase = 'match';
}

function blocked(x, z) {
  return Math.hypot(x, z) > 49 || island.cover.some(([cx, cz, w, , d]) =>
    Math.abs(x - cx) < w / 2 + 0.4 && Math.abs(z - cz) < d / 2 + 0.4);
}

function shot(room, player) {
  if (!player.fire || player.ammo <= 0 || room.elapsed < player.nextShot) return;
  const opponents = [...room.players.values()].filter(other => other.team !== player.team && other.hp > 0);
  if (room.modern) {
    Arsenal.fire(room, player, opponents, player.yaw);
    return;
  }
  player.nextShot = room.elapsed + 0.24;
  if (room.mode !== 'training') player.ammo--;
  let aim = player.yaw;
  let bestDifference = 0.09 * player.assist;
  for (const other of opponents) {
    const range = Math.hypot(other.x - player.x, other.z - player.z);
    if (range < 0.5 || range > 33 || Math.abs(other.y - player.y) >= 1.2) continue;
    const bearing = Math.atan2(other.x - player.x, other.z - player.z);
    const difference = Math.abs(Math.atan2(Math.sin(bearing - player.yaw), Math.cos(bearing - player.yaw)));
    if (difference >= bestDifference) continue;
    let clear = true;
    for (let distance = 0.5; distance < range; distance += 0.25) {
      if (blocked(player.x + Math.sin(bearing) * distance, player.z + Math.cos(bearing) * distance)) {
        clear = false;
        break;
      }
    }
    if (clear) {
      bestDifference = difference;
      aim = bearing;
    }
  }
  const dx = Math.sin(aim);
  const dz = Math.cos(aim);
  for (let distance = 0.5; distance <= 33; distance += 0.25) {
    const x = player.x + dx * distance;
    const z = player.z + dz * distance;
    if (blocked(x, z)) break;
    const hit = opponents.find(other => Math.hypot(x - other.x, z - other.z) < 0.85 && Math.abs(other.y - player.y) < 1.2);
    if (!hit) continue;
    hit.hp = Math.max(0, hit.hp - 25);
    if (!hit.hp) {
      player.score++;
      if (hit.target) hit.hp = 100;
    }
    break;
  }
}

function advance(room, now) {
  if (room.nextRound) {
    if (now >= room.nextRound) {
      room.round++;
      prepareRound(room);
    }
    return;
  }
  const delta = tickMs / 1000;
  if (room.prep > 0) {
    room.prep = Math.max(0, room.prep - delta);
    if (room.prep > 0) return;
  }
  room.elapsed += delta;
  const initialRadius = room.mode === 'contra' ? 36 : room.modern ? Arsenal.radius : 47;
  const shrink = room.mode === 'contra' ? 1.15 : room.modern ? 0.70 : 0.48;
  room.radius = room.mode === 'training' ? initialRadius : Math.max(3, initialRadius - Math.max(0, room.elapsed - 15) * shrink);
  for (const player of room.players.values()) {
    if (player.target) {
      if (player.id === 'target-1') {
        player.x = 5 + Math.sin(room.elapsed * 1.5) * 2.3;
        player.moving = true;
        player.legAngle = Math.sin(room.elapsed * 12) * 0.56;
        player.yaw = Math.cos(room.elapsed * 1.5) > 0 ? Math.PI / 2 : -Math.PI / 2;
      } else if (player.id === 'target-2') {
        player.y = Math.max(0, Math.sin(room.elapsed * 2) * 0.8);
        player.stance = 0.85 + 0.15 * Math.sin(room.elapsed * 2);
      }
      continue;
    }
    if (!player.hp) continue;
    if (now - player.lastInput > 500) Object.assign(player, { mx: 0, mz: 0, fire: false, jump: false, sprint: false });
    const running = player.sprint && !player.crouch && player.energy > 0 && Math.hypot(player.mx, player.mz) > 0;
    const speed = player.crouch ? 4 : running ? 10 : 7.4;
    player.running = running;
    player.energy = limit(player.energy + (running ? -22 : 13) * delta, 0, 100);
    Arsenal.heal(player, delta);
    const x = player.x + player.mx * speed * delta;
    const z = player.z + player.mz * speed * delta;
    const previousX = player.x;
    const previousZ = player.z;
    if (room.modern) Arsenal.move(room, player, x, z, delta);
    else {
      if (player.jump && player.y === 0 && !player.crouch) player.vy = 6;
      player.y = Math.max(0, player.y + player.vy * delta);
      player.vy = player.y > 0 ? player.vy - 22 * delta : 0;
      if (!blocked(x, player.z)) player.x = x;
      if (!blocked(player.x, z)) player.z = z;
    }
    player.jump = false;
    player.moving = player.x !== previousX || player.z !== previousZ;
    player.stance += ((player.crouch ? 0.70 : 1) - player.stance) * (1 - Math.exp(-12 * delta));
    if (player.moving) player.gait += (running ? 20 : 12) * delta;
    const swing = player.moving ? Math.sin(player.gait) * 0.56 : 0;
    player.legAngle += (swing - player.legAngle) * (1 - Math.exp(-14 * delta));
    if (Math.hypot(player.x, player.z) > room.radius) player.hp = Math.max(0, player.hp - delta * 10);
    if (!player.hp) continue;
    room.loot = room.loot.filter(item => {
      if (Math.hypot(item.x - player.x, item.z - player.z) > 1.25) return true;
      if (player.y > 1.2) return true;
      if (item.kind === 'heal' && room.modern) {
        if (player.kits >= 4) return true;
        player.kits++;
      } else if (item.kind === 'heal') {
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
    if (player.hp && !player.target && !player.healTime) shot(room, player);
  }
  const alive = [...room.players.values()].filter(player => player.hp > 0);
  if (room.mode === 'training') return;
  if (room.mode === 'contra') {
    const teams = new Set(alive.map(player => player.team));
    if (teams.size > 1 && room.elapsed < 55) return;
    const health = [0, 0];
    for (const player of alive) health[player.team] += player.hp;
    room.roundWinner = health[0] === health[1] ? -1 : Number(health[1] > health[0]);
    if (room.roundWinner >= 0) room.roundScores[room.roundWinner]++;
    if (room.roundScores.includes(3) || room.round >= 7 || new Set([...room.players.values()].map(player => player.team)).size < 2) {
      room.phase = 'result';
      room.winner = room.roundScores[0] === room.roundScores[1] ? '' : 'Equipe ' + (room.roundScores[1] > room.roundScores[0] ? 2 : 1);
    } else {
      room.nextRound = now + 3000;
    }
    return;
  }
  if (new Set(alive.map(player => player.team)).size <= 1 || room.elapsed >= 150) {
    room.phase = 'result';
    const leader = alive.sort((a, b) => b.hp - a.hp || b.score - a.score)[0];
    room.winner = leader && room.mode !== 'solo' ? 'Equipe ' + (leader.team + 1) : leader?.name ?? '';
  }
}

sockets.on('connection', socket => {
  if (sockets.clients.size > 512) {
    socket.close(1013, 'Servidor cheio');
    return;
  }
  let player = { id: randomBytes(6).toString('hex'), socket, room: null };
  let messageCount = 0;
  let rateWindow = Date.now();
  socket.alive = true;
  socket.on('pong', () => { socket.alive = true; });
  socket.on('error', () => socket.terminate());
  socket.on('close', () => {
    if (player.socket !== socket) return;
    if (!player.token || !player.room || player.room.mode === 'training' || player.room.publicQueue && player.room.phase === 'lobby') {
      leave(player);
    } else {
      player.disconnectedUntil = Date.now() + reconnectMs;
      Object.assign(player, { mx: 0, mz: 0, fire: false, jump: false, sprint: false });
    }
  });

  socket.on('message', raw => {
    if (player.socket !== socket) return;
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
      case 'resume': {
        if (room) return;
        const saved = resumable.get(message.token);
        if (!saved || saved.disconnectedUntil && saved.disconnectedUntil <= now) return error('A reconexão expirou.');
        const previousSocket = saved.socket;
        player = saved;
        player.socket = socket;
        previousSocket.terminate();
        player.disconnectedUntil = 0;
        acknowledge(player);
        break;
      }
      case 'training':
      case 'queue':
      case 'create': {
        if (room) return error('Saia da sala atual primeiro.');
        const mode = message.type === 'training' ? 'training' : typeof message.mode === 'string' && Object.hasOwn(modes, message.mode) ? message.mode : 'solo';
        const publicQueue = message.type === 'queue';
        const modern = message.protocol === 3;
        const waiting = publicQueue && [...rooms.values()].find(candidate =>
          candidate.publicQueue && candidate.modern === modern && candidate.phase === 'lobby' && candidate.mode === mode && candidate.players.size < capacity);
        const password = typeof message.password === 'string' ? message.password.slice(0, 32) : '';
        const created = waiting || createRoom(mode, publicQueue ? '' : password, publicQueue, modern);
        join(player, created, message);
        if (mode === 'training' || publicQueue && created.players.size === capacity) start(created);
        break;
      }
      case 'join': {
        if (room) return error('Saia da sala atual primeiro.');
        const target = typeof message.code === 'string' && rooms.get(message.code.trim().toUpperCase());
        if (!target || target.publicQueue || target.mode === 'training') return error('Código de sala inválido.');
        if (target.modern !== (message.protocol === 3)) return error('Use a mesma versão do anfitrião.');
        if (target.password && target.password !== message.password) return error('Senha incorreta.');
        if (target.phase !== 'lobby') return error('A partida já começou.');
        if (target.players.size >= capacity) return error('Sala cheia.');
        join(player, target, message);
        break;
      }
      case 'leave':
        leave(player);
        send(socket, { type: 'left' });
        break;
      case 'start':
        if (!room || room.host !== player.id || room.publicQueue || room.phase !== 'lobby') return;
        if ([...room.players.values()].filter(member => !member.disconnectedUntil).length < 2) return error('Convide pelo menos mais um jogador.');
        start(room);
        break;
      case 'rematch':
        if (!room || room.host !== player.id || room.publicQueue || room.phase !== 'result') return;
        room.phase = 'lobby';
        room.winner = '';
        break;
      case 'buy': {
        const weapon = message.weapon;
        if (!room?.modern || room.phase !== 'match' || !player.hp || !Number.isInteger(weapon) || !island.arsenal[weapon]) return;
        if (!room.prep && room.mode !== 'training') return;
        const item = island.arsenal[weapon];
        if (item[1] > 450) return;
        player.weapon = weapon;
        player.credits = 450 - item[1];
        player.ammo = item[5];
        break;
      }
      case 'heal':
        if (room?.modern && room.phase === 'match' && !room.prep && !room.nextRound &&
            player.hp > 0 && player.hp < 100 && player.kits > 0 && !player.healTime) {
          player.healTime = Arsenal.kitSeconds;
        }
        break;
      case 'input': {
        if (!room || room.phase !== 'match' || room.nextRound || room.prep || !player.hp) return;
        const mx = number(message.x);
        const mz = number(message.z);
        const magnitude = Math.max(1, Math.hypot(mx, mz));
        player.mx = limit(mx / magnitude, -1, 1);
        player.mz = limit(mz / magnitude, -1, 1);
        player.yaw = limit(number(message.yaw), -Math.PI, Math.PI);
        player.aimPitch = limit(number(message.pitch), -0.8, 0.85);
        player.fire = message.fire === true;
        player.jump ||= message.jump === true;
        player.crouch = message.crouch === true;
        player.sprint = message.sprint === true;
        player.assist = limit(number(message.assist), 0, 1);
        player.lastInput = now;
        break;
      }
    }
  });
});

setInterval(() => {
  const now = Date.now();
  for (const room of rooms.values()) {
    for (const player of room.players.values()) {
      if (player.disconnectedUntil && player.disconnectedUntil <= now) leave(player);
    }
    if (!rooms.has(room.code)) continue;
    if (room.phase === 'match') advance(room, now);
    const playing = room.phase !== 'lobby';
    const snapshot = {
      type: 'state', code: room.code, host: room.host, phase: room.phase, mode: room.mode, publicQueue: room.publicQueue,
      players: [...room.players.values()].map(player => ({
        id: player.id, name: player.name, outfit: player.outfit, connected: !player.disconnectedUntil,
        ...(playing ? { x: player.x, y: player.y, z: player.z, team: player.team, energy: Math.floor(player.energy),
          sprint: !!player.running, crouch: !!player.crouch, stance: player.stance ?? 1, legAngle: player.legAngle ?? 0, yaw: player.yaw,
          hp: Math.ceil(player.hp), ammo: player.ammo, score: player.score, weapon: player.weapon, credits: player.credits, kits: player.kits, healTime: player.healTime,
          moving: player.hp > 0 && !!player.moving, shot: player.nextShot } : {})
      })),
      ...(playing ? { radius: room.radius, prep: room.prep, round: room.round, roundScores: room.roundScores, roundWinner: room.roundWinner, intermission: !!room.nextRound, elapsed: room.elapsed, loot: room.loot, winner: room.winner } : {})
    };
    for (const player of room.players.values()) {
      if (player.socket && !player.disconnectedUntil) send(player.socket, player.lastHit && playing ? { ...snapshot, hit: player.lastHit } : snapshot);
    }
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

import fs from 'node:fs';
import path from 'node:path';

const argv = Object.fromEntries(process.argv.slice(2).map((a) => {
  const i = a.indexOf('=');
  return i > 0 ? [a.slice(2, i), a.slice(i + 1)] : [a.replace(/^--/, ''), '1'];
}));
const BASE = argv.base || 'http://127.0.0.1:8791';
const WS_URL = argv.ws || 'ws://127.0.0.1:8791/ws';
const USERS = Number(argv.users || 1000);
const RUN = argv.run || ('stress' + Date.now());
const OUT = argv.out || path.resolve('Temp/stress/node_result.json');
const CHAT_SETTLE_MS = Number(argv.chatSettleMs || 12000);
const DB_CONCURRENCY = Number(argv.concurrency || 50);

async function runPool(items, concurrency, fn) {
  let next = 0;
  const workers = Array.from({ length: Math.min(concurrency, items.length) }, async () => {
    while (true) {
      const idx = next++;
      if (idx >= items.length) return;
      await fn(items[idx], idx);
    }
  });
  await Promise.all(workers);
}

const summary = {
  run: RUN, users: USERS, base: BASE,
  phases: { login: null, seed: null, purchaseWrite: null, chat: null },
};

function pct(arr, p) {
  if (!arr.length) return 0;
  const s = [...arr].sort((a, b) => a - b);
  return s[Math.min(s.length - 1, Math.floor(s.length * p))];
}
function seedSave(i) {
  const uidName = `st_${RUN}_${i}`;
  return {
    version: 5,
    profile: {
      name: uidName, level: 1, exp: 0, openid: '',
      currencies: { gold: 120, shard: 30, energy: 99, energyMax: 99, enchantDust: 6, feather: 100 },
    },
    inventory: [], board: [], cube: [],
    meta: {
      team: ['剑客', '蚌精', '狐灵'],
      heroes: { '剑客': { level: 1, exp: 0 }, '蚌精': { level: 1, exp: 0 }, '狐灵': { level: 1, exp: 0 } },
      equipment: {}, heartMethods: {}, artifacts: [], talents: [], unlockedSkills: [],
      equipped: {}, activeArtifact: '', activeTalents: [], heartProgress: {}, craftLearned: [],
      characters: [{ id: '剑客_1', hero: '剑客', order: 1 }],
      currentCharacter: '剑客_1',
      sharedCurrencies: { gold: 120, feather: 100 },
    },
    flags: { starterGranted: true },
    settings: { music: true, sfx: true, musicVolume: 0.5, sfxVolume: 0.5, battleSpeed: 1, autoBattle: true, skillConfirm: true, moveMode: 'click' },
    statistics: { merges: 0, battles: 0, wins: 0, scans: 0 },
  };
}
async function req(method, urlPath, { token, body } = {}) {
  const headers = {};
  if (token) headers.authorization = `Bearer ${token}`;
  if (body !== undefined) headers['content-type'] = 'application/json';
  const res = await fetch(BASE + urlPath, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  let json = null;
  try { json = await res.json(); } catch {}
  return { status: res.status, json };
}

async function main() {
  const started = Date.now();
  // 1) 并发登录建号
  const loginLat = [];
  let loginErrors = 0;
  const logins = new Array(USERS);
  await runPool(Array.from({ length: USERS }, (_, i) => i), DB_CONCURRENCY, async (i) => {
    const t0 = Date.now();
    try {
      const r = await req('POST', '/login', { body: { code: `mock:${RUN}-${i}`, clientVersion: '0.1.0' } });
      loginLat.push(Date.now() - t0);
      if (r.status !== 200 || !r.json?.ok) { loginErrors += 1; return; }
      logins[i] = { uid: r.json.uid, token: r.json.token };
    } catch { loginErrors += 1; }
  });
  const loginOk = logins.filter(Boolean).length;
  const loginMs = Date.now() - started;
  summary.phases.login = { ok: loginOk, errors: loginErrors, elapsedMs: loginMs, p50: pct(loginLat, 0.5), p95: pct(loginLat, 0.95), p99: pct(loginLat, 0.99) };
  console.log(JSON.stringify({ phase: 'login', ...summary.phases.login }));
  if (loginErrors || loginOk !== USERS) throw new Error('login phase failed');

  // 2) 并发写入种子存档（100 羽毛）
  const seedLat = [];
  let seedErrors = 0;
  const saves = new Array(USERS);
  const tSeed = Date.now();
  await runPool(logins.map((u, i) => ({ u, i })), DB_CONCURRENCY, async ({ u, i }) => {
    const t0 = Date.now();
    try {
      const r = await req('PUT', '/save', {
        token: u.token,
        body: { schemaVersion: 1, saveRev: 0, requestId: `seed_${RUN}_${i}`, data: seedSave(i) },
      });
      seedLat.push(Date.now() - t0);
      if (r.status !== 200 || !r.json?.ok) { seedErrors += 1; return; }
      saves[i] = { rev: r.json.saveRev };
    } catch { seedErrors += 1; }
  });
  const seedOk = saves.filter(Boolean).length;
  summary.phases.seed = { ok: seedOk, errors: seedErrors, elapsedMs: Date.now() - tSeed, p50: pct(seedLat, 0.5), p95: pct(seedLat, 0.95), p99: pct(seedLat, 0.99) };
  console.log(JSON.stringify({ phase: 'seed', ...summary.phases.seed }));
  if (seedErrors || seedOk !== USERS) throw new Error('seed phase failed');

  // 3) 并发模拟购买写入：100 -> 97 羽毛，并加同一物品到 board（真实客户端逻辑另由 Godot 机器人跑）
  const buyLat = [];
  let buyErrors = 0;
  let buyOk = 0;
  const tBuy = Date.now();
  await runPool(logins.map((u, i) => ({ u, i })), DB_CONCURRENCY, async ({ u, i }) => {
    const t0 = Date.now();
    try {
      const data = seedSave(i);
      data.profile.currencies.feather = 97;
      data.meta.sharedCurrencies.feather = 97;
      data.board = [{ defId: '玄铁甲粗胚', qty: 1, slot: 0, uid: `stItem_${RUN}_${i}` }];
      const r = await req('PUT', '/save', {
        token: u.token,
        body: { schemaVersion: 1, saveRev: saves[i].rev, requestId: `buy_${RUN}_${i}`, data },
      });
      buyLat.push(Date.now() - t0);
      if (r.status !== 200 || !r.json?.ok) { buyErrors += 1; return; }
      saves[i].rev = r.json.saveRev;
      buyOk += 1;
    } catch { buyErrors += 1; }
  });
  summary.phases.purchaseWrite = { ok: buyOk, errors: buyErrors, elapsedMs: Date.now() - tBuy, p50: pct(buyLat, 0.5), p95: pct(buyLat, 0.95), p99: pct(buyLat, 0.99) };
  console.log(JSON.stringify({ phase: 'purchaseWrite', ...summary.phases.purchaseWrite }));
  if (buyErrors || buyOk !== USERS) throw new Error('purchase write phase failed');

  // 4) 并发读回校验（每账号应 97 羽毛且带同一物品）
  let readBad = 0;
  await runPool(logins.map((u, i) => ({ u, i })), DB_CONCURRENCY, async ({ u, i }) => {
    try {
      const r = await req('GET', '/save', { token: u.token });
      if (r.status !== 200 || !r.json?.ok) { readBad += 1; return; }
      const f = r.json.data?.profile?.currencies?.feather;
      const hasItem = Array.isArray(r.json.data?.board) && r.json.data.board.some((s) => s?.defId === '玄铁甲粗胚');
      if (f !== 97 || !hasItem) readBad += 1;
    } catch { readBad += 1; }
  });
  summary.phases.readBack = { bad: readBad, ok: USERS - readBad };
  console.log(JSON.stringify({ phase: 'readBack', ...summary.phases.readBack }));

  // 5) 1000 用户同时连 WS、自动进线、各发一条消息
  const chat = { connected: 0, subscribed: 0, ackOk: 0, ackFail: 0, wsErrors: 0, closeCodes: {}, sendErrorSamples: [], lineCounts: {}, perClientReceived: 0, expectedDeliveries: 0, deliveredPairs: 0, missingDeliveries: 0, elapsedMs: 0 };
  const clients = new Array(USERS);
  const tChat = Date.now();
  function connectOne(i, u) {
    return new Promise((resolve) => {
      let settled = false;
      const finish = (value) => { if (!settled) { settled = true; resolve(value); } };
      const cli = { i, text: `st-${RUN}-${i}-正常发言`, channelId: 0, received: new Set(), ackOk: false, closed: false };
      clients[i] = cli;
      let ws;
      try { ws = new WebSocket(WS_URL); } catch (e) { chat.wsErrors += 1; finish(cli); return; }
      cli.ws = ws;
      let seq = 0;
      const send = (type, payload = {}, reqId = '') => {
        seq += 1;
        try { ws.send(JSON.stringify({ v: 1, type, seq, reqId, payload })); } catch { chat.wsErrors += 1; }
      };
      ws.addEventListener('open', () => {
        chat.connected += 1;
        send('auth', { token: u.token }, `auth_${i}`);
      });
      ws.addEventListener('message', (ev) => {
        let m = null;
        try { m = JSON.parse(typeof ev.data === 'string' ? ev.data : String(ev.data)); } catch { return; }
        const p = m?.payload || {};
        if (m?.type === 'ws.welcome') {
          send('subscribe', { channel: 'auto' }, `sub_${i}`);
        } else if (m?.type === 'chat.subscribed') {
          if (p.ok) {
            chat.subscribed += 1;
            cli.channelId = Number(p.channelId || 0);
            chat.lineCounts[String(cli.channelId)] = (chat.lineCounts[String(cli.channelId)] || 0) + 1;
            send('chat.send', { text: cli.text, nickname: '' }, `say_${i}`);
          } else {
            chat.wsErrors += 1;
            finish(cli);
          }
        } else if (m?.type === 'chat.sendAck' && m.reqId === `say_${i}`) {
          if (p.ok) { chat.ackOk += 1; cli.ackOk = true; } else {
            chat.ackFail += 1;
            if (chat.sendErrorSamples.length < 10) chat.sendErrorSamples.push({ i, error: p.error || 'unknown' });
          }
          finish(cli);
        } else if (m?.type === 'chat.batch' && Array.isArray(p.messages)) {
          for (const msg of p.messages) {
            const text = String(msg?.text ?? '');
            if (text) cli.received.add(text);
          }
        }
      });
      ws.addEventListener('close', (ev) => { cli.closed = true; const k = `${ev.code}:${ev.reason || ''}`; chat.closeCodes[k] = (chat.closeCodes[k] || 0) + 1; if (!cli.ackOk) finish(cli); });
      ws.addEventListener('error', () => { chat.wsErrors += 1; finish(cli); });
      setTimeout(() => finish(cli), 20000);
    });
  }
  await Promise.all(logins.map((u, i) => connectOne(i, u)));
  // 等批次广播充分送达
  const deadline = Date.now() + CHAT_SETTLE_MS;
  let complete = false;
  while (Date.now() < deadline) {
    await new Promise((res) => setTimeout(res, 250));
    // 粗略判断：若每客户端收到的数量达到其线内人数则提前结束
    let allFull = true;
    for (const c of clients) {
      if (!c || !c.channelId) { allFull = false; break; }
      const lineSize = chat.lineCounts[String(c.channelId)] || 0;
      if (c.received.size < lineSize) { allFull = false; break; }
    }
    if (allFull) { complete = true; break; }
  }
  chat.elapsedMs = Date.now() - tChat;
  chat.allLinesSettled = complete;
  // 计算期望与缺失
  const lineTexts = {};
  for (const c of clients) {
    if (!c || !c.channelId) continue;
    (lineTexts[String(c.channelId)] ||= []).push(c.text);
  }
  for (const c of clients) {
    if (!c || !c.channelId) continue;
    const expected = new Set(lineTexts[String(c.channelId)]);
    chat.expectedDeliveries += expected.size;
    chat.perClientReceived += c.received.size;
    for (const t of expected) {
      if (c.received.has(t)) chat.deliveredPairs += 1;
      else chat.missingDeliveries += 1;
    }
  }
  summary.phases.chat = chat;
  console.log(JSON.stringify({ phase: 'chat', connected: chat.connected, subscribed: chat.subscribed, ackOk: chat.ackOk, ackFail: chat.ackFail, wsErrors: chat.wsErrors, lines: chat.lineCounts, expectedDeliveries: chat.expectedDeliveries, deliveredPairs: chat.deliveredPairs, missingDeliveries: chat.missingDeliveries, allLinesSettled: chat.allLinesSettled, elapsedMs: chat.elapsedMs }));
  // 关闭连接
  for (const c of clients) { try { c?.ws?.close(); } catch {} }
  await new Promise((r) => setTimeout(r, 300));
  summary.totalElapsedMs = Date.now() - started;
  summary.ok = readBad === 0 && chat.subscribed === USERS && chat.ackOk === USERS && chat.ackFail === 0 && chat.wsErrors === 0 && chat.missingDeliveries === 0;
  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  fs.writeFileSync(OUT, JSON.stringify(summary, null, 2));
  console.log(JSON.stringify({ done: true, ok: summary.ok, out: OUT }));
  process.exit(summary.ok ? 0 : 1);
}

main().catch((e) => {
  console.error('FATAL', e?.stack || e);
  try { fs.mkdirSync(path.dirname(OUT), { recursive: true }); fs.writeFileSync(OUT, JSON.stringify({ ...summary, fatal: String(e?.message || e) }, null, 2)); } catch {}
  process.exit(1);
});

import fs from 'node:fs';

const BASE = 'http://127.0.0.1:8791';
const DIR = 'E:/GodotProject/WebGameGD/XunHuanGD/Temp/';
const LOG = DIR + 'chat_peer_log.jsonl';
const STATUS = DIR + 'chat_peer_status.json';
const CMD = DIR + 'chat_peer_cmd.json';

function rec(obj) {
  try { fs.appendFileSync(LOG, JSON.stringify({ t: Date.now(), ...obj }) + '\n'); } catch {}
}

let login = null;
try {
  const r = await fetch(BASE + '/loginPassword', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ username: 'qa1227a', password: 'pass123456', clientVersion: '0.1.0' }),
  });
  login = await r.json();
  rec({ ev: 'login', status: r.status, ok: login.ok, uid: login.uid, error: login.error });
} catch (e) {
  rec({ ev: 'login_error', err: String(e && e.message || e) });
  process.exit(1);
}
if (!login || !login.token) process.exit(1);

const ws = new WebSocket('ws://127.0.0.1:8791/ws');
let outSeq = 0;
let pending = 0;
function send(type, payload = {}, reqId = '') {
  outSeq += 1;
  const env = { v: 1, type, seq: outSeq, reqId, payload };
  rec({ ev: 'send', env });
  try { ws.send(JSON.stringify(env)); } catch (e) { rec({ ev: 'send_err', err: String(e) }); }
}

ws.addEventListener('open', () => {
  rec({ ev: 'ws_open' });
  send('auth', { token: login.token }, 'auth1');
});
ws.addEventListener('message', (ev) => {
  let m = null;
  try { m = JSON.parse(ev.data); } catch { m = { raw: String(ev.data) }; }
  rec({ ev: 'recv', msg: m });
  const payload = m && m.payload ? m.payload : {};
  if (m && m.type === 'ws.welcome') {
    try { fs.writeFileSync(STATUS, JSON.stringify({ connected: true, uid: login.uid, welcome: payload, ws: 'authed' })); } catch {}
    send('subscribe', { channel: 'auto' }, 'sub1');
  }
  if (m && m.type === 'chat.subscribed') {
    try {
      fs.writeFileSync(STATUS, JSON.stringify({
        connected: true, uid: login.uid, channelId: payload.channelId,
        online: payload.online, capacity: payload.capacity, error: payload.error || '',
      }));
    } catch {}
  }
});
ws.addEventListener('close', (ev) => {
  rec({ ev: 'ws_close', code: ev.code, reason: ev.reason });
  try { fs.writeFileSync(STATUS, JSON.stringify({ connected: false, code: ev.code, reason: ev.reason })); } catch {}
});
ws.addEventListener('error', () => { rec({ ev: 'ws_error' }); });

let lastCmd = '';
setInterval(() => {
  try {
    if (!fs.existsSync(CMD)) return;
    const raw = fs.readFileSync(CMD, 'utf8');
    if (!raw || raw === lastCmd) return;
    lastCmd = raw;
    fs.unlinkSync(CMD);
    const cmd = JSON.parse(raw);
    if (cmd.quit) {
      try { ws.close(); } catch {}
      setTimeout(() => process.exit(0), 300);
      return;
    }
    if (typeof cmd.text === 'string') {
      pending += 1;
      send('chat.send', { text: cmd.text, nickname: '' }, cmd.reqId || ('peer_' + pending));
    }
  } catch (e) {
    rec({ ev: 'cmd_error', err: String(e && e.message || e) });
  }
}, 150);

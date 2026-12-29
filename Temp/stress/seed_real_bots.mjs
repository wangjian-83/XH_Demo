import fs from 'node:fs';
const BASE = 'http://127.0.0.1:8791';
const RUN = process.argv[2] || 'real100a';
const COUNT = Number(process.argv[3] || 100);
const OUT = process.argv[4] || `Temp/stress/real_seed_${RUN}.json`;
function seedSave(i) {
  return {
    version: 5,
    profile: {
      name: `rb_${RUN}_${i}`, level: 1, exp: 0, openid: '',
      currencies: { gold: 120, shard: 30, energy: 99, energyMax: 99, enchantDust: 6, feather: 100 },
    },
    inventory: [], board: [], cube: [],
    meta: {
      team: ['剑客'], heroes: { '剑客': { level: 1, exp: 0 } },
      equipment: {}, heartMethods: {}, artifacts: [], talents: [], unlockedSkills: [],
      equipped: {}, activeArtifact: '', activeTalents: [], heartProgress: {}, craftLearned: [],
      characters: [{ id: '剑客_1', hero: '剑客', order: 1, quests: {} }],
      currentCharacter: '剑客_1',
      sharedCurrencies: { gold: 120, feather: 100 },
      sharedFlags: { debugGrantFeatherV1: true, craftTestGoldV1: true },
    },
    flags: {
      starterGranted: true, swordStarterLoadoutV1: true,
      craftTestUnlearnV1: true, craftTestSeedV1: true, debugGrantXrayFeatherV1: true,
      craftTestBpV1: true, craftTestEnchantV1: true, craftTestEnchantV2: true,
      craftTestTalismanV1: true, craftTestRuneCubeV1: true, craftTestRuneCubeV2: true,
      digRevealSeedV1: true, digRevealSeedV2: true,
    },
    settings: { music: true, sfx: true, musicVolume: 0.5, sfxVolume: 0.5, battleSpeed: 1, autoBattle: true, skillConfirm: true, moveMode: 'click' },
    statistics: { merges: 0, battles: 0, wins: 0, scans: 0 },
  };
}
async function req(method, p, token, body) {
  const h = {};
  if (token) h.authorization = `Bearer ${token}`;
  if (body !== undefined) h['content-type'] = 'application/json';
  const r = await fetch(BASE + p, { method, headers: h, body: body === undefined ? undefined : JSON.stringify(body) });
  let j = null; try { j = await r.json(); } catch {}
  return { status: r.status, json: j };
}
const results = [];
let next = 0;
async function worker() {
  while (true) {
    const i = next++;
    if (i >= COUNT) return;
    const code = `mock:${RUN}-${i}`;
    const lr = await req('POST', '/login', null, { code, clientVersion: '0.1.0' });
    if (lr.status !== 200 || !lr.json?.ok) { results.push({ i, ok: false, phase: 'login', status: lr.status, error: lr.json?.error }); continue; }
    const u = lr.json;
    const pr = await req('PUT', '/save', u.token, { schemaVersion: 1, saveRev: 0, requestId: `seed_${RUN}_${i}`, data: seedSave(i) });
    if (pr.status !== 200 || !pr.json?.ok) { results.push({ i, uid: u.uid, ok: false, phase: 'seed', status: pr.status, error: pr.json?.error }); continue; }
    results.push({ i, uid: u.uid, code, ok: true, saveRev: pr.json.saveRev });
  }
}
await Promise.all(Array.from({ length: 20 }, () => worker()));
results.sort((a, b) => a.i - b.i);
fs.writeFileSync(OUT, JSON.stringify({ run: RUN, count: COUNT, results }, null, 2));
const bad = results.filter((r) => !r.ok);
console.log(JSON.stringify({ run: RUN, count: COUNT, ok: COUNT - bad.length, bad: bad.length, sample: bad.slice(0, 3), out: OUT }));
process.exit(bad.length ? 1 : 0);

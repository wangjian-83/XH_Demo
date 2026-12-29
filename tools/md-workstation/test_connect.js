const fs = require('fs');
const path = require('path');
const AiBot = require('@wecom/aibot-node-sdk');

const cfg = JSON.parse(fs.readFileSync(path.join(__dirname, 'bots.config.json'), 'utf8'));

function testBot(bot) {
  return new Promise((resolve) => {
    let settled = false;
    const client = new AiBot.WSClient({
      botId: bot.botId,
      secret: bot.secret,
      logger: {
        debug: () => {},
        info: () => {},
        warn: () => {},
        error: () => {},
      },
      maxReconnectAttempts: 0,
    });

    const timer = setTimeout(() => {
      if (!settled) {
        settled = true;
        try { client.disconnect(); } catch {}
        resolve({ name: bot.name, ok: false, reason: 'TIMEOUT (10s)' });
      }
    }, 10000);

    client.on('authenticated', () => {
      if (!settled) {
        settled = true;
        clearTimeout(timer);
        try { client.disconnect(); } catch {}
        resolve({ name: bot.name, ok: true, reason: 'AUTHENTICATED' });
      }
    });

    client.on('error', (err) => {
      if (!settled) {
        settled = true;
        clearTimeout(timer);
        try { client.disconnect(); } catch {}
        resolve({ name: bot.name, ok: false, reason: err?.message || String(err) });
      }
    });

    client.connect();
  });
}

(async () => {
  console.log(`Testing ${cfg.bots.length} WeCom Smart Bots...`);
  const results = await Promise.all(cfg.bots.map(testBot));
  for (const r of results) {
    console.log(`${r.ok ? 'OK  ' : 'FAIL'} | ${r.name.padEnd(14, ' ')} | ${r.reason}`);
  }
  const okCount = results.filter((r) => r.ok).length;
  console.log(`\nSummary: ${okCount}/${results.length} authenticated.`);
  process.exit(okCount === results.length ? 0 : 1);
})();

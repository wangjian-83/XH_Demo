const fs = require('fs');
const path = require('path');

const INBOX_PATH = path.join(__dirname, 'chief_inbox.json');
const POLL_MS = 500;

function readPending() {
  try {
    if (!fs.existsSync(INBOX_PATH)) return [];
    const raw = fs.readFileSync(INBOX_PATH, 'utf8').replace(/^\uFEFF/, '');
    const parsed = JSON.parse(raw);
    const arr = Array.isArray(parsed) ? parsed : (parsed && typeof parsed === 'object' ? [parsed] : []);
    return arr.filter((m) => m && !m.handled);
  } catch {
    return [];
  }
}

const timer = setInterval(() => {
  const pending = readPending();
  if (pending.length > 0) {
    clearInterval(timer);
    console.log(JSON.stringify(pending, null, 2));
    process.exit(0);
  }
}, POLL_MS);

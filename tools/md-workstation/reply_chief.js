const fs = require('fs');
const path = require('path');

const id = process.argv[2];
const reply = process.argv.slice(3).join(' ');
if (!id) {
  console.error('Usage: node reply_chief.js <id> <reply>');
  process.exit(1);
}

const INBOX_PATH = path.join(__dirname, 'chief_inbox.json');
const OUTBOX_PATH = path.join(__dirname, 'chief_outbox.json');

function readArr(p) {
  try {
    if (!fs.existsSync(p)) return [];
    const data = JSON.parse(fs.readFileSync(p, 'utf8').replace(/^\uFEFF/, ''));
    return Array.isArray(data) ? data : (data ? [data] : []);
  } catch {
    return [];
  }
}

const inbox = readArr(INBOX_PATH);
for (const m of inbox) {
  if (m && m.id === id) m.handled = true;
}
fs.writeFileSync(INBOX_PATH, JSON.stringify(inbox, null, 2), 'utf8');

const outbox = readArr(OUTBOX_PATH);
outbox.push({ id, reply });
fs.writeFileSync(OUTBOX_PATH, JSON.stringify(outbox, null, 2), 'utf8');
console.log('Replied cleanly to', id);

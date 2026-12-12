import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const root = import.meta.dirname;
const file = path.join(root, 'data', 'hotfix_probe.json');
const buf = fs.readFileSync(file);
const sha = crypto.createHash('sha256').update(buf).digest('hex');

const good = {
  version: 'probe-0.0.1',
  files: [{ path: 'data/hotfix_probe.json', size: buf.length, sha256: sha }],
};
const bad = {
  version: 'probe-bad-0.0.2',
  files: [{ path: 'data/hotfix_probe.json', size: buf.length, sha256: '0'.repeat(64) }],
};
fs.writeFileSync(path.join(root, 'manifest.json'), JSON.stringify(good, null, 2));
fs.writeFileSync(path.join(root, 'bad_manifest.json'), JSON.stringify(bad, null, 2));
console.log(JSON.stringify({ sha256: sha, size: buf.length, files: 2 }));
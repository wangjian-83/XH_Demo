import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
const RUN = process.argv[2] || 'real100a';
const COUNT = Number(process.argv[3] || 100);
const ROOT = 'E:\\GodotProject\\WebGameGD\\XunHuanGD';
const EXE = 'C:\\Godot_v4.5.2-stable_win64\\Godot_v4.5.2-stable_win64_console.exe';
const OUT = `Temp/stress/real_result_${RUN}.json`;
fs.mkdirSync('Temp/stress/apdata', { recursive: true });
fs.mkdirSync('Temp/stress/botlogs', { recursive: true });
const started = Date.now();
const results = new Array(COUNT);
function runOne(i) {
  return new Promise((resolve) => {
    const apdata = path.resolve('Temp/stress/apdata', `${RUN}_${i}`);
    fs.rmSync(apdata, { recursive: true, force: true });
    fs.mkdirSync(apdata, { recursive: true });
    const logPath = path.resolve('Temp/stress/botlogs', `${RUN}_${i}.log`);
    const out = fs.openSync(logPath, 'w');
    const child = spawn(EXE, ['--headless', '--path', ROOT, 'res://Temp/stress/StressBot.tscn', '--', `--bot=${i}`, `--run=${RUN}`], {
      env: { ...process.env, APPDATA: apdata },
      stdio: ['ignore', out, out],
    });
    child.on('exit', (code) => {
      fs.closeSync(out);
      let parsed = null;
      try {
        const text = fs.readFileSync(logPath, 'utf8');
        const line = text.split(/\r?\n/).find((l) => l.startsWith('BOT_RESULT '));
        if (line) parsed = JSON.parse(line.slice('BOT_RESULT '.length));
      } catch {}
      results[i] = { i, exitCode: code, result: parsed, ok: Boolean(parsed && parsed.ok && code === 0) };
      resolve();
    });
    child.on('error', (err) => {
      fs.closeSync(out);
      results[i] = { i, exitCode: -1, error: String(err.message || err), ok: false };
      resolve();
    });
  });
}
await Promise.all(Array.from({ length: COUNT }, (_, i) => runOne(i)));
const elapsedMs = Date.now() - started;
const ok = results.filter((r) => r && r.ok).length;
const failed = results.filter((r) => !r || !r.ok);
const summary = {
  run: RUN, count: COUNT, ok, failed: failed.length, elapsedMs,
  failureSamples: failed.slice(0, 10),
  sampleOk: results.find((r) => r && r.ok)?.result || null,
};
fs.writeFileSync(OUT, JSON.stringify({ summary, results }, null, 2));
console.log(JSON.stringify(summary));
process.exit(failed.length ? 1 : 0);

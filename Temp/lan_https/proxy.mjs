import https from 'node:https';
import http from 'node:http';
import fs from 'node:fs';

const dir = import.meta.dirname;
const tls = {
  key: fs.readFileSync(`${dir}/key.pem`),
  cert: fs.readFileSync(`${dir}/cert.pem`),
};

https.createServer(tls, (req, res) => {
  const upstream = http.request({
    host: '127.0.0.1',
    port: 8791,
    path: req.url,
    method: req.method,
    headers: { ...req.headers, host: '127.0.0.1:8791' },
  }, (ur) => {
    res.writeHead(ur.statusCode, ur.headers);
    ur.pipe(res);
  });
  upstream.on('error', (err) => {
    res.writeHead(502, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ ok: false, error: 'proxy_upstream', detail: String(err.message) }));
  });
  req.pipe(upstream);
}).listen(8443, '0.0.0.0', () => console.log('https proxy listening 0.0.0.0:8443 -> 127.0.0.1:8791'));
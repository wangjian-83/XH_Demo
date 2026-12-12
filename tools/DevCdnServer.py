#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""临时测试用静态 CDN：供抖音开发者工具窗口预览验证 user:// 落盘。

用法:
    python tools/DevCdnServer.py --root Temp/cdn_root --port 8792

生成 manifest.json 后，游戏启动时 HotUpdateService 会下载 files 列表到
user://content/<version>/ 并写 current.json。
"""
import argparse
import hashlib
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.abspath('.')


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(65536), b''):
            h.update(chunk)
    return h.hexdigest()


class Handler(BaseHTTPRequestHandler):
    server_version = 'DevCDN/1.0'

    def log_message(self, fmt, *args):
        # 经 cloudflared 转发的请求源地址也是 127.0.0.1，只有 CF-Connecting-IP 能区分真机与本机自测。
        peer = self.headers.get('CF-Connecting-IP') or self.headers.get('X-Forwarded-For') or '-'
        ua = (self.headers.get('User-Agent') or '-')[:40]
        sys.stdout.write('[cdn] peer=%s ua=%s - %s\n' % (peer, ua, fmt % args))
        sys.stdout.flush()

    def _send(self, code, body=b'', ctype='application/octet-stream'):
        self.send_response(code)
        self.send_header('Content-Type', ctype)
        self.send_header('Content-Length', str(len(body)))
        # 不压缩：抖音预览适配层会误判 Content-Encoding
        self.send_header('Cache-Control', 'no-store')
        self.end_headers()
        if self.command != 'HEAD':
            self.wfile.write(body)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        path = self.path.split('?')[0]
        if path == '/healthz':
            self._send(200, b'{"ok":true}', 'application/json')
            return
        rel = path.lstrip('/').replace('\\', '/')
        if '..' in rel:
            self._send(403, b'forbidden')
            return
        target = os.path.join(self.server.root, rel)
        if not os.path.isfile(target):
            self._send(404, ('not found: ' + rel).encode('utf-8'))
            return
        with open(target, 'rb') as f:
            data = f.read()
        ctype = 'application/json' if rel.endswith('.json') else 'application/octet-stream'
        self._send(200, data, ctype)


def build_manifest(root, version, host, files):
    entries = []
    for rel in files:
        full = os.path.join(root, rel)
        if not os.path.isfile(full):
            print('WARN 缺文件 %s' % rel)
            continue
        entries.append({
            'path': rel.replace(os.sep, '/'),
            'size': os.path.getsize(full),
            'sha256': sha256_of(full),
            'url': '%s/%s' % (host.rstrip('/'), rel.replace(os.sep, '/')),
        })
    return {'version': version, 'files': entries}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--root', default='Temp/cdn_root')
    ap.add_argument('--port', type=int, default=8792)
    ap.add_argument('--host', default='', help='manifest 里用的公网/局域网基址')
    ap.add_argument('--version', default='cdn-test-1')
    ap.add_argument('--files', nargs='*', default=[])
    ap.add_argument('--manifest-only', action='store_true')
    args = ap.parse_args()

    root = os.path.abspath(args.root)
    os.makedirs(root, exist_ok=True)

    if args.files:
        host = args.host or 'http://127.0.0.1:%d' % args.port
        manifest = build_manifest(root, args.version, host, args.files)
        path = os.path.join(root, 'manifest.json')
        with open(path, 'w', encoding='utf-8') as f:
            json.dump(manifest, f, ensure_ascii=False, indent=2)
        print('manifest -> %s (%d files)' % (path, len(manifest['files'])))
        for e in manifest['files']:
            print('  %-40s %8d  %s' % (e['path'], e['size'], e['sha256'][:12]))
        if args.manifest_only:
            return

    httpd = ThreadingHTTPServer(('0.0.0.0', args.port), Handler)
    httpd.root = root
    print('serving %s on 0.0.0.0:%d' % (root, args.port))
    print('LAN: http://192.168.0.3:%d' % args.port)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print('\nstopped')


if __name__ == '__main__':
    main()

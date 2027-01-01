// Показать сайт у себя: node site/serve.mjs → http://127.0.0.1:8123/ru/
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
const root = path.join(import.meta.dirname, '../build/site'), T = { html: 'text/html; charset=utf-8', css: 'text/css', js: 'text/javascript', webp: 'image/webp', png: 'image/png', jpg: 'image/jpeg', ttf: 'font/ttf', mp3: 'audio/mpeg', mp4: 'video/mp4' };
http.createServer((q, r) => {
  let p = path.join(root, path.normalize('/' + decodeURIComponent(q.url.split('?')[0]))); if (p.endsWith('/')) p += 'index.html';
  if (!fs.existsSync(p) || fs.statSync(p).isDirectory()) { r.writeHead(404); return r.end(); }
  const size = fs.statSync(p).size, m = /bytes=(\d*)-(\d*)/.exec(q.headers.range ?? ''), h = { 'content-type': T[p.split('.').pop()] ?? 'application/octet-stream', 'accept-ranges': 'bytes', 'cache-control': 'no-store' };
  const a = m ? +m[1] : 0, b = m && m[2] ? Math.min(+m[2], size - 1) : size - 1; if (m) h['content-range'] = `bytes ${a}-${b}/${size}`; h['content-length'] = b - a + 1;
  r.writeHead(m ? 206 : 200, h); fs.createReadStream(p, { start: a, end: b }).pipe(r);
}).listen(8123, '127.0.0.1', () => console.log('http://127.0.0.1:8123/ru/'));

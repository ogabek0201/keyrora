// Кадры ролика: node render.mjs <папка> <en|ru> <fps> [t1,t2,... только эти моменты]
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import puppeteer from 'puppeteer-core';
const [dir, lang, fps = '60', only] = process.argv.slice(2), here = import.meta.dirname, grain = process.env.NOISE !== '0', out = `${dir}/${lang}/frames${grain ? '' : '-clean'}`;
fs.rmSync(out, { recursive: true, force: true }); fs.mkdirSync(out, { recursive: true });
const type = { '.html': 'text/html', '.json': 'application/json', '.png': 'image/png', '.ttf': 'font/ttf' };
const server = http.createServer((q, r) => { const p = decodeURIComponent(q.url.split('?')[0]), f = p === '/scene.html' ? `${here}/scene.html` : path.join(dir, path.normalize(p));
  fs.readFile(f, (e, b) => { r.writeHead(e ? 404 : 200, { 'content-type': type[path.extname(f)] || 'application/octet-stream' }); r.end(e ? '' : b); }); }).listen(0, '127.0.0.1');
await new Promise(r => server.once('listening', r));
const url = `http://127.0.0.1:${server.address().port}/scene.html?lang=${lang}${grain ? '' : '&noise=0'}`, workers = only ? 1 : 5;
let times, next = 0, t0 = Date.now();
await Promise.all(Array.from({ length: workers }, async (_, n) => {
  const b = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true, args: ['--hide-scrollbars'] });
  const p = await b.newPage(); p.on('pageerror', e => { console.error('page error', e.message); process.exit(1); });
  await p.goto(url); const dur = await p.evaluate(() => window.ready);
  times ??= only ? only.split(',').map(Number) : Array.from({ length: Math.floor(dur * fps) }, (_, i) => i / fps);
  while (next < times.length) { const i = next++; const d = await p.evaluate(t => window.shot(t), times[i]); fs.writeFileSync(`${out}/${String(i).padStart(5, '0')}.jpg`, Buffer.from(d.split(',')[1], 'base64')); }
  await b.close();
}));
server.close(); console.log(lang, times.length, 'frames in', ((Date.now() - t0) / 1000).toFixed(0), 's');

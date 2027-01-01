// Живые картинки для README: node loops.mjs <папка> <куда> [wave,glow — только эти] (нужен img2webp: brew install webp)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import { execFileSync } from 'node:child_process'; import puppeteer from 'puppeteer-core';
const [dir, dest, only] = process.argv.slice(2), here = import.meta.dirname, type = { '.html': 'text/html', '.json': 'application/json', '.png': 'image/png', '.ttf': 'font/ttf' };
const server = http.createServer((q, r) => { const p = decodeURIComponent(q.url.split('?')[0]), f = p === '/scene.html' ? `${here}/scene.html` : path.join(dir, path.normalize(p));
  fs.readFile(f, (e, b) => { r.writeHead(e ? 404 : 200, { 'content-type': type[path.extname(f)] || 'application/octet-stream' }); r.end(e ? '' : b); }); }).listen(0, '127.0.0.1');
await new Promise(r => server.once('listening', r));
const b = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
async function loop(lang, name, times, w, fps, q, fx) {
  if (only && !only.split(',').includes(name)) return;
  const p = await b.newPage(); await p.goto(`http://127.0.0.1:${server.address().port}/scene.html?noise=0&lang=${lang}`); await p.evaluate(() => window.ready);
  const tmp = `${dir}/loop-${name}`; fs.rmSync(tmp, { recursive: true, force: true }); fs.mkdirSync(tmp); const files = [];
  for (const t of times) { const d = await p.evaluate((t, w, fx) => window.still(t, w, fx), t, w, fx), f = `${tmp}/${String(files.length).padStart(4, '0')}.png`; fs.writeFileSync(f, Buffer.from(d.split(',')[1], 'base64')); files.push(f); }
  await p.close();
  // -kmax 1: каждый кадр целиком, иначе на тёмном фоне остаются следы прошлых кадров
  execFileSync('img2webp', ['-loop', '0', '-kmin', 0, '-kmax', 1, '-lossy', '-q', q, '-m', '4', '-d', Math.round(1000 / fps), ...files, '-o', `${dest}/${name}.webp`].map(String));
  console.log(name, files.length, 'frames', Math.round(fs.statSync(`${dest}/${name}.webp`).size / 1024), 'KB');
}
const range = (a, b, fps) => Array.from({ length: Math.round((b - a) * fps) }, (_, i) => a + i / fps);
for (const lang of ['en', 'ru']) { const { marks: m } = JSON.parse(fs.readFileSync(`${dir}/${lang}/events.json`));
  await loop(lang, `hero-${lang}`, range(1.4, m.musicEnd, 20), 960, 20, 60); }
for (const [name, d] of [['wave', 3], ['sparks', 3], ['glow', 3], ['music', 60 / 118 * 8]]) await loop('en', name, range(0, d, 20), 720, 20, 62, name);
await b.close(); server.close();

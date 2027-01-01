// Кадры экрана ноутбука: node screens.mjs <папка языка> <папка кадров> <fps> [t1 t2 ...]
import puppeteer from 'puppeteer-core'; import fs from 'node:fs';
const [dir, out, fps, ...only] = process.argv.slice(2), D = JSON.parse(fs.readFileSync(dir + '/events.json')), here = import.meta.dirname; fs.mkdirSync(out, { recursive: true });
const icon = 'data:image/png;base64,' + fs.readFileSync(here + '/../../Resources/Icon/icon.png').toString('base64');
const n = Math.round(D.marks.dur * fps), list = only.length ? only.map(t => Math.round(t * fps)) : [...Array(n).keys()]; let next = 0;
const launch = () => puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true, protocolTimeout: 60000 });
// Каждому потоку свой браузер: в общем фоновые вкладки засыпают и загрузка в них не заканчивается.
await Promise.all([...Array(only.length ? 1 : 4)].map(async () => {
  const b = await launch(), p = await b.newPage(); p.on('pageerror', e => { console.error(e.message); process.exit(1) }); await p.goto('file://' + here + '/screen.html'); await p.evaluate((d, s) => load(d, s), D, icon);
  while (next < list.length) { const f = list[next++]; const d = await p.evaluate(t => { frame(t); return c.toDataURL('image/jpeg', .96) }, f / fps); fs.writeFileSync(`${out}/${String(f).padStart(5, '0')}.jpg`, Buffer.from(d.split(',')[1], 'base64')) }
  await b.close();
}));
console.log(out, list.length, 'screens');

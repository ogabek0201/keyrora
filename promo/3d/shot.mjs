import puppeteer from 'puppeteer-core'; import fs from 'node:fs';
const [out, js] = process.argv.slice(2), b = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
const p = await b.newPage(); p.on('pageerror', e => console.error(e.message)); await p.goto('file://' + import.meta.dirname + '/screen.html');
const r = await p.evaluate(js + `;`); const d = await p.evaluate(`c.toDataURL('image/png')`); fs.writeFileSync(out, Buffer.from(d.split(',')[1], 'base64')); if (r) fs.writeFileSync(out + '.json', JSON.stringify(r)); await b.close();

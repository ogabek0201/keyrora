// Собирает сайт: node site/make.mjs [адрес] → build/site (английский в корне, русский в /ru/).
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import TEXT from './text.mjs';

const here = import.meta.dirname, repo = path.join(here, '..'), out = path.join(repo, 'build/site');
const base = process.argv[2] ?? 'https://ogabek0201.github.io/keyrora/';
const version = execFileSync('/usr/bin/sed', ['-n', 's/^VERSION=//p', path.join(repo, 'build.sh')]).toString().trim().replaceAll('"', '') || '1.5.2';
const zip = `https://github.com/ogabek0201/keyrora/releases/download/v${version}/Keyrora-${version}.zip`;
const PACKS = { holypanda: 'Holy Panda', topre: 'Topre', mxbrown: 'Cherry MX Brown', mxblue: 'Cherry MX Blue', boxnavy: 'Kailh Box Navy', bluealps: 'Blue Alps', buckling: 'Buckling Spring',
  mxblack: 'Cherry MX Black', cream: 'NovelKeys Cream', alpaca: 'Alpaca', blackink: 'Gateron Black Ink', redink: 'Gateron Red Ink', turquoise: 'Turquoise Tealios' };

const films = ['film-en.mp4', 'film-ru.mp4'].filter(f => fs.existsSync(path.join(out, f)));
fs.mkdirSync(path.join(out, 'ru'), { recursive: true });
for (const d of ['img', 'sounds']) fs.rmSync(path.join(out, d), { recursive: true, force: true });
fs.cpSync(path.join(here, 'img'), path.join(out, 'img'), { recursive: true });
fs.cpSync(path.join(repo, 'Resources/Sounds'), path.join(out, 'sounds'), { recursive: true });
for (const f of ['style.css', 'app.js']) fs.copyFileSync(path.join(here, f), path.join(out, f));
fs.writeFileSync(path.join(out, '.nojekyll'), '');

const scene = JSON.parse(fs.readFileSync(path.join(here, 'scene.json')));
const files = Object.fromEntries(Object.keys(PACKS).map(p => [p, ['press', 'release'].flatMap(d => fs.readdirSync(path.join(repo, 'Resources/Sounds', p, d)).filter(f => f.endsWith('.mp3')).map(f => `${d}/${f.slice(0, -4)}`))]));
const page = fs.readFileSync(path.join(here, 'index.html'), 'utf8');
for (const lang of ['en', 'ru']) {
  const t = TEXT[lang], ru = lang === 'ru', root = ru ? '../' : '';
  const v = { ...t, lang, root, base, zip, url: base + (ru ? 'ru/' : ''), otherHref: ru ? '../' : 'ru/', otherLang: ru ? 'en' : 'ru', otherName: ru ? 'English' : 'По-русски',
    chips: Object.entries(PACKS).map(([k, n], i) => `<button type="button" data-pack="${k}" aria-pressed="${!i}">${n}</button>`).join(''),
    questions: t.faq.map(([q, a]) => `<details><summary>${q}</summary><p>${a}</p></details>`).join('\n'),
    data: JSON.stringify({ lang, root, scene, files, packs: PACKS, demo: t.demo, untitled: t.untitled, copied: t.copied, title: t.h1 }) };
  const html = page.replace(/\{\{(\w+)\}\}/g, (_, k) => { if (v[k] === undefined) throw Error(`нет текста ${k} (${lang})`); return v[k]; });
  fs.writeFileSync(path.join(out, ru ? 'ru' : '', 'index.html'), html);
}
console.log(out, 'версия', version, films.length === 2 ? '' : 'роликов пока нет');

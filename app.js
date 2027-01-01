// Живой MacBook на странице. Формулы волн те же, что в Sources/Overlay.swift, звуки те же файлы.
const D = JSON.parse(document.getElementById('data').textContent), $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
const phone = /iPhone|iPad|Android/.test(navigator.userAgent) || (/Mac/.test(navigator.platform) && navigator.maxTouchPoints > 1);
document.documentElement.classList.toggle('phone', phone);
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), mix = (a, b, k) => a + (b - a) * k, now = () => performance.now() / 1000;

// ---- клавиши: ряд, столбец и место по горизонтали, как в KeyMap
const POS = {}, CHAR = {};
for (const [codes, start, row] of [
  ['Backquote Digit1 Digit2 Digit3 Digit4 Digit5 Digit6 Digit7 Digit8 Digit9 Digit0 Minus Equal Backspace', 0, 1],
  ['KeyQ KeyW KeyE KeyR KeyT KeyY KeyU KeyI KeyO KeyP BracketLeft BracketRight Backslash', 1.5, 2],
  ['KeyA KeyS KeyD KeyF KeyG KeyH KeyJ KeyK KeyL Semicolon Quote Enter', 1.75, 3],
  ['KeyZ KeyX KeyC KeyV KeyB KeyN KeyM Comma Period Slash', 2.25, 4]]) codes.split(' ').forEach((c, i) => POS[c] = { row, col: start + i, x: (start + i + .5) / 14.5 });
POS.Space = { row: 5, col: 4.25, x: .45 }; POS.Enter.x = .94;
const layout = { en: ['1234567890-=', 'qwertyuiop[]\\', "asdfghjkl;'", 'zxcvbnm,./'], ru: ['1234567890-=', 'йцукенгшщзхъ\\', 'фывапролджэ', 'ячсмитьбю.'] };
for (const l of ['en', 'ru']) [['Digit1', 1, 1], ['KeyQ', 1.5, 2], ['KeyA', 1.75, 3], ['KeyZ', 2.25, 4]].forEach(([, start, row], n) => [...layout[l][n]].forEach((ch, i) => {
  const code = Object.keys(POS).find(k => POS[k].row === row && POS[k].col === start + i); CHAR[ch] ??= code; if (l === D.lang) POS[code].ch = ch; }));
CHAR[' '] = 'Space'; CHAR['ё'] = 'Backquote';
const kindOf = c => c === 'Enter' ? 'enter' : c === 'Backspace' ? 'delete' : c === 'Space' ? 'space' : 'normal';

// ---- рисование
const canvas = $('#screen'), g = canvas.getContext('2d'), W = 1512, H = 982, FONT = 'system-ui, -apple-system, "Helvetica Neue", sans-serif';
const hsb = (h, s, b) => { h = ((h % 1) + 1) % 1 * 6; const i = Math.floor(h), f = h - i, p = b * (1 - s), q = b * (1 - s * f), t = b * (1 - s * (1 - f)); return [[b, t, p], [q, b, p], [p, b, t], [p, q, b], [t, p, b], [b, p, q]][i % 6].map(v => Math.round(v * 255)); };
const THEME = { neon: x => hsb(x * .88, .85, 1), ocean: x => hsb(.45 + x * .2, .8, 1), sunset: x => hsb(.86 + x * .26, .8, 1), mono: () => [255, 255, 255] }, rgba = (c, a) => `rgba(${c},${a})`;
function easeOut(x) { x = clamp(x); let u = x; for (let i = 0; i < 6; i++) { const f = 3 * u * u * (1 - u) * .58 + u ** 3 - x, d = 3 * .58 * (2 * u - 3 * u * u) + 3 * u * u; u = clamp(u - f / (d || 1e-6)); } return 3 * u * u * (1 - u) + u ** 3; }
function radial(x, y, r, stops, c, a, flat = 1) { if (a < .003 || r < 1) return; g.save(); g.translate(x, y); g.scale(1, flat); g.globalAlpha = Math.min(1, a); const q = g.createRadialGradient(0, 0, 0, 0, 0, r); for (const [p, v] of stops) q.addColorStop(p, rgba(c, v)); g.fillStyle = q; g.fillRect(-r, -r, 2 * r, 2 * r); g.restore(); }
const RING = [[0, 0], [.62, 0], [.84, .22], [.93, .85], [1, 0]], GLOW = [[0, 1], [.35, .45], [1, 0]];
const ring = (t, x, c, r, time, o) => { if (t < time) { const e = easeOut(t / time); radial(x, H, r * mix(.04, 1, e), RING, c, .95 * o * (1 - e)); } };
const glow = (t, x, c, r, time, o, flat) => { if (t < time) { const e = easeOut(t / time); radial(x, H, r * mix(.6, 1, e), GLOW, c, o * (1 - e), flat); } };
function sparks(t, e, x, c, h, o) { for (const s of e.sparks) { if (t > s.time) continue; const k = easeOut(t / s.time), m = 1 - k; g.globalAlpha = (k < .55 ? 1 : 1 - (k - .55) / .45) * o; g.fillStyle = rgba(c.map(v => Math.round(mix(v, 255, s.white))), 1); g.beginPath();
  g.arc(m * m * x + 2 * m * k * (x + s.dx * .6) + k * k * (x + s.dx), H - 2 * m * k * h * s.top * 1.4 - k * k * h * s.top * .55, s.d / 2 * mix(1, .3, k), 0, 7); g.fill(); } g.globalAlpha = 1; }

const look = { effect: 'wave', theme: 'neon', pack: 'holypanda', mute: false };
let events = [], text = [], heat = 0, heatAt = 0, running = false;
function effect(e, t) {
  const c = THEME[e.theme](e.x), x = W * (.06 + .88 * e.x), z = .7 + .5 * e.heat, o = .7 + .3 * e.heat, w = W * z;
  if (e.kind === 'enter') { ring(t, W / 2, c, w * .75, 1.3, o); glow(t, W / 2, c, w * .35, .8, .6 * o); return; }
  if (e.kind === 'delete') { glow(t, x, [255, 69, 58], w * .13, .45, .9 * o); return; }
  if (e.kind === 'space') { glow(t, W / 2, c, w * .42, .7, .8 * o, .22); return; }
  if (e.effect === 'wave') { glow(t, x, c, w * .10, .5, .55 * o); ring(t, x, c, w * .34, .95, o); }
  if (e.effect === 'glow') glow(t, x, c, w * .20, .9, .7 * o);
  if (e.effect === 'sparks') { glow(t, x, c, w * .07, .4, .6 * o); sparks(t, e, x, c, H * .38 * z, o); }
}
const box = { x: 191, y: 128, w: 1130, h: 560 }, pane = document.createElement('canvas'); pane.width = W; pane.height = H;
{ const k = pane.getContext('2d'), { x, y, w, h } = box; k.save(); k.shadowColor = 'rgba(0,0,0,.6)'; k.shadowBlur = 110; k.shadowOffsetY = 44; k.fillStyle = '#16181f'; k.beginPath(); k.roundRect(x, y, w, h, 14); k.fill(); k.restore();
  k.save(); k.beginPath(); k.roundRect(x, y, w, h, 14); k.clip(); k.fillStyle = '#1e2029'; k.fillRect(x, y, w, 46); k.fillStyle = 'rgba(255,255,255,.07)'; k.fillRect(x, y + 45.5, w, 1); k.restore();
  k.strokeStyle = 'rgba(255,255,255,.16)'; k.beginPath(); k.roundRect(x + .5, y + .5, w - 1, h - 1, 13.5); k.stroke(); ['#ff5f57', '#febc2e', '#28c840'].forEach((c, i) => { k.fillStyle = c; k.beginPath(); k.arc(x + 24 + i * 21, y + 23, 6.3, 0, 7); k.fill(); });
  k.fillStyle = 'rgba(255,255,255,.62)'; k.font = `600 14px ${FONT}`; k.textAlign = 'center'; k.textBaseline = 'middle'; k.fillText(D.untitled, x + w / 2, y + 23); }
function letters(t) {
  const size = 82, left = box.x + 78, max = box.w - 156; g.font = `700 ${size}px ${FONT}`; g.textBaseline = 'alphabetic'; const space = g.measureText(' ').width, lines = [[]]; let x = 0, word = [];
  const flush = () => { const w = word.reduce((s, l) => s + l.w, 0); if (x && x + w > max) { lines.push([]); x = 0; } for (const l of word) { if (x + l.w > max && x) { lines.push([]); x = 0; } lines.at(-1).push({ ...l, x }); x += l.w; } word = []; };
  for (const l of text) { if (l.ch === '\n') { flush(); lines.push([]); x = 0; } else if (l.ch === ' ') { flush(); x += space; } else word.push({ ...l, w: g.measureText(l.ch).width }); } flush();
  const shown = lines.slice(-4), top = box.y + 46 + (box.h - 46 - (shown.length - 1) * 104) / 2 + 30;
  shown.forEach((line, n) => { for (const l of line) { const k = clamp(1 - (t - l.t) / .75) ** 1.5, c = THEME[l.theme](l.x0); g.fillStyle = rgba(c.map(v => Math.round(mix(242, v, k))), 1); if (k > .02) { g.shadowColor = rgba(c, k); g.shadowBlur = 50 * k; } g.fillText(l.ch, left + l.x, top + n * 104); g.shadowBlur = 0; } });
  const fresh = t - (text.at(-1)?.t ?? -9) < .5; if (fresh || Math.floor(t * 2) % 2 === 0) { g.fillStyle = '#4cc2ff'; g.fillRect(left + x + 4, top + (shown.length - 1) * 104 - size * .8, 4, size * 1.02); }
}
const lit = $('#lit'), spill = $('#spill');
function draw() {
  const t = now(); g.clearRect(0, 0, W, H); g.drawImage(pane, 0, 0); letters(t); events = events.filter(e => t - e.t < 1.4); let flash = 0;
  for (const e of events) { const a = t - e.t; if (a < 0) continue; effect(e, a); const p = .45 + .55 * e.heat; flash = Math.max(flash, a < .07 ? p : a < .42 ? p * (1 - (a - .07) / .35) : 0); }
  g.clearRect(662, 0, 188, 35); lit.style.opacity = flash; spill.style.opacity = flash * .55;
}
function loop() { draw(); if (events.length) requestAnimationFrame(loop); else running = false; }
const wake = () => { if (!running) { running = true; requestAnimationFrame(loop); } };
let seen = true; setInterval(() => { if (!running && seen && !document.hidden) draw(); }, 500);

// ---- экран ноутбука: холст ложится на четыре угла экрана с кадра
const stage = $('#stage');
function place() {
  const w = stage.clientWidth, h = stage.clientHeight, [[x0, y0], [x1, y1], [x2, y2], [x3, y3]] = D.scene.screen.map(([x, y]) => [x * w, y * h]);
  const dx1 = x1 - x2, dx2 = x3 - x2, sx = x0 - x1 + x2 - x3, dy1 = y1 - y2, dy2 = y3 - y2, sy = y0 - y1 + y2 - y3, q = dx1 * dy2 - dx2 * dy1, a = (sx * dy2 - dx2 * sy) / q, b = (dx1 * sy - sx * dy1) / q;
  const m = [[x1 - x0 + a * x1, x3 - x0 + b * x3, x0], [y1 - y0 + a * y1, y3 - y0 + b * y3, y0], [a, b, 1]];
  canvas.style.transform = `matrix3d(${[m[0][0] / W, m[1][0] / W, 0, m[2][0] / W, m[0][1] / H, m[1][1] / H, 0, m[2][1] / H, 0, 0, 1, 0, m[0][2], m[1][2], 0, 1]})`;
}
new ResizeObserver(place).observe(stage); place();

// ---- звук
let audio, turn = 0; const banks = {}, raw = {};
const fetchPack = p => raw[p] ??= Promise.all(D.files[p].map(async f => [f, await (await fetch(`${D.root}sounds/${p}/${f}.mp3`)).arrayBuffer()]));
function unlock() { audio ??= new (window.AudioContext || window.webkitAudioContext)(); if (audio.state !== 'running') audio.resume(); }
async function load(p) {
  if (banks[p]) return banks[p]; const probe = new (window.OfflineAudioContext || window.webkitOfflineAudioContext)(1, 1, 44100), got = {}, top = s => { let m = .001; for (const v of s) m = Math.max(m, Math.abs(v)); return m; };
  for (const [f, buf] of await fetchPack(p)) { const s = (await probe.decodeAudioData(buf.slice(0))).getChannelData(0), m = top(s), i = s.findIndex(v => Math.abs(v) > m * .05); got[f] = s.slice(Math.max(0, i - 40)); }
  const peak = Math.max(...Object.entries(got).filter(([f]) => f.startsWith('press')).map(([, s]) => top(s))), bank = {};
  for (const [f, s] of Object.entries(got)) { const own = top(s), b = new AudioBuffer({ length: s.length, numberOfChannels: 1, sampleRate: 44100 }), k = .7 * (f.startsWith('press') ? 1 : .7) * Math.min(1, Math.sqrt(own / peak)) / own; b.copyToChannel(s.map(v => v * k), 0); bank[f] = b; }
  return banks[p] = bank;
}
function sound(code, down) {
  const bank = banks[look.pack]; if (!audio || !bank || look.mute) return; const name = { enter: 'ENTER', delete: 'BACKSPACE', space: 'SPACE' }[kindOf(code)], dir = down ? 'press/' : 'release/';
  const b = bank[dir + name] ?? bank[down ? `press/GENERIC_R${clamp((POS[code]?.row ?? 5) - 1, 0, 4)}` : 'release/GENERIC']; if (!b) return; const s = audio.createBufferSource(); s.buffer = b; s.connect(audio.destination); s.start();
}
const preload = () => load(look.pack).catch(() => {}); 'requestIdleCallback' in window ? requestIdleCallback(preload) : setTimeout(preload, 600);

// ---- нажатие
function press(code, ch, loud = true) {
  const p = POS[code]; if (!p) return; const t = now(), kind = kindOf(code); heat = clamp(heat * Math.exp(-(t - heatAt) / 1.6) + .14); heatAt = t;
  events.push({ t, x: p.x, kind, effect: look.effect, theme: look.theme, heat: Math.max(heat, .35), sparks: look.effect === 'sparks' ? Array.from({ length: 18 }, () => ({ d: mix(6, 13, Math.random()), white: Math.random() * .5, dx: mix(-150, 150, Math.random()), top: mix(.35, 1, Math.random()), time: mix(.55, .95, Math.random()) })) : [] });
  if (events.length > 40) events.shift();
  if (kind === 'delete') text.pop(); else if (kind === 'enter') text.push({ ch: '\n', t }); else if (ch) text.push({ ch, t, x0: p.x, theme: look.theme });
  if (text.length > 120) text = text.slice(-90);
  const c = THEME[look.theme](p.x); spill.style.setProperty('--c', c); spill.style.setProperty('--x', `${p.x * 100}%`); if (loud) sound(code, true); wake();
}
let job = 0, mine = false, last = 0;
function take() { unlock(); last = now(); if (!mine || job < 0) { mine = true; text = []; } job = Math.abs(job) + 1; }      // человек начал печатать: показ замолкает
const wait = ms => new Promise(r => setTimeout(r, ms));
async function play(s, cps, loud) { const id = ++job; text = []; for (const ch of s) { if (id !== job) return false; const code = CHAR[ch.toLowerCase()]; if (code) { press(code, ch, loud); if (loud) setTimeout(() => sound(code, false), 70); } await wait(1000 / cps * mix(.8, 1.25, Math.random())); } return id === job; }
async function show() { for (let i = 0; !mine; i++) { if (!seen || document.hidden) { await wait(400); continue; } if (!await play(D.demo[i % D.demo.length], 7.5, false)) return; await wait(2600); } }

const own = e => e.target.closest?.('a, button, summary, video, input');
addEventListener('keydown', e => {
  if (e.metaKey || e.ctrlKey || e.altKey || !POS[e.code] || !seen) return; if (own(e) && (e.code === 'Space' || e.code === 'Enter')) return;
  if (['Space', 'Quote', 'Slash', 'Backspace'].includes(e.code)) e.preventDefault(); if (e.repeat) return;
  take(); press(e.code, e.key.length === 1 ? e.key : ''); });
addEventListener('keyup', e => { if (mine && seen && !e.metaKey && !own(e)) sound(e.code, false); });
const byPlace = D.scene.keys.map(([r, c, x, y]) => ({ x, y, code: Object.keys(POS).find(k => POS[k].row === r && Math.abs(POS[k].col - c) < .01) })).filter(k => k.code);
$('#keys').addEventListener('pointerdown', e => {
  const b = stage.getBoundingClientRect(), x = (e.clientX - b.left) / b.width, y = (e.clientY - b.top) / b.height, near = byPlace.map(k => [Math.hypot(k.x - x, (k.y - y) * .9), k.code]).sort((a, b) => a[0] - b[0])[0][1];
  take(); press(near, near === 'Space' ? ' ' : POS[near].ch ?? ''); setTimeout(() => sound(near, false), 90); });

// ---- пульт
const choose = (attr, el) => $$(`[data-${attr}]`).forEach(b => b.setAttribute('aria-pressed', b === el));
for (const attr of ['effect', 'theme', 'pack']) $$(`[data-${attr}]`).forEach(b => b.addEventListener('click', async () => {
  unlock(); mine = true; look[attr] = b.dataset[attr]; choose(attr, b); if (attr === 'pack') { look.mute = false; $('[data-mute]').setAttribute('aria-pressed', false); }
  const id = ++job; await load(look.pack).catch(() => {}); if (id === job) play(attr === 'pack' ? D.packs[look.pack] : b.textContent || b.title, 9, true); }));
$('[data-mute]').addEventListener('click', e => { look.mute = !look.mute; e.currentTarget.setAttribute('aria-pressed', look.mute); });

// ---- скачивание и отправка себе
fetch('https://api.github.com/repos/ogabek0201/keyrora/releases/latest').then(r => r.ok ? r.json() : 0).then(r => { const a = r && r.assets.find(a => a.name.endsWith('.zip')); if (a) $$('[data-download]').forEach(l => l.href = a.browser_download_url); }).catch(() => {});
$$('[data-download]').forEach(l => l.addEventListener('click', () => { $('.started').hidden = false; setTimeout(() => $('#install').scrollIntoView({ behavior: calm ? 'auto' : 'smooth' }), 350); }));
$$('[data-share]').forEach(b => b.addEventListener('click', async () => {
  const url = location.href.split(/[?#]/)[0]; try { if (navigator.share) { await navigator.share({ title: D.title, url }); return; } } catch (e) { if (e.name === 'AbortError') return; }
  try { await navigator.clipboard.writeText(url); $$('[data-share-note]').forEach(n => n.textContent = D.copied); } catch { prompt('', url); } }));

new IntersectionObserver(([e]) => { seen = e.intersectionRatio > .25; }, { threshold: [0, .25, .5] }).observe($('.hero'));
Object.assign(window, { keyrora: { press, play, look, draw, stop: () => { mine = true; job++; } } });
draw(); if (!calm && !location.search.includes('still')) setTimeout(show, 900);

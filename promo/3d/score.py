"""Сценарий ролика: музыка 120 ударов в минуту, печать попадает в долю.  python score.py en|ru <папка> <Resources/Sounds>

Пишет audio.wav и events.json. Кадры до 4-й и после 14-й секунды одинаковы для обоих языков.
"""
import json, os, subprocess, sys, wave
import numpy as np

LANG, OUT, PACKS = sys.argv[1:4]
R = 48000; BEAT = .5; S16 = BEAT / 4; S32 = BEAT / 8; BAR = 2.0
A, BUILD, DROP, SWITCH, MUSIC, DONE, END, DUR = 4.0, 13.5, 14.0, 20.0, 24.0, 28.0, 32.0, 38.0
rng = np.random.default_rng(4)
T = {'en': ('Every key makes light.', 'Type faster and it burns brighter.'), 'ru': ('Каждая клавиша светится.', 'Чем быстрее печатаешь, тем ярче.')}[LANG]

# ---- клавиши: ряд и место, как в программе (ширина ряда 14.5)
KEY = {c: (r, start + i) for s, start, r in (("`1234567890-=", 0, 1), ("qwertyuiop[]\\", 1.5, 2), ("asdfghjkl;'", 1.75, 3), ("zxcvbnm,./", 2.25, 4)) for i, c in enumerate(s)}
KEY.update({' ': (5, 4.25), '\n': (3, 12.75)})
RU = dict(zip("йцукенгшщзхъфывапролджэячсмитьбю", "qwertyuiop[]asdfghjkl;'zxcvbnm,.")); RU.update({'.': '/', ',': '/'})
events, texts, heat, last = [], [], 0., 0.
def press(t, ch, theme, effect, pack, gain=1., ru=False):
    global heat, last
    heat = min(1, heat * np.exp(-(t - last) / 1.5) + .1); last = t; k = ch.lower(); k = RU.get(k, k) if ru else k
    r, x = KEY[k]; kind = {' ': 'space', '\n': 'enter'}.get(k, 'normal')
    events.append(dict(t=round(t, 5), row=r, col=x, x=(x + (5 if k == ' ' else 1.75 if k == '\n' else 1) / 2) / 14.5, kind=kind, theme=theme, effect=effect, pack=pack, heat=round(heat, 3), gain=gain))
def line(times, text, theme, effect, pack, style, end, **k):
    for t, ch in zip(times, text): press(t, ch, theme, effect, pack, **k)
    texts.append(dict(text=text, times=[round(float(t), 5) for t in times], style=style, end=end))
def ramp(n, slow, mid):   # восьмые, потом шестнадцатые, потом тридцать вторые
    return np.array([BEAT / 2] * slow + [S16] * mid + [S32] * (n - slow - mid))

d = ramp(len(T[0]), 6, 99); line(A + np.concatenate([[0], np.cumsum(d)[:-1]]), T[0], 'neon', 'wave', 'holypanda', 'big', 8.0, ru=LANG == 'ru')
press(8.0, '\n', 'neon', 'wave', 'holypanda')
n = len(T[1]); d = ramp(n, 5, 12 if LANG == 'ru' else 13); start = BUILD - S16 - d.sum() + d[-1]; line(start + np.concatenate([[0], np.cumsum(d)[:-1]]), T[1], 'sunset', 'sparks', 'cream', 'big', DROP, ru=LANG == 'ru')
heat, last = 1., DROP
press(DROP, '\n', 'neon', 'wave', 'cream'); events[-1]['heat'] = 1.
for t0, word, th, fx, pack in ((DROP + .25, 'neon waves', 'neon', 'wave', 'cream'), (DROP + 2, 'sunset sparks', 'sunset', 'sparks', 'blackink'), (DROP + 4, 'ocean glow', 'ocean', 'glow', 'turquoise')):
    heat = max(heat, .75); line(t0 + np.arange(len(word)) * S16, word, th, fx, pack, 'word', DROP + 2 * (1 + int((t0 - DROP) // 2)))
for i, (name, pack, th, fx) in enumerate((('Holy Panda', 'holypanda', 'neon', 'wave'), ('Topre', 'topre', 'ocean', 'wave'), ('Blue Alps', 'bluealps', 'neon', 'sparks'), ('Buckling Spring', 'buckling', 'sunset', 'wave'))):
    step = S16 if len(name) < 8 else S16 / 1.5 if len(name) < 12 else S32
    heat = .7; line(SWITCH + i + np.arange(len(name)) * step, name, th, fx, pack, 'switch', SWITCH + i + 1)
heat = .3; press(DONE + .5, '\n', 'mono', 'wave', 'mxbrown')
heat = 1.; press(END, '\n', 'neon', 'wave', 'holypanda'); events[-1]['heat'] = 1.
heat = .5; line(END + .75 + np.arange(7) * .25, 'Keyrora', 'neon', 'wave', 'holypanda', 'logo', DUR + 9, gain=.8)
for t in (END + 2.5, END + 4): press(t, '\n', 'neon', 'wave', 'holypanda', gain=.8); events[-1]['heat'] = .8
marks = dict(a=A, build=BUILD, drop=DROP, switches=SWITCH, music=MUSIC, terminal=DONE, enter=DONE + .5, ok=DONE + 1.45, done=DONE + 1.5, end=END, dur=DUR)

# ---- звук
N = int(DUR * R); tt = np.arange(N) / R; note = lambda n: 440 * 2 ** ((n - 69) / 12)
def load(path):
    w = f'{OUT}/tmp.wav'; subprocess.run(['afconvert', '-f', 'WAVE', '-d', f'LEI16@{R}', '-c', '1', path, w], check=True)
    with wave.open(w) as f: s = np.frombuffer(f.readframes(f.getnframes()), np.int16).astype(np.float32) / 32768
    return s[max(0, np.argmax(np.abs(s) > np.abs(s).max() * .05) - 40):]
bank = {}
def sample(pack, name, down):
    if pack not in bank:
        d = {(side, f[:-4]): load(f'{PACKS}/{pack}/{side}/{f}') for side in ('press', 'release') for f in sorted(os.listdir(f'{PACKS}/{pack}/{side}'))}
        top = max(np.abs(v).max() for (s, _), v in d.items() if s == 'press')
        for k, v in d.items(): own = np.abs(v).max(); d[k] = v * (.7 * (1 if k[0] == 'press' else .7) * min(1, (own / top) ** .5) / own)
        bank[pack] = d
    d = bank[pack]; side = 'press' if down else 'release'; return d.get((side, name), d.get((side, 'GENERIC'), d.get((side, 'GENERIC_R2'))))
def bus(): return np.zeros((N, 2), np.float32)
def put(b, s, t, gain, pan=0.):
    i = int(t * R); s = s[:max(0, N - i)]; a = (pan + 1) * np.pi / 4
    b[i:i + len(s), 0] += s * gain * np.cos(a) * 1.414; b[i:i + len(s), 1] += s * gain * np.sin(a) * 1.414
def env(*p): return np.interp(tt, [q[0] for q in p], [q[1] for q in p])
def band(x, lo=None, hi=None):
    f, g = np.fft.rfft(x), np.fft.rfftfreq(len(x), 1 / R)
    if hi: f = f / (1 + (g / hi) ** 4)
    if lo: f = f * (g / lo) ** 4 / (1 + (g / lo) ** 4)
    return np.fft.irfft(f, len(x))
def sweep(x, fc, chunks=64):   # фильтр с движущейся частотой: склейка полос с перекрытием
    out = np.zeros(N); L = N // chunks; w = np.hanning(2 * L)
    for i in range(-1, chunks + 1):
        a = i * L; lo, hi = max(0, a), min(N, a + 2 * L)
        if hi - lo < 64: continue
        seg = np.zeros(2 * L); seg[lo - a:hi - a] = x[lo:hi]; seg *= np.sqrt(w); y = band(seg, hi=float(fc[min(N - 1, max(0, a + L))])) * np.sqrt(w); out[lo:hi] += y[lo - a:hi - a]
    return out

keys = bus()
for e in events:
    name = {'enter': 'ENTER', 'space': 'SPACE'}.get(e['kind']); pan = e['x'] * 1.2 - .6
    put(keys, sample(e['pack'], name or f"GENERIC_R{e['row'] - 1}", True), e['t'], .5 * e['gain'], pan); put(keys, sample(e['pack'], name or 'GENERIC', False), e['t'] + .07, .36 * e['gain'], pan)

CH = [[45, 57, 64, 67, 71, 76], [41, 57, 60, 64, 69, 76], [48, 55, 64, 67, 74, 79], [43, 55, 62, 69, 71, 74]]   # Am9 Fmaj7 Cadd9 Gadd9
def chord(b): return CH[b % 4] if b * BAR < END - .1 else CH[0]
saw = lambda f, ph=0.: 2 * ((f * tt + ph) % 1) - 1
raw = np.zeros((2, N))
for b in range(int(DUR / BAR) + 1):
    a = b * BAR; g = np.clip((tt - a) / .12, 0, 1) * np.clip((a + BAR + .12 - tt) / .16, 0, 1)
    if a >= END: g = np.clip((tt - END) / .02, 0, 1) if a == END else g * 0
    i0, i1 = int(max(0, a - .1) * R), int(min(DUR, a + BAR + .3 if a < END else DUR) * R)
    if i1 <= i0: continue
    for c in (0, 1):
        s = np.zeros(i1 - i0); t = tt[i0:i1]
        for j, m in enumerate(chord(b)[1:]):
            for v in range(4): s += 2 * ((note(m) * (1 + (v - 1.5) * .0032 * (1 if c else -1)) * t + v * .27 + c * .13 + j * .31) % 1) - 1
        raw[c, i0:i1] += s * g[i0:i1]
cut = np.exp(np.interp(tt, [0, 3.4, 4, 8, 8.05, 9.5, 13.4, 13.5, 14, 20, 20.05, 24, 24.05, 28, 28.1, 32, 32.05, 36, 38], np.log([140, 900, 420, 700, 2200, 600, 5200, 5200, 6500, 5200, 420, 520, 6000, 5200, 500, 700, 5200, 1100, 500])))
vol = env((0, 0), (.6, .5), (3.4, 1.05), (4, .55), (8, .6), (8.04, 1.15), (10, .7), (13.45, 1.2), (13.5, 0), (13.98, 0), (14, .95), (20, .95), (20.03, .42), (23.95, .42), (24, .95), (27.95, .95), (28.1, .5), (31.9, .55), (32, 1.25), (35, .9), (37.9, 0))
kicks = [DROP + i * BEAT for i in range(12)] + [MUSIC + i * BEAT for i in range(8)]
duck = np.ones(N)
for k in kicks: i = int(k * R); m = min(N - i, int(.34 * R)); duck[i:i + m] = np.minimum(duck[i:i + m], .18 + .82 * (np.arange(m) / m) ** 1.5)
pad = np.stack([sweep(raw[c], cut) for c in (0, 1)], 1) * (vol * duck)[:, None] * .030

drums, fxb, bass = bus(), bus(), bus()
x = np.arange(int(.5 * R)) / R; kick = np.sin(2 * np.pi * (47 * x + 7.5 * (1 - np.exp(-x * 38)))) * np.exp(-x * 7.5) + .35 * np.exp(-x * 900) * rng.uniform(-1, 1, len(x))
def noise(sec, lo, hi, dec): k = int(sec * R); return band(rng.uniform(-1, 1, k), lo, hi) * np.exp(-np.arange(k) / R * dec)
clap = noise(.35, 900, 7000, 17) + .5 * np.roll(noise(.35, 900, 7000, 40), int(.012 * R)); hat = noise(.09, 7500, 15000, 60); ohat = noise(.28, 6500, 14000, 14); snare = noise(.16, 500, 9000, 30)
for i, k in enumerate(kicks):
    put(drums, kick, k, .85); put(drums, ohat, k + BEAT / 2, .22, .15)
    if i % 2: put(drums, clap, k, .50)
    for h in (1, 3): put(drums, hat, k + h * S16, .20, -.3 if h == 1 else .3)
for i in range(16): put(drums, hat, 10 + i * BEAT / 2, .05 + .006 * i, .3 if i % 2 else -.3) if 10 + i * BEAT / 2 < 13.4 else None
t = 11.5
while t < 13.49: put(drums, snare, t, .05 + .30 * ((t - 11.5) / 2) ** 1.6); t += BEAT / 2 if t < 12.5 else S16 if t < 13 else S32     # дробь к удару
for i in range(4): put(drums, kick, SWITCH + i, .55)
def bnote(m, sec, dr=1.6): q = np.arange(int(sec * R)) / R; s = np.sin(2 * np.pi * note(m) * q) + .45 * band(2 * ((note(m) * q) % 1) - 1, hi=420); return np.tanh(s * dr) * np.minimum(1, q / .004) * np.minimum(1, (sec - q) / .03)
for a, b in ((DROP, SWITCH), (MUSIC, DONE)):
    t = a
    while t < b - .01:
        root = chord(int(t / BAR))[0] - 12
        for h, s in ((1, .19), (2, .11), (3, .11)): put(bass, bnote(root + (12 if h == 3 else 0), s), t + h * S16, .34)
        t += BEAT
for i in range(4): put(bass, bnote([33, 29, 36, 31][i], .9, 1.1) * np.exp(-np.arange(int(.9 * R)) / R * 2.2), SWITCH + i, .42)
for i in range(8): put(bass, bnote(33 if i < 4 else 29, .42, 1.) * np.exp(-np.arange(int(.42 * R)) / R * 6), A + i * BEAT, .22)
def pluck(m, sec=.55, dec=9): q = np.arange(int(sec * R)) / R; f = note(m); return (np.sin(2 * np.pi * f * q) + .4 * np.sin(4 * np.pi * f * q) * np.exp(-q * 8) + .15 * np.sin(6 * np.pi * f * q) * np.exp(-q * 14)) * np.exp(-q * dec) * np.minimum(1, q / .002)
pl = bus(); arp = [0, 2, 4, 3, 1, 4, 2, 3]
for a, b, g in ((8.0, 13.4, .10), (DROP, SWITCH, .13), (MUSIC, DONE, .15)):
    i = 0
    while a + i * S16 < b - .01: t = a + i * S16; c = chord(int(t / BAR + 1e-6)); put(pl, pluck(c[1:][arp[i % 8]] + 12), t, g * (.35 + .65 * min(1, (t - a) / 4) if a == 8 else 1) * (1 if i % 4 == 0 else .7), .5 if i % 2 else -.5); i += 1
q = np.arange(int(3 * R)) / R; boom = np.tanh(1.5 * np.sin(2 * np.pi * (36 * q + 9 * (1 - np.exp(-q * 16))))) * np.exp(-q * 1.7); crash = noise(2.6, 2500, 14000, 1.9)
for t, g in ((8.0, .55), (DROP, .85), (MUSIC, .5), (END, .95)): put(fxb, boom, t, g * .8); put(fxb, crash, t, g * .30, -.2); put(fxb, np.roll(crash, 211), t, g * .28, .2)
def riser(a, b, g):
    k = int((b - a) * R); u = np.arange(k) / k; n0 = rng.uniform(-1, 1, k); s = sum(band(n0, f * .7, f * 1.5) * np.exp(-((u - c) / .16) ** 2) for f, c in ((500, .1), (1100, .35), (2400, .6), (5200, .85), (9000, 1.)))
    f0 = np.cumsum(220 * 4 ** u) / R; put(fxb, (s + .10 * np.sin(2 * np.pi * f0)) * u ** 2, a, g)
riser(.5, 3.5, .30); riser(9.5, BUILD, .55); riser(22.8, MUSIC, .35); riser(30.6, END, .35)
for a in (16, 18): put(fxb, crash[:int(.9 * R)], a, .10)
bell = lambda m: pluck(m, 1.6, 3.2)
for t0 in (DONE + 1.5, DONE + 2.25):
    for j, m in enumerate((76, 81, 88)): put(pl, bell(m), t0 + j * .06, .20 - .03 * j, (j - 1) * .4)
for j, m in enumerate((69, 76, 79, 83, 84, 88, 93)): put(pl, bell(m), END + .75 + j * .25, .13, (j - 3) * .18)         # каждая буква названия получает ноту

k = int(1.6 * R); ir = np.stack([band(rng.normal(0, 1, k), 250, 7000) for _ in (0, 1)], 1) * np.exp(-np.arange(k) / R * 4.2)[:, None]; ir[:300] = 0; ir /= np.sqrt((ir ** 2).sum(0))
def reverb(b): L = 1 << int(np.ceil(np.log2(N + k))); return np.stack([np.fft.irfft(np.fft.rfft(b[:, c], L) * np.fft.rfft(ir[:, c], L), L)[:N] for c in (0, 1)], 1)
music = pad + drums * .75 + bass * .8 + (pl + reverb(pl) * .55) * duck[:, None] ** .5 + fxb * .8 + reverb(drums + fxb) * .10 + reverb(pad) * .25
mute = env((BUILD - .01, 1), (BUILD + .02, .10), (DROP - .012, .02), (DROP, 1)); music *= mute[:, None]       # вдох перед ударом
kg = env((0, 1), (9.4, 1), (9.6, 1.7), (13.9, 1.9), (14, 2.0), (20, 2.0), (20.02, 1.5), (24, 1.5), (28, 1.2), (31.9, 1.2), (32, .95), (38, .95))[:, None]
mix = music * .62 + (keys * 2.3 + reverb(keys) * .30) * kg
mix = np.tanh(mix * 1.25); mix *= .93 / np.abs(mix).max(); mix *= env((DUR - 1.2, 1), (DUR - .05, 0))[:, None]
with wave.open(f'{OUT}/audio.wav', 'wb') as f: f.setnchannels(2); f.setsampwidth(2); f.setframerate(R); f.writeframes((np.clip(mix, -1, 1) * 32767).astype('<i2').tobytes())

# ---- пульс клавиатуры считаем из самой музыки тем же способом, что программа
S = 2048; mono = (drums + bass * .8).mean(1); hz = R / S; bp, bt, pulse = 1e-3, 0., []
for fr in range(int((DONE - MUSIC + .6) * 60)):
    c = int((MUSIC + fr / 60) * R); blk = mono[c - S // 2:c + S // 2]; mag = np.abs(np.fft.rfft(blk * np.hanning(S))); b = mag[int(40 / hz):int(150 / hz) + 1].mean() / S
    bp = max(b, bp * .998, 1e-4); bt = max((b / bp) ** 2, bt * .78); pulse.append(round(float(bt), 3))
json.dump(dict(lang=LANG, events=events, texts=texts, marks=marks, beat=pulse), open(f'{OUT}/events.json', 'w'), ensure_ascii=False); os.remove(f'{OUT}/tmp.wav')
def db(a, b, x): s = x[int(a * R):int(b * R)]; return round(float(20 * np.log10(np.sqrt((s ** 2).mean()) + 1e-9)), 1)
print(LANG, 'keys', len(events), 'first B', round(texts[1]['times'][0], 3), 'last B', texts[1]['times'][-1])
for n, a, b in (('intro', 0, 4), ('A', 4, 8), ('build', 9.5, 13.5), ('drop', 14, 20), ('switches', 20, 24), ('music', 24, 28), ('done', 28, 32), ('end', 32, 38)): print(f'{n:9} mix {db(a, b, mix):6} music {db(a, b, music * .62):6} keys {db(a, b, keys * 2.3 * kg):6}')

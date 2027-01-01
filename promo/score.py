"""Сценарий ролика: по нему строятся и звук (audio.wav), и события для картинки (events.json).

    python score.py en|ru <папка> <Resources/Sounds>
"""
import json, os, subprocess, sys, wave
import numpy as np

LANG, OUT, PACKS = sys.argv[1:4]
R = 44100
rng = np.random.default_rng(4)
T = {
    'en': dict(a='Every key makes light.', b='Type faster and it burns brighter.', c='It hears your music, too.',
               sub='13 real switches, press and release', ok='All tests passed',
               tag='Free and open source, for Mac'),
    'ru': dict(a='Каждая клавиша зажигает свет.', b='Печатай быстрее, и он разгорится.', c='Музыку он тоже слышит.',
               sub='13 настоящих переключателей: нажатие и отпускание', ok='Все тесты пройдены',
               tag='Бесплатно, с открытым кодом, для Mac'),
}[LANG]

# ---- клавиши: ряд и место, как в программе (ширина ряда 14.5)
ROWS = [("§1234567890-=", 0, 1), ("qwertyuiop[]\\", 1.5, 2), ("asdfghjkl;'", 1.75, 3), ("zxcvbnm,./", 2.25, 4)]
KEY = {c: (r, start + i) for s, start, r in ROWS for i, c in enumerate(s)}
KEY.update({' ': (5, 4.25), '\n': (3, 12.75), '`': (1, 0)})
RU = dict(zip("йцукенгшщзхъфывапролджэячсмитьбю.", "qwertyuiop[]asdfghjkl;'zxcvbnm,./"))
SHIFT = {'$': '4', '&': '7', ':': ';', '_': '-'}


def key(c):
    c = c.lower()
    if LANG == 'ru' and c in RU and c not in '.,':
        c = RU[c]
    elif LANG == 'ru' and c in '.,':
        c = '/'
    return SHIFT.get(c, c)


WIDTH = {' ': 5, '\n': 1.75}
events, texts, heat, last = [], [], 0.0, 0.0


def press(t, ch, theme, effect, pack, show=True):
    global heat, last
    heat = min(1, heat * np.exp(-(t - last) / 1.5) + 0.1)
    last = t
    k = key(ch)
    r, x = KEY[k]
    kind = {' ': 'space', '\n': 'enter'}.get(k, 'normal')
    events.append(dict(t=round(t, 4), row=r, col=x, x=(x + WIDTH.get(k, 1) / 2) / 14.5, kind=kind, theme=theme, effect=effect,
                       pack=pack, heat=round(heat, 3), show=show))


def line(t, text, cps, theme, effect, pack, style='big', enter=True, hold=.8):
    """Печатает строку, cps может меняться от начала к концу. Возвращает время конца."""
    a, b = cps if isinstance(cps, tuple) else (cps, cps)
    times = []
    for i, ch in enumerate(text):
        times.append(round(t, 4))
        press(t, ch, theme, effect, pack)
        speed = a + (b - a) * min(1, i / max(1, len(text) - 1)) ** .8
        t += (1 + rng.uniform(-.28, .28) + (.35 if ch in ',.' else 0)) / speed
    item = dict(text=text, times=times, style=style)
    texts.append(item)
    t += hold
    if enter:
        press(t, '\n', theme, effect, pack)
    item['end'] = round(t, 4)
    return t


marks = {}
t = line(.9, T['a'], (5.5, 9.5), 'neon', 'wave', 'holypanda', hold=.85)
t = line(t + .75, T['b'], (7, 19), 'sunset', 'sparks', 'cream', hold=.6)
t = line(t + .75, T['c'], 11, 'ocean', 'glow', 'topre', enter=False, hold=.1)
BEAT = 60 / 118
marks['music'] = round(t + .15, 4)
marks['musicEnd'] = round(marks['music'] + BEAT * 8, 4)
texts[-1]['end'] = marks['musicEnd']
t = marks['musicEnd'] + .25
marks['switches'] = round(t, 4)
for name, pack, theme, fx in (('Holy Panda', 'holypanda', 'neon', 'wave'), ('Topre', 'topre', 'ocean', 'wave'),
                              ('Blue Alps', 'bluealps', 'neon', 'sparks'), ('Buckling Spring', 'buckling', 'sunset', 'wave')):
    old = LANG
    LANG = 'en'
    t = line(t, name, 13, theme, fx, pack, style='switch', enter=False, hold=.42)
    LANG = old
marks['switchesEnd'] = round(t, 4)
LANG, old = 'en', LANG
t = line(t + .3, 'npm test && open -g keyrora://done', 19, 'mono', 'wave', 'mxbrown', style='term', hold=.25)
LANG = old
marks['ok'] = round(t + .55, 4)
marks['done'] = round(t + .75, 4)          # два зелёных импульса, как keyrora://done
texts[-1]['end'] = marks['termEnd'] = round(t + 2.6, 4)
marks['logo'] = round(t + 3.0, 4)
events.append(dict(t=marks['logo'], row=3, col=8.75, x=.638, kind='normal', theme='neon', effect='none', pack='holypanda', heat=1, show=True))
DUR = marks['logo'] + 4.6

# ---- звук
N = int(DUR * R)


def load(path):
    w = f'{OUT}/tmp.wav'
    subprocess.run(['afconvert', '-f', 'WAVE', '-d', 'LEI16@44100', '-c', '1', path, w], check=True)
    with wave.open(w) as f:
        s = np.frombuffer(f.readframes(f.getnframes()), np.int16).astype(np.float32) / 32768
    first = np.argmax(np.abs(s) > np.abs(s).max() * .05)
    return s[max(0, first - 40):]


bank = {}


def sample(pack, name, down):
    if pack not in bank:
        d = {}
        for side in ('press', 'release'):
            for f in sorted(os.listdir(f'{PACKS}/{pack}/{side}')):
                d[side, f[:-4]] = load(f'{PACKS}/{pack}/{side}/{f}')
        top = max(np.abs(v).max() for (s, _), v in d.items() if s == 'press')
        for k, v in d.items():
            own = np.abs(v).max()
            d[k] = v * (.7 * (1 if k[0] == 'press' else .7) * min(1, (own / top) ** .5) / own)
        bank[pack] = d
    return bank[pack]['press' if down else 'release', name]


def put(bus, s, t, gain, pan=0.0):
    i = int(t * R)
    s = s[:max(0, N - i)]
    a = (pan + 1) * np.pi / 4
    bus[i:i + len(s), 0] += s * gain * np.cos(a) * 1.414
    bus[i:i + len(s), 1] += s * gain * np.sin(a) * 1.414


keys = np.zeros((N, 2), np.float32)
for e in events:
    name = {'enter': 'ENTER', 'space': 'SPACE'}.get(e['kind'])
    pan = e['x'] * 1.2 - .6
    put(keys, sample(e['pack'], name or f"GENERIC_R{e['row'] - 1}", True), e['t'], .5, pan)
    put(keys, sample(e['pack'], name or 'GENERIC', False), e['t'] + .075, .42, pan)

tt = np.arange(N) / R


def tone(f, kind='saw', detune=0.0):
    ph = np.cumsum(np.full(N, f * (1 + detune))) / R
    return 2 * (ph % 1) - 1 if kind == 'saw' else np.sin(2 * np.pi * ph)


def low(x, fc):
    a = 1 - np.exp(-2 * np.pi * np.asarray(fc) / R)
    f, g = np.fft.rfft(x), np.fft.rfftfreq(len(x), 1 / R)
    return np.fft.irfft(f / (1 + (g / float(np.mean(fc))) ** 4), len(x))


def env(points):
    return np.interp(tt, [p[0] for p in points], [p[1] for p in points])


mus = np.zeros((N, 2), np.float32)
M0, M1, L0 = marks['music'], marks['musicEnd'], marks['logo']
note = lambda n: 440 * 2 ** ((n - 69) / 12)
bar = BEAT * 4
chords = [[57, 64, 67, 71, 72], [53, 60, 64, 67, 69], [48, 55, 64, 67, 74], [55, 59, 62, 69, 74]]
start = M0 - bar * int(M0 / bar + 1)
i = 0
while start + i * bar < DUR:
    a = start + i * bar
    c = chords[i % 4]
    if a + bar > L0 - .2:
        c = [45, 57, 64, 71, 72, 76]
    gate = np.clip((tt - a) / .35, 0, 1) * np.clip((a + bar + .45 - tt) / .5, 0, 1)
    if gate.max() > 0:
        for ch, sgn in ((0, 1), (1, -1)):
            pad = sum(tone(note(n), 'saw', sgn * d) for n in c for d in (.0016, -.0022))
            mus[:, ch] += (low(pad, 900) * gate * .010).astype(np.float32)
    i += 1
mus *= env([(0, 0), (2, .55), (M0 - .2, .75), (M0, 1.25), (M1, 1.25), (M1 + .5, .7), (L0 - .1, .6), (L0 + .05, 1.7), (DUR - 1.2, 1), (DUR, 0)])[:, None].astype(np.float32)

beat = np.zeros((N, 2), np.float32)
n = int(.42 * R)
x = np.arange(n) / R
kick = np.sin(2 * np.pi * (48 * x + 9 * (1 - np.exp(-x * 34)))) * np.exp(-x * 9)
hat = np.diff(rng.uniform(-1, 1, 3001)) * np.exp(-np.arange(3000) / 420)
snare = (np.diff(rng.uniform(-1, 1, 9001)) * np.exp(-np.arange(9000) / 1900) + .5 * np.sin(2 * np.pi * 190 * np.arange(9000) / R) * np.exp(-np.arange(9000) / 1500))
arp = [69, 76, 79, 84, 83, 79, 76, 72, 65, 72, 76, 81, 79, 76, 72, 69]
for b in range(8):
    tb = M0 + b * BEAT
    put(beat, kick, tb, .62)
    if b % 2:
        put(beat, snare, tb, .13)
    bass = np.sin(2 * np.pi * note(33 if b < 4 else 29) * x[:int(.36 * R)]) * np.exp(-x[:int(.36 * R)] * 5)
    put(beat, bass, tb + BEAT / 2, .30)
    for h in range(4):
        put(beat, hat, tb + h * BEAT / 4, .05 if h % 2 else .09, .3)
        m = int(.5 * R)
        y = np.arange(m) / R
        f = note(arp[(b * 4 + h) % 16])
        pluck = (np.sin(2 * np.pi * f * y) + .35 * np.sin(4 * np.pi * f * y)) * np.exp(-y * 11)
        put(beat, pluck, tb + h * BEAT / 4, .085, -.45 if h % 2 else .45)
# удар и отзвук на логотипе
boom = np.sin(2 * np.pi * (41 * np.arange(R * 2) / R + 7 * (1 - np.exp(-np.arange(R * 2) / R * 20)))) * np.exp(-np.arange(R * 2) / R * 2.4)
put(beat, boom, L0, .55)
for j, nn in enumerate((69, 76, 81, 88)):
    y = np.arange(R * 2) / R
    put(beat, np.sin(2 * np.pi * note(nn) * y) * np.exp(-y * 2.6), L0 + .05 + j * .07, .06, (j - 1.5) * .35)

ir_n = int(.9 * R)
ir = rng.normal(0, 1, (ir_n, 2)) * np.exp(-np.arange(ir_n) / R * 7)[:, None]
ir[:200] = 0
ir /= np.sqrt((ir ** 2).sum(0))


def reverb(b):
    L = 1 << int(np.ceil(np.log2(N + ir_n)))
    return np.stack([np.fft.irfft(np.fft.rfft(b[:, c], L) * np.fft.rfft(ir[:, c], L), L)[:N] for c in (0, 1)], 1)


mix = keys * 2.6 + reverb(keys) * .32 + mus * .9 + (beat + reverb(beat) * .16) * .5
mix = np.tanh(mix * 1.15) / np.tanh(1.15)
mix *= .89 / np.abs(mix).max()
with wave.open(f'{OUT}/audio.wav', 'wb') as f:
    f.setnchannels(2); f.setsampwidth(2); f.setframerate(R)
    f.writeframes((np.clip(mix, -1, 1) * 32767).astype('<i2').tobytes())

# ---- пульс клавиатуры считаем из самой музыки тем же способом, что программа
S = 2048
mono = (mus + beat * .8).mean(1)
hz = R / S
bp, bt, pulse = 1e-3, 0.0, []
for fr in range(int((M1 - M0 + .6) * 60)):
    c = int((M0 + fr / 60) * R)
    blk = mono[max(0, c - S // 2):c + S // 2]
    if len(blk) < S:
        break
    mag = np.abs(np.fft.rfft(blk * np.hanning(S)))
    b = mag[int(40 / hz):int(150 / hz) + 1].mean() / S
    bp = max(b, bp * .998, 1e-4)
    bt = max((b / bp) ** 2, bt * .78)
    pulse.append(round(float(bt), 3))

json.dump(dict(lang=LANG, dur=round(DUR, 3), events=events, texts=texts, marks=marks, beat=pulse, copy=T), open(f'{OUT}/events.json', 'w'), ensure_ascii=False)
os.remove(f'{OUT}/tmp.wav')
print(LANG, 'duration', round(DUR, 2), 's, keys', len(events), marks)

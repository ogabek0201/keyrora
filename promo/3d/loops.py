"""Сцены для картинок эффектов в README: python loops.py <build/3d> — пишет <build/3d>/loop-<имя>/events.json
Всё повторяется с периодом period, поэтому кадры второго периода замыкаются без шва.
"""
import json, os, sys
B = sys.argv[1]; ROWS = (('qwertyuiop', 1.5, 2), ('asdfghjkl', 1.75, 3), ('zxcvbnm', 2.25, 4)); KEY = {c: (r, s + i) for t, s, r in ROWS for i, c in enumerate(t)}; KEY[' '] = (5, 4.25)
beat = json.load(open(f'{B}/en/events.json'))['beat']
#        слово, тема, период, камера: угол, расстояние, высота, качание, цель, объектив, свет студии
SC = {'wave': ('neon waves', 'neon', 3., (0, .66, .215, 3, (0, .035, .088), 50, .8)), 'sparks': ('sunset sparks', 'sunset', 3., (-32, .74, .23, 3, (0, .030, .080), 50, .65)),
      'glow': ('ocean glow', 'ocean', 3., (28, .74, .27, 3, (0, .030, .078), 50, .65)), 'music': ('', 'neon', 2., (-22, .74, .28, 3, (0, .026, .076), 50, .45))}
for name, (word, theme, P, cam) in SC.items():
    ev, tx, FAR = [], [], 1e4; dur = 3 * P
    for c in range(3):
        ts = [round(c * P + .15 + i * .155, 5) for i in range(len(word))]
        for t, ch in zip(ts, word):
            r, x = KEY[ch]; ev.append(dict(t=t, row=r, col=x, x=(x + (5 if ch == ' ' else 1) / 2) / 14.5, kind='space' if ch == ' ' else 'normal', theme=theme, effect=name, pack='', heat=.85, gain=1))
        if word: tx.append(dict(text=word, times=ts, style='word', end=(c + 1) * P))
    M = dict(a=-100, build=-100, drop=-100, switches=FAR, music=FAR, terminal=FAR, enter=FAR, ok=FAR, done=FAR, end=FAR, dur=dur)
    if name == 'music': M.update(switches=-60, music=0, terminal=FAR, drop=-100)
    d = f'{B}/loop-{name}'; os.makedirs(d, exist_ok=True); json.dump(dict(lang='en', events=ev, texts=tx, marks=M, beat=beat[:120] * 4, cam=cam, period=P), open(f'{d}/events.json', 'w')); print(name, len(ev), 'events', dur, 's')

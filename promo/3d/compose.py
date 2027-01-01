"""Обработка кадров и титры: python compose.py <raw> <папка языка> <out jpg> <Nunito.ttf> [номера кадров через запятую]
raw: папка с общими кадрами; свои кадры языка лежат в <папка языка>/raw и имеют приоритет.
"""
import json, os, sys
from multiprocessing import Pool
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from grade import grade
RAW, DIR, OUT, FONT = sys.argv[1:5]; D = json.load(open(f'{DIR}/events.json')); M = D['marks']; RU = D['lang'] == 'ru'; FPS = 30
def font(size, w):
    f = ImageFont.truetype(FONT, size); f.set_variation_by_axes([w]); return f
S = 1.0
SW = '13 настоящих переключателей' if RU else '13 real mechanical switches'
CAPS = [  # начало, конец, заголовок, подпись
    (M['drop'] + .75, M['switches'] - .1, 'Три эффекта.\nЧетыре темы.' if RU else 'Three effects.\nFour themes.', 'Каждое нажатие – как хочешь ты' if RU else 'Make every press yours'),
    *[(M['switches'] + i + .02, M['switches'] + i + 1, n, SW) for i, n in enumerate(('Holy Panda', 'Topre', 'Blue Alps', 'Buckling Spring'))],
    (M['music'] + .25, M['terminal'] - .1, 'Пульсирует под музыку' if RU else 'Pulses to your music', 'Клавиатура бьётся вместе с басом' if RU else 'The keyboard follows the bass'),
    (M['terminal'] + 1.0, M['end'] - .15, 'Подаст знак, когда всё готово' if RU else 'Tells you when it’s done', 'Сборка, тесты, Claude Code' if RU else 'Builds, tests, Claude Code')]
smooth = lambda k: (lambda k: k * k * (3 - 2 * k))(min(1, max(0, k)))
def layer(t, size):
    """Титры: белый текст и мягкая тень под ним."""
    W, H = size; txt = Image.new('RGBA', size, (0, 0, 0, 0)); d = ImageDraw.Draw(txt); shade = 0
    def put(x, y, s, f, col, a, anchor='ls'): d.text((x, y), s, font=f, fill=(*col, int(255 * a)), anchor=anchor)
    for a, b, head, sub in CAPS:
        if a <= t < b:
            sw = b - a < 1.01; k = smooth((t - a) / (.10 if sw else .35)) * (1 if sw else smooth((b - t) / .25)); y = (1 - k) * 16; shade = max(shade, k)
            if '\n' in head:      # титр справа от ноутбука
                shade = 0; put(1300, 420 + y, head.split('\n')[0], font(74, 800), (255, 255, 255), k); put(1300, 508 + y, head.split('\n')[1], font(74, 800), (255, 255, 255), k); put(1304, 572 + y, sub, font(33, 700), (178, 188, 224), k); continue
            put(112, 962 + y, head, font(88 if sw else 74, 800), (255, 255, 255), k); put(116, 1016 + y, sub, font(33, 700), (178, 188, 224), k)
    e = t - M['end']
    if e > 2.7:
        k = smooth((e - 2.7) / .5); put(W / 2, 958 + (1 - k) * 14, 'Бесплатно и с открытым кодом. Для Mac.' if RU else 'Free and open source. For Mac.', font(50, 800), (255, 255, 255), k, 'ms')
        k = smooth((e - 3.1) / .5); put(W / 2, 1012 + (1 - k) * 14, 'github.com/ogabek0201/keyrora', font(33, 700), (79, 233, 200), k, 'ms')
    return txt, shade
def one(f):
    t = f / FPS; own = f'{DIR}/raw/{f:05d}.png'; im = Image.open(own if os.path.exists(own) else f'{RAW}/{f:05d}.png'); im = im.convert('RGB')
    if im.size != (1920, 1080): im = im.resize((1920, 1080), Image.LANCZOS)
    txt, shade = layer(t, im.size); a = np.asarray(im, np.float32)
    if shade: h, w = a.shape[:2]; y, x = np.mgrid[0:h, 0:w]; a = a * (1 - .88 * shade * np.clip(1 - x / 1250, 0, 1) ** .8 * np.clip((y / h - .60) / .32, 0, 1) ** 1.2)[..., None]
    im = grade(Image.fromarray(a.astype('uint8')), seed=f, bloom=.42, vignette=.26, noise=.9); im.paste(txt, (0, 0), txt)
    k = smooth((M['dur'] - .05 - t) / .7)      # уход в чёрное; первый кадр сразу яркий, он же обложка
    if k < 1: im = Image.eval(im, lambda v: int(v * k))
    im.save(f'{OUT}/{f:05d}.jpg', quality=97, subsampling=0)
if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True); fs = [int(v) for v in sys.argv[5].split(',')] if len(sys.argv) > 5 else range(round(M['dur'] * FPS))
    with Pool(8) as p:
        for _ in p.imap_unordered(one, fs, 4): pass
    print(OUT, len(fs), 'frames')

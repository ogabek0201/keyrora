"""Рисует логотип Keyrora: клавиша K, внутри которой северное сияние.

    python3 -m venv /tmp/v && /tmp/v/bin/pip install numpy pillow
    /tmp/v/bin/python Tools/logo.py Resources/Icon

icon.png для крупных размеров, icon-small.png для 16 и 32 точек: рамка тоньше, буква крупнее.
"""
import sys
import numpy as np
from PIL import Image

N = 2048
K = N / 1024
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
X, Y = (xx + .5) / K, (yy + .5) / K


def blur(a, s):
    if a.ndim == 3:
        return np.stack([blur(a[..., i], s) for i in range(a.shape[2])], -1)
    f, g = np.fft.rfftfreq(N)[None, :], np.fft.fftfreq(N)[:, None]
    return np.fft.irfft2(np.fft.rfft2(a) * np.exp(-2 * (np.pi * s * K) ** 2 * (f**2 + g**2)), s=(N, N)).astype(np.float32)


def squircle(cx, cy, w, h, r, p=2.5):
    dx, dy = np.abs(X - cx) - w / 2, np.abs(Y - cy) - h / 2
    qx, qy = np.maximum(dx + r, 0), np.maximum(dy + r, 0)
    return np.where((qx > 0) & (qy > 0), (qx**p + qy**p) ** (1 / p) - r, np.maximum(dx, dy))


def cover(d, soft=.6):
    return np.clip(.5 - d / (2 * soft), 0, 1)


def stroke(ax, ay, bx, by, w):
    dx, dy = bx - ax, by - ay
    t = np.clip(((X - ax) * dx + (Y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
    return np.hypot(X - ax - t * dx, Y - ay - t * dy) - w / 2


def letter(cx, cy, s, w):
    def seg(a, b, c, d):
        return stroke(cx + a * s, cy + b * s, cx + c * s, cy + d * s, w)
    return np.minimum(np.minimum(seg(-.36, -.5, -.36, .5), seg(-.33, .14, .36, -.5)), seg(-.05, -.10, .40, .5))


def color(h):
    return np.array([int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)], np.float32) ** 2.2


def ramp(t, stops):
    cs = np.array([color(c) for _, c in stops])
    return np.stack([np.interp(np.clip(t, 0, 1), [p for p, _ in stops], cs[:, i]) for i in range(3)], -1).astype(np.float32)


def over(base, top, a):
    return base * (1 - a[..., None]) + top * a[..., None]


AURORA = [(0, '#7CFFB8'), (.28, '#2FF0C0'), (.5, '#2BB6FF'), (.75, '#8A5BFF'), (1, '#FF5FC8')]


def rays(mask, length, seed):
    """Свет поднимается от ленты вверх лучами разной длины."""
    rnd, x, n = np.random.default_rng(seed), np.arange(N) / K, np.zeros(N)
    for s, w in ((70, 1), (26, .8), (10, .45)):
        v = rnd.random(int(1024 / s) + 3)
        i = (x / s).astype(int)
        f = x / s - i
        f = f * f * (3 - 2 * f)
        n += w * (v[i] * (1 - f) + v[i + 1] * f)
    n /= 2.25
    fall = np.exp(-1 / (length * (.25 + 1.5 * n**1.6) * K)).astype(np.float32)
    out, acc = np.zeros_like(mask), np.zeros(N, np.float32)
    for y in range(N - 1, -1, -1):
        acc = np.maximum(acc * fall, mask[y])
        out[y] = acc
    return out * (.45 + .9 * n).astype(np.float32)[None, :]


def sky():
    c = ramp((Y - 100) / 824, [(0, '#0b0b26'), (.6, '#141a44'), (1, '#12304e')])
    for seed, y0, waves, thick, length, power in (
            (3, 600, ((58, 760, .4), (20, 310, 1.2)), 9, 170, .8),
            (11, 720, ((70, 900, 2.6), (24, 360, .3)), 11, 210, 1.15)):
        y = y0 + sum(a * np.sin(X / p * 2 * np.pi + ph) for a, p, ph in waves)
        m = np.exp(-((Y - y) / thick) ** 2).astype(np.float32)
        light = ramp((y - Y) / 430, AURORA)
        c = c + light * (rays(m, length, seed) * power * (Y < y + 30))[..., None] + blur(light * (m * power)[..., None], 20) * .7
    return c


def draw(small=False):
    fy, fw, fh, fr = (486, 728, 712, 168) if small else (470, 650, 636, 146)
    size, width, ky = (430, 104, 480) if small else (338, 70, 470)
    body, face, k = squircle(512, 512, 824, 824, 190), squircle(512, fy, fw, fh, fr), letter(512, ky, size, width)
    a, mk = cover(body), cover(k)

    c = ramp((Y - 100) / 824, [(0, '#3a3868'), (1, '#0c0b1c')])
    c += (np.exp(-((body + 3) / 3.2) ** 2) * np.clip(1 - (Y - 100) / 420, 0, 1) * .4)[..., None] * color('#b9b6ff')
    c *= (1 - .5 * np.clip((Y - (fy + fh / 2 - 60)) / 150, 0, 1))[..., None]
    c *= (1 - .5 * np.exp(-np.clip(face, 0, None) / 20) * (face > 0))[..., None]

    s = sky() * .85
    s += (np.exp(-((face + 2.6) / 2.6) ** 2) * np.clip(.35 + (Y - 160) / 700, 0, 1) * .5)[..., None] * color('#d6d3ff')
    s *= (1 - .6 * blur(mk, 18))[..., None]
    c = over(c, s, cover(face))

    c = c / (1 + np.clip(c - .75, 0, None) * .6)
    c = over(c, ramp((Y - 280) / 390, [(0, '#ffffff'), (1, '#e6fff4')]), mk)
    rgb = np.clip(c, 0, 1) ** (1 / 2.2)
    shadow = np.roll(blur(a, 11), int(10 * K), 0) * .33 * (1 - a)
    alpha = np.clip(a + shadow, 0, 1)
    rgb *= (a / np.maximum(alpha, 1e-6))[..., None]
    px = (np.dstack([rgb, alpha]) * 255 + .5).astype(np.uint8)
    return Image.fromarray(px).resize((1024, 1024), Image.LANCZOS)


if __name__ == '__main__':
    out = sys.argv[1]
    draw().save(f'{out}/icon.png', optimize=True)
    draw(small=True).save(f'{out}/icon-small.png', optimize=True)

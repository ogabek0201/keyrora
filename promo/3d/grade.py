"""Обработка кадра как у камеры: мягкое свечение ярких мест, виньетка, лёгкое зерно.  python grade.py вход.png выход.png"""
import sys, numpy as np
from PIL import Image, ImageFilter
def grade(im, seed=0, bloom=.34, vignette=.30, noise=1.1):
    a = np.asarray(im.convert('RGB'), np.float32) / 255; h, w = a.shape[:2]
    lum = a.max(2, keepdims=True); hot = a * np.clip((lum - .42) / .5, 0, 1); src = Image.fromarray((hot * 255).astype('uint8')); g = np.zeros_like(a)
    for r, k in ((w / 380, .45), (w / 110, .33), (w / 34, .22)): g += k * np.asarray(src.filter(ImageFilter.GaussianBlur(r)), np.float32) / 255
    a = 1 - (1 - a) * (1 - bloom * g)
    y, x = np.mgrid[0:h, 0:w]; d = np.hypot((x - w / 2) / (w / 2), (y - h / 2) / (h / 2)) / 1.414
    a *= (1 - vignette * np.clip((d - .45) / .55, 0, 1) ** 2)[..., None]
    a += np.random.default_rng(seed).normal(0, noise / 255, (h, w, 1))
    return Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype('uint8'))
if __name__ == '__main__': grade(Image.open(sys.argv[1])).save(sys.argv[2])

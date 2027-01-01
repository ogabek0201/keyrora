"""Собирает живые картинки: python webp.py <build/3d> <docs> [имена через запятую]"""
import os, subprocess, sys, tempfile
from multiprocessing import Pool
from PIL import Image
from grade import grade
B, DOCS = sys.argv[1:3]; ONLY = sys.argv[3].split(',') if len(sys.argv) > 3 else None
def hero(a): src, dst = a; Image.open(src).convert('RGB').resize((1200, 675), Image.LANCZOS).save(dst, compress_level=1); return dst
def loop(a): src, dst = a; grade(Image.open(src).convert('RGB'), bloom=.42, vignette=.26, noise=0).resize((840, 472), Image.LANCZOS).save(dst, compress_level=1); return dst
def build(name, fn, files, q):
    if ONLY and name not in ONLY: return
    with tempfile.TemporaryDirectory() as t, Pool(6) as p:
        fs = p.map(fn, [(f, f'{t}/{i:04d}.png') for i, f in enumerate(files)])
        # -kmax 1: каждый кадр целиком, иначе на тёмном фоне остаются следы прошлых кадров
        subprocess.run(['img2webp', '-loop', '0', '-kmin', '0', '-kmax', '1', '-lossy', '-q', str(q), '-m', '4', '-d', '33', *fs, '-o', f'{DOCS}/{name}.webp'], check=True, capture_output=True)
    print(name, len(files), 'frames', os.path.getsize(f'{DOCS}/{name}.webp') // 1024, 'KB', flush=True)
if __name__ == '__main__':
    for l, end in (('en', 285), ('ru', 285)): build(f'hero-{l}', hero, [f'{B}/{l}/out/{i:05d}.jpg' for i in range(18, end)], 58)      # крышка, первые нажатия, большая волна
    for n in ('wave', 'sparks', 'glow', 'music'): d = f'{B}/loop-{n}/raw'; build(n, loop, [f'{d}/{f}' for f in sorted(os.listdir(d)) if f.endswith('.png')] if os.path.isdir(d) else [], 60) if os.path.isdir(d) else None

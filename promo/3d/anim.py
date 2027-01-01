"""Ролик по кадрам. Берёт сцену из macbook.py, события из events.json и готовые кадры экрана.

    blender -b --factory-startup -P anim.py -- --norender --dir build/3d/en --screens build/3d/en/screens --out build/3d/en/raw --range 0:1140 [--only 12,40] [--samples 96] [--scale 100]
"""
import os, sys
exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'macbook.py')).read(), 'macbook.py', 'exec'))
FPS = 30; D_ = json.load(open(arg('dir', '') + '/events.json')); M = D_['marks']; EV = D_['events']; OUT = os.path.abspath(arg('out', '')); SCR = os.path.abspath(arg('screens', '')); os.makedirs(OUT, exist_ok=True)
clamp = lambda v, a=0., b=1.: min(b, max(a, v)); mix = lambda a, b, k: a + (b - a) * k
def smooth(k): k = clamp(k); return k * k * k * (k * (6 * k - 15) + 10)
def out(k): return 1 - (1 - clamp(k)) ** 4
out2 = lambda k: 1 - (1 - clamp(k)) ** 2
soft = lambda k: clamp(k) * .55 + smooth(k) * .45      # медленный ход без остановок по краям

# ---- подсветка: одна зона, формула из приложения
def light(t):
    L = 0.; shot = max([s[0] for s in SHOTS if s[0] <= t + 1e-6])
    for e in EV:
        a = t - e['t']
        if 0 <= a <= .42 and (e['t'] >= shot or shot < M['drop']): p = .35 + .65 * e['heat']; L = max(L, p if a < .07 else p * (1 - (a - .07) / .35))
    if M['music'] <= t < M['terminal']: L = max(L, D_['beat'][min(len(D_['beat']) - 1, int((t - M['music']) * 60))])
    for d in (0, .75):
        a = t - M['done'] - d
        if 0 <= a < .7: L = max(L, clamp(a / .12) if a < .35 else 1 - (a - .35) / .35)
    return L

# ---- камеры: (начало, конец, свет студии, путь(u) -> где, куда, объектив, диафрагма)
def path(a, b, ease=soft): return lambda u: tuple(tuple(mix(p, q, ease(u)) for p, q in zip(x, y)) if isinstance(x, tuple) else mix(x, y, ease(u)) for x, y in zip(a, b))
def orbit(a0, a1, r0, r1, z0, z1, tgt, lens, f, ease=soft):
    def go(u): k = ease(u); a = math.radians(mix(a0, a1, k)); r = mix(r0, r1, k); return ((r * math.sin(a), -r * math.cos(a), mix(z0, z1, k)), tgt, lens, f)
    return go
SHOTS = [
    (0.0, 3.5, .22, path(((-.66, -.52, .090), (.0, -.005, .062), 52, 9), ((-.46, -.72, .20), (.0, .0, .088), 52, 11), out2)),              # крышка открывается, свет разливается по столу
    (3.5, 5.75, .45, path(((-.150, -.150, .076), (-.052, .036, .012), 48, 13), ((-.090, -.165, .080), (.000, .034, .012), 48, 13))),      # макро: первые нажатия
    (5.75, 8.0, .55, path(((-.05, -.30, .17), (-.004, .03, .018), 45, 7), ((0, -.72, .25), (0, .035, .094), 52, 11), smooth)),         # подъём от клавиш к экрану
    (8.0, 9.5, .75, path(((0, -.72, .25), (0, .035, .094), 52, 11), ((0, -.84, .30), (0, .03, .090), 52, 11), out)),                      # Enter: большая волна
    (9.5, 14.0, .5, path(((.42, -.60, .25), (.01, .03, .070), 50, 8), ((.20, -.40, .155), (.012, .075, .072), 44, 8), lambda k: clamp(k) ** 1.7)),   # разгон
    (14.0, 16.0, .85, path(((0, -.52, .17), (0, .07, .100), 40, 10), ((0, -.80, .25), (0, .03, .090), 50, 11), out)),                     # удар
    (16.0, 18.0, .6, path(((-.62, -.36, .135), (.0, .035, .092), 48, 11), ((-.52, -.52, .18), (.0, .035, .090), 48, 11))),                    # искры сбоку
    (18.0, 20.0, .6, path(((.10, -.50, .66), (.0, .060, .072), 42, 11), ((-.02, -.62, .55), (.0, .065, .078), 42, 11))),                      # сияние сверху
    (20.0, 21.0, .5, path(((.115, -.170, .098), (.012, .032, .012), 48, 14), ((.092, -.165, .094), (.004, .032, .012), 48, 14))),
    (21.0, 22.0, .5, path(((-.225, -.075, .100), (-.036, .046, .012), 48, 16), ((-.212, -.095, .104), (-.026, .046, .012), 48, 16))),
    (22.0, 23.0, .5, path(((-.004, .001, .30), (-.004, .015, .0), 45, 8), ((.004, .001, .272), (.004, .015, .0), 45, 8))),
    (23.0, 24.0, .5, path(((.235, -.085, .104), (.034, .044, .012), 48, 16), ((.214, -.110, .108), (.024, .044, .012), 48, 16))),
    (24.0, 28.0, .30, orbit(-50, 34, .90, .82, .46, .30, (0, .02, .088), 48, 11)),                                                     # музыка: облёт
    (28.0, 32.0, .35, path(((.04, -.50, .21), (.0, .07, .105), 46, 9), ((.52, -.86, .42), (.0, .01, .075), 48, 11), lambda k: smooth((k - .06) / .62))),   # отошёл от стола
    (32.0, 38.0, .85, path(((0, -.62, .19), (0, .055, .100), 48, 10), ((0, -.95, .28), (0, .010, .058), 48, 11), out)),                   # финал
]
N_ = round(M['dur'] * FPS)
if 'cam' in D_:      # короткая сцена для README: камера чуть покачивается и возвращается в начало
    az, r_, z_, sway, tgt, ln_, k_ = D_['cam']; P_ = D_['period']
    def rock(u): a = math.radians(az + sway * math.sin(2 * math.pi * u * M['dur'] / P_)); return ((r_ * math.sin(a), -r_ * math.cos(a), z_), tuple(tgt), ln_, 11)
    SHOTS = [(0.0, M['dur'], k_, rock)]
# сдвиг кадра, чтобы титрам было место: (сцена) -> начало, конец
SHIFT = {5: (0, .135), 6: (.03, .03), 7: (.135, .135), 12: (-.17, -.08), 13: (0, -.10)} if 'cam' not in D_ else {}
def linear(o):
    for c in o.animation_data.action.layers[0].strips[0].channelbags[0].fcurves:
        for k in c.keyframe_points: k.interpolation = 'LINEAR'
cams = []
for i, (a, b, k, fn) in enumerate(SHOTS):
    d = bpy.data.cameras.new(f'c{i}'); o = bpy.data.objects.new(f'c{i}', d); col.objects.link(o); d.clip_start = .005; d.dof.use_dof = True; o.rotation_mode = 'QUATERNION'; q = None
    for f in range(round(a * FPS) - 1, round(b * FPS) + 2):
        loc, tgt, ln, fs = fn((f / FPS - a) / (b - a)); v = Vector(tgt) - Vector(loc); o.location = loc; r = v.to_track_quat('-Z', 'Y')
        if q: r.make_compatible(q)
        q = r.copy(); o.rotation_quaternion = r; d.lens = ln; d.dof.aperture_fstop = fs; d.dof.focus_distance = v.length; d.shift_x = mix(*SHIFT.get(i, (0, 0)), smooth(((f / FPS - a) / (b - a) - .12) / .5)); d.keyframe_insert('shift_x', frame=f)
        o.keyframe_insert('location', frame=f); o.keyframe_insert('rotation_quaternion', frame=f); d.keyframe_insert('lens', frame=f); d.dof.keyframe_insert('focus_distance', frame=f)
    linear(o); linear(d); cams.append(o)
for f in range(0, round(3.6 * FPS) if 'cam' not in D_ else 0): hinge.rotation_euler = (-math.radians(mix(9, OPEN, smooth(f / FPS / 3.35))), 0, 0); hinge.keyframe_insert('rotation_euler', frame=f)
if 'cam' not in D_: linear(hinge)
def travel(a): return 0 if a <= -.034 or a >= .15 else 1 + a / .034 if a < 0 else 1 if a < .075 else 1 - smooth((a - .075) / .075)
for o in keys.values(): o.location.z = (TOP + .05) * mm
hits = {}
for e in EV: hits.setdefault((e['row'], round(e['col'], 2), None), []).append(e['t'])
for k, ts in hits.items():
    o = keys[k]; z = o.location.z; fs = sorted({f for t in ts for f in range(int(t * FPS) - 3, int(t * FPS) + 8)})
    for f in fs: o.location.z = z - 1.0 * mm * max(travel(f / FPS - t) for t in ts); o.keyframe_insert('location', index=2, frame=f)
    linear(o)
pool = sc.objects['pool']; lamps = {l: l.data.energy for l in sc.objects if l.type == 'LIGHT'}

sc.render.fps = FPS; sc.render.use_persistent_data = True; sc.render.use_motion_blur = True; sc.render.motion_blur_shutter = .45
cy.use_animated_seed = True; cy.denoising_use_gpu = True; cy.samples = int(arg('samples', 96)); cy.adaptive_threshold = .03
sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in arg('size', '1920x1080').split('x')); sc.render.image_settings.color_depth = '8'; sc.render.image_settings.compression = 15
if '--only' in A: frames = [int(v) for v in arg('only', '').split(',')]
else: a, b = arg('range', '0:%d' % N_).split(':'); frames = list(range(int(a), int(b)))
E1, LG = leak.node_tree.nodes['E'].inputs[1], km.node_tree.nodes['LEGEND'].inputs[1]
for f in frames:
    path_ = f'{OUT}/{f:05d}.png'
    if os.path.exists(path_) and '--only' not in A: continue
    t = f / FPS; i = max(j for j, s in enumerate(SHOTS) if s[0] <= t + 1e-6); t0 = time.time()
    sc.camera = cams[i]; k = SHOTS[i][2] * float(arg('studio', 1)); lum = light(t)
    for l, e in lamps.items(): l.data.energy = e * k
    E1.default_value = 7.0 * lum + .10; LG.default_value = 2.5 * lum + .12; n_ = scr.node_tree.nodes; n_['SPILL'].outputs[0].default_value = mix(8., 2.6, smooth(t / 3)) if i == 0 and 'cam' not in D_ else 4. if i in (5, 14) else 2.6
    pool.visible_glossy = i != 7
    im = bpy.data.images.load(f'{SCR}/{f:05d}.jpg'); prev = si.image; si.image = im; bpy.data.images.remove(prev)
    sc.frame_set(f); sc.render.filepath = path_; bpy.ops.render.render(write_still=True); print(f'FRAME {f} {time.time() - t0:.1f}s', flush=True)

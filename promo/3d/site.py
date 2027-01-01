"""Кадры ноутбука для сайта: та же сцена, но экран пустой, клавиатура в двух состояниях.
Сайт плавно смешивает их по нажатию, а на экране рисует волны сам. Нужна модель macbook.py, её в репозитории нет.

    blender -b --factory-startup -P site.py -- --norender --screen build/site3d/wall.png --out build/site3d/hero [--az -12] [--shift -.17] [--dist .82] [--size 2560x1440] [--samples 160] [--scale 100]

Пишет <out>-dim.png, <out>-lit.png и <out>.json: углы экрана и места клавиш в долях кадра.
"""
import os, sys
exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'macbook.py')).read(), 'macbook.py', 'exec'))
from bpy_extras.object_utils import world_to_camera_view as project
OUT = os.path.abspath(arg('out', '')); az, dist, height = math.radians(float(arg('az', -12))), float(arg('dist', .82)), float(arg('height', .27))
d = bpy.data.cameras.new('site'); o = bpy.data.objects.new('site', d); col.objects.link(o); d.clip_start = .005; sc.camera = o
tgt = Vector((0, .035, float(arg('aim', .088)))); o.location = (dist * math.sin(az), -dist * math.cos(az), height); v = tgt - o.location; o.rotation_euler = v.to_track_quat('-Z', 'Y').to_euler()
d.lens = 52; d.shift_x = float(arg('shift', -.17)); d.shift_y = float(arg('shifty', 0)); d.dof.use_dof = True; d.dof.aperture_fstop = 16; d.dof.focus_distance = v.length
for l in [l for l in sc.objects if l.type == 'LIGHT']: l.data.energy *= float(arg('room', .7))
for k in keys.values(): k.location.z = (TOP + .05) * mm
sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in arg('size', '2560x1440').split('x')); cy.denoising_use_gpu = True
bpy.context.view_layer.update()
def at(p): q = project(sc, o, p); return [round(q.x, 5), round(1 - q.y, 5)]
s = sc.objects['display']; xs, ys = [v.co.x for v in s.data.vertices], [v.co.y for v in s.data.vertices]; z = s.data.vertices[0].co.z
quad = [at(s.matrix_world @ Vector((x, y, z))) for x, y in ((min(xs), min(ys)), (max(xs), min(ys)), (max(xs), max(ys)), (min(xs), max(ys)))]      # верх-лево, верх-право, низ-право, низ-лево
if quad[0][1] > quad[3][1]: quad = [quad[3], quad[2], quad[1], quad[0]]
spots = []
for (r, c, *_), k in keys.items():
    b = [k.matrix_world @ Vector(q) for q in k.bound_box]; m = sum(b, Vector()) / 8; spots.append([r, round(c, 2), *at(m)])
json.dump(dict(screen=quad, keys=spots, size=[sc.render.resolution_x, sc.render.resolution_y]), open(OUT + '.json', 'w'))
E1, LG = leak.node_tree.nodes['E'].inputs[1], km.node_tree.nodes['LEGEND'].inputs[1]
for name, lum in (('dim', .04), ('lit', 1.)):
    E1.default_value = 7. * lum + .10; LG.default_value = 2.5 * lum + .12; sc.render.filepath = f'{OUT}-{name}.png'; t0 = time.time(); bpy.ops.render.render(write_still=True); print('SITE', name, round(time.time() - t0, 1), 's', flush=True)

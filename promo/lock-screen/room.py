"""the room: the film's laptop on a desk at night, with nothing on but its own screen.
python room.py front <wallpaper> [width] [samples]     head on, into build/front
python room.py arc <keys> [width] [samples]            the way round to the front, a few pictures of it, into build/key
python room.py fill <keys>                             every frame between them, into build/arc, and build/room.json
only the first two need blender. fill moves each picture to where the camera is by working out what it's looking at, which needs opencv."""
import json, math, os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); B = HERE + '/build/'
W, D, H, SW = 31.26, 22.12, 1.12, 30.1; SH = SW * 982 / 1512; TILT = math.radians(17); LOW = 1.55; LENS = 60 * 2.05 / (2000 / 1512); FAR = SW / .6 * 2.05   # as in mac.py
v = lambda *a: np.array(a, float)
UP, OUT = v(0, math.sin(TILT), math.cos(TILT)), v(0, -math.cos(TILT), math.sin(TILT)); HINGE = v(0, D / 2 - .55, H - .12); MID = HINGE + UP * (LOW + SH / 2) + OUT * .02; FLOOR = -.15
ARC = 3.9                                        # seconds, as in lock.js
def ease(x): x = min(1, max(0, x)); return x * x * (3 - 2 * x)
def lead(t): x = min(1, max(0, t / ARC)); return 1 - (1 - x) ** 2.2 * (1 + 1.2 * x) if x else 0.          # already moving in the first frame, and slow to stop
def cam(k):                                      # 0 is off to one side and close, 1 is head on
    m = lambda a, b: a + (b - a) * k
    a, e = math.radians(m(-31, 0)), math.radians(m(8.5, 17)); to = v(-4.0, 1.5, 8.9) * (1 - k) + (MID - UP * 3.9) * k
    return to + v(math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)) * m(84, FAR), to
def view(k):
    loc, to = cam(k); f = (to - loc) / np.linalg.norm(to - loc); r = np.cross(f, v(0, 0, 1)); r /= np.linalg.norm(r); return loc, np.stack([r, -np.cross(r, f), f])
def spot(p, k, w=1080, h=1920):                  # where a point in the room lands in the picture
    loc, m = view(k); q = (np.asarray(p) - loc) @ m.T; f = LENS / 36 * w; return np.stack([q[..., 0] / q[..., 2] * f + w / 2, q[..., 1] / q[..., 2] * f + h / 2], -1)
def corners(k): return (spot([MID + v(1, 0, 0) * x * SW / 2 + UP * y * SH / 2 for x, y in ((-1, 1), (1, 1), (1, -1), (-1, -1))], k) / [1080, 1920]).round(6).tolist()

def scene(wall):
    sys.path.insert(0, HERE + '/../film'); import bpy, mac
    sc, co, _ = mac.build('front-none'); D_ = bpy.data
    for o in [o for o in D_.objects if o.type == 'LIGHT']: D_.objects.remove(o)
    nt = D_.materials['scr'].node_tree if 'scr' in D_.materials else None; nt.nodes.clear(); N, L = nt.nodes.new, nt.links.new
    # what the camera sees, what the desk reflects, and what the room is lit by. the last is stronger, as an eye used to the dark would have it
    im = N('ShaderNodeTexImage'); im.image = D_.images.load(B + 'screen/%s.png' % wall); sat = N('ShaderNodeHueSaturation'); sat.inputs['Saturation'].default_value = 1.7; L(im.outputs[0], sat.inputs['Color'])
    px = np.empty(len(im.image.pixels), np.float32); im.image.pixels.foreach_get(px); mean = float((px.reshape(-1, 4)[:, :3] ** 2.2).mean()); lit = .12 / mean
    e1, e2, e3 = (N('ShaderNodeEmission') for _ in range(3)); L(im.outputs[0], e1.inputs[0]); L(sat.outputs[0], e2.inputs[0]); L(im.outputs[0], e3.inputs[0]); e1.inputs[1].default_value = 1.5; e2.inputs[1].default_value = 15 * lit; e3.inputs[1].default_value = 4.6
    lp, a, b, out = N('ShaderNodeLightPath'), N('ShaderNodeMixShader'), N('ShaderNodeMixShader'), N('ShaderNodeOutputMaterial')
    L(lp.outputs['Is Glossy Ray'], a.inputs[0]); L(e2.outputs[0], a.inputs[1]); L(e3.outputs[0], a.inputs[2]); L(lp.outputs['Is Camera Ray'], b.inputs[0]); L(a.outputs[0], b.inputs[1]); L(e1.outputs[0], b.inputs[2]); L(b.outputs[0], out.inputs[0])
    b = D_.materials['floor'].node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (.030, .030, .032, 1); b.inputs['Roughness'].default_value = .30
    D_.materials['ink'].node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value = .16
    sc.world.node_tree.nodes['Background'].inputs[0].default_value = (.0008, .0009, .0012, 1)
    # a trace of night on the edge of the lid, so it has an outline. it doesn't reach the desk
    l = D_.lights.new('edge', 'AREA'); l.shape = 'RECTANGLE'; l.size = 95; l.size_y = 26; l.energy = 2600; l.color = (.80, .88, 1); o = D_.objects.new('edge', l); sc.collection.objects.link(o); o.location = (0, 62, 58); o.visible_camera = False
    from mathutils import Vector; o.rotation_euler = (Vector((0, 0, 8)) - o.location).to_track_quat('-Z', 'Y').to_euler(); o.light_linking.receiver_collection = D_.collections['lit']; return bpy, sc, co

def shoot(bpy, sc, co, k, path, width, spp):
    from mathutils import Vector
    if os.path.exists(path): return
    sc.render.engine = 'CYCLES'; y = sc.cycles; y.device = 'CPU'; y.samples = spp; y.use_denoising = True; y.denoiser = 'OPENIMAGEDENOISE'; y.use_adaptive_sampling = True; y.adaptive_threshold = .03; y.max_bounces = 4; y.diffuse_bounces = 2; y.glossy_bounces = 3; y.caustics_reflective = False; y.seed = 0
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = 1080, 1920, round(width / 10.8); sc.render.use_persistent_data = True; sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_depth = '16'
    sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Medium High Contrast'; loc, to = cam(k); loc, to = Vector(loc), Vector(to); co.location = loc; co.rotation_euler = (to - loc).to_track_quat('-Z', 'Y').to_euler()
    os.makedirs(os.path.dirname(path), exist_ok=True); sc.render.filepath = path + '.tmp.png'; bpy.ops.render.render(write_still=True); os.replace(path + '.tmp.png', path)

def box(o, d, c, ax, half):                      # how far along each ray a box is
    lo, hi = np.full(d.shape[:2], -np.inf), np.full(d.shape[:2], np.inf)
    for a, h in zip(ax, half):
        q, s = (c - o) @ a, d @ a; s = np.where(np.abs(s) < 1e-9, 1e-9, s); x, y = (q - h) / s, (q + h) / s; lo = np.maximum(lo, np.minimum(x, y)); hi = np.minimum(hi, np.maximum(x, y))
    return np.where((lo < hi) & (lo > 0), lo, np.inf)
def grade(p): x = p / 255; return 255 * (1 - (1 - np.clip(x, 0, 1)) ** 1.55)        # lifts the dark a little, and never past white
def fill(n):
    import cv2; os.makedirs(B + 'arc', exist_ok=True); rng = np.random.default_rng(1)
    keys = {}; def_ = lambda i: keys.setdefault(i, cv2.imread(B + 'key/%02d.png' % i, -1)[..., :3].astype(np.float32) / 257); total = math.ceil(ARC * 60) + 1; out = []; LH = LOW + SH + .62
    yy, xx = np.mgrid[0:1920, 0:1080]; f = LENS / 36 * 1080; px = np.stack([(xx + .5 - 540) / f, (yy + .5 - 960) / f, np.ones_like(xx, float)], -1)
    for j in range(total):
        k = lead(j / 60); out.append(corners(k))
        if os.path.exists(B + 'arc/%04d.jpg' % j): continue
        s = k * (n - 1); i = min(n - 2, int(s)); u = s - i; loc, m = view(k); d = px @ m
        t = np.minimum(box(loc, d, v(0, 0, H / 2), np.eye(3), (W / 2, D / 2, H / 2)), box(loc, d, HINGE + UP * (LH / 2 - .125) - OUT * .2, (v(1, 0, 0), UP, OUT), (W / 2, LH / 2 + .125, .2)))
        z = np.where(d[..., 2] < -1e-6, (FLOOR - loc[2]) / np.minimum(d[..., 2], -1e-6), np.inf); t = np.minimum(np.minimum(t, z), 5000); p = loc + d * t[..., None]; pic = 0
        for q, w in ((i, 1 - u), (i + 1, u)):
            if w < 1e-4: continue
            img = def_(q); hh, ww = img.shape[:2]; g = spot(p, q / (n - 1)) * (ww / 1080) - .5; g = g.astype(np.float32); pic = pic + w * cv2.remap(img, g[..., 0], g[..., 1], cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
        cv2.imwrite(B + 'arc/%04d.jpg' % j, (grade(pic) + rng.uniform(-1, 1, pic.shape)).clip(0, 255).round().astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 96, cv2.IMWRITE_JPEG_SAMPLING_FACTOR, cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444])
        for q in [q for q in keys if q < i]: del keys[q]
    for n in os.listdir(B + 'front'):
        if n.endswith('.png'): g = cv2.imread(B + 'front/' + n, -1)[..., :3].astype(np.float32) / 257; cv2.imwrite(B + 'front/' + n[:-4] + '.jpg', (grade(g) + rng.uniform(-1, 1, g.shape)).clip(0, 255).round().astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 95])
    json.dump({'front': corners(1), 'arc': out}, open(B + 'room.json', 'w'))

if __name__ == '__main__':
    what, x = sys.argv[1], sys.argv[2]; width = int(sys.argv[3]) if len(sys.argv) > 3 else 1080; spp = int(sys.argv[4]) if len(sys.argv) > 4 else 64
    if what == 'front': s = scene(x); shoot(*s, 1, B + 'front/%s.png' % x, width, spp)
    if what == 'arc':
        s = scene('halo'); n = int(x)
        for i in ([int(a) for a in sys.argv[5:]] or range(n)): shoot(*s, i / (n - 1), B + 'key/%02d.png' % i, width, spp)
    if what == 'fill': fill(int(x))

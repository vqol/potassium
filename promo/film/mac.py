# the machine: a laptop modelled and lit from scratch, rendered with cycles on the cpu.
# python mac.py <shot> <from> <to> [scale%] [samples]    one shot's frames, into build/plate/<shot>/. shots: open, keys, front-<wallpaper>
# every frame also writes where the four corners of the screen are, so the page can lay the desktop on it exactly.
import bpy, math, sys, os, json
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = HERE + '/build/plate/'
FPS = 60
W, D, H = 31.26, 22.12, 1.12                 # centimetres
SW, SH = 30.1, 30.1 * 982 / 1512             # the lit part of the screen
TILT = math.radians(17)                      # how far the lid leans back
HINGE = Vector((0, D / 2 - .55, H - .12))
UP, OUTW = Vector((0, math.sin(TILT), math.cos(TILT))), Vector((0, -math.cos(TILT), math.sin(TILT)))
LOW = 1.55                                   # from the hinge to the bottom of the picture
MID = HINGE + UP * (LOW + SH / 2) + OUTW * .02

# ---------------------------------------------------------------- shots. t in seconds, from its first frame
def ease(x): x = min(1, max(0, x)); return x * x * x * (x * (x * 6 - 15) + 10)
def soft(x): x = min(1, max(0, x)); return .5 - .5 * math.cos(math.pi * x)
def mix(a, b, k): return a + (b - a) * k
LENS, SENSOR = 60, 36
FILL = SW / (SENSOR / LENS)                  # how far away the picture is exactly as wide as the frame
def orbit(az, el, dist, to):                 # az and el in degrees around a point
    a, e = math.radians(az), math.radians(el)
    return to + Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * dist, to
def head(dist, drop=0): return MID + OUTW * dist - UP * drop, MID - UP * drop
def cam(shot, t):
    if shot == 'open':                       # comes round to the front, slowly
        k = t / 5.2
        return orbit(mix(-33, -20, k), mix(15, 12.5, k), mix(121, 106, k), Vector((-.9, -.6, 6.5)))
    if shot == 'keys':
        return orbit(-13, 36, 21.5, Vector((-4.5, -.7, H)))      # held still. the page pushes in on it
    # head on. one still, seen from far enough back that the page can zoom all the way in on it
    return head(FILL * 2.05, 3.9)
FRONT = 2000 / 1512                          # how many screens wide the head-on still is
def press(shot, t):                          # option goes down, then space, then both come up
    if shot != 'keys': return 0, 0
    f = lambda a, b: soft((t - a) / .09) * (1 - soft((t - b) / .14))
    return f(.70, 1.62), f(1.12, 1.42)

# ---------------------------------------------------------------- building
def clean():
    bpy.ops.wm.read_factory_settings(use_empty=True)
def mat(name, base, metal=0, rough=.4, **k):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*base, 1); b.inputs['Metallic'].default_value = metal; b.inputs['Roughness'].default_value = rough
    for a, v in k.items(): b.inputs[a.replace('_', ' ')].default_value = v
    return m
def slab(name, w, d, h, r, bevel, m, seg=5):
    "a rounded rectangle, standing on z = 0"
    import bmesh
    bm = bmesh.new(); pts = []
    for cx, cy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for i in range(17):
            # a superellipse corner, so it has no visible start
            a = math.radians(i * 90 / 16); n = 2 / 2.35; c, s = math.cos(a) ** n, math.sin(a) ** n
            q = {0: (c, s), 90: (-s, c), 180: (-c, -s), 270: (s, -c)}[a0]
            pts.append((cx * (w / 2 - r) + q[0] * r, cy * (d / 2 - r) + q[1] * r))
    f = bm.faces.new([bm.verts.new((x, y, 0)) for x, y in pts])
    e = bmesh.ops.extrude_face_region(bm, geom=[f]); bmesh.ops.translate(bm, vec=(0, 0, h), verts=[v for v in e['geom'] if isinstance(v, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    if bevel:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = seg; b.limit_method = 'ANGLE'; b.angle_limit = math.radians(50); b.harden_normals = False
    for p in me.polygons: p.use_smooth = True
    s = o.modifiers.new('n', 'WEIGHTED_NORMAL'); s.keep_sharp = False
    if m: me.materials.append(m)
    return o
def text(s, size, m, font, x, y, z, ax='CENTER', ay='CENTER'):
    c = bpy.data.curves.new(s, 'FONT'); c.body = s; c.size = size; c.font = font; c.align_x = ax; c.align_y = ay; c.resolution_u = 6
    o = bpy.data.objects.new(s, c); bpy.context.collection.objects.link(o); o.location = (x, y, z); c.materials.append(m); return o
def strokes(paths, w, m, x, y, z, s):
    "small line drawings on the keys"
    c = bpy.data.curves.new('i', 'CURVE'); c.dimensions = '2D'; c.bevel_depth = 0; c.extrude = 0
    obs = []
    c = bpy.data.curves.new('i', 'CURVE'); c.dimensions = '3D'; c.bevel_depth = w / 2; c.bevel_resolution = 2
    for p in paths:
        sp = c.splines.new('POLY'); sp.points.add(len(p) - 1)
        for i, (a, b) in enumerate(p): sp.points[i].co = (a * s, b * s, 0, 1)
    o = bpy.data.objects.new('i', c); bpy.context.collection.objects.link(o); o.location = (x, y, z); o.scale = (1, 1, .02); c.materials.append(m); return o

def build(shot):
    clean(); sc = bpy.context.scene
    metal = mat('metal', (.155, .158, .168), 1, .34)
    n = metal.node_tree; tex = n.nodes.new('ShaderNodeTexNoise'); tex.inputs['Scale'].default_value = 90; tex.inputs['Detail'].default_value = 3
    bump = n.nodes.new('ShaderNodeBump'); bump.inputs['Strength'].default_value = .012; bump.inputs['Distance'].default_value = .02
    n.links.new(tex.outputs['Fac'], bump.inputs['Height']); n.links.new(bump.outputs['Normal'], n.nodes['Principled BSDF'].inputs['Normal'])
    pad = mat('pad', (.165, .168, .178), 1, .30); key = mat('key', (.0075, .0075, .0085), 0, .52); well = mat('well', (.004, .004, .0045), 0, .7)
    glass = mat('glass', (.002, .002, .0024), 0, .10); rubber = mat('rubber', (.01, .01, .01), 0, .6); dots = mat('dots', (.006, .006, .007), .2, .8)
    ink = bpy.data.materials.new('ink'); ink.use_nodes = True; b = ink.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (.62, .62, .64, 1); b.inputs['Roughness'].default_value = .7
    b.inputs['Emission Color'].default_value = (.9, .93, 1, 1); b.inputs['Emission Strength'].default_value = .42

    base = slab('base', W, D, H, 1.35, .30, metal, 8)
    # the scoop at the front that you open it by
    cut = slab('cut', 3.6, .9, .5, .22, 0, None); cut.location = (0, -D / 2 + .05, H - .20); cut.hide_render = True
    m = base.modifiers.new('c', 'BOOLEAN'); m.object = cut; m.operation = 'DIFFERENCE'
    base.modifiers.move(len(base.modifiers) - 1, 0)

    # keyboard
    pk = slab('pk', 14.5 * 1.895 + .20, 6 * 1.895 + .18, .5, .30, 0, None); pk.location = (0, 9.25 - (6 * 1.895 + .08) / 2 + .04, H - .15); pk.hide_render = True
    m = base.modifiers.new('p', 'BOOLEAN'); m.object = pk; m.operation = 'DIFFERENCE'; base.modifiers.move(len(base.modifiers) - 1, 1)
    U, KW = 1.895, 1.64; kx = -14.5 * U / 2; ky = 9.25
    wellw, welld = 14.5 * U + .10, 6 * U + .08
    wl = slab('well', wellw + .10, welld + .10, .02, .30, 0, well); wl.location = (0, ky - welld / 2 + .04, H - .165)
    font = bpy.data.fonts.load('/usr/share/fonts/opentype/inter/Inter-Medium.otf'); thin = bpy.data.fonts.load('/usr/share/fonts/opentype/inter/Inter-Regular.otf')
    rows = [[('esc', 1.5)] + [('f%d' % i, 1) for i in range(1, 13)] + [('', 1)],
            [('~\n`', 1), ('!\n1', 1), ('@\n2', 1), ('#\n3', 1), ('$\n4', 1), ('%\n5', 1), ('^\n6', 1), ('&\n7', 1), ('*\n8', 1), ('(\n9', 1), (')\n0', 1), ('_\n-', 1), ('+\n=', 1), ('delete', 1.5)],
            [('tab', 1.5)] + [(c, 1) for c in 'QWERTYUIOP'] + [('{\n[', 1), ('}\n]', 1), ('|\n\\', 1)],
            [('caps lock', 1.75)] + [(c, 1) for c in 'ASDFGHJKL'] + [(':\n;', 1), ('"\n\'', 1), ('return', 1.75)],
            [('shift', 2.25)] + [(c, 1) for c in 'ZXCVBNM'] + [('<\n,', 1), ('>\n.', 1), ('?\n/', 1), ('shift', 2.25)],
            [('fn', 1), ('control', 1), ('option', 1), ('command', 1.25), ('space', 5), ('command', 1.25), ('option', 1), ('left', 1), ('updown', 1), ('right', 1)]]
    TOP = H - .008; Z = TOP + .004; moving = {'option': [], 'space': []}; seen = set()
    for r, row in enumerate(rows):
        x = kx; y = ky - (r + .5) * U
        for name, u in row:
            w = u * U - (U - KW); cx = x + u * U / 2; parts = []
            def cap(cy, dd, w=w):
                k = slab('k', w, dd, .22, .17, .03, key, 3); k.location = (cx, cy, TOP - .22); parts.append(k)
            left = x < 0; L = cx - w / 2 + .20; R = cx + w / 2 - .20; lo = y - KW / 2 + .26; hi = y + KW / 2 - .34
            if name in ('left', 'right', 'updown'):
                half = KW / 2 - .02; ys = [y - KW / 4 - .01] if name != 'updown' else [y - KW / 4 - .012, y + KW / 4 + .012]
                for i, cy in enumerate(ys):
                    cap(cy, half); s = .13; tri = {'left': [(-1, 0), (.7, 1), (.7, -1)], 'right': [(1, 0), (-.7, 1), (-.7, -1)]}.get(name) or ([(0, -1), (1, .7), (-1, .7)] if i == 0 else [(0, 1), (1, -.7), (-1, -.7)])
                    me = bpy.data.meshes.new('t'); me.from_pydata([(a * s, b * s, 0) for a, b in tri], [], [(0, 1, 2)]); o = bpy.data.objects.new('t', me); bpy.context.collection.objects.link(o); o.location = (cx, cy, Z); me.materials.append(ink)
            else:
                cap(y, KW)
                if name == 'space' or name == '': pass
                elif '\n' in name:
                    a, c = name.split('\n'); parts += [text(a, .46, ink, thin, cx, y + .32, Z), text(c, .50, ink, thin, cx, y - .32, Z)]
                elif len(name) == 1: parts.append(text(name, .66, ink, thin, cx, y, Z))
                elif name[0] == 'f' and name[1:].isdigit(): parts.append(text(name.upper(), .27, ink, font, cx, lo + .06, Z))
                elif name == 'fn': parts.append(text('fn', .30, ink, font, R, hi, Z, 'RIGHT'))
                elif name in ('option', 'command', 'control'):
                    sign = {'option': '⌥', 'command': '⌘', 'control': '⌃'}[name]
                    parts += [text(sign, .42, ink, font, R if left else L, hi + .06, Z, 'RIGHT' if left else 'LEFT'), text(name, .27, ink, font, R if left and name != 'control' else (cx if name == 'control' else L), lo + .04, Z, 'RIGHT' if left and name != 'control' else ('CENTER' if name == 'control' else 'LEFT'))]
                else: parts.append(text(name, .29, ink, font, L if left else R, lo + .04, Z, 'LEFT' if left else 'RIGHT'))
            if name in moving and name not in seen: moving[name] = [(p, p.location.z) for p in parts]; seen.add(name)
            x += u * U
    # speakers: rows of little holes, as one mesh
    vs, fs = [], []; p = .115; rad = .034; gx0 = wellw / 2 + .28; gx1 = W / 2 - .42
    nx = int((gx1 - gx0) / p); ny = int(welld / p)
    for s in (-1, 1):
        for i in range(nx + 1):
            for j in range(ny):
                cx, cy = s * (gx0 + i * p), ky - welld + .08 + j * p + (p / 2 if i % 2 else 0); b0 = len(vs)
                vs += [(cx + rad * math.cos(a * math.pi / 3), cy + rad * math.sin(a * math.pi / 3), H + .0015) for a in range(6)]; fs.append(tuple(range(b0, b0 + 6)))
    me = bpy.data.meshes.new('sp'); me.from_pydata(vs, [], fs); o = bpy.data.objects.new('sp', me); bpy.context.collection.objects.link(o); me.materials.append(dots)
    # trackpad, with a hairline round it
    g = slab('gap', 13.06, 8.06, .012, .42, 0, well); g.location = (0, -D / 2 + 4.46, H - .010)
    t = slab('pad', 13.0, 8.0, .014, .40, .004, pad, 2); t.location = (0, -D / 2 + 4.46, H - .010)
    for x in (-1, 1):
        for y in (-1, 1):
            f = bpy.data.objects.new('f', slab('f', 1.6, 1.6, .16, .79, .05, rubber).data); f.location = (x * 13, y * 8.6, -.14); bpy.context.collection.objects.link(f)

    # lid. built flat with its face up, then stood on the hinge
    rot = Matrix((Vector((1, 0, 0)), UP, OUTW)).transposed().to_4x4(); LH = LOW + SH + .62
    def stand(o, y, z): o.matrix_world = Matrix.Translation(HINGE + UP * y + OUTW * z) @ rot
    lid = slab('lid', W, LH + .25, .42, 1.25, .12, metal, 4); stand(lid, LH / 2 - .125, -.42)
    fr = slab('face', W - .16, LH + .05, .012, 1.17, 0, glass); stand(fr, LH / 2 - .05, -.004)
    hg = slab('hinge', W - 6, .8, .5, .2, .1, rubber); hg.location = (0, HINGE.y + .12, H - .40)
    me = bpy.data.meshes.new('scr'); me.from_pydata([(-SW / 2, -SH / 2, 0), (SW / 2, -SH / 2, 0), (SW / 2, SH / 2, 0), (-SW / 2, SH / 2, 0)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new(); [setattr(uv.data[i], 'uv', c) for i, c in enumerate(((0, 0), (1, 0), (1, 1), (0, 1)))]
    scr = bpy.data.objects.new('scr', me); bpy.context.collection.objects.link(scr); stand(scr, LOW + SH / 2, .02)
    sm = bpy.data.materials.new('scr'); sm.use_nodes = True; nt = sm.node_tree; nt.nodes.clear()
    em, out, im = nt.nodes.new('ShaderNodeEmission'), nt.nodes.new('ShaderNodeOutputMaterial'), nt.nodes.new('ShaderNodeTexImage')
    pic = HERE + '/build/desk-%s.jpg' % (shot[6:] if shot.startswith('front') else 'silver')
    if os.path.exists(pic): im.image = bpy.data.images.load(pic); nt.links.new(im.outputs[0], em.inputs[0])
    else: em.inputs[0].default_value = (.3, .32, .36, 1)
    em.inputs[1].default_value = 1.7; nt.links.new(em.outputs[0], out.inputs[0]); me.materials.append(sm)

    # the table it's on, and the dark behind it
    fl = bpy.data.meshes.new('fl'); fl.from_pydata([(-400, -300, 0), (400, -300, 0), (400, 500, 0), (-400, 500, 0)], [], [(0, 1, 2, 3)])
    fo = bpy.data.objects.new('fl', fl); bpy.context.collection.objects.link(fo); fo.location.z = -.15; fl.materials.append(mat('floor', (.012, .0122, .0135), 0, .36))

    lit = bpy.data.collections.new('lit'); [lit.objects.link(o) for o in list(bpy.context.collection.objects) if o is not fo]
    def area(loc, to, w, h, power, col=(1, 1, 1)):
        l = bpy.data.lights.new('a', 'AREA'); l.shape = 'RECTANGLE'; l.size = w; l.size_y = h; l.energy = power; l.color = col
        o = bpy.data.objects.new('a', l); bpy.context.collection.objects.link(o); o.location = loc; o.rotation_euler = (Vector(to) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); o.visible_camera = False; return o
    area((0, 62, 58), (0, 0, 8), 95, 26, 52000, (.93, .96, 1))        # behind and above, for the edges
    area((-72, -6, 30), (0, 0, 6), 18, 62, 17000, (.90, .95, 1))      # tall, from the left
    area((64, 18, 36), (0, 0, 6), 16, 50, 8000, (1, .96, .92)).light_linking.receiver_collection = lit      # not on the table, where it's only a blot
    area((-10, -74, 9), (0, -10, 1), 90, 10, 5200, (.95, .97, 1))      # low, for the front edge
    area((0, -30, 78), (0, -2, 0), 52, 34, 9000)                      # over the keyboard
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.0045, .0046, .0052, 1)
    c = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', c); bpy.context.collection.objects.link(co); sc.camera = co; c.lens = LENS; c.sensor_width = SENSOR; c.sensor_fit = 'HORIZONTAL'; c.lens = {'open': 89, 'keys': 63}.get(shot, LENS * 2.05 / FRONT); c.clip_end = 2000
    if shot in ('keys',): c.dof.use_dof = True; c.dof.aperture_fstop = .55
    return sc, co, moving

def corners(sc, co):
    from bpy_extras.object_utils import world_to_camera_view as wv
    bpy.context.view_layer.update()
    return [[(v := wv(sc, co, MID + Vector((1, 0, 0)) * x * SW / 2 + UP * y * SH / 2)).x, 1 - v.y] for x, y in ((-1, 1), (1, 1), (1, -1), (-1, -1))]

def tidy(path):
    "the light along the top of the lid is thinner than a pixel, so it comes out ragged. evened out along its length, and a jpg the page can load"
    import numpy as np; from PIL import Image
    p = np.asarray(Image.open(path + '.png').convert('RGB')).astype(np.float32); c = json.load(open(path + '.json')); h, w = p.shape[:2]
    top, l, r = int(c[0][1] * h), int(c[0][0] * w), int(c[1][0] * w); pad = int(.012 * w); a, b = l + pad, r - pad
    y0, y1 = top - int(.035 * w), top - int(.004 * w); band = p[y0:y1, a:b]; n = int(.09 * w); k = np.ones(n) / n
    flat = np.stack([[np.convolve(np.pad(row[:, i], n // 2, 'edge'), k, 'valid')[:b - a] for i in range(3)] for row in band]).transpose(0, 2, 1)
    f = np.clip(np.minimum(np.arange(b - a), np.arange(b - a)[::-1]) / (.03 * w), 0, 1)[None, :, None]
    out = p.copy(); out[y0:y1, a:b] = (band * (1 - f) + flat * f) * (1 - .35 * f); Image.fromarray(out.clip(0, 255).astype(np.uint8)).save(path + '.jpg', quality=96, subsampling=0)

def main():
    shot, a, b = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); pct = int(sys.argv[4]) if len(sys.argv) > 4 else 100; spp = int(sys.argv[5]) if len(sys.argv) > 5 else 64
    every = int(sys.argv[6]) if len(sys.argv) > 6 else 1
    sc, co, moving = build(shot)
    sc.render.engine = 'CYCLES'; y = sc.cycles; y.device = 'CPU'; y.samples = spp; y.use_denoising = True; y.denoiser = 'OPENIMAGEDENOISE'; y.use_adaptive_sampling = True; y.adaptive_threshold = .02
    y.max_bounces = 5; y.diffuse_bounces = 2; y.glossy_bounces = 4; y.caustics_reflective = False; y.seed = 0; y.use_animated_seed = False
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = 1080, 1920, pct
    sc.render.use_persistent_data = True; sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.compression = 20; sc.render.dither_intensity = 1.6
    sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Medium High Contrast'; sc.view_settings.exposure = .0
    os.makedirs(OUT + ('front' if shot.startswith('front') else shot), exist_ok=True)
    if shot == 'keys': co.data.dof.focus_distance = 1
    same = {}
    for f in range(a, b, every):
        t = f / FPS; loc, to = cam(shot, t); co.location = loc
        if shot.startswith('front'): co.matrix_world = Matrix.Translation(loc) @ Matrix((Vector((1, 0, 0)), UP, OUTW)).transposed().to_4x4()
        else: co.rotation_euler = (to - loc).to_track_quat('-Z', 'Y').to_euler()
        if co.data.dof.use_dof: co.data.dof.focus_distance = (Vector((-5.0, -1.4, H)) - loc).length
        for (name, ps), d in zip(moving.items(), press(shot, t)):
            for p, z in ps: p.location.z = z - .075 * d
        path = OUT + ('front/' + shot[6:] if shot.startswith('front') else '%s/%04d' % (shot, f))
        # the camera is still here, so only draw what's new
        if shot == 'keys':
            d = '%.3f-%.3f' % press(shot, t)
            if d in same: import shutil; shutil.copy(same[d], path + '.png'); continue
            same[d] = path + '.png'
        json.dump(corners(sc, co), open(path + '.json', 'w'))
        if os.path.exists(path + '.png') and every == 1: continue
        sc.render.filepath = path + '.tmp.png'; bpy.ops.render.render(write_still=True); os.replace(path + '.tmp.png', path + '.png')
        if shot.startswith('front'): tidy(path)
if __name__ == '__main__': main()

# the same machine as the film's, on a table by a window, at six times of one day. one still each.
# python room.py <name,name...> [scale%] [samples]    into build/room/<name>.jpg and .json (where the screen's corners are)
# the camera never moves, so the page can dissolve from one hour to the next and do its own zooming.
import bpy, sys, os, json, math
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE + '/../film')
import mac
from mathutils import Vector, Matrix
W, H = 5728, 2776                            # wide enough to put the machine on the right and leave the left for words
SPAN = 4546 / 1512                           # how many screens wide that is

def area(sc, loc, to, w, h, power, col=(1, 1, 1), only=None, spec=1):
    l = bpy.data.lights.new('a', 'AREA'); l.shape = 'RECTANGLE'; l.size = w; l.size_y = h; l.energy = power; l.color = col; l.specular_factor = spec
    o = bpy.data.objects.new('a', l); sc.collection.objects.link(o); o.location = loc; o.rotation_euler = (Vector(to) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); o.visible_camera = False
    if only: o.light_linking.receiver_collection = only
    return o
def sun(sc, az, el, power, col, soft=1.1, at=(0, 0, 0), panes=(2, 3), size=(34, 26), bar=3.2):
    "the sun through a window: az is where it comes from, 0 is behind the screen, 90 the right"
    a, e = math.radians(az), math.radians(el); d = Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e)))
    l = bpy.data.lights.new('s', 'SUN'); l.energy = power; l.color = col; l.angle = math.radians(soft * .18); o = bpy.data.objects.new('s', l); sc.collection.objects.link(o); o.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
    # the wall round the window, facing the sun, with a hole for each pane
    nx, ny = panes; w, h = size; tw, th = nx * w + (nx - 1) * bar, ny * h + (ny - 1) * bar; quads = []
    def q(x0, y0, x1, y1): quads.append((x0, y0, x1, y1))
    B = 6000; q(-B, -B, -tw / 2, B); q(tw / 2, -B, B, B); q(-tw / 2, -B, tw / 2, -th / 2); q(-tw / 2, th / 2, tw / 2, B)
    for i in range(nx - 1): x = -tw / 2 + (i + 1) * w + i * bar; q(x, -th / 2, x + bar, th / 2)
    for i in range(ny - 1): y = -th / 2 + (i + 1) * h + i * bar; q(-tw / 2, y, tw / 2, y + bar)
    v = [p for a0, b0, a1, b1 in quads for p in ((a0, b0, 0), (a1, b0, 0), (a1, b1, 0), (a0, b1, 0))]; me = bpy.data.meshes.new('win'); me.from_pydata(v, [], [tuple(range(i * 4, i * 4 + 4)) for i in range(len(quads))])
    g = bpy.data.objects.new('win', me); sc.collection.objects.link(g); g.rotation_euler = d.to_track_quat('Z', 'Y').to_euler(); g.location = Vector(at) + d * 900
    # only the sun is stopped by it
    c = bpy.data.collections.new('w'); c.objects.link(g); l2 = o
    for k in ('visible_camera', 'visible_diffuse', 'visible_glossy', 'visible_transmission'): setattr(g, k, False)
    return g
def edges(sc, lit, k, col):                  # the thin lights that draw the machine's outline
    area(sc, (0, 62, 58), (0, 0, 8), 95, 26, 52000 * k, col, lit); area(sc, (-72, -6, 30), (0, 0, 6), 18, 62, 17000 * k, col, lit); area(sc, (64, 18, 36), (0, 0, 6), 16, 50, 9000 * k, col, lit)
    area(sc, (-10, -74, 9), (0, -10, 1), 90, 10, 5200 * k, col, lit); area(sc, (0, -30, 78), (0, -2, 0), 52, 34, 9000 * k, col, lit)

COOL, DAY, WARM, LOW, BLUE = (.80, .90, 1), (1, .97, .93), (1, .86, .68), (1, .58, .28), (.42, .58, 1)
SUN = dict(
    lunch=dict(edge=.8, rim=DAY, az=-32, el=50, power=7.5, col=(1, .90, .76), at=(4, -2, 0), size=(34, 26), bar=3.2, sky=60000, glow=0, far=(.016, .018, .023)),
    afternoon=dict(edge=.45, rim=WARM, az=58, el=20, power=34, col=LOW, at=(12, 6, 0), size=(26, 20), bar=2.6, sky=0, glow=40000, far=(.017, .0125, .0125)),
    gone=dict(edge=.28, rim=(1, .80, .60), az=74, el=4, power=10, col=(1, .34, .12), at=(12, 6, 0), size=(26, 20), bar=2.6, sky=0, glow=9000, far=(.0085, .0065, .0070)))
SWEEP = dict(noon=14, dusk=8)
def light(sc, name, lit):                    # returns how bright the screen is, and the sky's own colour
    if name == 'morning':                    # raining. one big grey window on the left
        edges(sc, lit, .75, COOL); area(sc, (-170, 60, 95), (-10, 0, 0), 150, 110, 520000, (.72, .85, 1)); return 1.7, (.013, .0165, .022)
    if name == 'work':                       # brighter, still no sun
        edges(sc, lit, 1.0, (.93, .97, 1)); area(sc, (-120, 130, 130), (0, 0, 0), 190, 110, 260000, (.90, .96, 1)); return 1.7, (.014, .015, .017)
    if name in SUN or name[:5] in ('noon-', 'dusk-'):         # the sun's out: lunch, high from behind on the left. afternoon, low from the right. and on the way
        n, _, i = name.partition('-'); u = (int(i) + 1) / (SWEEP[n] + 1) if i else 0; a, b = (SUN[name],) * 2 if not i else (SUN['lunch'], SUN['afternoon']) if n == 'noon' else (SUN['afternoon'], SUN['gone'])
        m = lambda k: tuple(mac.mix(p, q, u) for p, q in zip(a[k], b[k])) if isinstance(a[k], tuple) else mac.mix(a[k], b[k], u)
        edges(sc, lit, m('edge'), m('rim')); 
        # it would be blinding halfway, straight behind the screen
        power = mac.mix(a['power'], b['power'], u ** 2.2) * (1 - .5 * math.sin(math.pi * u)) if n == 'noon' else m('power'); sun(sc, m('az'), m('el'), power, m('col'), 1.2, at=m('at'), size=m('size'), bar=m('bar'))
        area(sc, (-120, 130, 130), (0, 0, 0), 190, 110, m('sky'), (.8, .9, 1)); area(sc, (150, 90, 60), (0, 0, 0), 120, 60, m('glow') + 1, LOW); return 1.7, m('far')
    if name == 'evening':                    # a lamp, out of the picture on the left
        edges(sc, lit, .28, (1, .80, .60)); area(sc, (-74, 34, 62), (-34, 4, 0), 13, 13, 62000, (1, .66, .36)); return 1.6, (.0085, .0065, .0070)
    if name == 'night':                      # the screen, and a little moon
        edges(sc, lit, .15, BLUE); sun(sc, 40, 34, .62, BLUE, 1.2, at=(6, 4, 0), size=(30, 24), bar=3); return 1.7, (.0032, .0046, .0085)

def main():
    pct = int(sys.argv[2]) if len(sys.argv) > 2 else 100; spp = int(sys.argv[3]) if len(sys.argv) > 3 else 64
    for name in sys.argv[1].split(','): one(name, pct, spp)
def one(name, pct, spp):
    sc, co, _ = mac.build('front-silver'); lit = bpy.data.collections['lit']
    for o in list(bpy.data.objects):
        if o.type == 'LIGHT': bpy.data.objects.remove(o)
    fl = bpy.data.objects['fl']; b = fl.data.materials[0].node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (.030, .0300, .0315, 1); b.inputs['Roughness'].default_value = .42
    s, sky = light(sc, name, lit)
    sc.world.node_tree.nodes['Background'].inputs[0].default_value = (*sky, 1)
    nt = bpy.data.objects['scr'].data.materials[0].node_tree; em = nt.nodes['Emission']; em.inputs[1].default_value = s; pic = HERE + '/build/desk-%s.jpg' % (name if '-' not in name else 'lunch' if name[:4] == 'noon' and int(name[5:]) < 7 else 'afternoon')
    im = nt.nodes['Image Texture']; im.image = bpy.data.images.load(pic); nt.links.new(im.outputs[0], em.inputs[0])
    c = co.data; c.sensor_fit = 'HORIZONTAL'; c.lens = mac.LENS * 2.05 / SPAN; c.shift_y = -124 / 4546
    co.location = mac.head(mac.FILL * 2.05, 3.9)[0]; co.matrix_world = Matrix.Translation(co.location) @ Matrix((Vector((1, 0, 0)), mac.UP, mac.OUTW)).transposed().to_4x4()
    r = sc.render; r.engine = 'CYCLES'; y = sc.cycles; y.device = 'CPU'; y.samples = spp; y.use_denoising = True; y.denoiser = 'OPENIMAGEDENOISE'; y.use_adaptive_sampling = True; y.adaptive_threshold = .02; y.max_bounces = 5; y.diffuse_bounces = 2; y.glossy_bounces = 4; y.caustics_reflective = False
    r.resolution_x, r.resolution_y, r.resolution_percentage = W, H, pct; r.image_settings.file_format = 'PNG'; r.dither_intensity = 1.6
    sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Medium High Contrast'
    os.makedirs(HERE + '/build/room', exist_ok=True); path = HERE + '/build/room/' + name + ('' if pct == 100 or '-' in name and pct == 50 else '-small')
    json.dump(mac.corners(sc, co), open(path + '.json', 'w')); r.filepath = path + '.png'; bpy.ops.render.render(write_still=True)
    if not path.endswith('-small'): from PIL import Image; Image.open(path + '.png').convert('RGB').save(path + '.jpg', quality=96, subsampling=0); os.remove(path + '.png')
if __name__ == '__main__': main()

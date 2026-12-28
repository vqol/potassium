# the same laptop as promo/film/mac.py, in silver, lit for paper: no table, only its shadow, on nothing.
# python mac.py [scale%] [samples]    writes build/mac.png (with alpha) and build/mac.json, the corners of its screen
import bpy, sys, os, json, importlib.util
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__))
s = importlib.util.spec_from_file_location('film', HERE + '/../film/mac.py'); F = importlib.util.module_from_spec(s); s.loader.exec_module(F)
pct = int(sys.argv[1]) if len(sys.argv) > 1 else 40; spp = int(sys.argv[2]) if len(sys.argv) > 2 else 32
sc, co, _ = F.build('front-silver'); D = bpy.data
def tone(n, c, rough=None):
    b = D.materials[n].node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*c, 1)
    if rough: b.inputs['Roughness'].default_value = rough
im = [n for n in D.materials['scr'].node_tree.nodes if n.type == 'TEX_IMAGE'][0]; im.image = D.images.load(HERE + '/build/desk.png'); D.materials['scr'].node_tree.links.new(im.outputs[0], D.materials['scr'].node_tree.nodes['Emission'].inputs[0])      # only for what it throws on the keys
tone('metal', (.66, .67, .69), .36); tone('pad', (.66, .67, .69), .33); tone('dots', (.05, .05, .055))
D.objects['fl'].is_shadow_catcher = True; b = D.materials['floor'].node_tree.nodes['Principled BSDF']; b.inputs['Roughness'].default_value = 1; b.inputs['Specular IOR Level'].default_value = 0; b.inputs['Base Color'].default_value = (.8, .8, .8, 1)
for o in [o for o in D.objects if o.type == 'LIGHT']: D.objects.remove(o)
def area(loc, to, w, h, power, col=(1, 1, 1)):
    l = D.lights.new('a', 'AREA'); l.shape = 'RECTANGLE'; l.size = w; l.size_y = h; l.energy = power; l.color = col
    o = D.objects.new('a', l); bpy.context.collection.objects.link(o); o.location = loc; o.rotation_euler = (Vector(to) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); o.visible_camera = False
area((-34, -34, 100), (0, 0, 0), 46, 46, 90000)            # a window, high on the left
area((60, -40, 60), (0, 0, 2), 80, 60, 16000, (1, .98, .95))
area((0, -90, 14), (0, -10, 1), 120, 16, 17000)             # low, for the front edge
w = sc.world.node_tree.nodes['Background']; w.inputs[0].default_value = (1, 1, 1, 1); w.inputs[1].default_value = .34
sc.render.engine = 'CYCLES'; y = sc.cycles; y.device = 'CPU'; y.samples = spp; y.use_denoising = True; y.denoiser = 'OPENIMAGEDENOISE'; y.max_bounces = 5
sc.render.film_transparent = True; sc.render.threads_mode = 'FIXED'; sc.render.threads = 3
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = 1080, 1920, pct
sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'; sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Medium High Contrast'; sc.view_settings.exposure = .3
co.data.lens *= .85      # room for the shadow
loc, _ = F.cam('front', 0); co.matrix_world = Matrix.Translation(loc) @ Matrix((Vector((1, 0, 0)), F.UP, F.OUTW)).transposed().to_4x4()
json.dump(F.corners(sc, co), open(HERE + '/build/mac.json', 'w')); sc.render.filepath = HERE + '/build/mac.png'; bpy.ops.render.render(write_still=True)

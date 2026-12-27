"""lifts the notch off its purple wallpaper, so the silk can go behind it."""
import sys, glob, os, numpy as np
from PIL import Image, ImageFilter
src, dst = sys.argv[1:]; os.makedirs(dst, exist_ok=True)
for f in sorted(glob.glob(src + '/*.jpg')):
    a = np.asarray(Image.open(f).convert('RGB')).astype(int); m = np.zeros(a.shape[:2], 'uint8')
    dark = (a.max(2) < 24)
    for y in range(a.shape[0]):
        xs = np.flatnonzero(dark[y])
        if len(xs) < 150: break
        m[y, xs[0]:xs[-1] + 1] = 255
    im = Image.fromarray(a.astype('uint8')); im.putalpha(Image.fromarray(m).filter(ImageFilter.GaussianBlur(.8)))
    im.save(f'{dst}/{os.path.basename(f)[:-4]}.png', compress_level=2)

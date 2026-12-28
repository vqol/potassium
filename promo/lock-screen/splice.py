"""joins the parts of the song this film uses into build/song/track.wav: verse one, straight into verse two, then the way it ends.
every join is a whole number of bars, so the beat carries on. python splice.py, with the song in ../film/build/song/whole.wav (48k stereo)"""
import os, numpy as np
from scipy.io import wavfile
os.chdir(os.path.dirname(os.path.abspath(__file__))); D = '../film/build/song/'; R, x = wavfile.read(D + 'whole.wav'); x = x.astype(float); BAR = 240 / 174; f = int(.015 * R)
PARTS = [(0, 11.13), (11.13 + 8 * BAR, 33.05), (33.05 + 25 * BAR, 78)]      # each starts where the voice is between lines
out = np.zeros((0, 2)); r = np.sin(np.linspace(0, np.pi / 2, f))[:, None]
for i, (a, b) in enumerate(PARTS):
    p = x[round(a * R):round(b * R) + f].copy()
    if i: p[:f] *= r; q = out[-f:] * r[::-1] + p[:f]; out = np.concatenate([out[:-f], q, p[f:]])
    else: out = p
wavfile.write(D + 'track.wav', R, out.astype(np.float32))

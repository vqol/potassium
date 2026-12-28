"""the sound: the song, joined up by splice.py, and a few soft noises made here. node shoot.js events, then python sound.py (numpy, scipy)
writes build/song.wav, with the song from ../film/build/song/track.wav if it's there, and build/bare.wav, with only the noises."""
import json, os, numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
from scipy.io import wavfile
os.chdir(os.path.dirname(os.path.abspath(__file__))); R = 48000; ev = json.load(open('build/events.json')); T = ev['T']; N = round(T['stop'] * R); rng = np.random.default_rng(5)
fx = np.zeros((N + R * 4, 2)); wet = np.zeros_like(fx); tt = lambda s: np.arange(int(s * R)) / R
bp = lambda x, a, b: sosfilt(butter(2, [a, b], 'band', fs=R, output='sos'), x, axis=0)
def put(x, at, g=1., pan=0., send=0.):
    if x.ndim == 1: x = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1) * 2 ** .5
    i = max(0, round(at * R)); x = x[:len(fx) - i] * g; fx[i:i + len(x)] += x; wet[i:i + len(x)] += x * send
def press(low=1., s=.14):            # a key: a dull knock and a bit of click
    t = tt(s); n = rng.normal(size=len(t)); return bp(n, 1500 * low, 5200) * np.exp(-t * 170) * .5 + bp(n, 260 * low, 900) * np.exp(-t * 75) * .9 + np.sin(2 * np.pi * 170 * low * t) * np.exp(-t * 60) * .25
def tick(): t = tt(.05); return bp(rng.normal(size=len(t)), 2200, 6500) * np.exp(-t * 200)
def air(s, a, b, peak=.5):           # something moving past, slow and low
    t = tt(s); u = t / s; k = np.where(u < peak, np.sin(np.pi / 2 * u / peak), np.cos(np.pi / 2 * (u - peak) / (1 - peak))) ** 2; n = rng.normal(size=(len(t), 2)); return bp(n, a, b) * k[:, None]
put(press(.8), 0, .20, 0, .2); put(tick(), .10, .05)                                 # the key that locks it
put(air(3.6, 130, 520, .35), .02, .10, send=.4); put(air(2.6, 170, 700), 1.8, .075, send=.4)    # round to the front, and in
put(tick(), T['click'] - .02, .13, -.2, .1); put(press(1.1, .08), T['click'] - .015, .07, -.2, .1); put(tick(), T['click'] + .085, .06, -.2)
put(air(.9, 260, 1300, .4), T['click'], .07, send=.4)
for w in ev['walls']: put(air(1.0, 200, 900, .4), w - .3, .075, send=.5)
put(air(T['full'] - T['pull'], 120, 480), T['pull'], .10, send=.4)
put(press(.62, .2), T['out'] - .02, .17, 0, .35)                                       # the screen going off
ir = rng.normal(size=(int(1.6 * R), 2)) * np.exp(-tt(1.6) * 4)[:, None]; ir = bp(ir, 200, 3800); ir[:int(.012 * R)] = 0; ir /= np.sqrt((ir ** 2).sum(0))
fx += .35 * np.stack([fftconvolve(wet[:, c], ir[:, c])[:len(wet)] for c in (0, 1)], 1)
t = np.arange(N) / R; end = (np.clip(t / .002, 0, 1) * np.clip((T['stop'] - t) / .9, 0, 1) ** 1.4)[:, None]; fx = fx[:N] * end
wavfile.write('build/bare.wav', R, fx.astype(np.float32)); song = '../film/build/song/track.wav'
if os.path.exists(song):
    x = wavfile.read(song)[1].astype(float); x /= 32768 if np.abs(x).max() > 2 else 1; i = round(ev['from'] * R)
    wavfile.write('build/song.wav', R, (x[i:i + N] * end + fx * .5).astype(np.float32))

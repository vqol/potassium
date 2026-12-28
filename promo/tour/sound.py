"""the sound for the day. node shoot.js events, then: python sound.py   (numpy and scipy)
writes build/song.wav (the song over the noises) and build/noises.wav (only the noises). nothing here plays a note of its own."""
import json, numpy as np
from scipy.signal import butter, sosfilt
from scipy.io import wavfile
R = 48000; ev = json.load(open('build/events.json')); N = int(round(ev['stop'] * R)); rng = np.random.default_rng(11)
fx = np.zeros((N + R, 2)); tt = lambda s: np.arange(int(s * R)) / R
bp = lambda x, a, b: sosfilt(butter(2, [a, b], 'band', fs=R, output='sos'), x, axis=0)
def put(x, at, g, pan=0.):
    if x.ndim == 1: x = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1) * 2 ** .5
    i = max(0, int(at * R)); x = x[:len(fx) - i]; fx[i:i + len(x)] += x * g
def press(low=1., s=.09):            # a low laptop key: a dull knock, a bit of click
    t = tt(s); n = rng.normal(size=len(t)); f = 175 * low * rng.uniform(.93, 1.07)
    return bp(n, 1500 * low, 5200) * np.exp(-t * 170) * .55 + bp(n, 260 * low, 900) * np.exp(-t * 75) * .9 + np.sin(2 * np.pi * f * t) * np.exp(-t * 60) * .22
def up(): t = tt(.05); return bp(rng.normal(size=len(t)), 2200, 6500) * np.exp(-t * 200)
def air(s, a, b): t = tt(s); n = rng.normal(size=(len(t), 2)); k = np.sin(np.pi * np.clip(t / s, 0, 1)) ** 2; return bp(n, a, b) * k[:, None]
for w in ev['keys']: g = rng.uniform(.75, 1.1); p = rng.uniform(-.1, .3); put(press(rng.uniform(.95, 1.15)), w, .085 * g, p); put(up(), w + rng.uniform(.055, .08), .022 * g, p)
for w in ev['option']: put(press(.95, .12), w, .13, -.1); put(up(), w + .42, .04, -.1)
for w in ev['space']: put(press(.72, .16), w, .19, .1); put(up(), w + .2, .04, .1)
for w in ev['enter']: put(press(.82, .13), w, .14, .3); put(up(), w + .1, .035, .3)
for w in ev['esc']: put(press(1.05, .1), w, .08, -.2); put(up(), w + .09, .025, -.2)
for w in ev['open']: put(air(.30, 350, 1500), w - .04, .045)
for w in ev['notch']: put(air(.42, 240, 1100), w - .02, .055, .1)
for w in ev['shut']: put(air(.36, 220, 900), w, .045)
for w, s in ev['moves']: put(air(s, 130, 520), w, .050)               # the camera, barely
put(up(), ev['click'] - .02, .09); put(up(), ev['click'] + .07, .05)
# rain on a window, from the first frame until the sun's out. closer while the weather page is up
a, b, c = ev['rain']; t = tt(c + .8); n = rng.normal(size=(len(t), 2)); near = np.interp(t, [0, 2.3, 2.8, 5.9, 7.2, c - .8, c + .7], [.6, .6, 1, 1, .42, .36, 0]); put((bp(n, 900, 6500) * .30 + bp(n, 250, 900) * .28) * near[:, None], 0, .038)
for _ in range(330):
    w = c * rng.random() ** 1.4; s = tt(.05); put(bp(rng.normal(size=len(s)), *(lambda f: (f, f * 1.7))(rng.uniform(900, 3600))) * np.exp(-s * rng.uniform(120, 260)), w, rng.uniform(.01, .05) * np.interp(w, t, near), rng.uniform(-.8, .8))
# the rest of the day has a quiet room round it
n = rng.normal(size=(N + R, 2)); put(bp(n, 90, 700), 0, .0042)

tr = wavfile.read('../film/build/song/track.wav')[1].astype(float); tr /= np.abs(tr).max(); cut = ev['eve']; f = .012; mus = np.zeros((N + R, 2))
def lay(x, i): x = x[:len(mus) - i]; mus[i:i + len(x)] += x
k = int(f * R); r = np.sin(np.linspace(0, np.pi / 2, k))[:, None]
one = tr[:int(cut * R) + k].copy(); one[-k:] *= r[::-1]; two = tr[int((cut + ev['skip']) * R):int((ev['stop'] + ev['skip'] + .5) * R)].copy(); two[:k] *= r; lay(one, 0); lay(two, int(cut * R))
t = np.arange(N) / R; end = (np.clip(t / .002, 0, 1) * np.clip((ev['stop'] - t) / 1.5, 0, 1) ** 1.3)[:, None]
wavfile.write('build/song.wav', R, ((mus * .62 + fx * .9)[:N] * end * .8).astype(np.float32)); wavfile.write('build/noises.wav', R, (fx[:N] * end * 2).astype(np.float32))

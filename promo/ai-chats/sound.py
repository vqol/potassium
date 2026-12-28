"""the sound, two ways: build/song.wav has the song, build/plain.wav only the keys, clicks and pages.
node shoot.js events, then: python sound.py   (numpy and scipy)"""
import json, numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
from scipy.io import wavfile
R = 48000; ev = json.load(open('build/events.json')); bar = ev['bar']; N = int(ev['stop'] * R); rng = np.random.default_rng(11)
fx = np.zeros((N + R * 3, 2)); wet = np.zeros_like(fx); tt = lambda s: np.arange(int(s * R)) / R
bp = lambda x, a, b: sosfilt(butter(2, [a, b], 'band', fs=R, output='sos'), x, axis=0)
def put(x, at, g, pan=0., send=0.):
    if x.ndim == 1: x = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1) * 2 ** .5
    i = max(0, int(at * R)); x = x[:len(fx) - i] * g; fx[i:i + len(x)] += x; wet[i:i + len(x)] += x * send
def press(low=1., s=.09):            # a low laptop key: a dull knock, a bit of click
    t = tt(s); n = rng.normal(size=len(t)); f = 175 * low * rng.uniform(.93, 1.07)
    return bp(n, 1500 * low, 5200) * np.exp(-t * 170) * .55 + bp(n, 260 * low, 900) * np.exp(-t * 75) * .9 + np.sin(2 * np.pi * f * t) * np.exp(-t * 60) * .22
def up(): t = tt(.05); return bp(rng.normal(size=len(t)), 2200, 6500) * np.exp(-t * 200)
def paper(s):                        # a sheet sliding over another: a soft hush, with a little grain in it, and it settles
    t = tt(s); u = t / s; n = rng.normal(size=(len(t), 2)); g = np.repeat(rng.uniform(.55, 1.2, int(s * 90) + 2), R // 90)[:len(t)]; g = np.convolve(g, np.ones(400) / 400, 'same')
    return (bp(n, 380, 1500) + .35 * bp(n, 1500, 4200) * g[:, None]) * (np.sin(np.pi * u ** .8) ** 2)[:, None]
for w in ev['keys']: g = rng.uniform(.75, 1.1); p = rng.uniform(-.2, .2); put(press(rng.uniform(.95, 1.15)), w, .085 * g, p, .1); put(up(), w + rng.uniform(.055, .08), .022 * g, p)
put(press(1.05), 0, .08); put(up(), .07, .02)      # one is on its way down as it starts
for w in ev['arrows']: put(press(1.1), w, .1, .25, .1); put(up(), w + .07, .025, .25)
for w in ev['enter']: put(press(.82, .13), w, .15, .15, .12); put(up(), w + .09, .035, .15)
for w in ev['combo']: put(press(.9, .11), w - .09, .1, -.25, .1); put(press(1.05), w, .1, .1, .1); put(up(), w + .1, .03)
for w in ev['clicks']: put(up(), w - .02, .09); put(press(1.5, .05), w - .02, .05); put(up(), w + .07, .05)
for w in ev['turns']: put(paper(.7), w - .36, .05, send=.15); put(press(.6, .16), w + .24, .045, 0, .2)
ir = rng.normal(size=(int(.9 * R), 2)) * np.exp(-tt(.9) * 7)[:, None]; ir = bp(ir, 250, 4000); ir[:int(.01 * R)] = 0; ir /= np.sqrt((ir ** 2).sum(0))
fx += .3 * np.stack([fftconvolve(wet[:, c], ir[:, c])[:len(wet)] for c in (0, 1)], 1); fx = fx[:N]; t = np.arange(N) / R; end = np.clip((ev['stop'] - t) / .02, 0, 1)[:, None]
wavfile.write('build/plain.wav', R, (fx * end).astype(np.float32))
# bar 30 of the song to bar 46: a line starts on the first frame, and the last one ends as the name comes up
tr = wavfile.read('../film/build/song/track.wav')[1].astype(float); a = int(30 * bar * R); s = tr[a:a + N].copy(); s /= np.abs(s).max(); k = int(.004 * R); s[:k] *= np.linspace(0, 1, k)[:, None]
s *= (np.clip((ev['stop'] - t) / .9, 0, 1) ** 1.2)[:, None]; wavfile.write('build/song.wav', R, (s * .4 + fx * 1.1 * end).astype(np.float32))

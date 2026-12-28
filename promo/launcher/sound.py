"""the sound: a stretch of the song, and the noises of keys under it. no music is made here.
node shoot.js events, then: python sound.py   (numpy and scipy)   writes build/song.wav and build/keys.wav
the song is build/song/track.wav in ../film, 48k stereo, 140 a minute with bar 0 at 0:00. it isn't in git"""
import json, os, numpy as np
from scipy.signal import butter, sosfilt
from scipy.io import wavfile
os.chdir(os.path.dirname(os.path.abspath(__file__)))
R = 48000; BAR = 60 / 140 * 4; FROM = 27; ev = json.load(open('build/events.json')); N = round(ev['T']['stop'] * R); rng = np.random.default_rng(5)
fx = np.zeros((N + R, 2)); tt = lambda s: np.arange(int(s * R)) / R
bp = lambda x, a, b: sosfilt(butter(2, [a, b], 'band', fs=R, output='sos'), x, axis=0)
def put(x, at, g, pan=0.):
    if x.ndim == 1: x = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1) * 2 ** .5
    i = max(0, int(at * R)); fx[i:i + len(x)] += x[:len(fx) - i] * g
def press(low=1., s=.09):            # a low laptop key: a dull knock, a bit of click
    t = tt(s); n = rng.normal(size=len(t)); f = 175 * low * rng.uniform(.93, 1.07)
    return bp(n, 1500 * low, 5200) * np.exp(-t * 170) * .55 + bp(n, 260 * low, 900) * np.exp(-t * 75) * .9 + np.sin(2 * np.pi * f * t) * np.exp(-t * 60) * .22
def up(): t = tt(.05); return bp(rng.normal(size=len(t)), 2200, 6500) * np.exp(-t * 200)
def air(s, a, b): t = tt(s); return bp(rng.normal(size=(len(t), 2)), a, b) * (np.sin(np.pi * t / s) ** 2)[:, None]
for w in ev['keys']:
    put(press(rng.uniform(.95, 1.15)), w, .5 * rng.uniform(.75, 1.1), rng.uniform(-.2, .2)); put(up(), w + rng.uniform(.05, .07), .10)
for w in ev['cuts']: put(press(.72, .16), w, .62)                    # a deeper key on every cut
put(press(.95, .12), ev['option'], .8, -.25); put(press(.72, .16), ev['space'], 1.15); put(air(.30, 350, 1500), ev['space'], .16)
for w in ev['enter']: put(press(.82, .13), w, .85, .15)
fx = fx[:N]; tail = np.clip((N - np.arange(N)) / R / .02, 0, 1)[:, None]
def save(n, x): wavfile.write(f'build/{n}.wav', R, x.astype(np.float32))
save('keys', fx * tail * .5 / np.abs(fx).max())
f = '../film/build/song/track.wav'
if os.path.exists(f):
    x = wavfile.read(f)[1]; x = x / (32768 if x.dtype == np.int16 else 1); a = round(FROM * BAR * R); x = x[a:a + N].astype(float); t = np.arange(N) / R
    x *= (np.clip(t / .004, 0, 1) * np.clip((N / R - t) / .30, 0, 1) ** 1.2)[:, None]
    rms = lambda y: np.sqrt((y ** 2).mean()); m = x + fx * (rms(x) * .30 / rms(fx)); save('song', m * .8 / np.abs(m).max())

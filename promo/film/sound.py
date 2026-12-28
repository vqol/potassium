"""the film's sound, all of it made here: a quiet score and the noises of keys and windows.
node shoot.js events, then: python sound.py   (numpy and scipy)   writes build/film.wav"""
import json, os, numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
from scipy.io import wavfile
R = 48000; ev = json.load(open('build/events.json')); T = ev['T']; N = int(T['stop'] * R); rng = np.random.default_rng(3)
mus = np.zeros((N + R * 6, 2)); fx = np.zeros_like(mus); wet = np.zeros_like(mus)
hz = lambda n: 440 * 2 ** ((n - 69) / 12)
tt = lambda s: np.arange(int(s * R)) / R
lp = lambda x, f, o=2: sosfilt(butter(o, f, 'low', fs=R, output='sos'), x, axis=0)
hp = lambda x, f, o=2: sosfilt(butter(o, f, 'high', fs=R, output='sos'), x, axis=0)
bp = lambda x, a, b: sosfilt(butter(2, [a, b], 'band', fs=R, output='sos'), x, axis=0)
def put(to, x, at, g=1., pan=0., send=0.):
    if x.ndim == 1: x = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1) * 2 ** .5
    i = int(at * R); x = x[:len(to) - i] * g; to[i:i + len(x)] += x
    if send: wet[i:i + len(x)] += x * send
def edge(x, a, b): n = len(x); t = np.arange(n) / R; k = np.clip(t / a, 0, 1) ** 1.5 * np.clip((n / R - t) / b, 0, 1) ** 1.5; return x * (k if x.ndim == 1 else k[:, None])

# ------------------------------------------------ the score. d major, 80 a minute, a chord to a bar
def pad(notes, s, bright):
    t = tt(s); o = np.zeros((len(t), 2))
    for n in notes:
        for d, p in ((-.06, -.7), (.05, .7), (0, 0)):
            f = hz(n + d); ph = rng.random() * 6.28; w = sum(np.sin(2 * np.pi * f * k * t + ph * k) / k ** 1.7 for k in range(1, 9)); o += np.stack([w * (1 - p) / 2, w * (1 + p) / 2], 1)
    return edge(lp(o, bright), 1.1, 1.6) / len(notes)
def key(n, s=3.2, soft=1.):          # a felt hammer on a string
    t = tt(s); f = hz(n); o = sum(np.sin(2 * np.pi * f * k * (1 + .0002 * k * k) * t) * a * np.exp(-t * (1.1 + .75 * k) * (f / 330) ** .4) for k, a in ((1, 1), (2, .42 * soft), (3, .16 * soft), (4, .07 * soft), (6, .02)))
    return edge(o * np.clip(t / .004, 0, 1), .002, .4) + lp(rng.normal(size=len(t)), 900) * np.exp(-t * 90) * .10
def sub(n, s): t = tt(s); f = hz(n); return edge(np.sin(2 * np.pi * f * t) + .22 * np.sin(4 * np.pi * f * t), .03, .5) * np.exp(-t * .35)
def kick(): t = tt(.4); return np.sin(2 * np.pi * (46 * t + 34 / 32 * (1 - np.exp(-32 * t)))) * np.exp(-t * 11) * np.clip(t / .002, 0, 1)
def tick(): t = tt(.07); return hp(rng.normal(size=len(t)), 6500) * np.exp(-t * 75)
D, G, B, A, E = (38, [54, 57, 62, 64]), (43, [55, 59, 62, 66]), (47, [54, 57, 61, 66]), (45, [52, 57, 61, 64]), (40, [55, 59, 62, 66])
beat = .75; t0 = T['in']; end = T['end']
put(mus, pad([50, 57, 62, 66], 7.4, 700), 0, .115, send=.5)          # before the launcher opens there's only this
for at, n in ((.9, 69), (2.4, 66), (4.05, 64)): put(mus, key(n, soft=.6), at, .10, rng.uniform(-.3, .3), .8)
song = [D, D, G, A, B, G, D, B, G, D, G, A, B, G]; at = t0; i = 0
line = [74, None, 73, 69, None, 66, 69, None, 71, None, 69, 66, None, 64, 66, None]
while at < end - .1:
    root, ch = song[i % len(song)]; s = min(4 * beat, end - at)
    lift = 0 if at < T['notch'] else 1
    put(mus, pad(ch, s + 1.5, 900 + 500 * lift), at - .15 if i else at, .10 + .025 * lift, send=.45); put(mus, sub(root, s + .3), at, .065 + .02 * lift)
    for q in range(8):                                                 # eighths, broken chord
        w = at + q * beat / 2
        if w > end - .3: break
        n = ch[[0, 2, 1, 3, 2, 1, 3, 2][q]] + 12; put(mus, key(n, 2.2, .7), w + rng.uniform(-.006, .006), (.055 if q % 2 else .085) * rng.uniform(.85, 1.1), rng.uniform(-.45, .45), .45)
        m = line[(i * 8 + q) % 16]
        if lift and m and i % 2 == 0 and q in (0, 3, 5): put(mus, key(m + (12 if q == 0 else 0), 3), w, .07, .15, .8)
    if at >= T['notch'] - .01:
        for b in range(4):
            w = at + b * beat
            if w < end - .3: put(mus, kick(), w, .22 if b % 2 == 0 else .13); put(mus, tick(), w + beat / 2, .030, .35, .2); put(mus, tick(), w + beat * .75, .012, -.35, .2)
    at += 4 * beat; i += 1
put(mus, pad([50, 57, 62, 66, 69], 5.6, 1000), end - .1, .12, send=.6); put(mus, sub(38, 3.4), end, .08)
for k, n in enumerate((62, 69, 74, 78)): put(mus, key(n, 3.6, .8), end + .1 + k * .19, .09, (k - 1.5) * .25, .9)

# ------------------------------------------------ or the real song, if build/song/track.wav is there (48k stereo, kept out of git)
# in time with the lyrics on screen: 13.1s in at the notch, 44.814s in at the lock screen. the skip between is 8 bars, so the beat never trips
real = os.path.exists('build/song/track.wav')
if real:
    tr = wavfile.read('build/song/track.wav')[1].astype(float); bar = 60 / 140 * 4; zero = T['notch'] - 13.1; cut = 27.40; f = .03
    mus[:] = 0; wet[:] = 0
    for a, b, at in ((0, bar, zero - bar * 3), (bar * 2, bar * 4, zero - bar * 2), (0, cut, zero), (cut + 8 * bar, 44.814 + T['stop'] - T['lock'], zero + cut)):   # three bars of its intro loop, then the song from the top
        x = tr[int(a * R):int((b + f) * R)].copy(); k = int(f * R); r = np.linspace(0, np.pi / 2, k)[:, None]
        if a: x[:k] *= np.sin(r)
        x[-k:] *= np.cos(r); x = x[:len(mus) - int(at * R)]; put(mus, x, at, .34)
    # wind from the first frame, rising and brightening, gone a breath before the beat drops
    s = zero - bar * 3 - .035; t = tt(s); u = t / s; n = rng.normal(size=(len(t), 2)); n = .75 * n + .25 * n[:, ::-1]; w = np.zeros_like(n)
    for i, f0 in enumerate(np.geomspace(260, 7000, 9)): w += bp(n, f0 * .72, f0 * 1.38) * (np.exp(-((u * 6.2 + 1.2 - i) / 1.7) ** 2) * (1 + .25 * np.sin(2 * np.pi * (.7 + .13 * i) * t + i)))[:, None]
    w /= np.sqrt(np.convolve((w ** 2).mean(1), np.ones(R // 4), 'same') / np.convolve(np.ones(len(w)), np.ones(R // 4), 'same'))[:, None]; w *= ((.45 + .55 * u ** 1.5) * np.clip(t / .06, 0, 1) * np.clip((s - t) / .08, 0, 1))[:, None]; put(mus, w, 0, .045)

# ------------------------------------------------ the noises
def press(low=1., s=.09):            # a low laptop key: a dull knock, a bit of click
    t = tt(s); n = rng.normal(size=len(t)); f = 175 * low * rng.uniform(.93, 1.07)
    return bp(n, 1500 * low, 5200) * np.exp(-t * 170) * .55 + bp(n, 260 * low, 900) * np.exp(-t * 75) * .9 + np.sin(2 * np.pi * f * t) * np.exp(-t * 60) * .22
def up(): t = tt(.05); return bp(rng.normal(size=len(t)), 2200, 6500) * np.exp(-t * 200)
def air(s, a, b): t = tt(s); n = rng.normal(size=(len(t), 2)); k = np.sin(np.pi * np.clip(t / s, 0, 1)) ** 2; return bp(n, a, b) * k[:, None]
for w in ev['keys']: g = rng.uniform(.75, 1.1); p = rng.uniform(-.2, .2); put(fx, press(rng.uniform(.95, 1.15)), w, .085 * g, p, .10); put(fx, up(), w + rng.uniform(.055, .08), .022 * g, p)
put(fx, press(.95, .12), ev['option'], .17, -.25, .12); put(fx, press(.72, .16), ev['space'], .24, 0, .14)
for w in ev['ups']: put(fx, up(), w, .045)
for w in ev['enter']: put(fx, press(.82, .13), w, .15, .15, .12)
for w in ev['open']: put(fx, air(.30, 350, 1500), w - .04, .05, send=.3)
put(fx, air(.42, 240, 1100), ev['notch'] - .02, .075, send=.3); put(fx, air(.36, 220, 900), ev['shut'], .05, send=.3)
put(fx, up(), ev['click'] - .02, .09); put(fx, up(), ev['click'] + .07, .05); put(fx, air(.55, 260, 1200), ev['click'], .055, send=.3)
for k, n in enumerate(() if real else (81, 88)): put(fx, key(n, 1.2, .5), ev['set'] + k * .11, .055, .1, .5)
n = rng.normal(size=(int((T['lock'] - T['sky']) * R), 2)); rain = bp(n, 900, 6500) * .30 + bp(n, 250, 900) * .28       # the weather page, behind glass
put(fx, edge(rain, .35, .3), T['sky'], .035)
for _ in range(90): t = tt(.03); put(fx, np.sin(2 * np.pi * rng.uniform(1400, 3400) * t) * np.exp(-t * 190), T['sky'] + rng.uniform(.2, T['lock'] - T['sky'] - .3), rng.uniform(.002, .009), rng.uniform(-.8, .8), .4)

ir = rng.normal(size=(int(2.6 * R), 2)) * np.exp(-tt(2.6) * 2.6)[:, None]; ir = hp(lp(ir, 4200, 1), 220); ir[:int(.018 * R)] = 0; ir /= np.sqrt((ir ** 2).sum(0))
rev = np.stack([fftconvolve(wet[:, c], ir[:, c])[:len(wet)] for c in (0, 1)], 1)
mix = hp(mus * .9 + fx * 1.15 + rev * .30, 28)[:N]; t = np.arange(N) / R; mix *= (np.clip(t / (.003 if real else .5), 0, 1) * np.clip((T['stop'] - t) / 1.4, 0, 1) ** 1.3)[:, None]
mix = np.tanh(mix / np.abs(mix).max() * 1.15) / 1.15
wavfile.write('build/raw.wav', R, (mix * .8).astype(np.float32))

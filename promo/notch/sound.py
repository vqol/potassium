"""the notch video's sound: the song if it's there, and soft noises of keys, clicks and movement. no notes are made here.
python sound.py bands          SoundMeter.swift's five levels for the whole song, for the bars in the notch
node shoot.js events; python sound.py      writes build/song.wav and build/no-song.wav   (numpy and scipy)"""
import json, os, sys, numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
from scipy.io import wavfile
os.chdir(os.path.dirname(os.path.abspath(__file__))); R = 48000; TR = '../film/build/song/track.wav'
if sys.argv[1:] == ['bands']:
    _, x = wavfile.read(TR); x = x.astype(float).mean(1); x /= np.abs(x).max(); n = 1024; w = np.hanning(n); edges = np.array([40, 130, 380, 1100, 3600, 12000]) / (R / n)
    peaks = np.full(5, .02); s = np.zeros(5); out = []
    for i in range(0, len(x) - n, R // 24):
        p = np.abs(np.fft.rfft(x[i:i + n] * w)) ** 2 * 4
        for k in range(5):
            a = max(1, int(edges[k])); b = min(511, max(a + 1, int(edges[k + 1]))); loud = np.sqrt(p[a:b].mean()) / n; peaks[k] = max(loud, peaks[k] * .994, .0004); to = min(1, loud / peaks[k]) ** .75; s[k] += (to - s[k]) * (.8 if to > s[k] else .5)
        out.append([round(v, 3) for v in s])
    json.dump(out, open('build/bands.json', 'w')); sys.exit()
ev = json.load(open('build/events.json')); BAR, STOP, TURN = ev['BAR'], ev['STOP'], ev['TURN']; N = round(STOP * R); rng = np.random.default_rng(14); fx = np.zeros((N + 3 * R, 2)); wet = np.zeros_like(fx)
tt = lambda s: np.arange(int(s * R)) / R
bp = lambda x, a, b: sosfilt(butter(2, [a, b], 'band', fs=R, output='sos'), x, axis=0)
def put(x, at, g, pan=0., send=0.):
    if x.ndim == 1: x = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1) * 2 ** .5
    i = max(0, int(at * R)); x = x[:len(fx) - i] * g; fx[i:i + len(x)] += x; wet[i:i + len(x)] += x * send
def key(low=1., s=.10): t = tt(s); n = rng.normal(size=len(t)); return bp(n, 1500 * low, 5200) * np.exp(-t * 170) * .5 + bp(n, 240 * low, 850) * np.exp(-t * 70) * .95        # a low laptop key
def click(): t = tt(.05); return bp(rng.normal(size=len(t)), 1800, 6000) * np.exp(-t * 210) + bp(rng.normal(size=len(t)), 300, 900) * np.exp(-t * 110) * .5
def air(s, a, b, peak=.35):                                              # something soft moving past: quick to rise, slower to go
    t = tt(s); u = t / s; n = rng.normal(size=(len(t), 2)); k = np.where(u < peak, np.sin(np.pi / 2 * u / peak), np.cos(np.pi / 2 * (u - peak) / (1 - peak))) ** 2; return bp(n, a, b) * k[:, None]
def felt(): t = tt(.16); return bp(rng.normal(size=len(t)), 90, 420) * np.exp(-t * 38) * np.clip(t / .003, 0, 1)                                                              # a padded stop
put(air(.24, 260, 1300, .12), 0, .05, send=.3); put(felt(), .04, .09, send=.1)
for at, how in ev['moves']:
    s, a, b, g = {'open': (.44, 230, 1300, .080), 'shut': (.38, 220, 1000, .060), 'wing': (.30, 280, 1200, .052)}[how]; put(air(s, a, b), at, g, send=.3); put(felt(), at + {'open': .22, 'shut': .19, 'wing': .16}[how], .10 if how == 'open' else .075, send=.1)
put(air(.30, 500, 2200), ev['turn'], .035, send=.3)
for w in ev['keys']: put(key(rng.uniform(.95, 1.1)), w, .085, .25, .1); put(click(), w + .075, .018, .25)
for w in ev['press']: put(click(), w - .05, .055, .1, .1); put(click(), w + .05, .030, .1)
put(key(.6, .14), ev['plug'], .11, -.35, .15); put(click(), ev['plug'] + .012, .05, -.35)      # the charger, going in
a, b = ev['dial']; f = lambda x: x ** 3 * (x * (x * 6 - 15) + 10); u = np.linspace(0, 1, 4000)
for m in range(1, 11): put(click(), a + (b - a) * u[np.searchsorted(f(u), (m - .5) / 10)], .020, -.2)     # a tick for each minute
a, b = ev['pull']; put(air(b - a, 160, 700, .45), a, .045, send=.35)
ir = rng.normal(size=(int(1.2 * R), 2)) * np.exp(-tt(1.2) * 6)[:, None]; ir = bp(ir, 220, 4000); ir /= np.sqrt((ir ** 2).sum(0)); fx += .3 * np.stack([fftconvolve(wet[:, c], ir[:, c])[:len(wet)] for c in (0, 1)], 1); fx = fx[:N]
out = np.clip((STOP - np.arange(N) / R) / .12, 0, 1)[:, None]; fx *= out; wavfile.write('build/no-song.wav', R, fx.astype(np.float32))
if os.path.exists(TR):
    tr = wavfile.read(TR)[1].astype(float); tr /= np.abs(tr).max(); T0, T1 = 14 * BAR, 28 * BAR; k = int(.012 * R); mus = np.zeros((N, 2)); ramp = np.linspace(0, np.pi / 2, k)[:, None]
    # its bars 14 to 23, then 28 to 31. joined on the bar line, and it ends where a line of the song ends
    c = round(TURN * R); a = tr[round(T0 * R):round(T0 * R) + c + k].copy(); a[-k:] *= np.cos(ramp); b = tr[round(T1 * R):round(T1 * R) + N - c].copy(); b[:k] *= np.sin(ramp); mus[:c + k] += a; mus[c:] += b
    mus *= np.clip((STOP - np.arange(N) / R) / .22, 0, 1)[:, None] ** 1.2; wavfile.write('build/song.wav', R, (mus * .5 + fx * .62).astype(np.float32))

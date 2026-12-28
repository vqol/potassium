#!/usr/bin/env python3
"""puts any song on the promos. the picture isn't touched, so it takes seconds.

    python3 swap.py song.mp3                      every promo in this folder
    python3 swap.py song.mp3 launcher notch       only those
    python3 swap.py song.mp3 --start 0:45         from there, moved onto the nearest beat
    python3 swap.py song.mp3 --keys 0             without the key and click noises

it finds the song's beat, picks a strong part that starts on a bar, and nudges the speed (never the pitch) if
that puts the cuts on the beat. it reads <name>-no-song.mp4 and writes <name>-<song>.mp4 beside it.
needs ffmpeg: brew install ffmpeg"""
import argparse, array, cmath, math, os, re, shutil, subprocess, sys

FILM = 140                                 # the promos are cut to 140 beats a minute
FIRST = {'launch': 1.3429}                 # where a film's first bar starts, if that isn't its first frame
SHOWS = {'notch', 'lock-screen', 'tour', 'launch'}      # these have a song's cover and lyrics in the picture
NEAR = .09                                 # how far the speed may be nudged
RATE, HOP = 11025, 110                     # about 100 looks a second

def run(*a): return subprocess.run(a, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
def length(f): return float(run('ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', f).stdout)
def levels(song, band):
    "how loud one band of the song is, a hundred times a second"
    x = array.array('h'); x.frombytes(run('ffmpeg', '-v', 'error', '-i', song, '-map', '0:a:0', '-af', band, '-ac', '1', '-ar', str(RATE), '-f', 's16le', '-').stdout)
    return [sum(map(abs, x[i:i + HOP])) / HOP for i in range(0, len(x) - HOP, HOP)]
def hits(l):
    "where it jumps up"
    g = [math.log1p(v / 60) for v in l]; return [0, 0] + [max(0, g[i] - g[i - 2]) for i in range(2, len(g))]

def beat(on):
    "beats a minute, and how far into the song one of them is"
    fps = RATE / HOP; m = sum(on) / len(on); on = [v - m for v in on]
    def spin(on, w):
        s = 0j; r = cmath.exp(w); z = 1 + 0j
        for v in on: s += v * z; z *= r
        return s
    some = on[:int(fps * 90)]
    def score(o, b): return abs(spin(o, -2j * math.pi * b / 60 / fps)) + .5 * abs(spin(o, -4j * math.pi * b / 60 / fps))
    top = max((70 + i * .5 for i in range(221)), key=lambda b: score(some, b) * math.exp(-.5 * (math.log2(b / 125) / .6) ** 2))
    for step in (.1, .02): top = max((top + step * i for i in range(-6, 7)), key=lambda b: score(on, b))
    return top, (-cmath.phase(spin(on, -2j * math.pi * top / 60 / fps)) / (2 * math.pi) % 1) * 60 / top

def clock(s):
    p = s.split(':'); return sum(float(v) * 60 ** i for i, v in enumerate(reversed(p)))
def show(t): return '%d:%04.1f' % (t // 60, t % 60)

def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument('song'); a.add_argument('names', nargs='*'); a.add_argument('--start', type=clock); a.add_argument('--keys', type=float, default=1, help='how loud the key and click noises are, 0 to 2'); a.add_argument('--folder', default=os.path.dirname(os.path.abspath(__file__)))
    o = a.parse_args()
    if not shutil.which('ffmpeg') or not shutil.which('ffprobe'): sys.exit('this needs ffmpeg. to get it: brew install ffmpeg')
    if not os.path.exists(o.song): sys.exit("can't find " + o.song)
    films = sorted(f[:-12] for f in os.listdir(o.folder) if f.endswith('-no-song.mp4')); names = o.names or films
    if not films: sys.exit('no <name>-no-song.mp4 files in ' + o.folder)
    for n in names:
        if n not in films: sys.exit(f"there's no {n} here. there's: " + ', '.join(films))
    low, every = levels(o.song, 'lowpass=f=150'), levels(o.song, 'anull'); fps = RATE / HOP; long = len(every) / fps
    lo, al = hits(low), hits(every); on = [x + y for x, y in zip(lo, al)]; bpm, first = beat(on)
    # the same song counted twice as fast or half as fast is still on the beat
    count = min((bpm * k for k in (.5, 1, 2)), key=lambda b: abs(math.log(FILM / b))); speed = FILM / count; fits = abs(speed - 1) <= NEAR
    if not fits: speed = 1
    step = 60 / count; n = int((long - first) / step); near = lambda l, t: max(l[max(0, int(t * fps) - 4):int(t * fps) + 6] or [0])
    beats = [first + i * step for i in range(n)]; one = max(range(4), key=lambda p: sum(near(lo, t) + .4 * near(al, t) for t in beats[p::4]) / max(1, len(beats[p::4]))); bars = beats[one::4]
    add = [0]; [add.append(add[-1] + v) for v in every]; loud = lambda s, e: (add[max(0, min(len(every), int(e * fps)))] - add[max(0, int(s * fps))]) / max(1, int((e - s) * fps)); most = max(every) or 1
    print(f'{count:.1f} beats a minute' + (f', played at {speed * 100:.1f}% speed so the cuts land on it' if fits and abs(speed - 1) > .002 else '' if fits else ". too far from the films' 140 to match, so it starts on a bar but not every cut will hit"))
    tag = re.sub(r'[^a-z0-9]+', '-', os.path.splitext(os.path.basename(o.song))[0].lower()).strip('-')[:40]
    for name in names:
        film = os.path.join(o.folder, name + '-no-song.mp4'); out = os.path.join(o.folder, f'{name}-{tag}.mp4'); d = length(film); lead = FIRST.get(name, 0) * speed; need = d * speed
        can = [t for t in bars if t - lead >= -.02 and t - lead + need <= long + .1] or bars[:1] or [0]
        # loud all the way through, and louder than what came just before it
        t = min(beats or [0], key=lambda t: abs(t - lead - o.start)) if o.start is not None else max(can, key=lambda t: loud(t - lead, t - lead + need) / most + .5 * (loud(t, t + 4 * step) - (loud(t - 4 * step, t) if t > 4 * step else 0)) / most)
        s = max(0, t - lead); pre = f'atrim=start={s:.4f}:duration={need + .5:.4f},asetpts=PTS-STARTPTS,' + (f'atempo={speed:.6f},' if speed != 1 else '') + f'aresample=48000,aformat=channel_layouts=stereo,apad,atrim=duration={d:.4f}'
        said = run('ffmpeg', '-hide_banner', '-i', o.song, '-map', '0:a:0', '-af', pre + ',ebur128', '-f', 'null', '-').stderr.decode(); lufs = float(re.findall(r'I:\s+(-?[\d.]+|-inf) LUFS', said)[-1])
        run('ffmpeg', '-v', 'error', '-y', '-i', film, '-i', o.song, '-filter_complex',
            f'[1:a:0]{pre},volume={-15.8 - max(lufs, -50):.2f}dB,afade=t=in:d=0.004,afade=t=out:st={d - .8:.3f}:d=0.8[m];[0:a]volume={o.keys}[k];[m][k]amix=inputs=2:normalize=0:duration=first,alimiter=limit=0.8:level=0:attack=2:release=60[o]',
            '-map', '0:v', '-map', '[o]', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '256k', '-ar', '48000', '-movflags', '+faststart', '-t', f'{d:.4f}', out)
        print(f'{os.path.basename(out)}   from {show(s)}' + (f'   the song stops before the film does' if s + need > long + .1 else '') + ('   the picture still shows beginners luck' if name in SHOWS else ''))
if __name__ == '__main__':
    try: main()
    except subprocess.CalledProcessError as e: sys.exit(e.stderr.decode().strip().splitlines()[-1])

// node shoot.js still 9.5 12            pictures of those moments, in build/still. DPR=1 or 2
// node shoot.js sheet a b step out.png  a contact sheet
// node shoot.js events                  what sound.py follows
// node shoot.js film a b out.mkv [w]    frames a up to b, into a lossless-enough file
// it needs the launch film's plates in ../film/build. sound.py bands first, so the bars in the notch follow the song
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { spawn, execFileSync: x } = require('child_process')
process.chdir(__dirname); fs.mkdirSync('build/still', { recursive: true })
const [mode, ...a] = process.argv.slice(2), F = '../film/build/', has = f => fs.existsSync(f), json = f => JSON.parse(fs.readFileSync(f))
const song = has(F + 'song/lyrics.lrc') ? { ...json(F + 'song/about.json'), lrc: fs.readFileSync(F + 'song/lyrics.lrc', 'utf8').trim(), cover: F + 'song/cover.jpg' } : null, front = { silver: json(F + 'plate/front/silver.json') }, bands = has('build/bands.json') ? json('build/bands.json') : null, W = 1080, H = 1920
; (async () => {
  const dpr = mode == 'film' ? +(a[3] || 2160) / W : mode == 'sheet' ? .5 : +(process.env.DPR || 1)
  const b = await chromium.launch({ args: ['--allow-file-access-from-files', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--force-color-profile=srgb', '--disable-lcd-text', '--font-render-hinting=none'] }), p = await b.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: dpr })
  p.on('pageerror', e => { console.error(e); process.exit(1) }); p.on('console', m => m.type() == 'error' && console.error(m.text()))
  await p.addInitScript(([s, f, l, w]) => { window.FRONT = f; if (s) window.SONG = s; if (l) window.BANDS = l; if (w) window.WALLS = w }, [song, front, bands, process.env.WALL ? [[-1, process.env.WALL, 'Finder', 0]] : null])
  await p.goto('file://' + path.resolve('notch.html')); await p.evaluate(() => window.ready2)
  const cdp = await p.context().newCDPSession(p), snap = async t => { await p.evaluate(t => seek(t), t); return Buffer.from((await cdp.send('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true, clip: { x: 0, y: 0, width: W, height: H, scale: dpr } })).data, 'base64') }
  if (mode == 'events') fs.writeFileSync('build/events.json', JSON.stringify(await p.evaluate(() => window.events)))
  if (mode == 'still') for (const t of a) fs.writeFileSync(`build/still/${t}.png`, await snap(+t))
  if (mode == 'sheet') { fs.rmSync('build/sheet', { recursive: true, force: true }); fs.mkdirSync('build/sheet'); let i = 0; for (let t = +a[0]; t < +a[1] - 1e-6; t += +a[2]) fs.writeFileSync(`build/sheet/${String(i++).padStart(4, '0')}.png`, await snap(t)); const n = Math.min(8, i); x('ffmpeg', ['-v', 'error', '-y', '-i', 'build/sheet/%04d.png', '-vf', `scale=${Math.floor(1920 / n)}:-2,tile=${n}x${Math.ceil(i / n)}`, '-frames:v', '1', a[3]]) }
  if (mode == 'film') {
    const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-c:v', 'png', '-framerate', '60', '-i', '-', '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '5', '-vf', `scale=${W}:${H}:flags=area+accurate_rnd:out_color_matrix=bt709:out_range=tv,format=yuv444p`, '-threads', '1', a[2]], { stdio: ['pipe', 'inherit', 'inherit'] })
    for (let f = +a[0]; f < +a[1]; f++) { const d = await snap(f / 60 + 1e-5); if (!ff.stdin.write(d)) await new Promise(r => ff.stdin.once('drain', r)); if (f % 60 == 0) console.log(f) } ff.stdin.end(); await new Promise(r => ff.on('close', r))
  }
  await b.close()
})()

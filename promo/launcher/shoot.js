// node shoot.js still 0 3.2 ...     pictures of those moments, in build/still
// node shoot.js events             when each key goes down, for sound.py
// node shoot.js film a b out.mkv   frames a up to b, at twice the size
// needs ../film/build: its blurred desktops, grain and laptop pictures
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { spawn, execFileSync } = require('child_process')
process.chdir(__dirname); fs.mkdirSync('build/still', { recursive: true })
const [mode, ...a] = process.argv.slice(2), FD = '../film/build/plate/front/', front = {}
for (const f of fs.readdirSync(FD)) if (f.endsWith('.json')) front[f.slice(0, -5)] = JSON.parse(fs.readFileSync(FD + f))
execFileSync('ffmpeg', ['-v', 'error', '-y', '-i', FD + 'silver.jpg', '-vf', 'crop=3024:8:0:5360,scale=12:1:flags=area,scale=1080:260:flags=bicubic', 'build/floor.png'])
; (async () => {
  const dpr = mode == 'film' ? 2 : +(process.env.DPR || 1)
  const b = await chromium.launch({ args: ['--allow-file-access-from-files', '--force-color-profile=srgb', '--disable-lcd-text', '--font-render-hinting=none'] }), p = await b.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: dpr })
  p.on('pageerror', e => { console.error(e); process.exit(1) }); p.on('requestfailed', r => console.error('missing', r.url()))
  await p.addInitScript(f => { window.FRONT = f }, front)
  await p.goto('file://' + path.resolve('launcher.html')); await p.evaluate(() => window.ready)
  const cdp = await p.context().newCDPSession(p), snap = async t => { await p.evaluate(t => seek(t), t); return Buffer.from((await cdp.send('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true, clip: { x: 0, y: 0, width: 1080, height: 1920, scale: 1 } })).data, 'base64') }
  if (mode == 'events') fs.writeFileSync('build/events.json', JSON.stringify(await p.evaluate(() => window.events)))
  if (mode == 'still') for (const t of a) fs.writeFileSync(`build/still/${t}.png`, await snap(+t))
  if (mode == 'film') {
    const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-c:v', 'png', '-framerate', '60', '-i', '-', '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '4', '-vf', 'scale=1080:1920:flags=lanczos+accurate_rnd:out_color_matrix=bt709:out_range=tv,format=yuv444p', '-threads', '1', a[2]], { stdio: ['pipe', 'inherit', 'inherit'] })
    for (let f = +a[0]; f < +a[1]; f++) { const d = await snap(f / 60 + 1e-5); if (!ff.stdin.write(d)) await new Promise(r => ff.stdin.once('drain', r)); if (f % 60 == 0) console.log(f) } ff.stdin.end(); await new Promise(r => ff.on('close', r))
  }
  await b.close()
})()

// node shoot.js pre                       the blurred desktops and other small things the page needs. first, and once
// node shoot.js still 9.5 12              pictures of those moments, in build/still
// node shoot.js strip 0 45 .5             lots of small ones
// node shoot.js events                    what the sound follows
// node shoot.js film a b out.mkv [scale]  frames a up to b, straight into a lossless-enough file
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { spawn, execFileSync: x } = require('child_process'), F = '../film/'
process.chdir(__dirname); fs.mkdirSync('build/still', { recursive: true })
fs.writeFileSync('build/film.css', fs.readFileSync(F + 'film.html', 'utf8').match(/<style>([\s\S]*?)<\/style>/)[1])
const [mode, ...a] = process.argv.slice(2), S = F + 'build/song/', song = fs.existsSync(S + 'lyrics.lrc') ? { ...JSON.parse(fs.readFileSync(S + 'about.json')), lrc: fs.readFileSync(S + 'lyrics.lrc', 'utf8').trim(), cover: fs.existsSync(S + 'cover.jpg') ? S + 'cover.jpg' : '' } : null
// a small still stands in until the full one's been rendered
const rooms = {}; for (const f of fs.readdirSync('build/room')) { const m = f.match(/^(.*?)(-small)?\.json$/); if (!m) continue; const png = `build/room/${m[1]}${m[2] || ''}.jpg`; if (!fs.existsSync(png)) { if (!m[2]) continue; x('ffmpeg', ['-v', 'error', '-y', '-i', png.replace('.jpg', '.png'), '-q:v', '2', png]) } if (!rooms[m[1]] || !m[2]) rooms[m[1]] = { c: JSON.parse(fs.readFileSync('build/room/' + f)), x: m[2] || '' } }
; (async () => {
  const dpr = mode == 'film' ? +(a[3] || 1) : mode == 'strip' ? .5 : +(process.env.DPR || 1)
  const b = await chromium.launch({ args: ['--allow-file-access-from-files', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--force-color-profile=srgb', '--disable-lcd-text', '--font-render-hinting=none'] }), p = await b.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: dpr })
  p.on('pageerror', e => { console.error(e); process.exit(1) }); p.on('console', m => m.type() == 'error' && console.error(m.text()))
  await p.addInitScript(([s, r]) => { if (s) window.SONG = s; window.ROOMS = r }, [song, rooms]); await p.goto('file://' + path.resolve('tour.html')); await p.evaluate(() => window.ready)
  const cdp = await p.context().newCDPSession(p), snap = async t => { await p.evaluate(t => seek(t), t); return Buffer.from((await cdp.send('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true, clip: { x: 0, y: 0, width: 1920, height: 1080, scale: dpr } })).data, 'base64') }
  if (mode == 'pre') {
    fs.copyFileSync(F + 'build/grain.png', 'build/grain.png'); await p.setViewportSize({ width: 1512, height: 982 })
    for (const [i, n] of ['morning', 'work', 'lunch', 'afternoon', 'evening'].entries()) {
      await p.evaluate(async i => { await seek(0); for (const k of ['rooms', 'under', 'hush', 'la', 'lock', 'no', 'ptr', 'words']) document.getElementById(k).style.display = 'none'; document.getElementById('mac').style.transform = ''; dk.forEach((d, j) => { d.style.visibility = i == j ? 'visible' : 'hidden'; d.style.opacity = 1 }) }, i)
      const f = `build/face-${n}.png`; await p.screenshot({ path: f }); x('ffmpeg', ['-v', 'error', '-y', '-i', f, '-vf', 'gblur=sigma=70:steps=3', '-q:v', '2', `build/blur-${n}.jpg`]) }
    fs.copyFileSync('build/blur-evening.jpg', 'build/blur-night.jpg')
  }
  if (mode == 'events') fs.writeFileSync('build/events.json', JSON.stringify(await p.evaluate(() => window.events)))
  if (mode == 'still') for (const t of a) fs.writeFileSync(`build/still/${t}.png`, await snap(+t))
  if (mode == 'strip') { let i = 0; for (const f of fs.readdirSync('build/still')) if (/^s\d/.test(f)) fs.unlinkSync('build/still/' + f); for (let t = +a[0]; t < +a[1] - 1e-6; t += +a[2]) fs.writeFileSync(`build/still/s${String(i++).padStart(4, '0')}.png`, await snap(t)) }
  if (mode == 'film') {
    const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-c:v', 'png', '-framerate', '60', '-i', '-', '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '4', '-vf', 'scale=1920:1080:flags=lanczos+accurate_rnd:out_color_matrix=bt709:out_range=tv,format=yuv444p', '-threads', '1', a[2]], { stdio: ['pipe', 'inherit', 'inherit'] })
    for (let f = +a[0]; f < +a[1]; f++) { const d = await snap(f / 60 + 1e-5); if (!ff.stdin.write(d)) await new Promise(r => ff.stdin.once('drain', r)); if (f % 60 == 0) console.log(f) } ff.stdin.end(); await new Promise(r => ff.on('close', r))
  }
  await b.close()
})()

// node shoot.js light                 the lock screens that light the room, into build/screen, for room.py
// node shoot.js still 0 9.5           pictures of those moments, into build/still. DPR=2 for big ones
// node shoot.js strip a b step        small ones
// node shoot.js events                when things happen, for sound.py
// node shoot.js film a b out.mkv [w]  frames a up to b
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { spawn } = require('child_process')
process.chdir(__dirname); for (const d of ['still', 'screen']) fs.mkdirSync('build/' + d, { recursive: true })
const [mode, ...a] = process.argv.slice(2), S = '../film/build/song/', song = fs.existsSync(S + 'lyrics.lrc') ? { ...JSON.parse(fs.readFileSync(S + 'about.json')), lrc: fs.readFileSync(S + 'lyrics.lrc', 'utf8').trim(), cover: fs.existsSync(S + 'cover.jpg') ? S + 'cover.jpg' : '' } : null
const room = fs.existsSync('build/room.json') ? JSON.parse(fs.readFileSync('build/room.json')) : undefined
; (async () => {
  const dpr = mode == 'film' ? +(a[3] || 1080) / 1080 : mode == 'strip' ? .4 : +(process.env.DPR || 1)
  const b = await chromium.launch({ args: ['--allow-file-access-from-files', '--force-color-profile=srgb', '--disable-lcd-text', '--font-render-hinting=none'] }), p = await b.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: dpr })
  p.on('pageerror', e => { console.error(e); process.exit(1) }); p.on('console', m => console.error(m.text()))
  await p.addInitScript(([s, r, x]) => { if (s) window.SONG = s; if (r) window.ROOM = r; window.EXACT = x }, [song, room, mode == 'film'])
  await p.goto('file://' + path.resolve('lock.html')); await p.evaluate(() => window.ready)
  const cdp = await p.context().newCDPSession(p), snap = async t => { await p.evaluate(t => seek(t), t); return Buffer.from((await cdp.send('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true, clip: { x: 0, y: 0, width: 1080, height: 1920, scale: dpr } })).data, 'base64') }
  if (mode == 'light') {
    await p.setViewportSize({ width: 1512, height: 982 })
    for (const [n, t] of [['halo', 1], ['ember', 12], ['glacier', 15.6], ['lilac', 19.6]]) { await p.evaluate(async t => { await seek(t); document.body.style.cssText = 'width:1512px;height:982px'; $('cap').style.display = 'none'; $('world').style.transform = $('mac').style.transform = 'none'; for (const i of ['arc', 'room', 'room2']) $(i).style.display = 'none' }, t); await p.screenshot({ path: `build/screen/${n}.png` }) }
  }
  if (mode == 'events') fs.writeFileSync('build/events.json', JSON.stringify(await p.evaluate(() => window.events)))
  if (mode == 'still') for (const t of a) fs.writeFileSync(`build/still/${t}.png`, await snap(+t))
  if (mode == 'strip') { let i = 0; for (const f of fs.readdirSync('build/still')) if (f[0] == 's') fs.unlinkSync('build/still/' + f); for (let t = +a[0]; t < +a[1] - 1e-6; t += +a[2]) fs.writeFileSync(`build/still/s${String(i++).padStart(4, '0')}.png`, await snap(t)) }
  if (mode == 'film') {
    const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-c:v', 'png', '-framerate', '60', '-i', '-', '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '4', '-vf', 'scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd,format=yuv444p', '-threads', '1', a[2]], { stdio: ['pipe', 'inherit', 'inherit'] })
    for (let f = +a[0]; f < +a[1]; f++) { const d = await snap(f / 60 + 1e-5); if (!ff.stdin.write(d)) await new Promise(r => ff.stdin.once('drain', r)); if (f % 60 == 0) console.log(f) } ff.stdin.end(); await new Promise(r => ff.on('close', r))
  }
  await b.close()
})()

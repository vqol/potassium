// node shoot.js pre                  the desktop alone, and blurred, which the page and mac.py want. first, and once
// node shoot.js still 9.5 12         those moments, in build/still     strip a b step    small ones
// node shoot.js events               what the sound follows
// node shoot.js film a b out.mkv [w] frames a up to b
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { spawn, execFileSync: x } = require('child_process')
process.chdir(__dirname); fs.mkdirSync('build/still', { recursive: true }); const [mode, ...a] = process.argv.slice(2)
; (async () => {
  const dpr = mode == 'film' ? +(a[3] || 1620) / 1080 : mode == 'strip' ? .4 : +(process.env.DPR || 1)
  const b = await chromium.launch({ args: ['--allow-file-access-from-files', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--force-color-profile=srgb', '--disable-lcd-text', '--font-render-hinting=none'] }), p = await b.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: dpr })
  p.on('pageerror', e => { console.error(e); process.exit(1) }); p.on('console', m => m.type() == 'error' && console.error(m.text()))
  await p.goto('file://' + path.resolve('page.html')); await p.evaluate(() => window.ready)
  const cdp = await p.context().newCDPSession(p), snap = async t => { await p.evaluate(t => seek(t), t); return Buffer.from((await cdp.send('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true, clip: { x: 0, y: 0, width: 1080, height: 1920, scale: dpr } })).data, 'base64') }
  if (mode == 'pre') { await p.setViewportSize({ width: 1512, height: 982 }); await p.evaluate(() => { document.body.append(document.getElementById('mac')); for (const e of [...document.body.children]) if (e.id != 'mac') e.style.display = 'none'; const m = document.getElementById('mac'); m.style.transform = ''; document.body.style.cssText = 'width:1512px;height:982px' }); await p.screenshot({ path: 'build/desk.png' }); x('ffmpeg', ['-v', 'error', '-y', '-i', 'build/desk.png', '-vf', 'gblur=sigma=70:steps=3', '-q:v', '2', 'build/blur.jpg']) }
  if (mode == 'events') fs.writeFileSync('build/events.json', JSON.stringify(await p.evaluate(() => window.promo)))
  if (mode == 'still') for (const t of a) fs.writeFileSync(`build/still/${t}.png`, await snap(+t))
  if (mode == 'strip') { for (const f of fs.readdirSync('build/still')) if (f[0] == 's') fs.unlinkSync('build/still/' + f); let i = 0; for (let t = +a[0]; t < +a[1] - 1e-6; t += +a[2]) fs.writeFileSync(`build/still/s${String(i++).padStart(4, '0')}.png`, await snap(t)) }
  if (mode == 'film') {
    const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-c:v', 'png', '-framerate', '60', '-i', '-', '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '4', '-vf', 'scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd,format=yuv444p', '-threads', '1', a[2]], { stdio: ['pipe', 'inherit', 'inherit'] })
    for (let f = +a[0]; f < +a[1]; f++) { const d = await snap(f / 60 + 1e-5); if (!ff.stdin.write(d)) await new Promise(r => ff.stdin.once('drain', r)); if (f % 60 == 0) console.log(f) } ff.stdin.end(); await new Promise(r => ff.on('close', r))
  }
  await b.close()
})()

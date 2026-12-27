// node shoot.js still 9.5 12          pictures of those moments, in build/still
// node shoot.js pre                   the blurred desktops and the grain, which the page needs. first, and once
// node shoot.js strip 0 50 .5         a contact sheet's worth of small ones
// node shoot.js film a b out.mkv [w]  frames a up to b, straight into a lossless-enough file
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { spawn, execFileSync: x } = require('child_process')
process.chdir(__dirname); fs.mkdirSync('build/still', { recursive: true })
const [mode, ...a] = process.argv.slice(2), song = fs.existsSync('build/song/lyrics.lrc') ? { ...JSON.parse(fs.readFileSync('build/song/about.json')), lrc: fs.readFileSync('build/song/lyrics.lrc', 'utf8').trim(), cover: fs.existsSync('build/song/cover.jpg') ? 'build/song/cover.jpg' : '' } : null
const front = {}; for (const f of fs.existsSync('build/plate/front') ? fs.readdirSync('build/plate/front') : []) if (f.endsWith('.json')) front[f.slice(0, -5)] = JSON.parse(fs.readFileSync('build/plate/front/' + f))
const has = {}, corners = {}; for (const s of ['open', 'keys']) { const d = 'build/plate/' + s; has[s] = fs.existsSync(d) ? fs.readdirSync(d).filter(f => /^\d+\.png$/.test(f)).map(f => +f.slice(0, 4)).sort((a, b) => a - b) : []; corners[s] = {}; if (s == 'open') for (const f of has[s]) corners[s][f] = JSON.parse(fs.readFileSync(`${d}/${String(f).padStart(4, '0')}.json`)) }
; (async () => {
  const dpr = mode == 'film' ? +(a[3] || 2160) / 1080 : mode == 'strip' ? .5 : +(process.env.DPR || 1)
  const b = await chromium.launch({ args: ['--allow-file-access-from-files', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--force-color-profile=srgb', '--disable-lcd-text', '--font-render-hinting=none'] }), p = await b.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: dpr })
  p.on('pageerror', e => { console.error(e); process.exit(1) }); p.on('console', m => m.type() == 'error' && console.error(m.text()))
  await p.addInitScript(([s, h, c, exact, front]) => { window.FRONT = front; if (s) window.SONG = s; window.PLATES = c; if (!exact) window.nearest = (n, f) => String(h[n].reduce((a, b) => Math.abs(b - f) < Math.abs(a - f) ? b : a, h[n][0] ?? 0)).padStart(4, '0') }, [song, has, corners, mode == 'film', front])
  await p.goto('file://' + path.resolve('film.html')); await p.evaluate(() => window.ready)
  const cdp = await p.context().newCDPSession(p), snap = async t => { await p.evaluate(t => seek(t), t); return Buffer.from((await cdp.send('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true, clip: { x: 0, y: 0, width: 1080, height: 1920, scale: dpr } })).data, 'base64') }
  if (mode == 'pre') {
    // light and dark specks, as in LauncherViews.swift
    const g = await p.evaluate(() => { const c = document.createElement('canvas'); c.width = c.height = 512; const x = c.getContext('2d'), d = x.createImageData(512, 512); let s = 7; const r = () => (s = s * 16807 % 2147483647) / 1073741823.5 - 1; for (let i = 0; i < d.data.length; i += 4) { const v = r(), a = Math.abs(v ** 3) * 90; d.data[i] = d.data[i + 1] = d.data[i + 2] = v > 0 ? 255 : 0; d.data[i + 3] = a } x.putImageData(d, 0, 0); return c.toDataURL().split(',')[1] }); fs.writeFileSync('build/grain.png', Buffer.from(g, 'base64'))
    for (const [n, w] of [['silver', 1], ['silver', 0], ['lilac', 0], ['ember', 0], ['glacier', 0]]) { await p.setViewportSize({ width: 1512, height: 982 }); await p.evaluate(async ([n, w]) => { await wall(n, { lilac: 'Music', silver: w ? 'TextEdit' : 'Finder' }[n] || 'Finder', w); for (const i of ['body', 'la', 'lock', 'no', 'ptr', 'plate', 'shade', 'cap', 'end', 'veil']) document.getElementById(i).style.display = 'none'; document.getElementById('desk').style.display = ''; document.getElementById('mac').style.transform = '' }, [n, w]); const f = `build/desk-${n}${w ? '-w' : ''}.png`; await p.screenshot({ path: f }); x('ffmpeg', ['-v', 'error', '-y', '-i', f, '-vf', 'gblur=sigma=70:steps=3', '-q:v', '2', `build/blur-${n}${w ? '-w' : ''}.jpg`]) }
    for (const [a, b] of [['silver-w', 'silver'], ['lilac', 'lilac'], ['ember', 'ember'], ['glacier', 'glacier']]) x('ffmpeg', ['-v', 'error', '-y', '-i', `build/desk-${a}.png`, '-q:v', '2', `build/desk-${b}.jpg`])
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

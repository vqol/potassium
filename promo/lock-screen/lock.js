// even when it's locked. window.ready, then seek(t) for any t in seconds. the room comes from room.py.
const R = '../../', $ = i => document.getElementById(i), E = (p, h = '', s = '', c = 'a') => { const e = document.createElement('div'); e.className = c; e.style.cssText = s; e.innerHTML = h; p.append(e); return e }
const cl = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), mix = (a, b, k) => a + (b - a) * k
const smooth = x => (x = cl(x), x * x * x * (x * (x * 6 - 15) + 10)), soft = x => .5 - .5 * Math.cos(Math.PI * cl(x)), out3 = x => 1 - (1 - cl(x)) ** 3
const show = (e, on, o = 1) => { e.style.display = on ? '' : 'none'; if (on) e.style.opacity = o }

// ------------------------------------------------------------------ when things happen. 174 beats a minute, counted in bars of the song
const BAR = 60 / 174 * 4, FROM = .8726, at = b => .6897 + b * BAR        // it starts .8726s into the song, on the first line, half a bar before bar 0. every change is on a bar
const T = { arc: 3.9, click: at(4) - .42, out: at(15), stop: 25, pull: 13.9, full: at(13) + .1 }
const WALLS = [['halo', 0], ['ember', at(7)], ['glacier', at(10)], ['lilac', at(12)]]
window.events = { T, from: FROM, walls: WALLS.slice(1).map(w => w[1]) }

// ------------------------------------------------------------------ parts of the app: Theme.swift's icons, and ones drawn to look like the system's
const G = { lyrics: 'M4 5h16v11h-8l-4.5 3.5V16H4zM9 9v2.5M13.5 9v2.5' }
const ic = (g, s, w = 2) => `<svg width=${s} height=${s} viewBox="0 0 24 24" fill=none stroke=#fff stroke-width=${w} stroke-linecap=round stroke-linejoin=round><path d="${G[g]}"/></svg>`
const F = {
  prev: 'M11.6 5.6v12.8c0 .9-.9 1.3-1.6.9L.9 13.1a1.3 1.3 0 0 1 0-2.2L10 4.7c.7-.4 1.6 0 1.6.9zM23.4 5.6v12.8c0 .9-.9 1.3-1.6.9l-9.1-6.2a1.3 1.3 0 0 1 0-2.2l9.1-6.2c.7-.4 1.6 0 1.6.9z',
  pause: 'M6.6 3h2.2c.9 0 1.6.7 1.6 1.6v14.8c0 .9-.7 1.6-1.6 1.6H6.6c-.9 0-1.6-.7-1.6-1.6V4.6C5 3.7 5.7 3 6.6 3zM15.2 3h2.2c.9 0 1.6.7 1.6 1.6v14.8c0 .9-.7 1.6-1.6 1.6h-2.2c-.9 0-1.6-.7-1.6-1.6V4.600c0-.9.7-1.600 1.600-1.600z',
  lock: 'M7 10V7.500a5 5 0 0 1 10 0V10h.5A1.500 1.500 0 0 1 19 11.500v8a1.500 1.500 0 0 1-1.500 1.500h-11A1.500 1.500 0 0 1 5 19.500v-8A1.500 1.500 0 0 1 6.500 10zm2 0h6V7.500a3 3 0 0 0-6 0z'
}
const fi = (g, s, x = '') => `<svg width=${s} height=${s} viewBox="0 0 24 24" fill=#fff style="${x}"><path d="${F[g]}"/></svg>`
const MOON = `<svg width=26 height=26 viewBox="0 0 24 24" fill=none stroke=#fff stroke-width=1.7 stroke-linecap=round stroke-linejoin=round><path d="M19.300 15.400A8.300 8.300 0 0 1 8.200 5.100 8.300 8.300 0 1 0 19.300 15.400z"/><path d="M14.600 3.200l.75 1.850 1.850.75-1.850.75-.75 1.850-.75-1.850-1.850-.75 1.850-.75zM19.300 8.900l.5 1.200 1.200.5-1.200.5-.5 1.200-.5-1.200-1.200-.5 1.200-.5z" fill=#fff stroke=none /></svg>`
const ring = (p, c) => { const l = 2 * Math.PI * 16; return `<svg width=36 height=36 fill=none stroke-width=4 stroke-linecap=round style="margin:-2px"><circle cx=18 cy=18 r=16 stroke="#fff3"/><circle cx=18 cy=18 r=16 stroke="${c}" stroke-dasharray="${l * p} ${l}" transform="rotate(-90 18 18)"/></svg>` }
const mmss = s => { const n = Math.floor(Math.max(0, s)); return Math.floor(n / 60) + ':' + String(n % 60).padStart(2, '0') }

// ------------------------------------------------------------------ the song. Lyrics.swift and Words.swift, as they are in the app
const SONG = window.SONG || { title: 'low tide', artist: 'northerly', length: 96, cover: '', lrc: ['harbour lights come on', 'one by one by one', 'leave the window open', 'let the evening in', 'all the rooms are quiet', 'and the tide is thin', 'leave the window open', ''].map((s, i) => `[01:${(1.7 + i * 1.9).toFixed(2)}] ${s}`).join('\n') }
const LINES = SONG.lrc.split('\n').map(l => l.match(/^\[(\d+):([\d.]+)\]\s*(.*)$/)).filter(Boolean).map(m => ({ at: m[1] * 60 + +m[2], text: m[3].trim() }))
function chunks(limit) {
  return LINES.flatMap((l, i) => {
    const next = i + 1 < LINES.length ? LINES[i + 1].at : Math.max(SONG.length, l.at + 6), all = l.text.split(' ').filter(Boolean)
    if (!all.length) return [{ words: [['♪', l.at]], at: l.at, end: next }]
    const we = all.map(w => 1.6 + (w.match(/\p{L}/gu) || []).length), total = we.reduce((a, b) => a + b), sung = Math.min(Math.max(.2, (next - l.at) * .92), total * .16); let at = l.at, g = [], size = 0
    const real = (SONG.words || [])[i]        // when each word is sung, if that's known
    all.forEach((w, j) => { const t = real ? real[j] : at; at += sung * we[j] / total; if (!g.length || size + 1 + w.length > limit) { g.push([]); size = -1 } g[g.length - 1].push([w, t]); size += 1 + w.length })
    if (g.length > 1 && g[g.length - 1].length == 1 && g[g.length - 2].length > 2) g[g.length - 1].unshift(g[g.length - 2].pop())
    return g.map((ws, j) => ({ words: ws, at: ws[0][1], end: j + 1 < g.length ? g[j + 1][0][1] : next }))
  })
}
function roll(el, limit, size, rh, around) {
  const c = chunks(limit), ls = c.map(k => { const d = E(el, '', `left:0;top:50%;height:${rh}px;margin-top:${-rh / 2}px;line-height:${rh}px;font-size:${size}px;letter-spacing:-.017em`, 'a lyr'); d.w = k.words.map(([w], i) => { const s = document.createElement('span'); s.textContent = (i ? ' ' : '') + w; d.append(s); return s }); return d })
  window.widest = Math.max(...ls.map(d => d.offsetWidth))
  return song => {
    const now = song + .14, t = now + .22; let i = -1; while (i + 1 < c.length && c[i + 1].at <= t) i++
    const at = i <= 0 ? Math.max(i, 0) : i - 1 + smooth((t - c[i].at) / Math.max(.12, Math.min(.62, c[i].end - c[i].at)))
    ls.forEach((d, n) => { const far = Math.abs(n - at), o = Math.max(0, 1 - Math.max(0, far - 1) * .45) * (1 - .62 * cl(at - n)); show(d, o > .003 && far < around + 2, o); if (o <= .003) return; d.style.transform = `translateY(${(n - at) * rh}px)`; c[n].words.forEach(([, a], j) => d.w[j].style.opacity = .36 + .64 * cl((now - a + .04) / .08)) })
  }
}
const noise = (i, n) => { const x = Math.sin(i * 127.1 + n * 311.7) * 43758.5453; return x - Math.floor(x) }
function bars(el, count, w, h) { // a new height every .07 s, gliding there, like the bars in Notch.swift
  const bw = w / (count * 1.8 - .8), b = [...Array(count)].map((_, i) => E(el, '', `left:${i * bw * 1.8}px;width:${bw}px;border-radius:${bw / 2}px;background:#fff`))
  return t => b.forEach((d, i) => { const f = t / .12, n = Math.floor(f), v = k => .18 + .82 * noise(i + 1, k) * (.55 + .45 * Math.sin(t * 2.2 - i * .8) ** 2), y = Math.max(bw, h * mix(v(n), v(n + 1), soft(f - n))); d.style.height = y + 'px'; d.style.top = (h - y) / 2 + 'px' })
}
const ART = SONG.cover ? `<img src="${SONG.cover}" style="display:block;width:100%;height:100%;object-fit:cover">` : '<div style="width:100%;height:100%;background:linear-gradient(#8d8797,#20242e)"></div>'

// ------------------------------------------------------------------ the lock screen: Lock.swift on a 1512 by 982 screen. the clock, the picture and the password are macos's own
const spring = (u, response, z) => { if (u <= 0) return 0; const w = 2 * Math.PI / response, d = w * Math.sqrt(1 - z * z); return 1 - Math.exp(-z * w * u) * (Math.cos(d * u) + z * w / d * Math.sin(d * u)) }
let K
function lock() {
  const el = $('lock'), k = .5523
  E(el, '', 'inset:0;background:linear-gradient(#0003,#0000 30%,#0000 70%,#0004)')
  E(el, `<div style="font-size:25px;font-weight:600;letter-spacing:-.018em;opacity:.92">Thursday 8 January</div><div class=n style="font-family:'Inter Display';font-size:122px;font-weight:600;letter-spacing:-.035em;line-height:126px;opacity:.94">21:41</div>`, 'left:0;right:0;top:78px;text-align:center;text-shadow:0 2px 18px #0006')
  E(el, `<div style="width:46px;height:46px;border-radius:23px;margin:0 auto 9px;background:linear-gradient(#a9b1bd,#666e7c);display:grid;place-items:center"><svg width=27 height=27 viewBox="0 0 24 24" fill=#fff><circle cx=12 cy=8 r=4.500 /><path d="M3.500 21a8.500 7.500 0 0 1 17 0z"/></svg></div><div style="font-size:12px;opacity:.85">Touch ID or Enter Password</div>`, 'left:0;right:0;top:878px;text-align:center;text-shadow:0 1px 4px #0008')
  { const w = 282, h = 32, f = 10, c = 11, a = f, b = w - f; E(el, `<svg width=${w} height=${h}><path d="M0 0C${f * k} 0 ${a} ${f * (1 - k)} ${a} ${f}L${a} ${h - c}C${a} ${h - c * .4} ${a + c * .4} ${h} ${a + c} ${h}L${b - c} ${h}C${b - c * .4} ${h} ${b} ${h - c * .4} ${b} ${h - c}L${b} ${f}C${b} ${f * (1 - k)} ${w - f * k} 0 ${w} 0Z"/></svg><div class=a style="left:24px;top:9px">${fi('lock', 13)}</div>`, `left:${756 - w / 2}px;top:0`) }
  // LockWidgets: 154 by 76, 14 apart
  const wid = E(el, '', 'left:511px;top:395px;gap:14px', 'a r'), pair = (a, b, s) => `<div style="line-height:1.22"><div style="font-size:${s}px;font-weight:600;letter-spacing:-.015em">${a}</div><div style="font-size:11px;margin-top:2px;white-space:nowrap">${b}</div></div>`, card = (h, x = '') => `<div class="glass rim r" style="position:relative;width:154px;height:76px;border-radius:24px;padding:0 12px;gap:12px;justify-content:center;${x}">${h}</div>`
  const rg = (n, name, c) => `<div style="text-align:center;font-size:10.5px;line-height:13px;color:#ffffffbf"><div style="position:relative;margin:0 auto 5px;width:32px;height:32px">${ring(n / 100, c)}<div class="a n" style="inset:0;line-height:32px;font-size:9.600px;font-weight:600;color:#fff">${n}</div></div>${name}</div>`
  wid.innerHTML = card(MOON + pair('4°', 'clear', 20)) + card(rg(84, 'mac', '#fff') + rg(62, 'airpods', '#5be584')) + card(`<div style="width:3px;height:32px;border-radius:2px;background:#fff"></div>${pair('busy', '22:00 · in 19 min', 13)}`, 'gap:10px')
  // LockPlayer
  const pl = E(el, '', '', 'a glass rim'), tx = E(pl, `<div style="font-size:14.500px;font-weight:600;letter-spacing:-.014em;line-height:18px">${SONG.title}</div><div style="font-size:13px;font-weight:400;opacity:.75;line-height:16px;margin-top:2px">${SONG.artist}</div>`, 'white-space:nowrap'), bb = E(pl, '', 'width:26px;height:17px'), bar = bars(bb, 5, 26, 17)
  const prd = E(pl, `<span style="width:32px"></span><div class=g style="height:5px;border-radius:3px;background:#ffffff2b;overflow:hidden"><div style="height:5px;border-radius:3px;background:#fff"></div></div><span style="width:36px;text-align:right"></span>`, 'left:16px;height:14px;gap:9px;font-size:11.500px;color:#a1a1aa', 'a r n'), [pa, pb, pc] = prd.children
  const btn = (h, w) => { const d = E(pl, h, `width:${w}px;height:${w}px;border-radius:${w / 2}px;display:grid;place-items:center`, 'a disc rim'); d.w = w; return d }, bs = [btn(fi('prev', 19), 36), btn(fi('pause', 22), 44), btn(fi('prev', 19, 'transform:scaleX(-1)'), 36)], lb = btn(ic('lyrics', 16), 34)
  const cv = E(el, `<div class=a style="inset:0;overflow:hidden;border-radius:inherit">${ART}</div><div class=a style="inset:-.5px;border-radius:inherit;box-shadow:inset 0 0 0 1px #ffffff24"></div>`)
  // LockWords: 24 letters to a line, size 38, two lines either side
  const wo = E(el, '', 'left:708px;top:265px;width:520px;height:521px;filter:drop-shadow(0 1px 2px #0008) drop-shadow(0 0 12px #00000059)'), wm = E(wo, '', 'inset:0;-webkit-mask:linear-gradient(#0000,#000 16%,#000 84%,#0000);overflow:hidden'), wr = roll(wm, 24, 38, 57, 2), tw = tx.offsetWidth
  K = (t, song) => {
    const u = t - T.click, k = spring(u, .62, .84), m = (a, b) => mix(a, b, k), x = m(576, 341), y = m(614, 628), w = m(360, 310), h = m(172, 158), hr = m(56, 38), gap = m(13, 15)
    const go = out3(u / .26); show(wid, go < 1, 1 - go); wid.style.filter = go > 0 ? `blur(${14 * go}px)` : ''
    Object.assign(pl.style, { left: x + 'px', top: y + 'px', width: w + 'px', height: h + 'px', borderRadius: '32px' })
    Object.assign(tx.style, { left: m(84, 155 - tw / 2) + 'px', top: 16 + hr / 2 - 18 + 'px', textAlign: k > .5 ? 'center' : 'left', width: tw + 'px' }); bb.style.left = w - 42 + 'px'; bb.style.top = 16 + hr / 2 - 8.5 + 'px'; bar(t)
    prd.style.width = w - 32 + 'px'; prd.style.top = 16 + hr + gap + 'px'; pa.textContent = mmss(song); pc.textContent = '-' + mmss(SONG.length - song); pb.firstChild.style.width = song / SONG.length * 100 + '%'
    const cy = 16 + hr + gap * 2 + 14 + 22;[-54, 0, 54].forEach((dx, i) => { bs[i].style.left = w / 2 + dx - bs[i].w / 2 + 'px'; bs[i].style.top = cy - bs[i].w / 2 + 'px' })
    const press = soft((u + .1) / .1) * (1 - soft(u / .18)); lb.style.left = '16px'; lb.style.top = cy - 17 + 'px'; lb.style.background = `rgba(255,255,255,${mix(.08, .35, cl(k)) + .2 * press})`; lb.style.transform = `scale(${1 + .1 * press})`
    const s = m(56, 280); Object.assign(cv.style, { left: m(592, 356) + 'px', top: m(630, 332) + 'px', width: s + 'px', height: s + 'px', borderRadius: s * .2 + 'px', boxShadow: `0 12px 52px rgba(0,0,0,${.45 * cl(k)})` })
    const q = cl(spring(u - .16, .7, .9)); show(wm, q > .003, q); wm.style.transform = `translateX(${56 * (1 - q)}px)`; wm.style.filter = q < .995 ? `blur(${14 * (1 - q)}px)` : ''; if (q > .003) wr(song)
  }
}

// ------------------------------------------------------------------ the camera. [pixels to a point, the point in the middle of the frame]
const ROOM = window.ROOM || { front: [[.122, .30681], [.878, .30681], [.878, .58299], [.122, .58299]], arc: [] }
const S0 = (ROOM.front[1][0] - ROOM.front[0][0]) * 1080 / 1512, HOME = [S0, 756, (960 - ROOM.front[0][1] * 1920) / S0]
const TALL = [1.99, 756, 494], NEAR = [2.05, 756, 505], LYRIC = [1.87, 957, 748], LYRIC2 = [1.91, 957, 740]
const pan = (a, b, k) => { const s = a[0] * (b[0] / a[0]) ** k, q = Math.abs(1 / b[0] - 1 / a[0]) < 1e-4 ? k : (1 / s - 1 / a[0]) / (1 / b[0] - 1 / a[0]); return [s, mix(a[1], b[1], q), mix(a[2], b[2], q)] }   // zooms towards a fixed point, so nothing swings on the way
function pinned(c) { // the four corners of the screen, to a matrix
  const [a, b, d, e] = c.map(([x, y]) => [x * 1080, y * 1920]), w = 1512, h = 982, sx = a[0] - b[0] + d[0] - e[0], sy = a[1] - b[1] + d[1] - e[1]
  if (Math.abs(sx) + Math.abs(sy) < .01) return `matrix(${(b[0] - a[0]) / w},0,0,${(e[1] - a[1]) / h},${a[0]},${a[1]})`
  const x1 = b[0] - d[0], x2 = e[0] - d[0], y1 = b[1] - d[1], y2 = e[1] - d[1], q = x1 * y2 - x2 * y1, g = (sx * y2 - x2 * sy) / q, f = (x1 * sy - sx * y1) / q
  return `matrix3d(${(b[0] - a[0] + g * b[0]) / w},${(b[1] - a[1] + g * b[1]) / w},0,${g / w},${(e[0] - a[0] + f * e[0]) / h},${(e[1] - a[1] + f * e[1]) / h},0,${f / h},0,0,1,0,${a[0]},${a[1]},0,1)`
}
function camera(t) {
  let v = pan(HOME, TALL, smooth((t - 1.75) / 2.75)); v = pan(v, NEAR, soft((t - 4.0) / 3.2)); const inn = smooth((t - T.click + .12) / 1.75)
  const l = pan(LYRIC, LYRIC2, soft((t - T.click - 1) / 6.2)); v = [v[0] * (l[0] / v[0]) ** inn, mix(v[1], l[1], inn), mix(v[2], l[2], inn)]
  const o = pan(v, HOME, smooth((t - T.pull) / (T.full - T.pull))); o[0] *= 1 + .022 * smooth((t - T.full + 1.2) / 6); return o       // and never quite still
}
async function pic(im, src) { if (im.getAttribute('src') == src) return; im.src = src; await im.decode().catch(() => { if (window.EXACT) throw Error('missing ' + src) }) }
const POINTER = '<svg width=17 height=24 viewBox="0 0 17 24" style="filter:drop-shadow(0 1.500px 2px #0008)"><path d="M1 1v17.200l4.100-3.900 2.700 6.500 3.200-1.300-2.700-6.400h5.900z" fill=#000 stroke=#fff stroke-width=1.300 stroke-linejoin=round /></svg>'

const CAPS = [[-1, 2.35, 'your mac,<br>even when it’s locked'], [T.full - .35, T.out - .25, 'widgets, music and lyrics<br>on your lock screen']]
window.seek = async t => {
  const song = FROM + t; let i = WALLS.length - 1; while (WALLS[i][1] > t) i--
  const k = i ? soft((t - WALLS[i][1] + .06) / .62) : 1, a = WALLS[Math.max(0, i - 1)][0], b = WALLS[i][0], arc = t < T.arc && !window.FLAT
  await pic($('w1'), `${R}wallpaper/${k < 1 ? a : b}.jpg`); await pic($('w2'), `${R}wallpaper/${b}.jpg`); show($('w2'), k < 1, k)
  const f = Math.min(Math.round(t * 60), ROOM.arc.length - 1), v = camera(t), z = v[0] / S0
  show($('arc'), arc); if (arc && f >= 0) await pic($('arc'), `build/arc/${String(f).padStart(4, '0')}.jpg`)
  show($('room'), !arc); show($('room2'), !arc && k < 1, k); if (!arc) { await pic($('room'), `build/front/${k < 1 ? a : b}.jpg`); if (k < 1) await pic($('room2'), `build/front/${b}.jpg`) }
  $('lid').style.transform = $('mac').style.transform = pinned(arc && f >= 0 ? ROOM.arc[f] : ROOM.front)
  $('world').style.transform = `matrix(${z},0,0,${z},${540 - (ROOM.front[0][0] * 1080 + v[1] * S0) * z},${960 - (ROOM.front[0][1] * 1920 + v[2] * S0) * z})`
  K(t, song)
  const go = smooth((t - T.click + 1.69) / 1.45), p = $('ptr'), back = smooth((t - T.click - .35) / 1.1), on = cl((t - T.click + 1.74) / .3) * (1 - soft((t - T.click - .4) / .35)), pr = soft((t - T.click + .1) / .1) * (1 - soft((t - T.click) / .16)), bow = Math.sin(Math.PI * go) * 26
  show(p, on > 0, on); p.style.transform = `translate(${mix(842, 609, go) + bow + back * 46}px,${mix(884, 749, go) + bow + back * 74}px) scale(${1 - .1 * pr})`
  // the screen goes out, and the room with it
  const off = soft((t - T.out + .05) / .3); show($('world'), off < 1, 1 - off)
  const c = CAPS.find(c => t >= c[0] && t < c[1] + .5), ce = $('cap'); if (c) { if (ce.innerHTML != c[2]) ce.innerHTML = c[2]; show(ce, 1, soft((t - c[0]) / .7) * (1 - soft((t - c[1]) / .5))) } else show(ce, 0)
  show($('end'), t > T.out); [...$('end').children].forEach((e, i) => { const o = soft((t - T.out - [.12, .12, .45][i]) / .55); e.style.opacity = o })
}
window.ready = (async () => {
  await Promise.all(['400 13px Inter', '500 13px Inter', '600 13px Inter', '700 38px Inter', '500 40px "Inter Display"', '600 40px "Inter Display"'].map(f => document.fonts.load(f)))
  lock(); $('ptr').innerHTML = POINTER
  $('end').innerHTML = `<img class=a src="${R}Resources/art/mark-white.svg" style="left:460px;top:590px;width:160px"><div class=a style="left:0;right:0;top:790px;text-align:center;font:600 118px/136px 'Inter Display';letter-spacing:-.04em">potassium</div><div class=a style="left:0;right:0;top:962px;text-align:center;font:500 44px/60px 'Inter Display';letter-spacing:-.01em;color:#e6e6ea">github.com/vqol/potassium<div style="font-size:32px;line-height:56px;margin-top:10px;color:#9a9aa3;letter-spacing:0">open source. macos 26, apple silicon</div></div>`
  await Promise.all([...document.images].filter(i => i.getAttribute('src')).map(i => i.decode().catch(() => 0)))
})()

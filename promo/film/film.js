// potassium, the film. window.ready, then seek(t) for any t in seconds. plates come from mac.py.
const R = '../../', $ = i => document.getElementById(i), E = (p, h = '', s = '', c = 'a') => { const e = document.createElement('div'); e.className = c; e.style.cssText = s; e.innerHTML = h; p.append(e); return e }
const cl = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), mix = (a, b, k) => a + (b - a) * k
const smooth = x => (x = cl(x), x * x * x * (x * (x * 6 - 15) + 10)), soft = x => .5 - .5 * Math.cos(Math.PI * cl(x)), out3 = x => 1 - (1 - cl(x)) ** 3
const show = (e, on, o = 1) => { e.style.display = on ? '' : 'none'; if (on) e.style.opacity = o }

// ------------------------------------------------------------------ when things happen, in seconds
const T = { // cuts sit on the beat: 80 a minute, counted from the launcher opening
  open: 0, keys: 4.05, in: 6.3, notch: 21.3, ai: 28.8, sky: 34.8, lock: 39.3, end: 46.8, stop: 50.4,
  type1: 8.75, go1: 11.35, up: 11.4, down: 14.55, again: 15.0, type2: 17.7,
  point: 23.1, leave: 28.05, ask: 29.4, send: 31.65, words: 41.7, out: 43.6
}
// a person typing: uneven, a little slower after a space
const typing = (s, at, pace = .105) => { let t = at, r = 7; return [...s].map((c, i) => { r = r * 16807 % 2147483647; t += i ? pace * (.62 + .76 * r / 2147483647) * (s[i - 1] == ' ' ? 1.35 : 1) : 0; return { c, t } }) }
const Q1 = typing('20 min nap', T.type1, .125), Q2 = typing('50 usd to gbp', T.type2, .118), Q3 = typing('explain how rain forms, in three steps', T.ask, .051)
// what the sound follows
window.events = { T, keys: [...Q1, ...Q2, ...Q3].map(k => k.t), option: T.keys + .7, space: T.keys + 1.12, ups: [T.keys + 1.42, T.keys + 1.62], enter: [T.go1, T.send], open: [T.in + .05, T.again], notch: T.point, shut: T.leave, click: T.words, set: T.go1 + .1 }

// ------------------------------------------------------------------ parts of the app
const G = {
  search: 'M10.5 17a6.5 6.5 0 1 0 0-13 6.5 6.5 0 0 0 0 13zM15.5 15.5L20 20', spark: 'M12 3c.7 4.6 4.4 8.3 9 9-4.6.7-8.3 4.4-9 9-.7-4.6-4.4-8.3-9-9 4.6-.7 8.3-4.4 9-9z', globe: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM3 12h18M12 3c3.2 3 3.2 15 0 18M12 3c-3.2 3-3.2 15 0 18',
  history: 'M4.5 12a7.5 7.5 0 1 0 2.5-5.6L4.5 8.5M4.5 4v4.5H9M12 8v4.5l3 1.8', cloud: 'M7 18h10a4 4 0 0 0 .5-8 6 6 0 0 0-11.6 1.5A3.3 3.3 0 0 0 7 18z', back: 'M15 5l-7 7 7 7', chevron: 'M7 10l5 5 5-5', arrow: 'M5 12h14M13 6l6 6-6 6', plus: 'M12 5v14M5 12h14', lines: 'M5 9.5h14M5 14.5h9', close: 'M6 6l12 12M18 6L6 18', tick: 'M5 12.5l4.5 4.5L19 7.5',
  lyrics: 'M4 5h16v11h-8l-4.5 3.5V16H4zM9 9v2.5M13.5 9v2.5', notch: 'M5 5h14a1.5 1.5 0 0 1 1.5 1.5v11A1.5 1.5 0 0 1 19 19H5a1.5 1.5 0 0 1-1.5-1.5v-11A1.5 1.5 0 0 1 5 5zM8 5v2.5A1.5 1.5 0 0 0 9.5 9h5A1.5 1.5 0 0 0 16 7.5V5', tray: 'M4 13.5L6.5 6h11L20 13.5V19H4zM4 13.5h4.5l1.2 2.5h4.6l1.2-2.5H20', bolt: 'M13 3L5 14h6l-1 7 8-11h-6z', timer: 'M12 21a8 8 0 1 0 0-16 8 8 0 0 0 0 16zM12 9v4l2.5 2M9 2h6',
  gauge: 'M4 18a9 9 0 1 1 16 0M12 15l4-5', gear: 'M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M18.4 5.6l-2.1 2.1M7.7 16.3l-2.1 2.1M12 15.5a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7z', widgets: 'M5 4.5h14a1.5 1.5 0 0 1 1.5 1.5v3a1.5 1.5 0 0 1-1.5 1.5H5A1.5 1.5 0 0 1 3.5 9V6A1.5 1.5 0 0 1 5 4.5zM3.5 13.5H10v6H5A1.5 1.5 0 0 1 3.5 18zM14 13.5h6.5V18a1.5 1.5 0 0 1-1.5 1.5h-5z',
  term: 'M5 8l4 4-4 4M12 17h7', copy: 'M9 9h11v11H9zM5 15H4V4h11v1', restart: 'M19.5 12a7.5 7.5 0 1 1-2.5-5.6M17.5 2.5v4.3h-4.3', folder: 'M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z', doc: 'M7 3h7l5 5v13H7zM14 3v5h5M10 13h6M10 17h6', image: 'M4 5h16v14H4zM4 16l5-5 4 4 2-2 5 5M15.5 9.5h.01', music: 'M9 18V6l11-2v12M6.5 20.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5zM17.5 18.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z', calendar: 'M5 6h14v14H5zM5 10h14M9 4v4M15 4v4',
  // drawn to look like the system's own
  rain: 'M7.2 14.6h9.6a3.7 3.7 0 0 0 .5-7.4 5.6 5.6 0 0 0-10.8 1.4 3 3 0 0 0 .7 6zM8.4 17.4l-1.3 3M12.4 17.4l-1.3 3M16.4 17.4l-1.3 3', cloudsun: 'M6 19h8.6a3.4 3.4 0 0 0 .4-6.8 5 5 0 0 0-9.7 1.2A2.8 2.8 0 0 0 6 19zM13.2 9.2a3.8 3.8 0 1 1 5 5M16 2.4v1.8M22.6 9h-1.8M20.7 4.3l-1.3 1.3M11.3 4.3l1.3 1.3M20.7 13.7l-.9-.9', sun: 'M12 2.5V5M12 19v2.5M2.5 12H5M19 12h2.5M5.3 5.3L7 7M17 17l1.7 1.7M18.7 5.3L17 7M7 17l-1.7 1.7M12 16a4 4 0 1 0 0-8 4 4 0 0 0 0 8z'
}
const ic = (g, s, c = 'currentColor', w = 2, x = '') => `<svg width=${s} height=${s} viewBox="0 0 24 24" fill=none stroke="${c}" stroke-width=${w} stroke-linecap=round stroke-linejoin=round style="${x}"><path d="${G[g]}"/></svg>`
const F = { // solid ones: play controls, microphone, lock
  prev: 'M11.6 5.6v12.8c0 .9-.9 1.3-1.6.9L.9 13.1a1.3 1.3 0 0 1 0-2.2L10 4.7c.7-.4 1.6 0 1.6.9zM23.4 5.6v12.8c0 .9-.9 1.3-1.6.9l-9.1-6.2a1.3 1.3 0 0 1 0-2.2l9.1-6.2c.7-.4 1.6 0 1.6.9z', pause: 'M6.6 3h2.2c.9 0 1.6.7 1.6 1.6v14.8c0 .9-.7 1.6-1.6 1.6H6.6c-.9 0-1.6-.7-1.6-1.6V4.600C5 3.700 5.700 3 6.600 3zM15.200 3h2.200c.9 0 1.600.7 1.600 1.600v14.800c0 .9-.7 1.600-1.600 1.600h-2.200c-.9 0-1.600-.7-1.600-1.600V4.600c0-.9.7-1.600 1.600-1.600z',
  mic: 'M12 2a3.6 3.6 0 0 1 3.600 3.600v6a3.600 3.600 0 0 1-7.200 0v-6A3.600 3.600 0 0 1 12 2zM5.800 10.600c.5 0 .9.4.9.9a5.300 5.300 0 0 0 10.600 0 .9.9 0 1 1 1.800 0 7.100 7.100 0 0 1-6.200 7v1.800h2.500a.9.9 0 1 1 0 1.800H8.600a.9.9 0 1 1 0-1.800h2.500v-1.800a7.100 7.100 0 0 1-6.200-7c0-.5.4-.9.9-.9z', lock: 'M7 10V7.500a5 5 0 0 1 10 0V10h.5A1.500 1.500 0 0 1 19 11.500v8a1.500 1.500 0 0 1-1.500 1.500h-11A1.500 1.500 0 0 1 5 19.500v-8A1.500 1.500 0 0 1 6.500 10zm2 0h6V7.500a3 3 0 0 0-6 0z'
}
const fi = (g, s, c = 'currentColor', x = '') => `<svg width=${s} height=${s} viewBox="0 0 24 24" fill="${c}" style="${x}"><path d="${F[g]}"/></svg>`
const tile = (g, s = 22) => `<div class=tile style="width:${s}px;height:${s}px;border-radius:${s * .27}px">${ic(g, s * .636, '#ececef')}</div>`
const cap = (t, s = 20) => `<div class=cap style="min-width:${s}px;height:${s}px;border-radius:${s / 4}px;font-size:${s * .575}px;letter-spacing:0;padding:0 ${s * .2}px">${t}</div>`
const caps = (a, s) => `<div class=r style="gap:3px">${a.map(k => cap(k, s)).join('')}</div>`
const logo = (n, s) => `<img src="${R}Resources/art/ai-${n}.svg" width=${s} height=${s} style="display:block;filter:brightness(0) invert(.95)">`
const row = (g, t, sub, on, kind = 'command', x = '') => `<div class="row r${on ? ' on' : ''}">${tile(g)}<span>${t}</span><span class=dim>${sub}</span>${x}<div class=g></div><span class=dim>${kind}</span></div>`
const lab = (t, f) => `<div class="lab${f ? ' f' : ''}">${t}</div>`
const foot = (g, name, verb, home, keys = ['↩'], act = 1) => `<div class="a r foot">${home ? `<div class=pill style="width:36px;display:grid;place-items:center;margin-right:8px">${ic('lines', 16)}</div>` : ''}<div class="pill r" style="gap:9px;padding:0 14px 0 8px">${tile(g, 20)}<span>${name}</span></div><div class=g></div>
 <div class="pill r" style="padding:0 7px 0 13px;gap:16px"><div class=r style="gap:8px"><b style="font-weight:600">${verb}</b>${caps(keys, 18)}</div>${act ? `<div class=r style="gap:8px">actions${caps(['⌘', 'K'], 18)}</div>` : ''}</div></div>`
const ring = (p, s, c = '#8cf0ac', w = s * .14, b = '#ffffff29') => { const r = (s - w) / 2 - (w == s * .14 ? s * .07 - w / 2 : 0), l = 2 * Math.PI * r; return `<svg width=${s} height=${s} fill=none stroke-width=${w} stroke-linecap=round><circle cx=${s / 2} cy=${s / 2} r=${r} stroke="${b}"/><circle cx=${s / 2} cy=${s / 2} r=${r} stroke="${c}" stroke-dasharray="${l * p} ${l}" transform="rotate(-90 ${s / 2} ${s / 2})"/></svg>` }
const clock = s => { const n = Math.ceil(s); return Math.floor(n / 60) + ':' + String(n % 60).padStart(2, '0') }, mmss = s => { const n = Math.floor(Math.max(0, s)); return Math.floor(n / 60) + ':' + String(n % 60).padStart(2, '0') }

// Ink.swift: each letter glides in from the left while it sharpens, and the cursor follows on a spring
const pen = document.createElement('canvas').getContext('2d')
function ink(el, keys, size, track, at) {
  el.classList.add('q'); const w = [0]; pen.font = `400 ${size}px Inter`; pen.letterSpacing = track + 'px'
  keys.forEach((k, i) => w.push(pen.measureText(keys.slice(0, i + 1).map(k => k.c).join('')).width))
  const sp = keys.map(k => { const s = document.createElement('span'); s.textContent = k.c; s.style.position = 'absolute'; el.append(s); return s }); sp.forEach((s, i) => s.style.left = w[i] + 'px')
  const bar = E(el, '', '', 'car'), h = size * 1.22; bar.style.height = h + 'px'
  return t => {
    let x = 0, v = 0, n = 0
    if (keys.length && t > keys[0].t) { let u = keys[0].t; while (u < t) { while (n < keys.length && keys[n].t <= u) n++; v += (676 * (w[n] - x) - 52 * v) / 240; x += v / 240; u += 1 / 240 } }
    keys.forEach((k, i) => { const p = cl((t - k.t) / .24), o = 1 - (1 - p) ** 3; sp[i].style.display = t < k.t ? 'none' : ''; sp[i].style.transform = `translateX(${-9 * (1 - o)}px)`; sp[i].style.opacity = cl((p - .12) / .6); sp[i].style.filter = p < .8 ? `blur(${1.6 * (1 - o)}px)` : '' })
    const trail = Math.min(Math.abs(v) * .02, 46), last = keys.filter(k => k.t <= t).pop(), idle = (t - (last ? last.t + .35 : at)) % 1.15 / 1.15
    bar.style.width = 2 + trail + 'px'; bar.style.left = x - trail + 'px'; bar.style.background = trail < .5 ? '#f4f4f6' : 'linear-gradient(90deg,#f4f4f605,#f4f4f6)'
    bar.style.opacity = !last || t > last.t + .35 ? idle < .5 ? 1 : idle < .65 ? 1 - (idle - .5) / .15 : idle < .88 ? 0 : (idle - .88) / .12 : 1
    return n
  }
}

// ------------------------------------------------------------------ the song. song.py fetches the real one
const SONG = window.SONG || { title: 'low tide', artist: 'northerly', length: 151, cover: '', lrc: ['harbour lights come on', 'one by one by one', 'leave the window open', 'let the evening in', 'all the rooms are quiet', 'and the tide is thin', 'leave the window open'].map((s, i) => `[00:${(13.76 + i * 2.1).toFixed(2)}] ${s}`).join('\n') }
const LINES = SONG.lrc.split('\n').map(l => l.match(/^\[(\d+):([\d.]+)\]\s*(.*)$/)).filter(Boolean).map(m => ({ at: m[1] * 60 + +m[2], text: m[3].trim() }))
// Lyrics.chunks, as it is in the app
function chunks(limit) {
  return LINES.flatMap((l, i) => {
    const next = i + 1 < LINES.length ? LINES[i + 1].at : Math.max(SONG.length, l.at + 6), all = l.text.split(' ').filter(Boolean)
    if (!all.length) return [{ words: [['♪', l.at]], at: l.at, end: next }]
    const we = all.map(w => 1.6 + (w.match(/\p{L}/gu) || []).length), total = we.reduce((a, b) => a + b), sung = Math.min(Math.max(.2, (next - l.at) * .92), total * .16); let at = l.at, g = [], size = 0
    all.forEach((w, j) => { const t = at; at += sung * we[j] / total; if (!g.length || size + 1 + w.length > limit) { g.push([]); size = -1 } g[g.length - 1].push([w, t]); size += 1 + w.length })
    if (g.length > 1 && g[g.length - 1].length == 1 && g[g.length - 2].length > 2) g[g.length - 1].unshift(g[g.length - 2].pop())
    return g.map((ws, j) => ({ words: ws, at: ws[0][1], end: j + 1 < g.length ? g[j + 1][0][1] : next }))
  })
}
// Words.swift: Roll and ChunkText
function roll(el, limit, size, rh, around) {
  const c = chunks(limit), ls = c.map(k => { const d = E(el, '', `left:0;top:50%;height:${rh}px;margin-top:${-rh / 2}px;line-height:${rh}px;font-size:${size}px;letter-spacing:-.017em`, 'a lyr'); d.w = k.words.map(([w], i) => { const s = document.createElement('span'); s.textContent = (i ? ' ' : '') + w; d.append(s); return s }); return d })
  return song => {
    const now = song + .14, t = now + .22; let i = -1; while (i + 1 < c.length && c[i + 1].at <= t) i++
    const at = i <= 0 ? Math.max(i, 0) : i - 1 + smooth((t - c[i].at) / Math.max(.12, Math.min(.62, c[i].end - c[i].at)))
    ls.forEach((d, n) => { const far = Math.abs(n - at), seen = around ? 1 - Math.max(0, far - 1) * .45 : 1 - far * 1.6, sung = around ? 1 - .62 * cl(at - n) : 1, o = Math.max(0, seen) * sung; show(d, o > .003 && far < around + 2, o); if (o <= .003) return; d.style.transform = `translateY(${(n - at) * rh}px)`; c[n].words.forEach(([, a], j) => d.w[j].style.color = `rgba(255,255,255,${.36 + .64 * cl((now - a + .04) / .08)})`) })
  }
}
const noise = (i, n) => { const x = Math.sin(i * 127.1 + n * 311.7) * 43758.5453; return x - Math.floor(x) }
// a new height every .07 s, gliding there, like the bars in Notch.swift
function bars(el, count, w, h) {
  const bw = w / (count * 1.8 - .8), b = [...Array(count)].map((_, i) => E(el, '', `left:${i * bw * 1.8}px;width:${bw}px;border-radius:${bw / 2}px;background:#fff`))
  return t => b.forEach((d, i) => { const f = t / .12, n = Math.floor(f), v = k => .18 + .82 * noise(i + 1, k) * (.55 + .45 * Math.sin(t * 2.2 - i * .8) ** 2), y = Math.max(bw, h * mix(v(n), v(n + 1), soft(f - n))); d.style.height = y + 'px'; d.style.top = (h - y) / 2 + 'px' })
}
const art = s => SONG.cover ? `<img src="${SONG.cover}" style="display:block;width:100%;height:100%;object-fit:cover">` : `<svg width=100% height=100% viewBox="0 0 100 100" preserveAspectRatio=none><defs><linearGradient id=sk x2=0 y2=1><stop stop-color="#20242e"/><stop offset=.62 stop-color="#8d8797"/><stop offset=.63 stop-color="#2b2f3a"/><stop offset=1 stop-color="#101218"/></linearGradient></defs><rect width=100 height=100 fill="url(#sk)"/><circle cx=50 cy=50 r=15 fill="#efe6dc"/><path d="M0 63h100v37H0z" fill="#171a22" opacity=.9 /></svg>`
function cover(el) { const d = E(el, `<div style="position:absolute;inset:0;overflow:hidden;border-radius:inherit">${art()}</div><div class=a style="inset:-.5px;border-radius:inherit;box-shadow:inset 0 0 0 1px #ffffff24"></div>`); return (x, y, s, o = 1, glow = '') => { d.style.cssText = `left:${x}px;top:${y}px;width:${s}px;height:${s}px;border-radius:${s * .2}px;opacity:${o};box-shadow:${glow}` } }
const prog = (el, x, y, w) => { const d = E(el, `<span style="width:32px"></span><div class=g style="height:5px;border-radius:3px;background:#ffffff2b;overflow:hidden"><div style="height:5px;border-radius:3px;background:#fff"></div></div><span style="width:36px;text-align:right"></span>`, `left:${x}px;top:${y}px;width:${w}px;height:14px;gap:9px;font-size:11.5px`, 'a r n'); const [a, b, c] = d.children; return s => { a.textContent = mmss(s); c.textContent = '-' + mmss(SONG.length - s); b.firstChild.style.width = s / SONG.length * 100 + '%' } }

// ------------------------------------------------------------------ the desktop round it
const CODE = `/// Eases a few numbers to where they're going, together.
public struct Glide: Sendable {
    public var to: [Double]
    public private(set) var at: [Double]
    /// How fast each one is going, a second.
    public private(set) var speed: [Double]
    private var lead: [Double], leadSpeed: [Double]

    public var resting: Bool { at == to }

    /// Straight there.
    public mutating func jump() {
        at = to; lead = to
        speed = to.map { _ in 0 }; leadSpeed = speed
    }

    public mutating func step(_ time: Double, pace w: Double) {
        guard time > 0, !resting else { return }
        let n = max(1, Int((time * 480).rounded(.up)))
        let dt = time / Double(n), e = exp(-w * dt)
        for _ in 0..<n {
            for i in at.indices {
                follow(&lead[i], &leadSpeed[i], to[i])
                follow(&at[i], &speed[i], lead[i])
            }
        }
    }
}`
const tint = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/(\/\/\/.*)|\b(public|private|struct|var|let|func|mutating|guard|else|return|for|in|set)\b|\b(Double|Int|Bool|Sendable|Glide)\b|\b(\d+)\b/g, (m, a, b, c) => a ? `<i style="font-style:normal;color:#7b828e">${m}</i>` : b ? `<i style="font-style:normal;color:#c79bd8">${m}</i>` : c ? `<i style="font-style:normal;color:#8ab8d8">${m}</i>` : `<i style="font-style:normal;color:#d9b98a">${m}</i>`)
const lights = '<div class="a r lights"><i></i><i></i><i></i></div>'
function desktop(app, win) {
  const d = $('desk'); d.innerHTML = ''
  if (win) {
    E(d, `${lights}<div class=a style="left:0;right:0;top:13px;text-align:center;font-size:13px;font-weight:600;color:#c9cad0">Glide.swift</div><div class=a style="left:0;right:0;top:43px;height:1px;background:#ffffff12"></div><pre class=a style="left:18px;top:60px;font:400 12px/19px 'JetBrains Mono';font-variant-ligatures:none;color:#5b5f68;text-align:right;width:20px">${CODE.split('\n').map((_, i) => i + 1).join('\n')}</pre><pre class=a style="left:56px;top:60px;font:400 12px/19px 'JetBrains Mono';font-variant-ligatures:none;color:#d5d7dc">${tint(CODE)}</pre>`, 'left:96px;top:84px;width:640px;height:650px', 'a dwin')
    const fold = n => `<div style="width:96px;text-align:center;font-size:12px;font-weight:400"><svg width=58 height=46 viewBox="0 0 58 46" style="margin:0 auto 7px"><defs><linearGradient id=fo x2=0 y2=1><stop stop-color="#9db4cc"/><stop offset=1 stop-color="#6f8aa6"/></linearGradient></defs><path d="M3 7a4 4 0 0 1 4-4h14l5 5h25a4 4 0 0 1 4 4v27a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4z" fill="#5d7690"/><path d="M3 15a3 3 0 0 1 3-3h46a3 3 0 0 1 3 3v24a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4z" fill="url(#fo)"/></svg>${n}</div>`
    E(d, `<div class=a style="left:0;top:0;bottom:0;width:158px;background:#ffffff09;border-right:1px solid #ffffff10"></div>${lights}<div class=a style="left:18px;top:52px;font-size:12.5px;font-weight:400;line-height:27px;color:#d0d1d6"><div style="font-size:11px;font-weight:600;color:#84858d">Favourites</div>${['folder Documents', 'tray Downloads', 'image Pictures', 'music Music'].map(s => { const [g, n] = s.split(' '); return `<div class=r style="gap:8px">${ic(g, 15, '#9fb4c9', 1.8)}${n}</div>` }).join('')}</div><div class=a style="left:180px;top:13px;font-size:13.5px;font-weight:600">Documents</div><div class=a style="left:176px;top:62px;width:400px;display:flex;flex-wrap:wrap;gap:26px 6px">${['Drafts', 'Recipes', 'Reading', 'House', 'Garden', 'Archive', 'Projects', 'Notes'].map(fold).join('')}</div>`, 'left:806px;top:196px;width:600px;height:430px', 'a dwin')
  }
  E(d, `<b style="font-weight:700;margin-right:21px">${app}</b>${['File', 'Edit', 'View', 'Go', 'Window', 'Help'].map(m => `<span style="margin-right:20px">${m}</span>`).join('')}<div class=g></div><img src="${R}Resources/art/eyes-white.svg" width=19 height=19 style="margin-right:17px"><svg width=17 height=13 viewBox="0 0 17 13" fill=none stroke=#fff stroke-width=1.7 stroke-linecap=round style="margin-right:16px"><path d="M1.200 4.600a10.300 10.300 0 0 1 14.600 0M3.800 7.400a6.600 6.600 0 0 1 9.400 0"/><circle cx=8.500 cy=10.600 r=1.100 fill=#fff stroke=none /></svg><svg width=26 height=12 viewBox="0 0 26 12" style="margin-right:16px"><rect x=.5 y=.5 width=22 height=11 rx=3.600 fill=none stroke=#ffffff88 /><rect x=2 y=2 width=15 height=8 rx=2.200 fill=#fff /><path d="M24 4.200v3.600c.9-.3 1.400-1 1.400-1.800s-.5-1.500-1.400-1.800z" fill=#ffffff88 /></svg><span class=n>Thu 8 Jan&ensp;19:41</span>`, '', 'a r').id = 'bar'
  const ap = [['folder', '#8fa7c2,#5c7693'], ['globe', '#e9ebef,#b9bec8', '#39404d'], ['doc', '#f1efe9,#cfcabd', '#55503f'], ['music', '#d4737d,#a14653'], ['image', '#7f8b74,#566150'], ['calendar', '#f2f2f4,#cfd0d6', '#a04a4a'], ['term', '#3a3c44,#1c1d22'], ['gear', '#9a9ca4,#6a6c75']]
  E(d, ap.map(([g, c, k]) => `<div style="background:linear-gradient(${c})">${ic(g, 25, k || '#fff', 1.7)}</div>`).join(''), '', 'a r').id = 'dock'
}
const POINTER = '<svg width=17 height=24 viewBox="0 0 17 24" style="filter:drop-shadow(0 1.500px 2px #0008)"><path d="M1 1v17.200l4.100-3.900 2.700 6.500 3.200-1.300-2.700-6.400h5.900z" fill=#000 stroke=#fff stroke-width=1.300 stroke-linejoin=round /></svg>'

// ------------------------------------------------------------------ the sky: SkyScene.swift's own shader, moved from metal to webgl
const GL = `#version 300 es
precision highp float; precision highp sampler3D;
uniform vec2 size, lean; uniform float time, scale, cover, rain, day; out vec4 o_;
#define sat(x) clamp(x, 0.0, 1.0)
const float SMALL = 1.4, TOP = 0.62;
vec3 hash(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.xxy + p.yxx) * p.zyx); }
`, SKY = GL + `uniform sampler3D n;
float cloud(vec3 p, bool fine, float soft_) {
  float gate = mix(0.60, 0.475, cover) + (p.y + 1.2) * mix(0.070, 0.046, cover);
  if (gate > 0.86) return 0.0;
  vec3 q = p * vec3(0.0072, 0.0092, 0.0072) + vec3(0.13, 0.31, time * 0.0016);
  float d = textureLod(n, q, 0.).r * 0.50 + textureLod(n, q * 2.13 + 0.37, 0.).r * 0.26 + textureLod(n, q * 4.4 + 0.11, 0.).r * 0.13;
  if (fine) d += textureLod(n, q * 9.1 - vec3(0, time * 0.0012, 0), 0.).r * 0.075 + textureLod(n, q * 19.0, 0.).r * 0.035; else d += 0.055;
  return sat((d - gate) * soft_);
}
void main() {
  vec2 at = gl_FragCoord.xy, sz = vec2(size.x, size.y * TOP), uv = at * SMALL / sz; float aspect = sz.x / sz.y;
  vec3 rd = normalize(vec3((uv.x - 0.5) * aspect * 0.95 + lean.x * 0.16, 0.50 - uv.y * 0.95 + lean.y * 0.10, 1.0)), sun = normalize(vec3(0.62, 0.26, 1.0));
  float grey = smoothstep(0.55, 1.0, cover), wet = rain;
  vec3 high = mix(vec3(0.012, 0.022, 0.065), mix(vec3(0.07, 0.20, 0.47), vec3(0.17, 0.21, 0.28), grey), day), low = mix(vec3(0.05, 0.08, 0.17), mix(vec3(0.34, 0.53, 0.74), vec3(0.34, 0.39, 0.46), grey), day);
  vec3 c = mix(low, high, smoothstep(-0.05, 0.42, rd.y)); float to = max(dot(rd, sun), 0.0);
  float nudge = fract(52.98 * fract(dot(at, vec2(0.0671, 0.00584)))), through = 1.0; vec3 sum = vec3(0);
  vec3 bright = mix(vec3(0.20, 0.25, 0.38), mix(vec3(1.04, 1.00, 0.94), vec3(0.66, 0.70, 0.76), grey), day) * (1.0 - 0.30 * wet), dark = mix(vec3(0.020, 0.028, 0.055), mix(vec3(0.22, 0.31, 0.46), vec3(0.105, 0.13, 0.17), grey), day) * (1.0 - 0.35 * wet);
  for (int i = 0; i < 60; i++) {
    if (through <= 0.03) break;
    float t = 2.0 * pow(32.0, (float(i) + nudge) / 60.0), dt = t * 0.0595; vec3 p = rd * t;
    float d = cloud(p, true, 20.0 / (1.0 + t * 0.045)) * smoothstep(2.0, 5.5, t);
    if (d < 0.01) continue;
    float shade = cloud(p + sun * 0.8 + vec3(0, 0.5, 0), false, 14.0) + cloud(p + sun * 2.0 + vec3(0, 1.4, 0), false, 14.0);
    float light = (0.12 + 0.95 * exp(-shade * 1.35)) * (0.85 + 0.5 * pow(to, 6.0)) * mix(0.55, 1.0, smoothstep(-3.5, 0.8, p.y));
    vec3 col = mix(low, mix(dark, bright, sat(light)), exp(-t * 0.022));
    float hold = 1.0 - exp(-d * dt * 0.95); sum += col * hold * through; through *= 1.0 - hold;
  }
  o_ = vec4(c * through + sum, 1.0);
}`, GLASS = GL + `uniform sampler2D pic;
vec3 bead(vec2 d, float r) { float l = length(d) / max(r, 0.01); return vec3(d / max(r, 0.01), 1.0) * smoothstep(1.0, 0.72, l); }
vec4 landed(vec2 p, float t, float cell, float amount) {
  vec2 g = p / cell, id = floor(g); vec3 r = hash(vec3(id, cell));
  float period = 3.5 + r.z * 6.0, clock = t / period + r.x, turn = floor(clock), age = fract(clock) * period; vec3 q = hash(vec3(id + turn * 13.7, cell + 5.0));
  if (q.z > amount) return vec4(0);
  vec2 d = (fract(g) - (0.28 + q.xy * 0.44)) * cell; d.x *= 1.0 + 0.16 * sin(q.x * 40.0 + d.y * 0.5);
  float squash = 1.0 + 0.55 * exp(-age * 16.0), size_ = cell * (0.07 + 0.19 * q.y * q.y * q.y) * squash * smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(period * 0.6, period, age));
  float ring = age * cell * 1.5, splash = (1.0 - smoothstep(0.0, 1.6, abs(length(d) - ring))) * (1.0 - smoothstep(0.0, 0.30, age)) * step(0.35, q.y);
  return vec4(bead(d, size_), splash);
}
vec4 running(vec2 p, float t, float lane, float height, float amount) {
  float id = floor(p.x / lane); vec3 r = hash(vec3(id, lane, 3.0));
  float period = 5.0 + r.y * 7.0, clock = t / period + r.x, turn = floor(clock), f = fract(clock); vec3 q = hash(vec3(id, turn, lane));
  if (q.z > amount) return vec4(0);
  float slips = 3.0 + floor(q.x * 4.0), go = f - 0.92 * sin(6.2832 * slips * f) / (6.2832 * slips), y = go * (height + 260.0) - 30.0, mid = (id + 0.36 + q.y * 0.28) * lane;
  #define PATH(Y) (mid + (sin((Y) * 0.031 + q.x * 30.0) + 0.5 * sin((Y) * 0.083 + q.y * 20.0)) * lane * 0.085)
  float size_ = lane * (0.075 + 0.045 * q.x); vec2 d = vec2(p.x - PATH(y), p.y - y); d.y *= d.y < 0.0 ? 0.62 : 1.0;
  vec3 b = bead(d, size_); float up = y - p.y, trail = 0.0;
  if (up > 0.0) {
    float gap = 8.0, row = floor(p.y / gap); vec3 k = hash(vec3(row, id + turn, 9.0)); float by = (row + 0.5) * gap, fade = sat(1.0 - (y - by) / 210.0);
    vec3 left = bead(vec2(p.x - PATH(by) - (k.x - 0.5) * size_ * 0.9, p.y - by - (k.y - 0.5) * 3.0), size_ * 0.46 * k.z * fade);
    if (left.z > b.z) b = left;
    trail = (1.0 - smoothstep(size_ * 0.35, size_ * 0.85, abs(p.x - PATH(p.y)))) * sat(1.0 - up / 150.0);
  }
  return vec4(b, trail);
}
void main() {
  vec2 p = vec2(gl_FragCoord.x, size.y * scale - gl_FragCoord.y) / scale, uv = p / size, suv = vec2(uv.x, uv.y / TOP); float t = time;
  vec3 c = texture(pic, suv).rgb; vec2 e = 4.5 / vec2(size.x, size.y * TOP);
  c = (c * 2.0 + texture(pic, suv + e * vec2(1, 0.4)).rgb + texture(pic, suv - e * vec2(1, 0.4)).rgb + texture(pic, suv + e * vec2(-0.4, 1)).rgb + texture(pic, suv - e * vec2(-0.4, 1)).rgb) / 6.0;
  float a = (1.0 - smoothstep(0.36, 0.61, uv.y)) * 0.94; c *= 0.86; vec4 o = vec4(c * a, a);
  for (int i = 0; i < 3; i++) {
    float z = float(i), w = 7.0 + z * 6.0, tall = 90.0 + z * 60.0; vec2 q = vec2(p.x + p.y * 0.07, p.y); float lane = floor(q.x / w); vec3 r = hash(vec3(lane, z, 11.0));
    float fall = q.y / tall - t * (3.4 + z * 0.9 + r.x) + r.y * 9.0; vec3 k = hash(vec3(lane, floor(fall), z + 20.0));
    float line = (1.0 - smoothstep(0.0, 0.55 + z * 0.25, abs(fract(q.x / w) - 0.5) * w)) * smoothstep(0.0, 0.28, fract(fall)) * (1.0 - smoothstep(0.30, 0.42, fract(fall)));
    float on = line * step(k.x, 0.25 + 0.5 * rain) * (0.10 + 0.05 * z) * (1.0 - 0.45 * uv.y) * mix(0.55, 1.0, day); o += vec4(vec3(0.80, 0.88, 1.0) * on, on) * (1.0 - o.a * 0.2);
  }
  vec4 b = landed(p, t, 26.0, 0.30 + 0.55 * rain), m = landed(p + 137.0, t * 1.1, 15.0, 0.20 + 0.45 * rain); float splash = max(b.w, m.w); if (m.z > b.z) b = m;
  vec4 l = running(p, t, 74.0, size.y, 0.30 + 0.65 * rain), k = running(p + vec2(31.0, 0), t * 0.83 + 40.0, 47.0, size.y, 0.15 + 0.50 * rain); if (l.z > b.z) b = l; if (k.z > b.z) b = k;
  float wipe = max(l.w, k.w); vec3 clear = texture(pic, suv).rgb; o.rgb = mix(o.rgb, clear * 0.92 * a, wipe * 0.75 * a); o += vec4(0.75, 0.84, 1.0, 1.0) * wipe * 0.030;
  if (b.z > 0.0) {
    vec2 look = vec2(uv.x + b.x * 0.09, 0.40 - b.y * 0.34); vec3 in_ = texture(pic, sat(look)).rgb;
    in_ = in_ * mix(0.45, 1.55, smoothstep(-0.8, 0.9, b.y)) + vec3(0.10, 0.12, 0.15) * smoothstep(-0.2, 1.0, b.y) * mix(0.4, 1.0, day); float edge = dot(b.xy, b.xy); in_ *= 1.0 - 0.45 * smoothstep(0.45, 1.0, edge);
    in_ += vec3(0.95, 0.98, 1.0) * (1.0 - smoothstep(0.0, 0.34, distance(b.xy, vec2(-0.36, -0.42)))) * 0.75 * mix(0.6, 1.0, day);
    float hold = b.z * mix(0.92, 0.72, smoothstep(0.3, 0.7, uv.y)); o = o * (1.0 - hold) + vec4(in_, 1.0) * hold;
  }
  o += vec4(0.85, 0.92, 1.0, 1.0) * splash * 0.22; o_ = min(o, vec4(1.0));
}`
function skies(cv) {
  let g, P, tex, pic, fb; const W = 750, H = 474, w = Math.floor(W / 1.4), h = Math.floor(H * .62 / 1.4)
  function init() {
    g = cv.getContext('webgl2', { premultipliedAlpha: true, preserveDrawingBuffer: true, antialias: false }); if (!g) throw Error('no webgl2'); g.getExtension('EXT_color_buffer_float'); g.getExtension('OES_texture_float_linear')
    P = [SKY, GLASS].map(f => { const p = g.createProgram(); for (const [k, s] of [[g.VERTEX_SHADER, '#version 300 es\nvoid main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0,1);}'], [g.FRAGMENT_SHADER, f]]) { const x = g.createShader(k); g.shaderSource(x, s); g.compileShader(x); if (!g.getShaderParameter(x, g.COMPILE_STATUS)) throw Error(g.getShaderInfoLog(x)); g.attachShader(p, x) } g.linkProgram(p); return p })
    let s = 0x9E3779B97F4A7C15n; const M = (1n << 64n) - 1n, by = new Uint8Array(48 ** 3); for (let i = 0; i < by.length; i++) { s ^= s << 13n & M; s ^= s >> 7n; s ^= s << 17n & M; by[i] = Number(s >> 24n & 255n) }
    tex = g.createTexture(); g.bindTexture(g.TEXTURE_3D, tex); g.pixelStorei(g.UNPACK_ALIGNMENT, 1); g.texImage3D(g.TEXTURE_3D, 0, g.R8, 48, 48, 48, 0, g.RED, g.UNSIGNED_BYTE, by); for (const [k, v] of [[g.TEXTURE_MIN_FILTER, g.LINEAR], [g.TEXTURE_MAG_FILTER, g.LINEAR], [g.TEXTURE_WRAP_S, g.REPEAT], [g.TEXTURE_WRAP_T, g.REPEAT], [g.TEXTURE_WRAP_R, g.REPEAT]]) g.texParameteri(g.TEXTURE_3D, k, v)
    pic = g.createTexture(); g.bindTexture(g.TEXTURE_2D, pic); g.texImage2D(g.TEXTURE_2D, 0, g.RGBA16F, w, h, 0, g.RGBA, g.HALF_FLOAT, null); for (const [k, v] of [[g.TEXTURE_MIN_FILTER, g.LINEAR], [g.TEXTURE_MAG_FILTER, g.LINEAR], [g.TEXTURE_WRAP_S, g.CLAMP_TO_EDGE], [g.TEXTURE_WRAP_T, g.CLAMP_TO_EDGE]]) g.texParameteri(g.TEXTURE_2D, k, v)
    fb = g.createFramebuffer(); g.bindFramebuffer(g.FRAMEBUFFER, fb); g.framebufferTexture2D(g.FRAMEBUFFER, g.COLOR_ATTACHMENT0, g.TEXTURE_2D, pic, 0)
  }
  return (time, scale, lean) => {
    if (!g) init(); const cw = Math.round(W * scale), ch = Math.round(H * scale); if (cv.width != cw) { cv.width = cw; cv.height = ch }
    P.forEach((p, i) => { g.useProgram(p); g.bindFramebuffer(g.FRAMEBUFFER, i ? null : fb); g.viewport(0, 0, i ? cw : w, i ? ch : h); g.bindTexture(i ? g.TEXTURE_2D : g.TEXTURE_3D, i ? pic : tex); const u = (n, ...v) => { const l = g.getUniformLocation(p, n); if (l) g['uniform' + v.length + 'f'](l, ...v) }; u('size', W, H); u('lean', ...lean); u('time', time); u('scale', cw / W); u('cover', .88); u('rain', .5); u('day', 1); g.drawArrays(g.TRIANGLES, 0, 3) }); g.finish()
  }
}

// ------------------------------------------------------------------ the launcher's pages
const WEATHER = on => `<div class="card${on ? ' on' : ''}"><div class=r style="gap:9px;height:16px"><div style="width:16px">${ic('cloud', 15)}</div>weather</div><div class=r style="gap:9px;height:16px;margin-top:7px"><div style="width:16px"></div>rain until 20:00<div class=g></div><span class=dim>-1° to 6°&ensp;·</span>4°</div></div>`
const SUGGEST = [row('history', 'ai chats', 'yours, and your claude and codex sessions'), row('search', 'search files', 'file search', 0, 'command', `<div style="margin-left:0">${caps(['⌥', '⌘', 'F'])}</div>`), row('tray', 'downloads', 'paste a link, watch it arrive'), row('term', 'terminal', 'right here in the launcher')]
const USE = (q, on) => lab(`use “${q}” with…`, on) + row('globe', 'search the web', 'your browser', on) + row('search', 'search files', 'file search') + row('spark', 'ask ai', 'your chats, and new ones')
const eyes = `<img src="${R}Resources/art/eyes-white.svg" class=a style="left:14px;top:19px;width:26px;height:26px;opacity:.92">`, backb = `<div class="a dim" style="left:22px;top:22px">${ic('back', 20)}</div>`
let L = {}
function launcher() {
  const p = $('in'); p.innerHTML = ''
  const page = () => E(p, '', 'inset:0'), field = (el, x) => E(el, '', `left:${x}px;top:12px;width:650px`)
  const root = (keys, start, home, stages) => {
    const el = page(); E(el, eyes); const m = E(el, '', '', 'a mask'), body = E(m, '', 'left:0;right:0;top:64px'), ft = E(el, '', 'inset:0'), ph = E(el, 'search for apps and commands…', 'left:50px;top:12px', 'a q ph'), f = field(el, 50), go = ink(f, keys, 18, K18, start)
    let was = -2
    return t => { const n = go(t); show(ph, n == 0); const s = n == 0 ? home : stages(n, keys.slice(0, n).map(k => k.c).join('')); if (n != was) { body.innerHTML = s[0]; ft.innerHTML = s[1]; was = n } if (s[2]) s[2](body, t) }
  }
  const homeFoot = foot('cloud', 'weather', 'open', 1)
  const one = root(Q1, T.in, [WEATHER(1) + lab('suggestions') + SUGGEST.join(''), homeFoot], (n, s) => n < 6 ? [USE(s.trim(), 1), foot('globe', 'search the web', 'open command', 1)] : [lab('do it', 1) + row('timer', 'start a 20 minute timer', (n > 7 ? s.slice(7) + '&ensp;·&ensp;' : '') + 'ends at 20:01', 1) + USE(s.trim()), foot('timer', 'start a 20 minute timer', 'start timer', 1)])
  const job = `<div class="job r"><div class=a id=jobp style="left:0;top:0;bottom:0;background:#ffffff14"></div><div style="width:28px;display:grid;place-items:center">${ic('timer', 19)}</div><div style="line-height:16px"><div>nap</div><div class=dim style="font-size:11px;line-height:14px;margin-top:1px">until 20:01</div></div><div class=g></div><span id=jobt class=n style="font-weight:600"></span><div class="x dim">${ic('close', 14)}</div></div>`
  const tick = (b, t) => { const left = 1200 - (t - T.go1), j = b.querySelector('#jobt'); if (j) { j.textContent = clock(left); b.querySelector('#jobp').style.width = (1 - left / 1200) * 100 + '%' } }
  const half = (a, b) => `<div style="flex:1;text-align:center"><div style="font-size:24px;font-weight:600;letter-spacing:-.022em;line-height:29px">${a}</div><div style="display:inline-block;margin-top:10px;font-size:11.500px;line-height:20px;height:20px;padding:0 8px;border-radius:6px;background:#ffffff14;color:#a1a1aa">${b}</div></div>`
  const two = root(Q2, T.again, [WEATHER(1) + lab('ongoing tasks') + job + lab('suggestions') + SUGGEST.slice(0, 3).join(''), homeFoot, tick], (n, s) => n < 6 ? [USE(s.trim(), 1), foot('globe', 'search the web', 'open command', 1)] : [lab('calculator', 1) + `<div class="r on" style="margin:0 8px;height:92px;border-radius:10px">${half('US$50.00', 'usd')}<div style="width:40px;display:grid;place-items:center" class=faint>${ic('arrow', 18)}</div>${half('£37.42', 'currency')}</div>` + USE(s.trim()), foot('spark', '£37.42', 'copy answer', 1)])

  // ask ai
  const ch = page(); E(ch, backb); const head = E(ch, '', 'left:58px;top:15px;line-height:16px')
  const pick = s => `<div class="r dim" style="gap:4px;font-size:12px">${s}${ic('chevron', 10)}</div>`
  const title = s => `<div class=r style="gap:5px;font-weight:600">${s}<span class=dim>${ic('chevron', 11)}</span></div><div class=r style="gap:10px;margin-top:2px">${pick('claude code')}${pick('its default')}${pick('effort')}</div>`
  const empty = E(ch, `<div style="opacity:.9;width:34px;margin:0 auto">${logo('claude', 34)}</div><div style="font-size:16px;font-weight:600;margin-top:14px;letter-spacing:-.014em">what are we working on?</div><div class=faint style="font-size:12.500px;font-weight:400;margin-top:14px">keep talking as long as you like. every chat is saved, so you can come back to it.</div>`, 'left:0;right:0;top:172px;text-align:center')
  const turn = E(ch, `<div style="width:fit-content;margin-left:auto;padding:9px 14px;border-radius:17px;background:#ffffff1a;font-size:13.500px;font-weight:400;line-height:17px">${Q3.map(k => k.c).join('')}</div><div class=r style="gap:7px;margin-top:16px">${logo('claude', 13)}<b style="font-size:12px;font-weight:600">claude code</b><span class=faint style="font-size:11px;font-weight:400">19:41</span></div>`, 'left:20px;right:20px;top:76px')
  const bones = E(turn, [.86, .94, .52].map(w => `<div style="width:${w * 100}%;height:11px;border-radius:5.500px;margin-bottom:11px;background:#ffffff14"></div>`).join(''), 'margin-top:14px', '')
  const ans = E(turn, '', 'margin-top:10px;font-size:13.500px;font-weight:400;line-height:20.500px;letter-spacing:-.006em', '')
  const A = [['', 'rain is water going round. it takes three steps:'], ['1.', '**it rises.** the sun warms the sea, and some of it lifts off as vapour.'], ['2.', '**it cools.** higher up it’s colder, so the vapour settles on specks of dust and becomes cloud.'], ['3.', '**it falls.** the droplets keep joining until they’re too heavy to stay up.']]
  const letters = []; A.forEach(([m, s], i) => { const d = E(ans, m ? `<span class="dim n" style="width:13px;text-align:right;flex:none">${m}</span>` : '', `margin-bottom:${i ? 8 : 10}px;gap:8px;display:flex`, ''), w = document.createElement('span'); d.append(w); let b = false; s.split('**').forEach((part, j) => { for (const c of part) { const x = document.createElement('span'); x.textContent = c; if (j % 2) x.style.fontWeight = 600; w.append(x); letters.push([x, d]) } }) })
  const circ = (h, x) => `<div class="a pill" style="${x};width:36px;display:grid;place-items:center">${h}</div>`
  const comp = E(ch, circ(ic('plus', 16), 'left:0;top:0') + circ('<span style="font-size:15px">⌘</span>', 'right:0;top:0') + '<div class="a pill" style="left:44px;right:44px;top:0"></div>', 'left:8px;right:8px;bottom:8px;height:36px'), cph = E(comp, '', 'left:59px;top:0;line-height:36px;font-size:13.500px;font-weight:400', 'a faint'), cf = E(comp, '', 'left:59px;top:3px'), cgo = ink(cf, Q3, 13.5, -.05, T.ai); cf.style.cssText += ';height:30px;line-height:30px;font-size:13.500px;letter-spacing:-.05px'; cf.querySelector('.car').style.cssText += ';top:7px;height:16.500px'
  const send = E(comp, ic('arrow', 14, 'currentColor', 2, 'transform:rotate(-90deg)'), 'right:49px;top:5px;width:26px;height:26px;border-radius:13px;display:grid;place-items:center'), stop = E(comp, `<b style="font-weight:600">stop</b>${caps(['esc'], 18)}`, 'right:51px;top:0;height:36px;gap:8px', 'a r')
  let told = null
  const chat = t => {
    const sent = t >= T.send; if (told !== sent) { told = sent; head.innerHTML = title(sent ? Q3.map(k => k.c).join('') : 'new chat'); cph.textContent = sent ? 'say something else, it goes next…' : 'message claude code…' }
    const n = sent ? 0 : cgo(t); show(cf, !sent); show(empty, !sent); show(turn, sent); show(cph, sent || n == 0); show(send, !sent); show(stop, sent); send.style.background = n ? '#fff' : '#ffffff14'; send.style.color = n ? '#000' : '#82828b'
    const say = t - T.send - .45; show(bones, say < 0, .65 + .35 * Math.sin(t * 5)); show(ans, say >= 0)
    if (say >= 0) { const upto = Math.floor(say * 150 + 3 * Math.sin(say * 9)); letters.forEach(([x, d], i) => { x.style.opacity = i >= upto ? 0 : cl((upto - i) / 17); if (i == 0 || letters[i - 1][1] != d) d.style.visibility = i < upto ? '' : 'hidden' }) }
  }
  // weather
  const we = page(); E(we, backb); E(we, 'weather', 'left:62px;top:12px', 'a q ph'); const wf = field(we, 62), wgo = ink(wf, [], 18, K18, T.sky)
  E(we, `<div style="font-size:13px;font-weight:600;opacity:.85;line-height:16px">tokyo</div><div style="font-size:72px;font-weight:500;letter-spacing:-4px;line-height:86px;margin:2px 0;font-family:'Inter Display'">4°</div><div class=r style="gap:8px;font-size:14px;font-weight:600;line-height:17px;letter-spacing:-.014em">rain until 20:00<span style="opacity:.7">-1° to 6°</span></div>`, 'left:26px;top:93px;text-shadow:0 1px 7px #00000073')
  E(we, [['20', 'cloud', 4, 10], ['21', 'cloud', 5, 20], ['22', 'rain', 5, 70], ['23', 'rain', 4, 80], ['00', 'rain', 3, 60], ['01', 'cloud', 3, 20], ['02', 'cloudsun', 2], ['03', 'cloudsun', 2], ['04', 'sun', 1], ['05', 'sun', 1]].map(([h, g, d, p]) => `<div class=g style="text-align:center;font-size:11px;line-height:13px"><div class=dim>${h}</div><div style="height:18px;margin:8px 0;display:grid;place-items:center">${ic(g, 22, '#f2f2f4', 1.5)}</div><div style="font-size:14px;font-weight:600;line-height:17px">${d}°</div><div style="margin-top:8px;height:13px;color:#5aa9ff">${p ? p + '%' : ''}</div></div>`).join(''), 'left:16px;width:718px;top:258px;height:118px;padding:16px;border-radius:16px;background:#ffffff0b;align-items:flex-start', 'a r')
  E(we, foot('cloud', 'weather', 'choose where it shows', 0), 'inset:0')
  L = { one: [one, one.el], two: [two], chat: [chat], sky: [wgo] }; const kids = [...p.children];['one', 'two', 'chat', 'sky'].forEach((k, i) => L[k] = { go: L[k][0], el: kids[i] })
}

// ------------------------------------------------------------------ the notch
const shape = (x, w, h, r, f) => { f = Math.max(0, Math.min(f, h / 2)); const c = Math.max(0, Math.min(r, h - f)), a = x + f, b = x + w - f, k = .5523; return `M${x} 0C${x + f * k} 0 ${a} ${f * (1 - k)} ${a} ${f}L${a} ${h - c}C${a} ${h - c * .4} ${a + c * .4} ${h} ${a + c} ${h}L${b - c} ${h}C${b - c * .4} ${h} ${b} ${h - c * .4} ${b} ${h - c}L${b} ${f}C${b} ${f * (1 - k)} ${x + w - f * k} 0 ${x + w} 0Z` }
const REST = { none: [105, 105, 32, 11, 10, 0, 900], notice: [165, 165, 68, 11, 10, 0, 900], timer: [143, 167, 32, 11, 10, 0, 900], lyrics: [177, 425, 32, 11, 10, 0, 900], near: [182, 430, 36, 11, 10, 0, 900], open: [450, 450, 204, 36, 16, 100, 900], lock: [141, 141, 32, 11, 10, 0, 900] }
// Glide.swift
function glide(from, moves, t) {
  let at = [...from], v = at.map(() => 0), l = [...from], lv = at.map(() => 0); const f = (x, s, g, w, dt, e) => { const d = x - g, k = s + w * d; return [g + (d + k * dt) * e, (s - w * k * dt) * e] }
  moves.forEach(([a, to, w], i) => { if (t <= a) return; const end = Math.min(t, moves[i + 1] ? moves[i + 1][0] : t), n = Math.max(1, Math.ceil(Math.min(end - a, 2) * 480)), dt = Math.min(end - a, 2) / n, e = Math.exp(-w * dt); for (let j = 0; j < n; j++) for (let q = 0; q < 7; q++) { [l[q], lv[q]] = f(l[q], lv[q], to[q], w, dt, e);[at[q], v[q]] = f(at[q], v[q], l[q], w, dt, e) } })
  return { at, v }
}
let N
function notch() {
  const el = $('no'); el.innerHTML = ''; const back = E(el), box = E(el, '', 'top:0;overflow:hidden'), k13 = 'letter-spacing:-.006em'
  const live = {}; const add = (n, h) => live[n] = E(box, h, 'left:0;top:0;width:100%;height:32px;font-size:12px;font-weight:600')
  add('timer', `<div class=a style="left:22px;top:8px">${ic('timer', 16)}</div><div class="a n" id=nt style="right:22px;top:0;line-height:32px"></div>`)
  add('notice', `<div class="r" style="position:absolute;left:0;right:0;top:29px;height:36px;gap:11px;justify-content:center;font-size:12.500px"><span class=dim>${ic('tick', 14)}</span>timer set</div>`)
  const ly = add('lyrics', ''); const cs = cover(ly), lb = E(ly, '', 'left:51px;top:9px;width:18px;height:14px'), lbar = bars(lb, 4, 18, 14), lw = E(ly, '', 'right:22px;top:0;width:298px;height:32px;overflow:hidden'), lr = roll(lw, 28, 15, 25.5, 0)
  add('lock', `<div class=a style="left:24px;top:9px">${fi('lock', 13)}</div>`)
  // open
  const pg = E(box, '', 'top:0;width:900px;height:204px;transform-origin:50% 0;' + k13), tab = (g, on) => `<div style="width:34px;height:24px;border-radius:12px;display:grid;place-items:center;${on ? 'background:#ffffff26' : 'color:#82828b'}">${ic(g, 15)}</div>`
  E(pg, tab('notch', 1) + tab('tray') + tab('widgets'), 'left:42px;top:0;height:32px;gap:4px', 'a r')
  E(pg, tab('gauge') + tab('bolt') + `<div class=g></div><span class="dim n" style="font-size:11px">84%</span><svg width=31 height=11 viewBox="-5 0 31 11"><rect x=.5 y=.5 width=20 height=10 rx=2.600 fill=none stroke=#a1a1aa /><rect x=2 y=2 width=14.300 height=7 rx=1.500 fill=#f2f2f4 /></svg><span class=dim style="width:26px;display:grid;place-items:center">${fi('mic', 14)}</span><span class=dim style="width:24px;display:grid;place-items:center">${ic('gear', 15)}</span>`, 'left:555px;top:0;width:303px;height:32px;gap:4px;padding-left:10px', 'a r')
  const big = cover(pg)
  E(pg, `<div style="font-size:16.500px;font-weight:600;letter-spacing:-.016em;line-height:20px">${SONG.title}</div><div class=dim style="font-size:13px;font-weight:400;line-height:16px;margin-top:2px">${SONG.artist}</div>`, 'left:184px;top:49px;width:260px')
  const pb = E(pg, '', 'left:459px;top:59.500px;width:25px;height:17px'), pbar = bars(pb, 5, 25, 17), pr = prog(pg, 184, 103, 300)
  E(pg, `<div class=a style="left:63px;top:0;width:174px;height:36px;display:flex;justify-content:space-between;align-items:center"><div class=x style="width:34px">${fi('prev', 21)}</div><div class=x style="width:34px">${fi('pause', 23)}</div><div class=x style="width:34px">${fi('prev', 21, 'currentColor', 'transform:scaleX(-1)')}</div></div><div class=a style="right:0;top:2px;width:32px;height:32px;border-radius:16px;background:#ffffff33;display:grid;place-items:center">${ic('lyrics', 15)}</div>`, 'left:184px;top:127px;width:300px;height:36px')
  const wb = E(pg, '', 'left:510px;top:46px;width:348px;height:132px;overflow:hidden;-webkit-mask:linear-gradient(#0000,#000 16%,#000 84%,#0000)'), wr = roll(wb, 38, 20, 30, 1), fly = cover(box)
  N = (t, song, from, moves, kinds) => {
    const { at: a, v } = glide(from, moves, t), w = a[0] + a[1], h = a[2], p = a[5] / 100, far = (s, m) => { const d = Math.abs(s) * .034; return d < .6 ? 0 : Math.min(m, d) }, gx = far((v[0] + v[1]) / 2, 30), gy = far(v[2], 24)
    let trail = ''; if (gx || gy) for (let i = 1; i < 7; i++) { const f = i / 6, W = w + gx * f; trail += `<path d="${shape(-a[0] - gx * f / 2, W, h + gy * f * .5, a[3], a[4])}" opacity=.26 />` }
    back.innerHTML = `<svg width=1 height=1 style="overflow:visible"><path d="${shape(-a[0], w, h, a[3], a[4])}"/>${trail}</svg>`
    box.style.left = -a[0] + 'px'; box.style.width = w + 'px'; box.style.height = h + 'px'; box.style.clipPath = `path("${shape(0, w, h, a[3], a[4])}")`
    const page = cl((p - .12) / .4), small = 1 - cl((p - .08) / .4), flies = p > .001 && p < .999, sm = Math.max(Math.min(gx * .22, gy * .22), Math.max(gx, gy) * .22 / 6)
    // what's in the closed notch changing places
    let cur = kinds[0], prev = null, k = 1; for (let i = 1; i < kinds.length; i++) if (t >= kinds[i][0]) { prev = kinds[i - 1]; cur = kinds[i]; k = t - kinds[i][0] }
    for (const n in live) { const on = n == cur[1], was = prev && n == prev[1] && !on, q = on ? prev ? out3(k / .2) : 1 : was ? 1 - out3(k / .1) : 0, o = q * small; show(live[n], o > .003, o); if (o > .003) { const b = (1 - q) * 6 + (1 - small) * 5 + sm; live[n].style.filter = b > .05 ? `blur(${b}px)` : ''; live[n].style.transform = `scale(${.95 + .05 * q})`; live[n].style.transformOrigin = '50% 0' } }
    if (cur[1] == 'timer' || prev && prev[1] == 'timer') $('nt').textContent = clock(1200 - (t - T.go1))
    show(pg, page > .003, page); pg.style.left = w / 2 - 450 + 'px'; pg.style.transform = p < .999 ? `scale(${Math.min(1, w / 900)})` : ''; { const b = (1 - page) * 5 + sm; pg.style.filter = b > .05 ? `blur(${b}px)` : '' }
    if (live.lyrics.style.display != 'none') { cs(22, 5.5, 21, flies ? 0 : 1); lbar(t); lr(song) }
    if (page > .003) { big(42, 46, 122, flies ? 0 : 1, '0 0 32px #ffffff1f'); pbar(t); pr(song); wr(song) }
    const s = 21 + 101 * p; fly((a[4] + 12) * (1 - p) + 42 * p, 5.5 * (1 - p) + 46 * p, s, flies && from[1] > 300 ? 1 : 0, `0 0 32px rgba(255,255,255,${.12 * p})`)
  }
}

// ------------------------------------------------------------------ the lock screen: Lock.swift. the clock and the password are macos's own
let K
function lock() {
  const el = $('lock'); el.innerHTML = ''; const mid = 756
  E(el, '', 'inset:0;background:linear-gradient(#0003,#0000 30%,#0000 70%,#0004)')
  E(el, `<div style="font-size:25px;font-weight:600;letter-spacing:-.018em;opacity:.92">Thursday 8 January</div><div class=n style="font-family:'Inter Display';font-size:122px;font-weight:600;letter-spacing:-.035em;line-height:126px;opacity:.94">19:41</div>`, 'left:0;right:0;top:78px;text-align:center;text-shadow:0 2px 18px #0004')
  E(el, `<div style="width:46px;height:46px;border-radius:23px;margin:0 auto 9px;background:linear-gradient(#a9b1bd,#666e7c);display:grid;place-items:center"><svg width=27 height=27 viewBox="0 0 24 24" fill=#fff><circle cx=12 cy=8 r=4.500 /><path d="M3.500 21a8.500 7.500 0 0 1 17 0z"/></svg></div><div style="font-size:12px;opacity:.85">Touch ID or Enter Password</div>`, 'left:0;right:0;top:878px;text-align:center')
  const wid = E(el, '', 'left:511px;top:395px;gap:14px', 'a r'), pair = (a, b, s) => `<div style="line-height:1.22"><div style="font-size:${s}px;font-weight:600;letter-spacing:-.015em">${a}</div><div style="font-size:11px;margin-top:2px;white-space:nowrap">${b}</div></div>`, card = (h, x = '') => `<div class="glass r" style="width:154px;height:76px;border-radius:24px;padding:0 12px;gap:12px;justify-content:center;${x}">${h}</div>`
  const rg = (n, name, c) => `<div style="text-align:center;font-size:10.500px;line-height:13px;color:#ffffffbf"><div style="position:relative;margin:0 auto 5px;width:32px;height:32px">${ring(n / 100, 36, c, 4, '#fff3').replace('<svg', '<svg style="margin:-2px"')}<div class="a n" style="inset:0;line-height:32px;font-size:9.600px;font-weight:600;color:#fff">${n}</div></div>${name}</div>`
  wid.innerHTML = card(ic('rain', 27, '#fff', 1.6) + pair('4°', 'rain until 20:00', 20)) + card(rg(84, 'mac', '#fff') + rg(62, 'headphones', '#5be584')) + card(`<div style="width:3px;height:32px;border-radius:2px;background:#fff"></div>${pair('busy', '20:00 · in 19 min', 13)}`, 'gap:10px')
  const pl = E(el, '', '', 'a glass'), tx = E(pl, `<div style="font-size:14.500px;font-weight:600;letter-spacing:-.014em;line-height:18px">${SONG.title}</div><div style="font-size:13px;font-weight:400;opacity:.75;line-height:16px;margin-top:2px">${SONG.artist}</div>`, 'white-space:nowrap'), bb = E(pl, '', 'width:26px;height:17px'), bar = bars(bb, 5, 26, 17); let pr = null, pw = E(pl, '', 'left:0;top:0')
  const pro = prog(pw, 16, 0, 328), prd = pw.firstChild
  const btn = (g, s, w, x = '') => { const d = E(pl, fi(g, s, '#fff', x), `width:${w}px;height:${w}px;border-radius:${w / 2}px;display:grid;place-items:center;background:#ffffff1c;box-shadow:inset 0 0 0 .7px #ffffff3d`); d.w = w; return d }, bs = [btn('prev', 18, 36), btn('pause', 22, 44), btn('prev', 18, 36, 'transform:scaleX(-1)')], lb = E(pl, ic('lyrics', 16, '#fff'), 'width:34px;height:34px;border-radius:17px;display:grid;place-items:center;box-shadow:inset 0 0 0 .7px #ffffff3d')
  const cv = cover(el), wo = E(el, '', 'left:708px;top:265px;width:520px;height:521px'), wm = E(wo, '', 'inset:0;-webkit-mask:linear-gradient(#0000,#000 16%,#000 84%,#0000);overflow:hidden'), wr = roll(wm, 24, 38, 57, 2); wo.style.textShadow = '0 1px 2px #0008,0 0 12px #0006'
  const tw = tx.offsetWidth
  K = (t, song) => {
    // spring(response 0.62, damping 0.84)
    const u = Math.max(0, t - T.words), w0 = 2 * Math.PI / .62, z = .84, wd = w0 * Math.sqrt(1 - z * z), k = 1 - Math.exp(-z * w0 * u) * (Math.cos(wd * u) + z * w0 / wd * Math.sin(wd * u)), m = (a, b) => mix(a, b, k), x = m(576, 341), y = m(614, 628), w = m(360, 310), h = m(172, 158), hr = m(56, 38), gap = m(13, 15)
    const go = out3(u / .26); show(wid, go < 1, 1 - go); wid.style.filter = go > 0 ? `blur(${14 * go}px)` : ''
    pl.style.left = x + 'px'; pl.style.top = y + 'px'; pl.style.width = w + 'px'; pl.style.height = h + 'px'; pl.style.borderRadius = '32px'
    tx.style.left = m(84, 155 - tw / 2) + 'px'; tx.style.top = 16 + hr / 2 - 18 + 'px'; tx.style.textAlign = k > .5 ? 'center' : 'left'; tx.style.width = tw + 'px'; bb.style.left = w - 42 + 'px'; bb.style.top = 16 + hr / 2 - 8.5 + 'px'; bar(t)
    prd.style.width = w - 32 + 'px'; prd.style.top = 16 + hr + gap + 'px'; pro(song); const cy = 16 + hr + gap * 2 + 14 + 22;[-54, 0, 54].forEach((dx, i) => { bs[i].style.left = w / 2 + dx - bs[i].w / 2 + 'px'; bs[i].style.top = cy - bs[i].w / 2 + 'px' })
    lb.style.left = '16px'; lb.style.top = cy - 17 + 'px'; lb.style.background = `rgba(255,255,255,${mix(.11, .35, cl(k))})`; const press = soft((t - T.words + .09) / .09) * (1 - soft((t - T.words) / .16)); lb.style.transform = `scale(${1 + .1 * press})`
    cv(m(592, 356), m(630, 332), m(56, 280), 1, `0 12px 52px rgba(0,0,0,${.45 * cl(k)})`)
    // comes into focus a beat after
    const v = Math.max(0, u - .16), w2 = 2 * Math.PI / .7, d2 = w2 * Math.sqrt(1 - .81), q = cl(1 - Math.exp(-.9 * w2 * v) * (Math.cos(d2 * v) + .9 * w2 / d2 * Math.sin(d2 * v))); show(wo, q > .003, q); wo.style.transform = `translateX(${56 * (1 - q)}px)`; wo.style.filter = q < .995 ? `blur(${14 * (1 - q)}px)` : ''; if (q > .003) wr(song)
  }
}

// ------------------------------------------------------------------ words under the picture
const CAPS = [
  [.9, 3.75, 'potassium, a native app for your mac'], [4.35, 6.3, 'press option and space'], [9.75, 11.9, 'it understands plain sentences'], [12.35, 14.5, 'timers show in the notch'],
  [15.45, 18.1, 'anything still running stays pinned'], [18.8, 21.3, 'converted with daily rates'], [21.65, 24.1, 'point at the notch and it opens'], [24.5, 28.0, 'lyrics, timed word by word'],
  [29.1, 34.8, 'claude, chatgpt, gemini, openrouter and ollama in one place'], [35.1, 39.3, 'the weather page draws the sky outside in 3d'], [39.7, 43.5, 'the same player and lyrics on the lock screen']]
function caption(t) { const c = CAPS.find(c => t >= c[0] && t < c[1] + .3), el = $('cap'); if (!c || ENDS.some(e => t >= e && c[0] < e)) { show(el, 0); return 0 } const o = soft((t - c[0]) / .45) * (1 - soft((t - c[1]) / .3)); if (el.textContent != c[2]) el.textContent = c[2]; show(el, 1, o); return 1 }
const ENDS = [T.keys, T.in, T.notch, T.ai, T.sky, T.lock, T.end]

// ------------------------------------------------------------------ the camera
let K13, K18, wallNow = '', view = { s: 1 }
const SW = 30.1
function look(k, cx, cy) { const s = 1920 / (1512 * k); view = { s }; $('mac').style.transform = `matrix(${s},0,0,${s},${960 - cx * s},${540 - cy * s})` }
const way = (shot, t) => { const [d, a, b, c, e] = { in: [3.4, 2.05, .7255, 3.9, .19], out: [3.6, .74, 2.05, 1.394, 3.9] }[shot], k = smooth(t / d); return [a * (b / a) ** k, 756, 491 + mix(c, e, k) * 1512 / SW] }  // the same sums as mac.py
const pan = (a, b, k) => [a[0] * (b[0] / a[0]) ** k, mix(a[1], b[1], k), mix(a[2], b[2], k)]
function pinned(c) { // the four corners of the screen, to a matrix
  const [a, b, d, e] = c.map(([x, y]) => [x * 1920, y * 1080]), w = 1512, h = 982, sx = a[0] - b[0] + d[0] - e[0], sy = a[1] - b[1] + d[1] - e[1], x1 = b[0] - d[0], x2 = e[0] - d[0], y1 = b[1] - d[1], y2 = e[1] - d[1], q = x1 * y2 - x2 * y1, g = (sx * y2 - x2 * sy) / q, f = (x1 * sy - sx * y1) / q
  $('mac').style.transform = `matrix3d(${(b[0] - a[0] + g * b[0]) / w},${(b[1] - a[1] + g * b[1]) / w},0,${g / w},${(e[0] - a[0] + f * e[0]) / h},${(e[1] - a[1] + f * e[1]) / h},0,${f / h},0,0,1,0,${a[0]},${a[1]},0,1)`; view = { s: .7 }
}
async function plate(shot, t) {
  const im = $('plate'); if (!shot) { show(im, 0); return } show(im, 1)
  const f = String(Math.max(0, Math.round(t * 60))).padStart(4, '0'), src = `build/plate/${shot}/${window.nearest ? window.nearest(shot, +f) : f}.png`
  if (im.getAttribute('src') != src) { im.src = src; const d = im.decode(); await (window.nearest ? d.catch(() => 0) : d) }
  if (shot == 'open') pinned(CORNERS[+src.match(/(\d+)\.png/)[1]])
}
let CORNERS = {}
async function wall(n, app, win) { const key = n + app + win; if (key == wallNow) return; wallNow = key; $('wall').src = `${R}wallpaper/${n}.jpg`; desktop(app, win); $('behind').src = `build/blur-${n}${win ? '-w' : ''}.jpg`; await $('wall').decode(); await $('behind').decode().catch(() => 0) }
const HOME = [.7255, 756, 500.6], NOTCH = [.5, 758, 213], still = [[0, 'none']]
let sky, at0 = 0
function pointer(x, y, on = 1, press = 0) { const p = $('ptr'); show(p, on, on); p.style.transform = `translate(${x}px,${y}px) scale(${1 - .1 * press})` }
const curve = (a, b, t, bend) => { const k = smooth(t), dx = b[0] - a[0], dy = b[1] - a[1], q = bend * Math.sin(Math.PI * k); return [a[0] + dx * k - dy * q, a[1] + dy * k + dx * q] }

window.seek = async t => {
  const s = t < T.keys ? 'open' : t < T.in ? 'keys' : t < T.notch ? 'in' : t < T.ai ? 'notch' : t < T.sky ? 'ai' : t < T.lock ? 'sky' : t < T.end ? 'lock' : 'end'
  const la = $('la'), pages = n => { for (const k in L) show(L[k].el, k == n) }, open = (a, on) => { show(la, on, .4 + .6 * cl((t - a) / .09)) }
  show($('mac'), s != 'end' && s != 'keys'); show($('end'), s == 'end'); show($('lock'), s == 'lock'); show($('desk'), s != 'lock'); show($('sky'), s == 'sky'); show(la, 0); pointer(0, 0, 0); let song = 0, shade = 0
  $('plate').style.transform = ''
  if (s == 'open') { await wall('silver', 'Editor', 1); N(t, 0, REST.none, [], still); await plate('open', t) }
  if (s == 'keys') { await plate('keys', Math.min(t - T.keys, 113 / 60)); $('plate').style.transformOrigin = '30% 62%'; $('plate').style.transform = `scale(${1.02 + .035 * (t - T.keys) / 2.25})`; shade = .85 }
  if (s == 'in') {
    await wall('silver', 'Editor', 1); const u = t - T.in; let v = way('in', u), up = smooth((t - T.up) / 1.15), dn = smooth((t - T.down) / 1.15)
    if (v[0] >= .97) await plate('in', u); else await plate()
    v = pan(v, NOTCH, up * (1 - dn)); v[0] *= 1 - .03 * soft((t - 16) / 5.3); look(...v)
    const first = t < T.go1 + .02; if (first ? u >= .05 : t >= T.again) { open(first ? T.in + .05 : T.again, 1); pages(first ? 'one' : 'two'); L[first ? 'one' : 'two'].go(t) }
    const a = T.go1 + .05; N(t, 0, REST.none, [[a, REST.notice, 27], [a + 2.2, REST.timer, 27]], [[0, 'none'], [a, 'notice'], [a + 2.2, 'timer']]); shade = soft((t - 9.4) / .6)
  }
  if (s == 'notch') {
    await wall('lilac', 'Music', 0); await plate(); const u = t - T.notch; song = 13.1 + u; look(...pan([.70, 756, 298], [.625, 756, 266], soft(u / 7.5)))
    const a = T.point, b = T.leave; N(t, song, REST.lyrics, [[a, REST.near, 27], [a + .06, REST.open, 22], [b, REST.lyrics, 25]], [[0, 'lyrics']])
    const p = t < 25.8 ? curve([1010, 520], [812, 20], (t - 22.05) / 1.06, .12) : curve([694, 74], [1040, 420], (t - 27.5) / 1.0, -.1), rest = curve([812, 20], [694, 74], (t - 23.7) / 1.1, .1); pointer(...(t < 23.4 ? p : t < 27.5 ? rest : p), 1); shade = .75
  }
  if (s == 'ai') { await wall('ember', 'Editor', 0); await plate(); look(...pan([.76, 756, 505], [.7155, 756, 500], soft((t - T.ai) / 6))); open(0, 1); pages('chat'); L.chat.go(t); N(t, 0, REST.none, [], still); shade = 1 }
  if (s == 'sky') {
    await wall('silver', 'Editor', 0); await plate(); const u = t - T.sky; look(...pan([.735, 756, 502], [.69, 756, 499], soft(u / 4.5))); open(0, 1); pages('sky'); L.sky.go(t); N(t, 0, REST.none, [], still); sky(22 + u, view.s * (window.DPR || devicePixelRatio), [mix(-.25, .25, soft(u / 4)), .1]); shade = 1
  }
  if (s == 'lock') {
    await wall('glacier', '', 0); const o = t - T.out; song = 45.1 + t - T.lock; const v = way('out', o); if (v[0] >= .97) await plate('out', o); else await plate(); look(...v); K(t, song); N(t, 0, REST.lock, [], [[0, 'lock']])
    const p = t < T.words + .5 ? curve([900, 860], [608, 744], (t - 40.35) / 1.15, .1) : curve([608, 744], [660, 850], (t - T.words - .6) / .9, 0), press = soft((t - T.words + .09) / .09) * (1 - soft((t - T.words) / .14)); pointer(...p, t > 40.1 && t < 43.6 ? cl((t - 40.1) / .2) * (1 - soft((t - 43.2) / .4)) : 0, press); shade = soft((t - 39.3) / .1) * (1 - soft((t - 43.5) / .5)) * .85
  }
  if (s == 'end') { await plate(); const u = t - T.end;[...$('end').children].forEach((e, i) => { const k = soft((u - .15 - [0, .1, .3, .55][i]) / .7); e.style.opacity = k }) }
  const c = caption(t); $('shade').classList.toggle('deep', t > T.up + .4 && t < T.down + .4); show($('shade'), shade > 0 && (s == 'keys' || c || s != 'open'), shade)
  const veil = Math.max(1 - soft(t / 1.1), s == 'lock' ? soft((t - T.end + .75) / .7) : 0, soft((t - T.stop + .7) / .6)); show($('veil'), veil > 0, veil)
}
function pencil(text, font, target) { pen.font = font; pen.letterSpacing = '0px'; return (target - pen.measureText(text).width) / text.length }
window.ready = (async () => {
  await Promise.all(['400 18px Inter', '500 13px Inter', '600 13px Inter', '700 20px Inter', '500 40px "Inter Display"', '600 40px "Inter Display"', '400 12px "JetBrains Mono"'].map(f => document.fonts.load(f)))
  // tracking that makes these letters as wide as the app's own, measured off its real pictures
  K18 = pencil('search for apps and commands…', '400 18px Inter', 265.5); K13 = 0; const K14 = pencil('yours, and your claude and codex sessions', '500 14px Inter', 291.7); console.log('k14', K14); document.body.style.setProperty('--k14', K14 + 'px'); document.body.style.setProperty('--k18', K18 + 'px'); document.body.style.setProperty('--k13', K13 + 'px')
  for (const f in (window.PLATES || {})) CORNERS = window.PLATES[f] && f == 'open' ? window.PLATES[f] : CORNERS
  E($('ptr'), POINTER); launcher(); notch(); lock(); sky = skies($('sky'))
  $('end').innerHTML = `<img class=a src="${R}Resources/art/mark-white.svg" style="left:868px;top:262px;width:184px"><div class=a style="left:0;right:0;top:470px;text-align:center;font:600 104px/120px 'Inter Display';letter-spacing:-.04em">potassium</div><div class=a style="left:0;right:0;top:612px;text-align:center;font:500 35px/46px 'Inter Display';letter-spacing:-.014em;color:#b4b4bb">a launcher, a live notch, a better lock screen and ai chats</div><div class=a style="left:0;right:0;top:762px;text-align:center;font:500 31px/42px 'Inter Display';letter-spacing:-.008em">github.com/vqol/potassium<div style="font-size:24px;line-height:44px;color:#8b8b94;letter-spacing:0">open source. macos 26, apple silicon</div></div>`
  await Promise.all([...document.images].filter(i => i.getAttribute('src')).map(i => i.decode().catch(() => 0)))
})()

// potassium, the notch. one object, one take. window.ready2, then seek(t). numbers are from Notch.swift, Glide.swift, ToolsPage.swift and Dashboard.swift
const BAR = 60 / 140 * 4, B = BAR / 4, at = (bar, beat = 0) => bar * BAR + beat * B, STOP = at(14)
// the song: from its bar 14, then a jump of four bars to its bar 28 as the camera pulls back. it ends where a line does
const TURN = at(10), songAt = t => t < TURN ? at(14) + t : at(28) + t - TURN
const EARLY = .05   // a shape sets off just before the beat, so it's moving on it

// ------------------------------------------------------------------ what the notch does, and when
const Q = { music: [143, 147, 32, 11, 10, 0], none: [105, 105, 32, 11, 10, 0], level: [133, 133, 68, 11, 10, 0], charging: [189, 179, 32, 11, 10, 0], timer: [143, 167, 32, 11, 10, 0], offer: [195, 195, 124, 26, 10, 0], loads: [145, 183, 32, 11, 10, 0], ask: [235, 235, 164, 26, 10, 0], lyrics: [177, 425, 32, 11, 10, 0], words: [450, 450, 204, 36, 16, 100], page: [360, 360, 196, 36, 16, 100] }
const near = q => q.map((v, i) => v + [5, 5, 4, 0, 0, 0][i]), OPEN = 22, SHUT = 25, WING = 27
const press = { start: at(4, 2.75), get: at(7) - .1, allow: at(9) - .1 }
const PLAN = [ // when, shape, pace, what's in it
  [-9, 'none', WING, ''], [-.1, 'music', WING, 'music'],
  [at(1) - EARLY - .06, near(Q.music), WING], [at(1) - EARLY, 'words', OPEN, null, 'home'],
  [at(3) - EARLY, 'level', SHUT, 'level'], [at(3, 2) - EARLY, 'charging', WING, 'charging'],
  [at(4) - EARLY - .06, near(Q.charging), WING], [at(4) - EARLY, 'page', OPEN, null, 'tools'],
  [at(5) - EARLY, 'timer', SHUT, 'timer'], [at(6) - EARLY, 'offer', WING, 'offer'], [at(7) - EARLY, 'loads', WING, 'loads'],
  [at(8) - EARLY, 'ask', WING, 'ask'], [at(9) - EARLY, 'page', OPEN, null, 'system'], [at(10) - EARLY, 'lyrics', SHUT, 'lyrics'], [at(12) - .001, 'music', WING, 'music']
].map(([t, q, pace, kind, page]) => ({ t, to: typeof q == 'string' ? Q[q] : q, pace, kind, page, open: !!page, half: page == 'home' ? 450 : 360 }))
const TURNPAGE = at(9, 2) - .06
const vol = [[at(3), 56], [at(3, .5), 63], [at(3, 1), 69], [at(3, 1.5), 75]]
window.events = { BAR, STOP, TURN, turn: TURNPAGE, moves: PLAN.slice(2).filter(p => p.kind != null || p.open).map(p => [p.t, p.open ? 'open' : p.pace == SHUT ? 'shut' : 'wing']), keys: vol.map(v => v[0]), press: Object.values(press), dial: [at(4, .55), at(4, 1.7)], plug: at(3, 2), pull: [at(10, .3), at(10, .3) + 1.95] }

// ------------------------------------------------------------------ parts
Object.assign(G, {
  sound: 'M4 9.5h3.5L12 6v12l-4.5-3.5H4zM15.5 9a4.5 4.5 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11', coffee: 'M5 9h11v5a5 5 0 0 1-5 5h-1a5 5 0 0 1-5-5zM16 10h1a2.5 2.5 0 0 1 0 5h-1M8 3v2.5M12 3v2.5', moon: 'M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z', eye: 'M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12zM12 14.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z', padlock: 'M6 11h12a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1zM8 11V8a4 4 0 0 1 8 0v3', text: 'M6 7V6h12v1M12 6v12M10 18h4', camera: 'M4 8h4l1.5-2.5h5L16 8h4v11H4zM12 16.5a3 3 0 1 0 0-6 3 3 0 0 0 0 6z', drop: 'M12 3.5s6.5 7 6.5 11.5a6.5 6.5 0 0 1-13 0C5.5 10.5 12 3.5 12 3.5z', keyboard: 'M3 6h18v12H3zM7 10h.01M11 10h.01M15 10h.01M8 14h8', sunny: 'M12 2.5V5M12 19v2.5M2.5 12H5M19 12h2.5M5.3 5.3L7 7M17 17l1.7 1.7M18.7 5.3L17 7M7 17l-1.7 1.7M12 16a4 4 0 1 0 0-8 4 4 0 0 0 0 8z'
})
const GREEN = '#5be584'
// the bars follow the song: SoundMeter.swift's five levels, worked out by sound.py. without them, its slow wave
function beats(el, count, w, h) {
  const bw = w / (count * 1.8 - .8), b = [...Array(count)].map((_, i) => E(el, '', `left:${i * bw * 1.8}px;width:${bw}px;border-radius:${bw / 2}px;background:#fff`))
  const lev = (s, i) => { const l = window.BANDS; return l ? .12 + .88 * (l[Math.min(l.length - 1, Math.max(0, Math.floor(s * 24)))] || [0, 0, 0, 0, 0])[Math.min(4, Math.floor(i * 5 / count))] : .42 + .18 * Math.sin(s * 3 - i * .9) }
  return s => { const f = s / .07, n = Math.floor(f), k = f - n; b.forEach((d, i) => { const y = Math.max(bw, h * mix(lev((n - 1) * .07, i), lev(n * .07, i), k)); d.style.height = y + 'px'; d.style.top = (h - y) / 2 + 'px' }) }
}
const arc = (cx, cy, r, from, sweep) => { const p = a => [cx + r * Math.cos(a), cy + r * Math.sin(a)], a = from * Math.PI / 180, z = (from + Math.max(.6, sweep)) * Math.PI / 180, [x, y] = p(a), [u, v] = p(z); return `M${x} ${y}A${r} ${r} 0 ${sweep > 180 ? 1 : 0} 1 ${u} ${v}` }

// ToolsPage.swift: a drum on its side with a mark for every minute
function drum(now) {
  const W = 168, H = 24, r = W / 2, turn = 10 / r, half = x => { const f = (x - r) / r; return H / 2 * (.7 + .3 * Math.sqrt(Math.max(0, 1 - f * f))) }; let top = '', low = '', marks = ''
  for (let i = 0; i <= 40; i++) { const x = W * i / 40; top += `${i ? 'L' : 'M'}${x} ${H / 2 - half(x)}`; low = `L${x} ${H / 2 + half(x)}` + low }
  for (let i = Math.floor(now) - 14; i <= Math.ceil(now) + 14; i++) { const a = (i - now) * turn; if (i < 0 || i > 180 || Math.abs(a) > Math.PI / 2 - .04) continue; const face = Math.cos(a), x = r + Math.sin(a) * r, five = i % 5 == 0, tall = half(x) * 2 * (five ? .66 : .36), w = Math.max(.5, (five ? 2.4 : 1.7) * face); marks += `<rect x=${x - w / 2 + .8 * face} y=${H / 2 - tall / 2} width=${w} height=${tall} rx=${w / 2} fill=#000 opacity=${.55 * face} /><rect x=${x - w / 2} y=${H / 2 - tall / 2} width=${w} height=${tall} rx=${w / 2} fill=#fff opacity=${face ** 1.3 * (five ? 1 : .55)} />` }
  return `<svg width=${W} height=${H}><defs><clipPath id=dc><path d="${top}${low}Z"/></clipPath><linearGradient id=d1><stop stop-color="#08080a"/><stop offset=.22 stop-color="#26262b"/><stop offset=.5 stop-color="#45454d"/><stop offset=.78 stop-color="#26262b"/><stop offset=1 stop-color="#08080a"/></linearGradient><linearGradient id=d2 x2=0 y2=1><stop stop-color="#fff" stop-opacity=.16 /><stop offset=.2 stop-color="#fff" stop-opacity=0 /><stop offset=.7 stop-color="#000" stop-opacity=0 /><stop offset=1 stop-color="#000" stop-opacity=.5 /></linearGradient></defs><g clip-path="url(#dc)"><rect width=${W} height=${H} fill="url(#d1)"/>${marks}<rect width=${W} height=${H} fill="url(#d2)"/></g><rect x=${r - 1.5} y=0 width=3 height=24 rx=1.5 fill=#f4f4f6 style="filter:drop-shadow(1px 0 1px #0009)"/></svg>`
}
const ZIP = `<svg width=26 height=26 viewBox="0 0 26 26"><path d="M5 1.500h11l5.500 5.500v17.500H5z" fill="#f1f1f4"/><path d="M16 1.500l5.500 5.500H17a1 1 0 0 1-1-1z" fill="#c9c9d0"/><path d="M12.300 2v13" stroke="#8b8b94" stroke-width=2.200 stroke-dasharray="1.500 1.300"/><rect x=10.500 y=14.500 width=3.600 height=5 rx=1 fill="#8b8b94"/></svg>`

let show2
function build() {
  const el = $('no'); el.innerHTML = ''; const back = E(el), box = E(el, '', 'top:0;overflow:hidden'), live = {}, tick = {}
  const add = (n, h) => live[n] = E(box, h, 'left:0;top:0;width:100%;height:100%;font-weight:600;transform-origin:50% 0'), L22 = 'left:22px;top:0;height:32px', R22 = 'right:22px;top:0;height:32px'
  add('')
  { const m = add('music', ''), c = cover(m), b = beats(E(m, '', 'right:22px;top:8.5px;width:24px;height:15px'), 5, 24, 15); tick.music = (t, s, fly) => { c(22, 5.5, 21, fly ? 0 : 1); b(s) } }
  { const m = add('lyrics', ''), c = cover(m), b = beats(E(m, '', 'left:51px;top:9px;width:18px;height:14px'), 4, 18, 14), r = roll(E(m, '', 'right:22px;top:0;width:298px;height:32px;overflow:hidden'), 28, 15, 25.5, 0); tick.lyrics = (t, s, fly) => { c(22, 5.5, 21, fly ? 0 : 1); b(s); r(s) } }
  { const m = add('level', `<div class="a r" style="left:28px;right:28px;top:29px;height:36px;gap:11px;font-size:12.5px">${ic('sound', 16)}<div class=g style="height:6px;border-radius:3px;background:#ffffff2e;overflow:hidden"><div style="height:6px;border-radius:3px;background:#fff"></div></div><span class=n style="width:27px;text-align:right"></span></div>`), row = m.firstChild, fill = row.children[1].firstChild, num = row.children[2]
    tick.level = t => { let v = 50, n = 50; for (const [a, to] of vol) if (t >= a) { v += (to - v) * out3((t - a) / .12); n = to } fill.style.width = v + '%'; num.textContent = n } }
  add('charging', `<div class="a r" style="${L22};color:${GREEN}">charging</div><div class="a r n" style="${R22};gap:4px;color:${GREEN}">84%${ic('bolt', 13)}</div>`)
  { const m = add('timer', `<div class="a r" style="${L22}">${ic('timer', 16)}</div><div class="a r n" style="${R22}"></div>`); tick.timer = t => { m.children[1].textContent = clock(1500 - (t - press.start)) } }
  { const m = add('loads', `<div class="a r" style="${L22};color:#5aa9ff">${ic('tray', 16)}</div><div class="a r n" style="${R22};gap:6px"><span></span><div style="width:14px;height:14px"></div></div>`), [num, dial] = m.children[1].children; tick.loads = t => { const u = cl((t - press.get) / 1.95), p = Math.floor(100 * cl(.02 + .74 * u + .05 * Math.sin(u * 9) * u * (1 - u))) / 100; num.textContent = Math.round(p * 100) + '%'; dial.innerHTML = `<svg width=14 height=14 fill=none stroke-width=2.5 stroke-linecap=round><circle cx=7 cy=7 r=7 stroke="#ffffff33"/><path d="${arc(7, 7, 7, -90, 360 * p)}" stroke=#fff /></svg>` } }
  { const m = add('offer', `<div class=a style="left:30px;right:30px;top:38px"><div class=r style="gap:9px">${ZIP}<div><div style="font-size:13px;line-height:16px">field recordings.zip</div><div class=dim style="font-size:11px;font-weight:400;line-height:14px;margin-top:1px">from example.com</div></div></div><div class=r style="gap:8px;margin-top:10px;justify-content:flex-end"><div class=btn style="height:28px;padding:0 13px;background:#ffffff1a">not now</div><div class=btn style="height:28px;padding:0 13px;background:#f4f4f6;color:#0b0b0d">download</div></div></div>`), b = m.querySelectorAll('.btn')[1]; tick.offer = t => push(b, t, press.get) }
  { const m = add('ask', `<div class=a style="left:30px;right:30px;top:40px;bottom:14px"><div class=r style="gap:8px;font-size:13px;line-height:16px">${logo('claude', 14)}claude code wants to run a command</div><div style="margin-top:9px;font:400 11.5px/17px 'JetBrains Mono'">npm test</div><div class="a r" style="left:0;right:0;bottom:0;gap:8px;font-size:12.5px"><span class=dim>open chat</span><div class=g></div><div class=btn style="height:28px;padding:0 18px;background:#ffffff29">deny</div><div class=btn style="height:28px;padding:0 18px;background:#f4f4f6;color:#0b0b0d">allow</div></div></div>`), b = m.querySelectorAll('.btn')[1]; tick.ask = t => push(b, t, press.allow) }
  function push(b, t, a) { b.style.transform = `scale(${1 - .03 * soft((t - a + .07) / .07) * (1 - soft((t - a - .03) / .12))})`; b.style.filter = t > a - .2 ? 'brightness(1.05)' : '' }

  // ------------------------------------------------ open
  const pages = {}, tabs = ['notch', 'tray', 'widgets', 'gauge', 'bolt'], tab = (g, on) => `<div style="width:34px;height:24px;border-radius:12px;display:grid;place-items:center;${on ? 'background:#ffffff26' : 'color:#82828b'}">${ic(g, 15)}</div>`
  const page = (n, half, high) => { const w = half * 2, p = E(box, '', `top:0;width:${w}px;height:${high}px;transform-origin:50% 0`), top = E(p, '', 'inset:0'), body = E(p, '', `left:42px;top:46px;width:${w - 84}px;height:${high - 46}px`); pages[n] = { el: p, top, body, half }; return body }
  const top = (p, on, plugged) => { const key = on + plugged; if (p.was == key) return; p.was = key; const x = p.half + 105; p.top.innerHTML = `<div class="a r" style="left:42px;top:0;height:32px;gap:4px">${tabs.slice(0, 3).map((g, i) => tab(g, i == on)).join('')}</div><div class="a r" style="left:${p.half + 95}px;right:42px;top:0;height:32px;gap:4px;padding-left:10px">${tabs.slice(3).map((g, i) => tab(g, i + 3 == on)).join('')}<div class=g></div><span class="dim n" style="font-size:11px;font-weight:500">84%</span><svg width=31 height=11 viewBox="-5 0 31 11"><rect x=.5 y=.5 width=20 height=10 rx=2.600 fill=none stroke=#a1a1aa /><rect x=2 y=2 width=14.300 height=7 rx=1.500 fill="${plugged ? GREEN : '#f2f2f4'}"/></svg><span class=dim style="width:26px;display:grid;place-items:center">${fi('mic', 14)}</span><span class=dim style="width:24px;display:grid;place-items:center">${ic('gear', 15)}</span></div>` }
  { // the player, with words
    const b = page('home', 450, 204), big = cover(b); E(b, `<div style="font-size:16.5px;font-weight:600;letter-spacing:-.016em;line-height:20px">${SONG.title}</div><div class=dim style="font-size:13px;font-weight:400;line-height:16px;margin-top:2px">${SONG.artist}</div>`, 'left:142px;top:3px;width:260px')
    const bar = beats(E(b, '', 'left:417px;top:13.5px;width:25px;height:17px'), 5, 25, 17), pr = prog(b, 142, 57, 300)
    E(b, `<div class=a style="left:63px;top:0;width:174px;height:36px;display:flex;justify-content:space-between;align-items:center"><div style="width:34px;display:grid;place-items:center">${fi('prev', 21)}</div><div style="width:34px;display:grid;place-items:center">${fi('pause', 23)}</div><div style="width:34px;display:grid;place-items:center">${fi('prev', 21, 'currentColor', 'transform:scaleX(-1)')}</div></div><div class=a style="right:0;top:2px;width:32px;height:32px;border-radius:16px;background:#ffffff33;display:grid;place-items:center">${ic('lyrics', 15)}</div>`, 'left:142px;top:81px;width:300px;height:36px')
    const ro = E(b, '', 'left:468px;top:0;width:348px;height:132px;overflow:hidden;-webkit-mask:linear-gradient(#0000,#000 16%,#000 84%,#0000)'), w = roll(ro, 38, 20, 30, 1); [...ro.children].forEach(d => d.style.letterSpacing = '-.028em'); chunks(38).forEach((c, i) => { if (c.at > songAt(at(3)) + 1.5) ro.children[i].style.visibility = 'hidden' })  // not up long enough to need the lines after
    pages.home.tick = (t, s, fly) => { big(0, 0, 122, fly ? 0 : 1, '0 0 32px #ffffff1f'); bar(s); pr(s); w(s) } }
  { // tools
    const b = page('tools', 360, 196), y = 'top:0;height:122px'
    const card = E(b, '', `left:0;width:196px;${y}`, 'a card'), set = E(card, `<div class="a round" style="left:0;right:0;top:9.500px;height:38px;display:flex;justify-content:center;align-items:baseline;gap:4px"><span class=n style="font-size:38px;font-weight:600;line-height:38px"></span><span class=dim style="font:500 13px Inter">min</span></div><div class=a style="left:14px;top:53.500px"></div><div class="a btn" style="left:52px;top:83.500px;width:92px;height:27px;background:#f4f4f6;color:#0b0b0d;font-size:12px">start</div>`, 'inset:0')
    const run = E(card, `<div class=a style="left:12px;top:19px"></div><div class="a round n" style="left:12px;top:19px;width:84px;line-height:84px;text-align:center;font-size:18px;font-weight:600"></div><div class=a style="left:110px;top:36px"><div style="font-size:12.5px;font-weight:600;line-height:15px">timer</div><div class=btn style="height:25px;padding:0 12px;margin-top:9px;background:#ffffff21;font-size:11.5px">stop</div></div>`, 'inset:0')
    const fader = (x, g, v) => E(b, `<div class=a style="left:0;right:0;bottom:0;height:${v}%;background:#fff"></div><div class=a style="left:19px;bottom:13px">${ic(g, 18, '#000')}</div>`, `left:${x}px;width:56px;${y};border-radius:20px;overflow:hidden;background:#ffffff17`); fader(206, 'sound', 75); fader(272, 'sunny', 62)
    E(b, [['coffee', 'awake'], ['moon', 'dark', 1], ['eye', 'tidy desk'], ['padlock', 'lock'], ['text', 'grab text'], ['camera', 'snip'], ['drop', 'colour'], ['keyboard', 'clean keys']].map(([g, n, on]) => `<div style="height:57px;border-radius:16px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:5px;font-size:10.5px;line-height:13px;letter-spacing:-.02em;white-space:nowrap;${on ? 'background:#f4f4f6;color:#0b0b0d' : 'background:#ffffff12'}">${ic(g, 18)}${n}</div>`).join(''), `left:338px;width:298px;${y};display:grid;grid-template-columns:repeat(4,1fr);gap:8px`)
    pages.tools.tick = t => {
      const k = smooth((t - events.dial[0]) / (events.dial[1] - events.dial[0])), now = mix(15, 25, k), on = soft((t - press.start) / .16); show(set, on < 1, 1 - on); show(run, on > 0, on)
      set.children[0].firstChild.textContent = Math.round(now); set.children[1].innerHTML = drum(now); push(set.children[2], t, press.start)
      const left = 1500 - Math.max(0, t - press.start); run.children[0].innerHTML = `<svg width=84 height=84 fill=none stroke-width=6 stroke-linecap=round><circle cx=42 cy=42 r=42 stroke="#ffffff1f"/><path d="${arc(42, 42, 42, -90, 359.9 * left / 1500)}" stroke=#f4f4f6 /></svg>`; run.children[1].textContent = clock(left) } }
  { // system, and at a glance after it
    const b = page('system', 360, 196), sys = E(b, '', 'inset:0'), gl = E(b, '', 'left:0;top:0;width:636px;height:122px')
    const gauges = [['cpu', .23, '23%', '#5aa9ff'], ['gpu', .13, '13%', '#b69cff'], ['memory', .61, '61%', '#63d68a'], ['heat', .32, '49°', '#6fe3d0']].map(([n, v, s, c], i) => { const g = E(sys, `<div class=a style="inset:34px 0 0 0;opacity:.35"></div><div class=a style="left:50%;margin-left:-28px;top:7.500px;width:56px;height:56px"></div><div class="a n" style="left:0;right:0;top:7.500px;line-height:56px;text-align:center;font-size:14px;font-weight:600">${s}</div><div class="a dim" style="left:0;right:0;top:67.500px;line-height:13px;text-align:center;font-size:10.5px">${n}</div>`, `left:${i * 161}px;top:0;width:153px;height:90px;border-radius:12px;background:#ffffff0b;overflow:hidden`); return { g, v, c, i } })
    E(sys, [['3d 4h', 'up for'], ['3 KB/s', 'down'], ['1 KB/s', 'up'], ['212.4 GB', 'disk free'], ['84%', 'charging']].map(([v, n]) => `<div class=g style="text-align:center"><div class=n style="font-size:11.5px;font-weight:600;line-height:14px">${v}</div><div class=faint style="font-size:9.5px;font-weight:400;line-height:12px;margin-top:1px">${n}</div></div>`).join(''), 'left:0;top:99px;width:636px', 'a r')
    const hour = ([h, g, d]) => `<div class=g style="text-align:center;font-size:10.5px;line-height:13px"><div class=faint>${h}</div><div style="height:12px;margin:4px 0;display:grid;place-items:center">${ic(g, 15, '#fff', 1.8)}</div>${d}°</div>`
    E(gl, `<div class=r style="gap:10px;height:32px"><div style="width:30px">${ic('cloudsun', 29, '#fff', 1.7)}</div><div style="font-size:26px;font-weight:600;letter-spacing:-.02em">4°</div><div style="line-height:15px"><div>rain at 22:00</div><div class=dim style="font-size:11.5px;font-weight:400">6° to -1°</div></div></div><div class=r style="margin-top:9px">${[['20', 'cloud', 4], ['21', 'cloud', 5], ['22', 'rain', 5], ['23', 'rain', 4], ['00', 'rain', 3]].map(hour).join('')}</div>`, 'left:0;top:0;width:313px;height:122px;padding:15px 14px', 'a card')
    const rg = (n, name) => `<div style="text-align:center"><div style="position:relative;width:46px;height:46px;margin:0 6px"><svg width=46 height=46 fill=none stroke-width=4 stroke-linecap=round><circle cx=23 cy=23 r=23 stroke="#ffffff33"/><path d="${arc(23, 23, 23, -90, 3.6 * n)}" stroke="${GREEN}"/></svg><div class="a n" style="inset:0;line-height:46px;font-size:13.8px;font-weight:600">${n}</div></div><div style="font-size:10.5px;font-weight:400;color:#ffffffbf;margin-top:5px;line-height:13px">${name}</div></div>`
    E(gl, rg(84, 'mac') + rg(62, 'headphones'), 'left:323px;top:0;width:313px;height:122px;justify-content:center;align-items:center;gap:12px', 'a card r')
    pages.system.tick = t => {
      const k = mix(.75, 1, smooth((t - at(9) + .1) / .8)); gauges.forEach(({ g, v, c, i }) => { const s = v * k; g.children[1].innerHTML = `<svg width=56 height=56 fill=none stroke-width=5 stroke-linecap=round><defs><linearGradient id=gg${i} x1=0 y1=1 x2=1 y2=0><stop stop-color="${c}" stop-opacity=.5 /><stop offset=1 stop-color="${c}"/></linearGradient></defs><path d="${arc(28, 28, 28, 135, 270)}" stroke="#ffffff17"/><path d="${arc(28, 28, 28, 135, 270 * s)}" stroke="url(#gg${i})" style="filter:drop-shadow(0 0 4px ${c}99)"/></svg>`
        if (i < 2) { const P = [...Array(48)].map((_, j) => `${153 * j / 47} ${56 * (1 - .92 * Math.min(1, v * (.3 + .5 * noise(j, i + 3)))) - 1}`); g.children[0].innerHTML = `<svg width=153 height=56 fill=none><defs><linearGradient id=sp${i} x2=0 y2=1><stop stop-color="${c}" stop-opacity=.45 /><stop offset=1 stop-color="${c}" stop-opacity=0 /></linearGradient></defs><path d="M0 56L${P.join('L')}L153 56Z" fill="url(#sp${i})"/><path d="M${P.join('L')}" stroke="${c}" stroke-width=1.300 /></svg>` } })
      // Motion.page. at a glance is to the left, so it comes from there
      const q = bez((t - TURNPAGE) / .34); [[sys, 1 - q, 46 * q], [gl, q, -46 * (1 - q)]].forEach(([e, o, x]) => { show(e, o > .003, o); const m = 1 - o; e.style.transform = `translateX(${x}px) scale(${1 - .02 * m})`; e.style.transformOrigin = '50% 0'; e.style.filter = m > .01 ? `blur(${3 * m}px)` : '' }) } }
  const bez = x => { x = cl(x); let a = 0, b = 1; for (let i = 0; i < 24; i++) { const m = (a + b) / 2, X = 3 * m * (1 - m) ** 2 * .5 + 3 * m * m * (1 - m) * .2 + m ** 3; X < x ? a = m : b = m } return 3 * a * a * (1 - a) + a ** 3 }
  const fly = cover(box)

  show2 = (t, song) => {
    const { at: a, v } = glide2(t), w = a[0] + a[1], h = a[2], p = a[5] / 100, far = (s, m) => { const d = Math.abs(s) * .034; return d < .6 ? 0 : Math.min(m, d) }, gx = far((v[0] + v[1]) / 2, 30), gy = far(v[2], 24)
    let trail = ''; if (gx || gy) for (let i = 1; i < 7; i++) { const f = i / 6; trail += `<path d="${shape(-a[0] - gx * f / 2, w + gx * f, h + gy * f * .5, a[3], a[4])}" opacity=.26 />` }
    back.innerHTML = `<svg width=1 height=1 style="overflow:visible">${trail}<path d="${shape(-a[0], w, h, a[3], a[4])}"/></svg>`
    box.style.left = -a[0] + 'px'; box.style.width = w + 'px'; box.style.height = h + 'px'; box.style.clipPath = `path("${shape(0, w, h, a[3], a[4])}")`
    const pg = cl((p - .12) / .4), small = 1 - cl((p - .08) / .4), sm = Math.max(Math.min(gx, gy) * .22, Math.max(gx, gy) * .22 / 6)
    const kinds = PLAN.filter(q => q.kind != null), i = kinds.findLastIndex(q => t >= q.t), cur = kinds[i], prev = kinds[i - 1], since = t - cur.t, seen = PLAN.filter(q => q.page && t >= q.t).pop()
    const flies = seen && seen.page == 'home' && p > .001 && p < .999 && (cur.kind == 'music' || cur.kind == 'lyrics')
    for (const n in live) { const on = n == cur.kind, was = prev && n == prev.kind && !on, q = on ? prev ? out3(since / .2) : 1 : was ? 1 - out3(since / .1) : 0, o = q * small; show(live[n], o > .003, o); if (o > .003) { const b = (1 - q) * 6 + (1 - small) * 5 + sm; live[n].style.filter = b > .05 ? `blur(${b}px)` : ''; live[n].style.transform = `scale(${.95 + .05 * q})`; tick[n] && tick[n](t, song, flies) } }
    for (const n in pages) { const P = pages[n], on = pg > .003 && seen && seen.page == n; show(P.el, on, pg); if (!on) continue; top(P, n == 'home' ? 0 : n == 'tools' ? 4 : t >= TURNPAGE + .05 ? 2 : 3, t > at(3, 2)); P.el.style.left = w / 2 - P.half + 'px'; P.el.style.transform = p < .999 ? `scale(${Math.min(1, w / P.half / 2)})` : ''; const b = (1 - pg) * 5 + sm; P.el.style.filter = b > .05 ? `blur(${b}px)` : ''; P.tick(t, song, flies) }
    fly((a[4] + 12) * (1 - p) + 42 * p, 5.5 * (1 - p) + 46 * p, 21 + 101 * p, flies ? 1 : 0, `0 0 32px rgba(255,255,255,${.12 * p})`)
    return a
  }
}
// Glide.swift, stepped from the first frame to t
function glide2(t) {
  let x = [...PLAN[0].to], v = x.map(() => 0), l = [...x], lv = x.map(() => 0); const f = (x, s, g, w, dt, e) => { const d = x - g, k = s + w * d; return [g + (d + k * dt) * e, (s - w * k * dt) * e] }
  PLAN.forEach((m, i) => { if (!i || t <= m.t) return; const end = Math.min(t, PLAN[i + 1] ? PLAN[i + 1].t : t), long = Math.min(end - m.t, 2), n = Math.max(1, Math.ceil(long * 480)), dt = long / n, e = Math.exp(-m.pace * dt); for (let j = 0; j < n; j++) for (let q = 0; q < 6; q++) { [l[q], lv[q]] = f(l[q], lv[q], m.to[q], m.pace, dt, e); [x[q], v[q]] = f(x[q], v[q], l[q], m.pace, dt, e) } if (end < t || x.every((a, q) => Math.abs(a - m.to[q]) < .06 && Math.abs(v[q]) < 1.5)) if (x.every((a, q) => Math.abs(a - m.to[q]) < .06)) { x = [...m.to]; l = [...m.to]; v = x.map(() => 0); lv = x.map(() => 0) } })
  return { at: x, v }
}

// ------------------------------------------------------------------ the camera: how many pixels to a point, what's in the middle, where the screen's top edge is
const EDGE = 330, CAM = [ // from, how long to get there, scale, middle, drift a second
  [-1, .1, 3.3, 758, .018], [at(1) - .1, .52, 1.13, 756, .006], [at(2) - .12, .95, 2.42, 981, .010], [at(3) - .1, .6, 3.4, 756, .012], [at(3, 2) - .06, .4, 2.62, 751, .012],
  [at(4) - .08, .55, 1.42, 756, .010], [at(5) - .08, .55, 3.1, 768, .014], [at(6) - .06, .5, 2.5, 756, .012], [at(7) - .06, .5, 2.95, 775, .014], [at(8) - .06, .5, 2.1, 756, .012], [at(9) - .08, .55, 1.42, 756, .008], [at(10) - .08, .5, 1.7, 880, 0], [at(10, .3), 1.95, .548, 756, -.006], [at(12) - 1e-3, .001, 3.3, 758, .018]]
function camera(t) {
  let s = CAM[0][2], x = CAM[0][3], top = EDGE
  CAM.forEach(([a, d, S, X, drift], i) => { if (t < a) return; const k = smooth((t - a) / d), n = CAM[i + 1], u = Math.min(t, n ? n[0] + n[1] : t) - a; s = s * (S * (1 + drift * Math.max(0, u)) / s) ** k; x = mix(x, X, k); if (i == 12) top = mix(EDGE, 640, k); if (i == 13) top = EDGE })
  return [s, x, top]
}
// ------------------------------------------------------------------ the words
const SAY = [[-1, 'the notch does|something now'], [at(1), 'point at it|and it opens'], [at(2), 'lyrics, timed|word by word'], [at(3), 'volume'], [at(3, 2), 'charging'], [at(4), 'set a timer'], [at(5), 'watch it count'], [at(6), 'copy a link,|download it'], [at(7), 'see how far|it’s got'], [at(8), 'an agent asks,|you decide'], [at(9), 'how your mac|is doing'], [at(9, 2), 'weather and|batteries'], [at(10), ''], [at(11), 'it’s there while|you work'], [at(12) + .04, '']]
let said = -1
function words(t) {
  const i = SAY.findLastIndex(s => t >= s[0] - .04), el = $('say'), [a, s] = SAY[i]; if (i != said) { said = i; el.innerHTML = s.split('|').map(l => `<div><span>${l}</span></div>`).join('') }
  ;[...el.querySelectorAll('span')].forEach((e, j) => { const k = i ? out3((t - a + .04 - j * .04) / .32) : 1; e.style.transform = `translateY(${100 * (1 - k)}%)` })
  el.style.top = i == 13 ? '262px' : '1000px'; $('fall').style.opacity = 1 - smooth((t - at(10)) / .9) * (t < at(12))
}
// the pointer goes to what it presses, in the desktop's points
const HAND = [ // from, to, where, seen
  [-1, 0, [900, 250], 0], [at(0, 2.2), at(1) - .02, [790, 22], 1], [at(1, .6), at(1, 2.4), [846, 238], 1], [at(2), at(2, 1), [846, 238], 0],
  [at(3, 2.4), at(4) - .08, [628, 24], 1], [events.dial[0], events.dial[1], [460, 112], 1], [at(4, 1.9), at(4, 2.6), [502, 145], 1], [at(4, 3.2), at(5), [560, 250], 1], [at(5), at(5, .6), [560, 250], 0],
  [at(6, .6), at(6, 2.4), [885, 99], 1], [at(7), at(7, .7), [885, 160], 0], [at(8, .6), at(8, 2.4), [930, 137], 1], [at(9), at(9, .8), [900, 230], 0]]
function hand(t) { let p = HAND[0][2], o = 0; HAND.forEach(([a, b, to, on]) => { if (t < a) return; const k = smooth((t - a) / (b - a)), d = [to[0] - p[0], to[1] - p[1]], q = .1 * Math.sin(Math.PI * k); p = [p[0] + d[0] * k - d[1] * q, p[1] + d[1] * k + d[0] * q]; o = mix(o, on, cl((t - a) / .15)) }); const down = Math.max(...Object.values(press).map(a => soft((t - a + .08) / .08) * (1 - soft((t - a) / .14))), t > events.dial[0] - .05 && t < events.dial[1] ? 1 : 0); pointer(p[0], p[1], o, down) }

let body2
const WALL = window.WALLS || [[-1, 'fluted', 'Finder', 0], [at(10), 'fluted', 'TextEdit', 1], [at(12), 'fluted', 'Finder', 0]]
async function wall2(t) { const [, n, app, win] = WALL.filter(w => t >= w[0]).pop(), key = n + win; if (key == body2) return; body2 = key; $('wall').src = `${R}wallpaper/${n}.jpg`; desktop(app, win); await $('wall').decode() }
window.seek = async t => {
  const song = songAt(t), [s, x, top] = camera(t), m = `matrix(${s},0,0,${s},${540 - x * s},${top})`; await wall2(t); $('mac').style.transform = m; $('body').style.transform = m; show($('body'), 1)
  // up close the picture is exposed for the wallpaper, so the black has something to stand against. as you'd see it from a chair by the time it's all in view
  for (const f of $('lift').children) f.setAttribute('exponent', (1 / (1 + .24 * (s - .548))).toFixed(4)), f.setAttribute('amplitude', (1 + .07 * (s - .548)).toFixed(4))
  // the windows come up the way macos opens them
  if (t > at(10) && t < at(12)) [...document.querySelectorAll('.dwin')].forEach((d, i) => { const k = out3((t - at(10) + .03 - i * .1) / .26); d.style.opacity = k; d.style.transform = `scale(${.94 + .06 * k})` })
  // no hairline where the notch meets the frame
  const sh = show2(t, song); $('seam').style.cssText = `left:${540 + (756 - sh[0] - x) * s}px;width:${(sh[0] + sh[1]) * s}px;top:${top - 3}px`; words(t); hand(t)
  const u = t - at(12), e = $('end'); show(e, u >= 0); if (u >= 0) [...e.children].forEach((d, i) => { const k = out3((u + .04 - i * .06) / .4); d.firstChild.style.transform = `translateY(${102 * (1 - k)}%)` })
}
window.ready2 = window.ready.then(async () => {
  await Promise.all(['600 38px Rounded', '600 104px "Inter Display"', '400 12px "JetBrains Mono"'].map(f => document.fonts.load(f)))
  build(); const n = 'silver', c = (window.FRONT || {})[n], im = $('body'); im.src = `../film/build/plate/front/${n}.jpg`; await im.decode(); const w = 1512 / (c[1][0] - c[0][0]), h = 982 / (c[3][1] - c[0][1]); im.style.cssText += `;width:${w}px;height:${h}px;left:${-c[0][0] * w}px;top:${-c[0][1] * h}px;transform-origin:${c[0][0] * w}px ${c[0][1] * h}px`
  const line = (h, x) => `<div style="overflow:hidden;${x}"><div>${h}</div></div>`
  $('end').innerHTML = line('potassium', `font:600 176px/190px 'Inter Display';letter-spacing:-.045em;margin-left:-8px`) + line('a live notch for your mac', `font:500 58px/72px 'Inter Display';letter-spacing:-.02em;margin-top:14px`) + line('github.com/vqol/potassium', `font:500 50px/64px 'Inter Display';letter-spacing:-.014em;margin-top:56px`) + line('open source. macos 26, apple silicon', `font:500 34px/48px 'Inter Display';color:#b4b4bc;margin-top:6px`)
})

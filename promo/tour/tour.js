// a day with potassium. one mac, one camera, 08:20 to 23:08. film.js draws the app, this says what happens and when.
// everything hangs off the song: 140 beats a minute, a bar is 1.7143s, and each part of the day starts on a bar line.
const BAR = 60 / 140 * 4, at = b => b * BAR, D = { work: at(4), lunch: at(8), noon: at(12), eve: at(16), night: at(20), end: at(24), stop: at(26.5) }
const SKIP = at(8), song = t => t < D.eve ? t : t + SKIP                            // eight bars of the song are left out at the evening
const hm = (h, m) => h * 60 + m
// the clock, in minutes. every time on screen is read off this
const HOURS = [[0, hm(8, 20)], [D.work, hm(11, 6), .62, .5], [18.95, hm(13, 25), .1, .72], [D.lunch, hm(13, 10), .62, .5], [D.noon, hm(15, 20), .12, .85], [D.eve, hm(20, 15), .62, .62], [D.night, hm(23, 8), .62, .5]].sort((a, b) => a[0] - b[0])
const now = t => { let m = HOURS[0][1]; for (const [a, to, before, after] of HOURS.slice(1)) m = mix(m, to, smooth((t - a + before) / (before + after))); return m }
const hhmm = m => { m = Math.floor(m + 1e-6); return String(Math.floor(m / 60)).padStart(2, '0') + ':' + String(m % 60).padStart(2, '0') }

const X = {
  option: .22, space: .5, open1: .62, sky: 2.36, shut1: 6.02,
  open2: at(4) + .72, find: at(4) + 1.32, sum: at(6), shut2: 13.1,
  open3: at(8) + .62, ask: at(8) + .92, set: 16.02, done: 19.67, over: 20.5,
  point: 22.36, leave: 26.5,
  open5: 28.45, chat: 29.0, send: 30.72, shut5: 33.55,
  words: 36.0
}
T.go1 = -1e9; T.words = X.words; T.send = X.send
const Q = { find: typing('letter', X.find, .1), sum: typing('180 usd to gbp', X.sum + .12, .1), ask: typing('15 min pasta', X.ask, .088), chat: typing('why is the sky dark at night?', X.chat, .05) }
window.events = { stop: D.stop, eve: D.eve, night: D.night, end: D.end, skip: SKIP, keys: [...Q.find, ...Q.sum, ...Q.ask, ...Q.chat].map(k => k.t), option: [X.option, X.open2 - .4, X.open3 - .4, X.open5 - .4], space: [X.space, X.open2 - .12, X.open3 - .12, X.open5 - .12], enter: [X.sky, X.set, X.send], esc: [X.shut1, X.shut2, X.shut5], open: [X.open1, X.open2, X.open3, X.open5], notch: [X.set + .05, X.done, X.point], shut: [X.leave], click: X.words, moves: [[.9, 1.9], [5.95, 1.2], [7.15, 1.4], [13.0, 1.1], [13.95, 1.2], [16.0, 1.1], [20.0, .9], [21.1, 1.2], [26.5, 1.1], [28.0, 1.3], [33.4, 1.1], [34.7, 1.2], [38.9, 2.2]], rain: [0, D.work, 13.2] }

// ------------------------------------------------------------------ the launcher's pages, at their own times
const card = (line, range, temp) => WEATHER(1).replace('rain until 20:00', line).replace('-1° to 6°', range).replace('</span>4°', `</span>${temp}°`)
let P = {}, lockClock
function pages() {
  const p = $('in'); p.innerHTML = ''; const page = () => E(p, '', 'inset:0'), field = (el, x) => E(el, '', `left:${x}px;top:12px;width:650px`)
  const root = (runs, start, home, stages) => {      // runs: things typed one after another, each over the last
    const el = page(); E(el, eyes); const body = E(E(el, '', '', 'a mask'), '', 'left:0;right:0;top:64px'), ft = E(el, '', 'inset:0'), ph = E(el, 'search for apps and commands…', 'left:50px;top:12px', 'a q ph'), f = runs.map((k, i) => field(el, 50)), go = runs.map((k, i) => ink(f[i], k, 18, K18, start)); let was = ''
    return { el, go: t => { let i = 0; while (i + 1 < runs.length && t >= runs[i + 1][0].t) i++; f.forEach((e, j) => show(e, i == j)); const n = go[i](t); show(ph, n == 0); const key = i + '.' + n, s = n == 0 ? home : stages[i](n, runs[i].slice(0, n).map(k => k.c).join('')); if (key != was) { body.innerHTML = s[0]; ft.innerHTML = s[1]; was = key } } }
  }
  const homeFoot = foot('cloud', 'weather', 'open', 1), home = (...w) => [card(...w) + lab('suggestions') + SUGGEST.join(''), homeFoot], web = (n, s) => [USE(s.trim(), 1), foot('globe', 'search the web', 'open command', 1)]
  P.one = root([[]], X.open1, home('rain until 12:00', '2° to 7°', 4), [])
  const file = (n, w, on) => row('doc', n, w, on, 'rtf')
  const half = (a, b) => `<div style="flex:1;text-align:center"><div style="font-size:24px;font-weight:600;letter-spacing:-.022em;line-height:29px">${a}</div><div style="display:inline-block;margin-top:10px;font-size:11.500px;line-height:20px;height:20px;padding:0 8px;border-radius:6px;background:#ffffff14;color:#a1a1aa">${b}</div></div>`
  P.two = root([Q.find, Q.sum], X.open2, home('rain until 12:00', '2° to 7°', 6), [
    (n, s) => n < 3 ? web(n, s) : [lab('files', 1) + file('Letter.rtf', '~/Documents', 1) + file('Letter, first go.rtf', '~/Documents/Drafts') + USE(s), foot('doc', 'Letter.rtf', 'open', 1)],
    (n, s) => n < 14 ? web(n, s) : [lab('calculator', 1) + `<div class="r on" style="margin:0 8px;height:92px;border-radius:10px">${half('US$180.00', 'usd')}<div style="width:40px;display:grid;place-items:center" class=faint>${ic('arrow', 18)}</div>${half('£134.71', 'currency')}</div>` + USE(s), foot('spark', '£134.71', 'copy answer', 1)]])
  P.three = root([Q.ask], X.open3, home('some cloud', '2° to 7°', 7), [(n, s) => n < 6 ? web(n, s) : [lab('do it', 1) + row('timer', 'start a 15 minute timer', (n > 7 ? s.slice(7) + '&ensp;·&ensp;' : '') + 'ends at 13:25', 1) + USE(s.trim()), foot('timer', 'start a 15 minute timer', 'start timer', 1)]])

  // the weather page
  const we = page(); E(we, backb); E(we, 'weather', 'left:62px;top:12px', 'a q ph'); const wgo = ink(field(we, 62), [], 18, K18, X.sky)
  E(we, `<div style="font-size:13px;font-weight:600;opacity:.85;line-height:16px">london</div><div style="font-size:72px;font-weight:500;letter-spacing:-4px;line-height:86px;margin:2px 0;font-family:'Inter Display'">4°</div><div class=r style="gap:8px;font-size:14px;font-weight:600;line-height:17px;letter-spacing:-.014em">rain until 12:00<span style="opacity:.7">2° to 7°</span></div>`, 'left:26px;top:93px;text-shadow:0 1px 7px #00000073')
  E(we, [['09', 'rain', 4, 80], ['10', 'rain', 5, 80], ['11', 'rain', 6, 60], ['12', 'cloud', 6, 20], ['13', 'cloudsun', 7, 10], ['14', 'sun', 7], ['15', 'sun', 7], ['16', 'sun', 6], ['17', 'cloudsun', 4], ['18', 'cloudsun', 4]].map(([h, g, d, p]) => `<div class=g style="text-align:center;font-size:11px;line-height:13px"><div class=dim>${h}</div><div style="height:18px;margin:8px 0;display:grid;place-items:center">${ic(g, 22, '#f2f2f4', 1.5)}</div><div style="font-size:14px;font-weight:600;line-height:17px">${d}°</div><div style="margin-top:8px;height:13px;color:#5aa9ff">${p ? p + '%' : ''}</div></div>`).join(''), 'left:16px;width:718px;top:258px;height:118px;padding:16px;border-radius:16px;background:#ffffff0b;align-items:flex-start', 'a r')
  E(we, foot('cloud', 'weather', 'choose where it shows', 0), 'inset:0'); P.sky = { el: we, go: wgo }

  // ask ai
  const ch = page(), q = Q.chat.map(k => k.c).join(''); E(ch, backb); const head = E(ch, '', 'left:58px;top:15px;line-height:16px')
  const pick = s => `<div class="r dim" style="gap:4px;font-size:12px">${s}${ic('chevron', 10)}</div>`, title = s => `<div class=r style="gap:5px;font-weight:600">${s}<span class=dim>${ic('chevron', 11)}</span></div><div class=r style="gap:10px;margin-top:2px">${pick('claude code')}${pick('its default')}${pick('effort')}</div>`
  const empty = E(ch, `<div style="opacity:.9;width:34px;margin:0 auto">${logo('claude', 34)}</div><div style="font-size:16px;font-weight:600;margin-top:14px;letter-spacing:-.014em">what are we working on?</div><div class=faint style="font-size:12.500px;font-weight:400;margin-top:14px">keep talking as long as you like. every chat is saved, so you can come back to it.</div>`, 'left:0;right:0;top:172px;text-align:center')
  const turn = E(ch, `<div style="width:fit-content;margin-left:auto;padding:9px 14px;border-radius:17px;background:#ffffff1a;font-size:13.500px;font-weight:400;line-height:17px">${q}</div><div class=r style="gap:7px;margin-top:16px">${logo('claude', 13)}<b style="font-size:12px;font-weight:600">claude code</b><span class=faint style="font-size:11px;font-weight:400">20:15</span></div>`, 'left:20px;right:20px;top:76px')
  const bones = E(turn, [.86, .94, .52].map(w => `<div style="width:${w * 100}%;height:11px;border-radius:5.500px;margin-bottom:11px;background:#ffffff14"></div>`).join(''), 'margin-top:14px', ''), ans = E(turn, '', 'margin-top:10px;font-size:13.500px;font-weight:400;line-height:20.500px;letter-spacing:-.006em', '')
  const A = [['', 'there are stars in every direction, but most of their light never reaches your eyes:'], ['1.', '**the universe has an age.** light from the farthest stars hasn’t had time to get here.'], ['2.', '**space is stretching.** the oldest light has been pulled out so far that eyes can’t see it.'], ['3.', '**what’s left is faint.** a few thousand near stars, and a lot of dark between them.']], letters = []
  A.forEach(([m, s], i) => { const d = E(ans, m ? `<span class="dim n" style="width:13px;text-align:right;flex:none">${m}</span>` : '', `margin-bottom:${i ? 8 : 10}px;gap:8px;display:flex`, ''), w = document.createElement('span'); d.append(w); s.split('**').forEach((part, j) => { for (const c of part) { const x = document.createElement('span'); x.textContent = c; if (j % 2) x.style.fontWeight = 600; w.append(x); letters.push([x, d]) } }) })
  const circ = (h, x) => `<div class="a pill" style="${x};width:36px;display:grid;place-items:center">${h}</div>`
  const comp = E(ch, circ(ic('plus', 16), 'left:0;top:0') + circ('<span style="font-size:15px">⌘</span>', 'right:0;top:0') + '<div class="a pill" style="left:44px;right:44px;top:0"></div>', 'left:8px;right:8px;bottom:8px;height:36px'), cph = E(comp, '', 'left:59px;top:0;line-height:36px;font-size:13.500px;font-weight:400', 'a faint'), cf = E(comp, '', 'left:59px;top:3px'), cgo = ink(cf, Q.chat, 13.5, -.05, X.open5); cf.style.cssText += ';height:30px;line-height:30px;font-size:13.500px;letter-spacing:-.05px'; cf.querySelector('.car').style.cssText += ';top:7px;height:16.500px'
  const send = E(comp, ic('arrow', 14, 'currentColor', 2, 'transform:rotate(-90deg)'), 'right:49px;top:5px;width:26px;height:26px;border-radius:13px;display:grid;place-items:center'), stop = E(comp, `<b style="font-weight:600">stop</b>${caps(['esc'], 18)}`, 'right:51px;top:0;height:36px;gap:8px', 'a r'); let told = null
  P.chat = { el: ch, go: t => {
    const sent = t >= X.send, say = t - X.send - .4, busy = sent && say * 195 < letters.length + 17; if (told !== sent) { told = sent; head.innerHTML = title(sent ? q : 'new chat') }
    cph.textContent = !sent ? 'message claude code…' : busy ? 'say something else, it goes next…' : 'message claude code…'
    const n = sent ? 0 : cgo(t); show(cf, !sent); show(empty, !sent); show(turn, sent); show(cph, sent || n == 0); show(send, !busy); show(stop, busy); send.style.background = n ? '#fff' : '#ffffff14'; send.style.color = n ? '#000' : '#82828b'
    show(bones, say < 0, .65 + .35 * Math.sin(t * 5)); show(ans, say >= 0)
    if (say >= 0) { const upto = Math.floor(say * 195 + 3 * Math.sin(say * 9)); letters.forEach(([x, d], i) => { x.style.opacity = i >= upto ? 0 : cl((upto - i) / 17); if (i == 0 || letters[i - 1][1] != d) d.style.visibility = i < upto ? '' : 'hidden' }) }
  } }
}
const at_ = (a, b, t) => t >= a && t < b
function launch(t) { // which page is up, and since when
  const now = [[X.open1, X.sky, 'one'], [X.sky, X.shut1, 'sky'], [X.open2, X.shut2, 'two'], [X.open3, X.set + .02, 'three'], [X.open5, X.shut5, 'chat']].find(([a, b]) => at_(a, b + .1, t) && !(a == X.open1 && t >= X.sky)), la = $('la')
  if (!now) { show(la, 0); return null } const [a, b, n] = now; show(la, 1, (n == 'sky' ? 1 : .4 + .6 * cl((t - a) / .09)) * (1 - cl((t - b) / .1))); for (const k in P) show(P[k].el, k == n); show($('sky'), n == 'sky'); P[n].go(t); return n
}

// ------------------------------------------------------------------ the room, and what's on the screen, dissolving from one hour to the next
const DAYS = [['morning', 'silver', 'Finder', 0], ['work', 'glacier', 'TextEdit', 1], ['lunch', 'moss', 'Finder', 0], ['afternoon', 'ember', 'Music', 0], ['evening', 'lilac', 'Finder', 0], ['night', 'halo', '', 0]]
const NOON = [...Array(14)].map((_, i) => 'noon-' + i), DUSK = [...Array(8)].map((_, i) => 'dusk-' + i), ALL = [...DAYS.map(d => d[0]), ...NOON, ...DUSK]
// [from, to, length, the stills to go through]
const TURNS = [[D.work, .95, ['morning', 'work']], [D.lunch, 1.05, ['work', 'lunch']], [D.noon + .12, 1.35, ['lunch', ...NOON, 'afternoon']], [D.eve + .05, 1.25, ['afternoon', ...DUSK, 'evening']], [D.night, 1.05, ['evening', 'night']]]
function blend(list, u) { const x = u * (list.length - 1), i = Math.min(list.length - 2, Math.floor(x)); return [list[i], list[i + 1], x - i] }
function room(t) { for (const [m, len, list] of TURNS) { if (t < m - len / 2) return [list[0], list[0], 0]; if (t < m + len / 2) { const u = (t - m) / len + .5; return blend(list, list.length > 2 ? soft(u) : smooth(u)) } } return ['night', 'night', 0] }
function face(t) { for (let i = 0; i < 5; i++) { const m = TURNS[i][0], len = .8; if (t < m - len / 2) return [i, i, 0]; if (t < m + len / 2) return [i, i + 1, smooth((t - m) / len + .5)] } return [5, 5, 0] }
const im = {}, dk = []
async function build() {
  for (const n of ALL) { const c = (window.ROOMS || {})[n]; if (!c) continue; const i = new Image(), w = 1512 / (c.c[1][0] - c.c[0][0]), h = 982 / (c.c[3][1] - c.c[0][1]); i.src = `build/room/${n}${c.x}.jpg`; i.style.cssText = `width:${w}px;height:${h}px;visibility:hidden`; i.at = [-c.c[0][0] * w, -c.c[0][1] * h]; $('rooms').append(i); im[n] = i }
  for (const [n, w, app, win] of DAYS) { desktop(app, win); const d = E($('desks'), `<img class=wall src="${R}wallpaper/${w}.jpg">`, 'visibility:hidden', 'desk'), k = document.createElement('div'); k.className = 'a'; k.style.inset = 0; if (n != 'night') k.innerHTML = $('desk').innerHTML.replace(/(<[^>]*? id="?)([\w-]+)/g, (m, a, i) => i == 'bar' || i == 'dock' ? m : a + i + n).replace(/url\((&quot;|"|')?#([\w-]+)(&quot;|"|')?\)/g, `url(#$2${n})`); d.append(k); d.clock = [...k.querySelectorAll('#bar .n')].pop(); dk.push(d) }
  $('desk').innerHTML = ''; await Promise.all([...document.images].map(i => i.decode().catch(() => 0)))
}
function scene(t) {
  const [a, b, k] = room(t); for (const n in im) { const on = n == a || n == b && k > 0; im[n].style.visibility = on ? 'visible' : 'hidden'; im[n].style.zIndex = n == b && a != b ? 2 : 1; im[n].style.opacity = n == b && a != b ? k : 1 }
  const [p, q, j] = face(t); dk.forEach((d, i) => { const on = i == p || i == q && j > 0; d.style.visibility = on ? 'visible' : 'hidden'; d.style.zIndex = i == q && p != q ? 2 : 1; d.style.opacity = i == q && p != q ? j : 1; if (on && d.clock) d.clock.innerHTML = 'Thu 8 Jan&ensp;' + hhmm(now(t)) }); return j > .5 ? q : p
}

// ------------------------------------------------------------------ the camera. [pixels to a point, the point across, the point down, and where they sit]
const WHOLE = [.5625, 756, 783, 1270, 540], LA = [1.42, 756, 464, 1270, 540], PILL = [2.0, 756, 0, 1270, 330], OPEN = [1.18, 756, 0, 1270, 330], LOCK = [1.12, 785, 497, 1270, 540]
const MOVES = [[.9, 1.9, LA], [5.95, 1.2, WHOLE], [7.1, 1.4, LA], [13.0, 1.15, WHOLE], [13.95, 1.2, LA], [16.0, 1.15, PILL], [20.0, .95, WHOLE], [21.1, 1.25, OPEN], [26.5, 1.15, WHOLE], [28.0, 1.3, LA], [33.4, 1.15, WHOLE], [34.65, 1.25, LOCK], [38.9, 2.2, WHOLE]]
function look(t) {
  let v = WHOLE, last = 0; const go = (a, b, k) => [a[0] * (b[0] / a[0]) ** k, ...[1, 2, 3, 4].map(i => mix(a[i], b[i], k))]; const drift = d => 1 + .0032 * Math.max(0, d) * cl(d / .8)
  // each move sets off from wherever the drift had got to
  for (const [a, len, to] of MOVES) if (t > a) { v = [v[0] * drift(a - last), ...v.slice(1)]; v = go(v, to, smooth((t - a) / len)); last = a + len }
  // never quite still
  const s = v[0] * drift(t - last), x = v[3] - v[1] * s, y = v[4] - v[2] * s, near = cl((Math.log(v[0]) - Math.log(.5625)) / (Math.log(1.1) - Math.log(.5625)))
  $('mac').style.transform = `matrix(${s},0,0,${s},${x},${y})`; for (const n in im) if (im[n].style.visibility == 'visible') im[n].style.transform = `matrix(${s},0,0,${s},${x + im[n].at[0] * s},${y + im[n].at[1] * s})`
  // the left goes quiet for the words. the same shadow lies over the room and over the desktop, but never over the app
  const dark = mix(.38, .985, near), end = mix(735, 1040, near), flat = mix(.1, .4, near), g = `linear-gradient(90deg,${[...Array(13)].map((_, i) => { const u = i / 12; return `rgba(0,0,0,${dark * (1 - soft(cl((u - flat) / (1 - flat))))}) ${u * 100}%` }).join()})`
  const u = $('under').style; u.background = g; u.width = end + 'px'; const h = $('hush').style; h.background = g; h.left = -x / s + 'px'; h.width = end / s + 'px'; return s
}

// ------------------------------------------------------------------ the words
const SAY = [[-1, 2.15, 'a day with<br>potassium'], [2.45, 6.2, 'the weather page<br>draws the sky<br>outside in 3d'], [7.2, 10.1, 'files turn up<br>as you type'], [10.45, 13.0, 'money converts<br>at daily rates'], [14.1, 16.45, 'it understands<br>plain sentences'], [16.75, 19.15, 'timers run<br>in the notch'], [19.4, 20.45, 'and say when<br>time’s up'], [21.3, 23.95, 'point at the notch<br>and it opens'], [24.25, 26.75, 'lyrics, timed<br>word by word'], [28.05, 33.75, 'claude, chatgpt,<br>gemini, openrouter<br>and ollama in<br>one place'], [34.85, 39.9, 'the same player<br>and lyrics on the<br>lock screen']]
function words(t) {
  $('hour').textContent = hhmm(now(t)); const out = 1 - soft((t - D.end + .55) / .5); show($('hour'), out > 0, out)
  SAY.forEach(([a, b], i) => { const e = $('lines').children[i], o = soft((t - a) / .3) * (1 - soft((t - b) / .24)); show(e, o > 0, o); e.style.transform = `translateY(${10 * (1 - out3((t - a) / .5))}px)` })
  const u = t - D.end; show($('fin'), u > -.1);[...$('fin').children].forEach((e, i) => { const k = (u - [-.05, .05, .25, .45][i]) / .5; e.style.opacity = soft(k); e.style.transform = `translateY(${12 * (1 - out3(k))}px)` })
}
const cursor = t => {
  if (at_(21.3, 26.9, t)) { const p = curve([1010, 520], [812, 20], (t - 21.45) / .95, .12), q = curve([812, 20], [712, 76], (t - 22.8) / 1, .1), r = curve([712, 76], [980, 430], (t - 26.2) / .7, -.1); return [...(t < 22.6 ? p : t < 26.2 ? q : r), cl((t - 21.3) / .25) * (1 - soft((t - 26.55) / .3)), 0] }
  if (at_(34.9, 38.4, t)) { const p = t < X.words + .5 ? curve([930, 860], [608, 744], (t - 35.05) / .85, .1) : curve([608, 744], [670, 850], (t - X.words - .6) / .9, 0); return [...p, cl((t - 34.9) / .2) * (1 - soft((t - 37.9) / .4)), soft((t - X.words + .09) / .09) * (1 - soft((t - X.words) / .14))] }
  return [0, 0, 0, 0]
}
window.seek = async t => {
  const f = scene(t), s = look(t), day = DAYS[f][0], page = launch(t), mt = now(t), left = Math.max(0, (hm(13, 25) - mt) * 60 - (mt < hm(13, 11) ? t - X.set : 0))
  const b = `build/blur-${day}.jpg`; if ($('behind').getAttribute('src') != b) { $('behind').src = b; await $('behind').decode().catch(() => 0) }
  if (page == 'sky') sky(22 + t - X.sky, s * (window.DPR || devicePixelRatio), [mix(-.25, .25, soft((t - X.sky) / 3.8)), .1])
  // the notch, all day
  const n1 = X.set + .05, nt = $('no').querySelectorAll('.r')[0]; let from = REST.none, moves = [], kinds = [[0, 'none']]
  if (t < D.noon) { moves = [[n1, REST.notice, 27], [n1 + 2.2, REST.timer, 27], [X.done, REST.notice, 27], [X.over, REST.none, 27]]; kinds.push([n1, 'notice'], [n1 + 2.2, 'timer'], [X.done, 'notice'], [X.over, 'none']) }
  else if (t < D.night) { const a = D.noon + .3; moves = [[a, REST.lyrics, 27], [X.point - .06, REST.near, 27], [X.point, REST.open, 22], [X.leave, REST.lyrics, 27]]; kinds.push([a, 'lyrics']) }
  else { from = REST.lock; kinds = [[0, 'lock']] }
  $('note').textContent = t < X.done ? 'timer set' : 'pasta: time’s up'; N(t, song(t), from, moves, kinds); $('nt').textContent = clock(left)
  show($('lock'), t >= D.night - .4, t < D.night + .4 ? face(t)[2] : 1); if (t >= D.night - .4) { lockClock.data = hhmm(now(t)); K(t, song(t)) }
  pointer(...cursor(t)); words(t)
}
const filmReady = window.ready
window.ready = (async () => {
  await filmReady; pages(); await build(); show($('sky'), 0)
  // the notch says other things than in the film
  const n = [...$('no').querySelectorAll('.r')].find(e => e.textContent.includes('timer set')); n.lastChild.remove(); const s = document.createElement('span'); s.id = 'note'; n.append(s)
  // and the lock screen is later
  const l = $('lock'); l.innerHTML = l.innerHTML && ''; lock(); const w = document.createTreeWalker($('lock'), NodeFilter.SHOW_TEXT); for (let x; x = w.nextNode();) { const v = { '19:41': '23:08', '4°': '1°', 'rain until 20:00': 'clear', '20:00 · in 19 min': 'fri 09:30' }[x.data]; if (x.data == '19:41') lockClock = x; if (v) x.data = v }
  const old = [...$('lock').querySelectorAll('svg')].find(e => e.querySelector('path')?.getAttribute('d') == G.rain); old.outerHTML = `<svg width=25 height=25 viewBox="0 0 24 24" fill=none stroke=#fff stroke-width=1.7 stroke-linejoin=round><path d="M19.500 15.200A8 8 0 1 1 9.300 4.700a6.600 6.600 0 0 0 10.200 10.500z"/><path d="M16 3.500l.7 1.800 1.800.7-1.800.7-.7 1.800-.7-1.800-1.800-.7 1.800-.7zM20.300 8.800l.4 1.100 1.100.4-1.100.4-.4 1.100-.4-1.100-1.100-.4 1.100-.4z" fill=#fff stroke=none /></svg>`
  SAY.forEach(([, , h]) => E($('lines'), h, '', 'say'))
  $('fin').innerHTML = `<img class=a src="${R}Resources/art/mark-white.svg" style="left:-4px;top:268px;width:126px"><div class=a style="left:-6px;top:414px;font-size:112px;line-height:124px;font-weight:600;letter-spacing:-.04em">potassium</div><div class=a style="left:0;top:556px;font-size:36px;line-height:50px;font-weight:500;letter-spacing:-.014em;color:#c9c9d0;white-space:nowrap">a launcher, a live notch,<br>a better lock screen and ai chats</div><div class=a style="left:0;top:702px;font-size:40px;line-height:52px;font-weight:500;letter-spacing:-.012em;white-space:nowrap">github.com/vqol/potassium<div style="font-size:27px;line-height:46px;color:#a3a3ac;letter-spacing:0">open source. macos 26, apple silicon</div></div>`
  await Promise.all([...document.images].map(i => i.decode().catch(() => 0)))
})()

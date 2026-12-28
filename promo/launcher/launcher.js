// one bar. the search field never moves; what's typed, and what comes back, changes on the bar lines of the song.
// answers, words and symbols are what Calculator, Colours, Phrase, Launcher and Commands give for the same text.
const BAR = 60 / 140 * 4, BEAT = BAR / 4, LAST = 14
Object.assign(G, {
  drop: 'M12 3.5s6.5 7 6.5 11.5a6.5 6.5 0 0 1-13 0C5.5 10.5 12 3.5 12 3.5z', coffee: 'M5 9h11v5a5 5 0 0 1-5 5h-1a5 5 0 0 1-5-5zM16 10h1a2.5 2.5 0 0 1 0 5h-1M8 3v2.5M12 3v2.5', text: 'M6 7V6h12v1M12 6v12M10 18h4', link: 'M10 13a5 5 0 0 0 7.5.5l3-3a5 5 0 0 0-7-7l-1.7 1.7M14 11a5 5 0 0 0-7.5-.5l-3 3a5 5 0 0 0 7 7l1.7-1.7',
  mute: 'M4 9.5h3.5L12 6v12l-4.5-3.5H4zM16 9.5l5 5M21 9.5l-5 5', eye: 'M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12zM12 14.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z', play: 'M8 5l11 7-11 7z', off: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM6 6l12 12', sound: 'M4 9.5h3.5L12 6v12l-4.5-3.5H4zM15.5 9a4.5 4.5 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11'
})
// what's there at the cut, then what's typed from a to b (beats into the bar), a little unevenly
const typed = (pre, rest, a, b) => { let r = 11; const w = [...rest].map(() => { r = r * 16807 % 2147483647; return .7 + .6 * r / 2147483647 }); let sum = 0; const at = w.map((x, i) => i ? sum += x : 0); return [...[...pre].map(c => ({ c, t: -1 })), ...[...rest].map((c, i) => ({ c, t: (a + (b - a) * (sum ? at[i] / sum : 0)) * BEAT }))] }

// ------------------------------------------------------------------ rows for the narrow launcher
let ICON = {}
const line = (pic, t, sub, kind, on) => `<div class="row r${on ? ' on' : ''}">${pic}<div class=two><div>${t}</div>${sub ? `<div class=dim>${sub}</div>` : ''}</div><div class=g></div>${kind ? `<span class=dim style="padding-left:8px">${kind}</span>` : ''}</div>`
const big = (g, ...a) => line(tile(g, 26), ...a), app = (n, on) => line(`<div class=app>${ICON[n]}</div>`, n, '', 'application', on)
const useWith = (q, on) => lab(`use “${q.trim()}” with…`, on) + big('globe', 'search the web', 'your browser', '', on) + big('search', 'search files', 'file search') + big('spark', 'ask ai', 'your chats, and new ones')
const under = (verb, root = 1, act = 1) => `<div class="a r foot">${root ? `<div class=pill style="width:36px;display:grid;place-items:center">${ic('lines', 16)}</div>` : ''}<div class=g></div><div class="pill r" style="padding:0 7px 0 13px;gap:16px"><div class=r style="gap:8px"><b style="font-weight:600">${verb}</b>${caps(['↩'], 18)}</div>${act ? `<div class=r style="gap:8px">actions${caps(['⌘', 'K'], 18)}</div>` : ''}</div></div>`
const calc = (a, at, b, bt, colour) => lab('calculator', 1) + `<div class=on style="margin:0 8px;height:178px;border-radius:10px;padding-top:9px"><div class=half><b>${a}</b><i>${at}</i></div><div style="height:33px;display:grid;place-items:center" class=faint>${colour ? `<div style="width:26px;height:26px;border-radius:13px;background:${colour};box-shadow:inset 0 0 0 1px #fff3"></div>` : ic('arrow', 18, 'currentColor', 2, 'transform:rotate(90deg)')}</div><div class=half><b>${b}</b><i>${bt}</i></div></div>`
const sums = (table, tags) => q => { const a = table[q]; return a ? [calc(...(Array.isArray(a) ? [a[0], tags[0], a[1], tags[1], a[2]] : [q, tags[0], a, tags[1]])) + useWith(q), under('copy answer')] : [useWith(q, 1), under('open command')] }

const CLIPS = [['link', 'github.com/vqol/potassium', 'Safari', '2m ago'], ['text', 'train from platform 2 at 08:14', 'Messages', '9m ago'], ['text', 'two leeks, three potatoes, a litre of stock', 'TextEdit', '26m ago'], ['text', 'booked: train out friday, back sunday', 'Mail', '1h ago'], ['text', '#3366ff', 'Safari', '3h ago']]
const FILES = [['invoice 042.pdf', '~/Documents/invoices', 'pdf'], ['invoice 041.pdf', '~/Documents/invoices', 'pdf'], ['invoice template.rtf', '~/Documents', 'rtf']]
const SCENES = [
  { n: 'apps', sub: 'and over 60 commands', bg: '#f4f4f6', keys: typed('m', 'usic', 1, 2), page: q => [lab('results', 1) + (q == 'm' ? [app('Mail', 1), app('Music'), big('mute', 'mute', 'off', 'command'), app('Messages'), big('eye', 'mirror', 'a look at yourself', 'command')] : q == 'mu' ? [app('Music', 1), big('mute', 'mute', 'off', 'command'), big('off', 'mute microphone', 'in every app', 'command'), big('play', 'play or pause', 'media', 'command')] : [app('Music', 1), big('play', 'play or pause', 'media', 'command')]).join('') + (q.length > 2 ? useWith(q) : ''), under('open')] },
  { n: 'sums', sub: 'worked out as you type', bg: '#b69cff', keys: typed('15%', ' off 240', .2, 1.5), page: sums({ '15% off 2': '1.7', '15% off 24': '20.4', '15% off 240': '204' }, ['sum', 'answer']) },
  { n: 'money', sub: 'converted with daily rates', bg: '#63d68a', keys: typed('€120 t', 'o gbp', .2, 1), page: sums({ '€120 to gbp': ['€120.00', '£104.40'] }, ['eur', 'currency']) },
  { n: 'colours', sub: 'hex, rgb or hsl', bg: q => q == '#3366ff' ? '#3366ff' : q.length > 3 ? '#333366' : '#1b1b20', ink: '#ffffff', keys: typed('#', '3366ff', .2, 1.5), page: sums({ '#336': ['#336', 'rgb(51, 51, 102)', '#333366'], '#3366ff': ['#3366ff', 'rgb(51, 102, 255)', '#3366ff'] }, ['hex', 'rgb']) },
  { n: 'timers', sub: 'in plain words', bg: '#ff9f5a', keys: typed('12 minute', ' pasta timer', .2, 2), enter: 3.45, page: q => { const l = q == '12 minute pasta timer' ? 'pasta' : q.slice(9).trim(); return [lab('do it', 1) + big('timer', 'start a 12 minute timer', (l ? l + '&ensp;·&ensp;' : '') + 'ends at 19:53', '', 1) + useWith(q), under('start timer')] } },
  { n: 'pinned', sub: 'until it’s done', bg: '#ff9f5a', keys: [], page: () => [lab('ongoing tasks', 1) + `<div class="job r" style="background:#ffffff17"><div class=a id=jp style="left:0;top:0;bottom:0;background:#ffffff14"></div><div style="width:28px;display:grid;place-items:center">${ic('timer', 19)}</div><div style="line-height:16px"><div>pasta</div><div class=dim style="font-size:11px;line-height:14px;margin-top:1px">until 19:53</div></div><div class=g></div><span id=jt class=n style="font-weight:600"></span><div class="x dim">${ic('close', 14)}</div></div>` + lab('suggestions') + big('history', 'ai chats', 'yours, and your claude and codex sessions') + big('search', 'search files', 'file search') + big('tray', 'downloads', 'paste a link, watch it arrive') + big('term', 'terminal', 'right here in the launcher'), under('add a minute')],
    tick: t => { const left = 716.5 - t; $('jt').textContent = clock(left); $('jp').style.width = (1 - left / 720) * 100 + '%' } },
  { n: 'files', sub: 'by name, from the same bar', bg: '#f4f4f6', keys: typed('inv', 'oice', .2, 1), page: q => [lab('files', 1) + FILES.map((f, i) => big('doc', ...f, i == 0)).join('') + useWith(q), under('open')] },
  { n: 'words', sub: 'meanings, inside the launcher', bg: '#ff7db0', back: 'type a word…', keys: typed('serendip', 'ity', .1, .6), page: q => q == 'serendipity' ? [`<div style="padding:0 14px"><div class=r style="gap:9px;padding-left:10px;align-items:baseline;height:38px"><span style="font-size:28px;font-weight:600;letter-spacing:-.022em">serendipity</span></div><div class=r style="gap:9px;padding-left:10px;height:24px;font-size:14px;font-weight:400;color:#a1a1aa">ˌsɛrənˈdɪpɪti${ic('sound', 15)}</div><div class=dim style="font-size:12px;font-weight:600;padding:12px 0 6px 10px">noun</div><div class="on r" style="align-items:baseline;gap:10px;padding:9px 10px;border-radius:10px"><span class=faint style="font-size:12px;font-weight:600">1</span><div style="font-size:16px;line-height:21px">finding something good when you weren’t looking for it<div class=dim style="font-size:12.5px;line-height:17px;font-weight:400;margin-top:5px">“a walk home full of serendipity”</div></div></div></div>`, under('copy meaning', 0)] : [`<div class=dim style="font-size:14px;padding:8px 24px;line-height:19px">“${q}” isn’t in your mac’s dictionary</div>`, under('look it up online', 0, 0)] },
  { n: 'clipboard', sub: 'searchable, off until you want it', bg: '#5aa9ff', back: 'search what you’ve copied…', keys: typed('', 'train', 1, 2), page: q => [lab('copied', 1) + CLIPS.filter(c => c[1].includes(q)).map((c, i) => big(c[0], c[1], c[2] + '&ensp;·&ensp;' + c[3], '', i == 0)).join(''), under('copy', 0)] },
  { n: '⌥ space', sub: 'opens it over whatever you’re doing', mac: 'far', ink: '#f5f5f7', bars: 2 },
  { n: 'plain words', sub: 'worked out on your mac, without ai', mac: 'near', ink: '#f5f5f7' },
  { n: 'potassium', sub: 'open source. macos 26, apple silicon', bg: '#f4f4f6', bars: 2, keys: typed('github.com/', 'vqol/potassium', .5, 3), page: q => [lab('results', 1) + big('globe', 'open ' + q, '', '', 1).replace('class=two', 'class=two style="font-size:14px"') + useWith(q), under('open in browser')] }
]
{ let b = 0; for (const s of SCENES) { s.at = b * BAR; b += s.bars || 1; s.to = b * BAR } if (b != LAST) throw Error('bars') }
// on the mac: one sentence across two shots, in seconds from the start
const FAR = SCENES.find(s => s.mac == 'far'), NEAR = SCENES.find(s => s.mac == 'near'), OPEN = FAR.at + BEAT
const SAY = [...typed('', 'keep my mac awake', 3, 6.5).map(k => ({ c: k.c, t: k.t + FAR.at })), ...typed('', ' for 2 hours', .2, 1.5).map(k => ({ c: k.c, t: k.t + NEAR.at }))]
window.events = { T: { stop: LAST * BAR }, keys: [...SCENES.flatMap(s => (s.keys || []).filter(k => k.t >= 0).map(k => +(s.at + k.t).toFixed(4))), ...SAY.map(k => k.t)].sort((a, b) => a - b), cuts: SCENES.map(s => s.at), option: OPEN - .19, space: OPEN - .02, enter: SCENES.filter(s => s.enter).map(s => s.at + s.enter * BEAT) }

// ------------------------------------------------------------------ building the pages
function scene(s) {
  const el = E($('p'), '', 'inset:0'), x = s.back ? 62 : 50; E(el, '', '', 'a grain'); el.insertAdjacentHTML('beforeend', s.back ? backb : eyes)
  const m = E(el, '', '', 'a mask'), body = E(m, '', 'left:0;right:0;top:64px'), ft = E(el, '', 'inset:0'), ph = E(el, s.back || 'search for apps and commands…', `left:${x}px;top:12px`, 'a q ph'), f = E(el, '', `left:${x}px;top:12px;width:260px`), go = ink(f, s.keys, 18, K18, 0); let was = -1
  s.el = el; s.go = t => { const n = go(t), q = s.keys.slice(0, n).map(k => k.c).join(''); show(ph, !n); if (n != was) { const [a, b] = s.page(q); body.innerHTML = a; ft.innerHTML = b; was = n } if (s.tick) s.tick(t); return q }
}
let desk
function real() { // the launcher as it is on the mac, 750 points across
  const el = $('mine'); E(el, eyes); const m = E(el, '', '', 'a mask'), body = E(m, '', 'left:0;right:0;top:64px'), ft = E(el, '', 'inset:0'), ph = E(el, 'search for apps and commands…', 'left:50px;top:12px', 'a q ph'), f = E(el, '', 'left:50px;top:12px;width:650px'), go = ink(f, SAY, 18, K18, OPEN); let was = -1
  const doit = (t, s, q) => [lab('do it', 1) + row('coffee', t, s, 1) + USE(q), foot('coffee', t, 'keep awake', 1)]
  desk = t => { const n = go(t), q = SAY.slice(0, n).map(k => k.c).join(''), k = q.trim(); show(ph, !n); if (n == was) return; was = n
    const [a, b] = !n ? [lab('suggestions', 1) + SUGGEST.map((r, i) => i ? r : r.replace('row r', 'row r on')).join(''), foot('history', 'ai chats', 'open command', 1)]
      : 'keep '.startsWith(q) || k == 'keep' ? [lab('results', 1) + row('coffee', 'keep awake', 'off', 1) + row('coffee', 'keep awake for…', 'minutes') + USE(k), foot('coffee', 'keep awake', 'open command', 1)]
        : k == 'keep my mac awake' ? doit('keep your mac awake', 'until you switch it off', k) : /for 2 (h|hours?)$/.test(k) ? doit('keep your mac awake for 2 hours', 'until 21:41', k) : [USE(k, 1), foot('globe', 'search the web', 'open command', 1)]
    body.innerHTML = a; ft.innerHTML = b }
}
window.seek = async t => {
  const s = SCENES.findLast(s => t >= s.at - 1e-4), u = t - s.at, mac = s.mac; let q = ''
  $('head').textContent = s.n; $('sub').textContent = s.sub; show($('p'), !mac); show($('mac'), mac); show($('floor'), mac == 'far'); $('head').style.color = s.ink || '#0b0b0d'; $('sub').style.color = s.ink ? s.ink + 'b8' : '#0b0b0dad'
  await body(mac ? 'silver' : null)
  if (!mac) { for (const o of SCENES) if (o.el) show(o.el, o == s); q = s.go(u) } else {
    await wall('silver', 'TextEdit', 1); N(t, 0, REST.none, [], still)
    // near: the launcher sits exactly where the narrow one was, edge for edge. far: its field is still at the same height
    look(mac == 'near' ? [992 / 750, 756, 430 - 227 * 992 / 750] : [.548, 756, 529 - 259 * .548])
    show($('la'), t >= OPEN, .4 + .6 * cl((t - OPEN) / .09)); if (t >= OPEN) desk(t)
  }
  show($('shade'), mac == 'near'); $('flat').style.background = mac ? '#000' : typeof s.bg == 'function' ? s.bg(q) : s.bg
}
window.ready = window.ready.then(async () => {
  for (const d of DOCK()) if (d) ICON[d[0]] = d[1]
  show($('end'), 0); show($('in'), 0); show($('sky'), 0); show($('lock'), 0); show($('ptr'), 0)
  SCENES.filter(s => !s.mac).forEach(scene); E($('p'), '', '', 'a edge'); real()
  // the laptop picture stops short of the bottom, so its last rows carry on
  const f = new Image(); f.src = '../launcher/build/floor.png'; await f.decode(); $('floor').style.background = `linear-gradient(#0000 15%,#00000038),url(${f.src}) 0 0/1080px 260px`
  await document.fonts.ready; await Promise.all([...document.images].filter(i => i.getAttribute('src')).map(i => i.decode().catch(() => 0)))
})

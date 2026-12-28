// one place to ask. window.ready, then seek(t). the parts of the app (row, foot, ink, ic…) are promo/film/film.js's.
{
  const BAR = 60 / 140 * 4, b = n => n * BAR
  // the page turns on a bar line. everything else is in between
  const C = { down1: b(2), down2: b(2.25), ask: b(2.75), answer: 5.5, who: b(6.5), pick: b(7.25), type2: 12.85, send: b(8.25), answer2: 14.75, all: b(10.6), find: 20.15, open: b(12.5), stop: b(16) }
  const TURN = [0, b(3), b(6), b(10), b(14)]
  const K1 = typing('how long should i boil an egg?', -.8, .115), K2 = typing('and for hard boiled?', C.type2, .052), K3 = typing('flat', C.find, .13)
  const words = k => k.map(x => x.c).join(''), Q = words(K1), Q2 = words(K2), OLD = 'what should i ask before renting a flat?'
  window.promo = { bar: BAR, stop: C.stop, keys: [...K1, ...K2, ...K3].map(k => k.t).filter(t => t > 0), arrows: [C.down1, C.down2], enter: [C.ask, C.send, C.open], combo: [C.all], clicks: [C.who, C.pick], turns: TURN.slice(1) }

  const PAGES = [['#e8ebe9', 'one place<br>to ask', 'type it in the launcher, press return'], ['#e2e9ef', 'the answer,<br>as it’s written', 'in a chat that’s saved on your mac'], ['#efe9e1', 'change who<br>answers', 'and the same chat carries on'], ['#e5ebe2', '<span style="letter-spacing:.05em">f</span>ind an<br>old chat', 'claude code and codex sessions too'], ['#f0efec', '', '']]
  Object.assign(G, { eye: 'M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12zM12 14.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z' })
  const logoRow = (l, t, sub, on, when) => `<div class="row r${on ? ' on' : ''}"><div style="width:22px;display:grid;place-items:center">${logo(l, 17)}</div><span>${t}</span><span class=dim>${sub}</span><div class=g></div><span class=dim>${when}</span></div>`
  const foot2 = (pic, name, verb) => foot('plus', name, verb, 0).replace(/<div class=tile.*?<\/svg><\/div>/s, pic)

  let S = {}
  function build() {
    const p = $('in'); p.innerHTML = ''; const page = () => E(p, '', 'inset:0')
    // ---------------- the launcher, with a question in it
    { const el = page(); E(el, eyes); const body = E(E(el, '', '', 'a mask'), '', 'left:0;right:0;top:64px'), ft = E(el, '', 'inset:0'), go = ink(E(el, '', 'left:50px;top:12px;width:650px'), K1, 18, K18, 0); let was = ''
      S.root = [el, t => { const s = words(K1.filter(k => k.t <= t)).trim(), i = (t >= C.down1) + (t >= C.down2), key = s + i; go(t); if (key == was) return; was = key
        body.innerHTML = lab(`use “${s}” with…`, 1) + row('globe', 'search the web', 'your browser', i == 0) + row('search', 'search files', 'file search', i == 1) + row('spark', 'ask ai', 'your chats, and new ones', i == 2)
        ft.innerHTML = [foot('globe', 'search the web', 'open command', 1), foot('search', 'search files', 'open command', 1), foot('spark', 'ask ai', 'ask', 1)][i] }] }
    // ---------------- a chat: ChatView.swift
    const pick = s => `<div class="r dim" style="gap:4px;font-size:12px">${s}${ic('chevron', 10)}</div>`
    const header = (title, ...ps) => `<div class=r style="gap:5px;font-weight:600">${title}<span class=dim>${ic('chevron', 11)}</span></div><div class=r style="gap:10px;margin-top:2px">${ps.map(pick).join('')}</div>`
    function turn(to, q, l, who, when, model, lines, letters) {
      const d = E(to, `<div style="width:fit-content;margin-left:auto;padding:9px 14px;border-radius:17px;background:#ffffff1a;line-height:17px">${q}</div><div class=r style="gap:7px;margin-top:16px">${logo(l, 13)}<b style="font-size:12px;font-weight:600">${who}</b><span class=faint style="font-size:11px;font-weight:400">${when}</span></div>`, 'margin-bottom:22px', 'said')
      const bones = E(d, [.86, .94, .52].map(w => `<div style="width:${w * 100}%;height:11px;border-radius:5.5px;margin-bottom:11px;background:#ffffff14"></div>`).join(''), 'margin-top:14px', ''), ans = E(d, '', 'margin-top:10px;line-height:20.5px', '')
      lines.forEach(([m, s], i) => { const e = E(ans, m ? `<span class="dim n" style="width:13px;text-align:right;flex:none">${m}</span>` : '', `margin-top:${i ? m && lines[i - 1][0] ? 6 : 8 : 0}px;gap:8px;display:flex`, ''), w = document.createElement('span'); e.append(w); s.split('**').forEach((part, j) => { for (const c of part) { const x = document.createElement('span'); x.textContent = c; if (j % 2) x.style.fontWeight = 600; w.append(x); letters.push([x, e]) } }) })
      const extra = E(d, `<div class=r style="width:27px;justify-content:center">${ic('copy', 13)}</div><div class=r style="width:27px;justify-content:center">${ic('restart', 13)}</div><span class=faint style="font-size:11px;padding-left:6px">${model}</span>`, 'margin:10px 0 0 -7px;height:25px;gap:2px', 'r dim'); extra.lastChild.classList.remove('dim')
      return { d, bones, ans, extra, letters, last: 1 }
    }
    // how much of an answer there is by then. every one of these is a moment in the app: waiting, writing, done
    function write(T, t, asked, from, rate) {
      show(T.d, t >= asked); T.d.style.display = t >= asked ? 'block' : 'none'; const u = t - from, n = T.letters.length, upto = u < 0 ? 0 : Math.floor(u * rate + 4 * Math.sin(u * 7) + 6), done = upto > n + 16
      show(T.bones, u < 0, .65 + .35 * Math.sin(t * 5)); show(T.ans, u >= 0); T.extra.style.display = done && T.last ? 'flex' : 'none'
      T.letters.forEach(([x, e], i) => { x.style.opacity = i >= upto ? 0 : cl((upto - i) / 17); if (i == 0 || T.letters[i - 1][1] != e) e.style.display = i < upto ? 'flex' : 'none' })
      return t >= asked && !done
    }
    const chat = () => { const el = page(), view = E(el, '', 'left:0;right:0;top:64px;bottom:0;overflow:hidden;-webkit-mask:linear-gradient(#0000,#000 14px)'), roll = E(view, '', 'left:20px;right:20px;top:12px'); E(el, backb); const head = E(el, '', 'left:58px;top:15px;line-height:16px')
      const circ = (h, x) => `<div class="a" style="${x};top:0;width:36px;height:36px;border-radius:18px;background:#2d313cf2;box-shadow:inset 0 0 0 1px #ffffff1f;display:grid;place-items:center">${h}</div>`
      const comp = E(el, circ(ic('plus', 16), 'left:0') + circ('<span style="font-size:15px">⌘</span>', 'right:0') + '<div class="a" style="left:44px;right:44px;top:0;height:36px;border-radius:18px;background:#2d313cf2;box-shadow:inset 0 0 0 1px #ffffff1f"></div>', 'left:8px;right:8px;bottom:8px;height:36px')
      const ph = E(comp, '', 'left:59px;top:0;line-height:36px;font-size:13.5px;font-weight:400', 'a faint'), send = E(comp, ic('arrow', 14, 'currentColor', 2, 'transform:rotate(-90deg)'), 'right:49px;top:5px;width:26px;height:26px;border-radius:13px;display:grid;place-items:center'), stop = E(comp, `<b style="font-weight:600">stop</b>${caps(['esc'], 18)}`, 'right:51px;top:0;height:36px;gap:8px', 'a r')
      return { el, roll, head, comp, bar: (busy, typed, name) => { ph.textContent = typed ? '' : busy ? 'say something else, it goes next…' : `message ${name}…`; show(send, !busy); show(stop, busy); send.style.background = typed ? '#fff' : '#ffffff14'; send.style.color = typed ? '#000' : '#82828b' } } }
    { const c = chat(), A = turn(c.roll, Q, 'claude', 'claude code', '19:41', 'claude-sonnet-5-6', [['', '**6½ minutes** for a large egg: set white, soft yolk.'], ['1.', 'start with it cold, straight from the fridge.'], ['2.', 'lower it into water that’s already boiling.'], ['3.', 'give it a minute in cold water, so it stops cooking.']], []), B = turn(c.roll, Q2, 'ollama', 'ollama', '19:42', 'gemma3:4b', [['', '**11 to 12 minutes**, then the same cold water.']], [])
      const f = E(c.comp, '', 'left:59px;top:3px'), go = ink(f, K2, 13.5, -.05, C.pick); f.style.cssText += ';height:30px;line-height:30px;font-size:13.5px;letter-spacing:-.05px'; f.querySelector('.car').style.cssText += ';top:7px;height:16.5px'
      // "who answers", in the order they're listed in AI.swift
      const names = ['claude code', 'codex', 'anthropic', 'openai', 'google gemini', 'openrouter or your server', 'ollama', 'set up another…']
      const menu = E(c.el, `<div class=dim style="font-size:12px;font-weight:600;line-height:26px;padding:0 10px">who answers</div>${names.map((n, i) => `<div class="m r">${ic(i == 7 ? 'gear' : 'spark', 14)}<span>${n}</span><div class=g></div>${i ? '' : `<span class=dim>${ic('tick', 14)}</span>`}</div>`).join('')}<div style="height:1px;margin:6px -8px 0;background:#ffffff17"></div><div class=faint style="height:34px;line-height:34px;padding:0 10px;font-size:13px;font-weight:400">search…</div>`, '', 'a menu'), items = [...menu.querySelectorAll('.m')]
      let was = ''
      S.chat = [c.el, t => {
        const key = t < C.pick ? 'c' : t < C.pick + .13 ? 'w' : 'o'; if (key != was) { was = key; c.head.innerHTML = key == 'c' ? header(Q, 'claude code', 'sonnet', 'effort') : header(Q, 'ollama', key == 'w' ? 'model' : 'gemma3:4b') }
        A.last = t < C.send; const one = write(A, t, C.ask, C.answer, 58), two = write(B, t, C.send, C.answer2, 62), n = t < C.send ? go(t) : 0
        show(f, t >= C.pick && t < C.send); c.bar(one || two, n, t < C.pick ? 'claude code' : 'ollama')
        // keeps the end in sight. the second question slides the first up
        const over = h => Math.max(0, h + 12 + 66 - 410), full = c.roll.offsetHeight - 22; c.roll.style.transform = `translateY(${-(t < C.send ? over(full) : S.slide(t, over(full)))}px)`
        const o = t < C.pick ? cl((t - C.who) / .14) : 1 - cl((t - C.pick - .05) / .12), k = out3(o); show(menu, t >= C.who && o > 0, k); menu.style.transform = `scale(${.97 + .03 * k})`; const over_ = S.hover(t); items.forEach((e, i) => e.classList.toggle('on', i == over_))
      }]; S.B = B; S.roll = c.roll
      // measured once: how far up it has to be when the second answer has started, and when it's all there
      S.slide = (t, want) => { if (!S.far) { const h = []; for (const u of [C.send + .1, C.answer2 + .1, C.answer2 + 3]) { write(A, u, C.ask, C.answer, 58); write(B, u, C.send, C.answer2, 62); h.push(Math.max(0, c.roll.offsetHeight - 22 + 78 - 410)) } S.far = h; write(A, t, C.ask, C.answer, 58); write(B, t, C.send, C.answer2, 62) } const [a, b2, d] = S.far; return mix(mix(a * out3((t - C.send) / .3), b2, soft((t - C.answer2) / .25)), d, soft((t - C.answer2 - (S.B.letters.length + 10) / 62) / .3)) } }
    // ---------------- all chats: chatSections() in Launcher.swift
    { const el = page(); E(el, backb); const body = E(E(el, '', '', 'a mask'), '', 'left:0;right:0;top:64px'), ft = E(el, '', 'inset:0'), ph = E(el, 'search your chats, or ask something new…', 'left:62px;top:12px', 'a q ph'), go = ink(E(el, '', 'left:62px;top:12px;width:520px'), K3, 18, K18, C.all)
      E(el, `all chats${ic('chevron', 14)}`, 'right:21px;top:16px;height:32px;gap:8px;font-size:13px', 'a r dim'); let was = -1
      const egg = on => logoRow('ollama', Q, 'potassium', on, 'just now'), flat = on => logoRow('claude', OLD, 'potassium', on, '4d ago')
      S.list = [el, t => { const n = go(t); show(ph, !n); if (n == was) return; was = n; const s = words(K3.slice(0, n))
        body.innerHTML = n == 0 ? lab('start', 1) + row('plus', 'new chat', 'ollama', 1, '') + lab('today') + egg() + logoRow('claude', 'tidy up the export script', 'claude code · website', 0, '3h ago') + lab('yesterday') + logoRow('openai', 'make the date tests pass', 'codex · notes-app', 0, '1d ago') + logoRow('claude', 'plan a weekend in lisbon', 'potassium', 0, '1d ago') + lab('this week') + flat()
          : (n == 1 ? lab('today', 1) + egg(1) : '') + lab('this week', n > 1) + flat(n > 1) + lab('something new') + row('spark', `ask “${s}”`, 'ollama', 0, '')
        ft.innerHTML = n == 0 ? foot('plus', 'new chat', 'start', 0) : foot2(`<div style="width:20px;display:grid;place-items:center">${logo(n == 1 ? 'ollama' : 'claude', 15)}</div>`, `<span style="display:inline-block;max-width:219px;overflow:hidden;text-overflow:ellipsis;vertical-align:bottom">${n == 1 ? Q : OLD}</span>`, 'open chat') }] }
    // ---------------- the old one, open again
    { const c = chat(), A = turn(c.roll, OLD, 'claude', 'claude code', '4 jan 2026 at 10:12', 'claude-sonnet-5-6', [['', 'three things worth asking:'], ['1.', '**the deposit.** who holds it, and what can come off it.'], ['2.', '**the bills.** what they came to last winter.'], ['3.', '**the noise.** what you can hear at night.']], []); c.head.innerHTML = header(OLD, 'claude code', 'sonnet', 'effort')
      const f = E(c.comp, '', 'left:59px;top:3px'), go = ink(f, [], 13.5, 0, C.open); f.style.cssText += ';height:30px'; f.querySelector('.car').style.cssText += ';top:7px;height:16.5px'
      S.old = [c.el, t => { write(A, t, 0, 0, 1e4); c.bar(0, 0, 'claude code'); go(t) }] }

    PAGES.forEach(([c, h, s], i) => { const e = document.createElement('div'); e.className = 'page'; e.style.background = c; e.innerHTML = i < 4 ? `<h1>${h}</h1><p>${s}</p>` : `<img src="${R}Resources/art/mark-white.svg" class=a style="left:66px;top:470px;width:150px;filter:brightness(0) opacity(.91)"><h1 style="top:690px;font-size:216px;line-height:200px;left:62px">potassium</h1><p style="top:912px;font-size:54px;line-height:66px;color:#17181b;letter-spacing:-.028em">one place to ask</p><div class=a style="left:78px;top:1058px;width:860px;height:2px;background:#17181b2e"></div><p style="top:1096px;font-size:46px;line-height:58px;color:#17181b;letter-spacing:-.026em">github.com/vqol/potassium</p><p style="top:1160px;font-size:34px">open source. macos 26, apple silicon</p>`; $('pages').append(e) })
  }
  // ---------------------------------------------------------------- where the window is: pixels to a point, then its top left corner
  const WIDE = [1.3, 52, 742], NEAR = [2, 70, 640], M = { s: 1.076, x: -41, y: 72 }, SCR = [.5 - .378 * .85, .5 - .193192482 * .85, .756 * .85 * 1080 / 1512]
  const macAt = (m = M) => { const s = SCR[2] * m.s; return [s, m.x + SCR[0] * 1080 * m.s + 381 * s, m.y + SCR[1] * 1920 * m.s + 227 * s] }
  const go = (a, z, k) => { const s = a[0] * (z[0] / a[0]) ** k, q = Math.abs(z[0] - a[0]) < 1e-6 ? k : (s - a[0]) / (z[0] - a[0]); return [s, mix(a[1], z[1], q), mix(a[2], z[2], q)] }
  const KEYS = [[.25, 2.0, NEAR], [C.ask - .1, 5.55, WIDE], [5.95, 7.35, NEAR], [C.send - .15, C.send + .75, [1.36, 30, 720]], [15.0, 16.1, NEAR], [TURN[3] - .36, TURN[3] + .58, 'mac'], [18.95, 20.1, NEAR], [C.open - .05, C.open + 1.1, [2.2, 64, 640]]]
  function win(t) { let v = WIDE; for (const [a, z, to] of KEYS) if (t > a) v = go(v, to == 'mac' ? macAt() : to, smooth((t - a) / (z - a))); return v }
  // the pointer, in the window's points
  const P = [[C.who - .85, 470, 330], [C.who - .12, 88, 44], [C.who + .28, 88, 44], [C.pick - .15, 120, 314], [C.pick + .25, 120, 314], [C.pick + 1.0, 380, 372]]
  const at = t => { let i = 0; while (i < P.length - 2 && t > P[i + 1][0]) i++; const [a, x, y] = P[i], [z, u, w] = P[i + 1]; return curve([x, y], [u, w], (t - a) / (z - a), .07) }
  S.hover = t => { if (t < C.who + .3) return 0; const [, y] = at(t); return y < 84 ? 0 : Math.min(7, Math.floor((y - 84) / 36)) }

  window.seek = async t => {
    const turn = [...$('pages').children]; turn.forEach((e, i) => { const k = i ? smooth((t - TURN[i] + .34) / .66) : 1; show(e, k > 0 && !(turn[i + 1] && t > TURN[i + 1] + .34)); e.style.transform = `translateY(${(1 - k) * 1990}px)`; e.style.zIndex = i == 4 ? 9 : 0 })
    const v = win(t), w = $('win'), page = t < C.ask ? 'root' : t < C.all ? 'chat' : t < C.open ? 'list' : 'old'
    for (const k in S) if (Array.isArray(S[k]) && S[k][0].style) show(S[k][0], k == page); S[page][1](t)
    w.style.transform = `matrix(${v[0]},0,0,${v[0]},${v[1]},${v[2]})`; $('lift').style.opacity = mix(1, .6, soft((t - TURN[3]) / .4) * (1 - soft((t - 19) / .8)))
    // the mac comes up with its page, under the window, and is left behind when we go back in
    const up = smooth((t - TURN[3] + .34) / .66), gone = smooth((t - 18.95) / .5), on = up > 0 && gone < 1; show($('laptop'), on, 1 - gone)
    if (on) { const m = { ...M }, z = v[0] / macAt()[0], q = gone > 0 ? z : 1; m.s *= q; if (gone > 0) { const s = SCR[2] * m.s; m.x = v[1] - 381 * s - SCR[0] * 1080 * m.s; m.y = v[2] - 227 * s - SCR[1] * 1920 * m.s } $('laptop').style.transform = `matrix(${m.s},0,0,${m.s},${m.x},${m.y + (1 - up) * 1990})`; N(t, 0, REST.none, [], [[0, 'none']]) }
    const a = cl((t - P[0][0]) / .2) * (1 - soft((t - C.pick - .75) / .3)), [x, y] = at(t), press = Math.max(...[C.who, C.pick].map(c => soft((t - c + .09) / .09) * (1 - soft((t - c) / .14)))); show($('ptr'), a > 0, a); $('ptr').style.transform = `translate(${v[1] + x * v[0]}px,${v[2] + y * v[0]}px) scale(${v[0] * (1 - .1 * press)})`
    // a logo that's only just been put there has to be drawn before the picture's taken
    await Promise.all([...w.querySelectorAll('img')].filter(i => !i.ready).map(i => (i.ready = 1, i.decode())))
  }
  const before = window.ready
  window.ready = (async () => {
    await before; document.querySelectorAll('#end,#lock,#la').forEach(e => e.innerHTML = ''); await document.fonts.load('400 176px Newsreader')
    await Promise.all(['Resources/art/ai-claude.svg', 'Resources/art/ai-openai.svg', 'Resources/art/ai-ollama.svg'].map(s => { const i = new Image(); i.src = R + s; return i.decode() }))
    $('wall').src = `${R}wallpaper/fluted.jpg`; $('wall').style.display = ''; desktop('Finder', 0); $('machine').src = 'build/mac.png'; $('mac').style.transform = `matrix(${SCR[2]},0,0,${SCR[2]},${SCR[0] * 1080},${SCR[1] * 1920})`
    build(); await Promise.all([...document.images].filter(i => i.getAttribute('src')).map(i => i.decode().catch(() => 0)))
  })()
}

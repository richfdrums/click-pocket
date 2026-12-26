// Writes kits.html, the kit-choice mockups. Run: node make.mjs
import { writeFileSync } from 'node:fs'

const themes = {
  rosewood:  { ground: '#231915', surface: '#2E211B', ivory: '#F0E6D4', dim: '#AB9A88', live: '#D9A441', onLive: '#2A1C0E', danger: '#E2735C', pads: ['#E9C85A','#F08A6C','#7FB2D9','#9CCF83','#C9A5E6','#84D1C4'] },
  synthwave: { ground: '#14062B', surface: '#1D0A3B', ivory: '#FBEAFF', dim: '#B496DA', live: '#2DE2E6', onLive: '#14062B', danger: '#FF8C2A', pads: ['#FFD319','#FF3FA4','#2DE2E6','#FF901F','#A66BFF','#00F5D4'] },
  midnight:  { ground: '#0B0B0D', surface: '#141416', ivory: '#ECECF0', dim: '#8F8F98', live: '#7FA3F5', onLive: '#0B0B0D', danger: '#FF5F57', pads: ['#FFCC4D','#FF7A66','#64A8FF','#6FD36F','#BF8CFF','#5AD8C8'] },
}
const phones = {
  l: { w: 393, h: 852, top: 59, bottom: 34, compact: false },
  s: { w: 375, h: 667, top: 20, bottom: 0, compact: true },
}
const kits = ['Tight', 'Boom bap', 'Jazz', 'Modern rock', '808']
const KITNAMES = ['Kick', 'Snare', 'HH', 'Shaker', 'Cowbell', 'Conga']
const PERC = ['Shaker', 'Cabasa', 'Tamb', 'Conga', 'Cowbell', 'Claves']

const vars = t => Object.entries(t).filter(([k]) => k !== 'pads').map(([k, v]) => `--${k}:${v}`).join(';')
const box = (h, inner, style = '', cls = '') => `<div class="${cls}" style="height:${h}px;${style}">${inner}</div>`
const chev = `<svg width="22" height="10" viewBox="0 0 22 10"><path d="M4 1l7 7 7-7" fill="none" stroke="var(--dim)" stroke-width="2"/></svg>`
const icon = d => `<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="var(--dim)" stroke-width="2">${d}</svg>`
const status = p => box(p.top, p.top > 30 ? '<b>9:41</b>' : '<b style="font-size:12px">9:41</b>', 'padding:0 28px;display:flex;align-items:center;font-size:16px')

const header = () => `<div class="row" style="height:44px;padding:0 13px 0 24px">
  <span style="font-size:26px;font-weight:700;margin-right:20px">Groove</span><span class="dim" style="font-size:26px;margin-right:auto;order:-1;padding-right:20px">Click</span>
  <span class="ic">${icon('<path d="M13 3h6v6M19 3l-7 7M9 19H3v-6M3 19l7-7"/>')}</span><span class="ic">${icon('<circle cx="11" cy="11" r="8"/><path d="M11 3a8 8 0 010 16z" fill="var(--dim)"/>')}</span></div>`

const preset = (kit, name, edited, kitHere = true) => `<div class="row preset" style="height:44px;padding:0 24px">
  <span class="lib row">${icon('<path d="M3 5h11M3 10h11M3 15h6M17 16V5l3 2"/><circle cx="15" cy="16" r="2"/>')}<span class="pname">${name}</span>${edited ? '<span class="dim ed">edited</span>' : ''}</span>
  ${kitHere ? `<span class="kitbtn row"><span><b class="iv">${kit}</b><span class="dim"> kit</span></span>${chev}</span>` : ''}</div>`

const sentence = (p, bars) => box(p.compact ? 48 : 60, `<div class="row" style="height:100%;padding:0 24px;gap:12px"><div style="flex:1;font-size:${p.compact ? 18 : 20}px;line-height:${p.compact ? 22 : 28}px">
  <div><b>4/4</b><span class="dim"> in </span><b>8ths</b><span class="dim">, </span><b>${bars === 2 ? '2 bars' : '1 bar'}</b></div><div class="dim">Gap click off</div></div>${chev}</div>`)

const view = (p, surface, bars, alt) => {
  const word = (w, on) => `<span style="font-size:18px;font-weight:${on ? 700 : 500};color:var(--${on ? 'ivory' : 'dim'});min-width:44px">${w}</span>`
  const right = surface === 'steps'
    ? (bars === 2 ? `<span class="row barsw" style="margin-right:-14px"><span class="dim" style="font-size:18px">Bar</span><span class="bn on">1</span><span class="bn">2</span></span>` : '')
    : (alt ? '' : `<span class="dim" style="font-size:14px;font-weight:500">Top is hard, bottom is soft</span>`)
  const mid = alt ? `<span class="row altkit" style="margin-left:auto;margin-right:${surface === 'steps' && bars === 2 ? 8 : 0}px;font-size:18px;font-weight:600;white-space:nowrap">${alt} kit ${chev}</span>` : ''
  return `<div class="row vrow" style="height:44px;padding:0 24px;gap:20px">${word('Steps', surface === 'steps')}${word('Pads', surface === 'pads')}${mid}<span style="margin-left:${alt ? 0 : 'auto'};white-space:nowrap">${right}</span></div>`
}

// 4/4 in 8ths: hats on every step, kick on 1 and 3, snare on 2 and 4.
const pattern = [[3,0,0,0,3,0,0,0], [0,0,3,0,0,0,3,0], [3,2,3,2,3,2,3,2], [0,1,0,1,0,1,0,1], [0,0,0,0,0,0,0,2], [0,0,0,2,0,0,0,0]]
const steps = (p, t, names, playing) => {
  const cell = (p.w - 108) / 8, ch = p.compact ? 26 : 32, now = playing ? 2 : -1
  const count = ['1','&','2','&','3','&','4','&'].map((c, i) => `<span style="width:${cell}px;text-align:center;font-size:${i === now ? (p.compact ? 26 : 30) : i % 2 ? 13 : 15}px;font-weight:${i === now ? 700 : 600};color:var(--${i === now ? 'live' : i % 2 ? 'dim' : 'ivory'})">${c}</span>`).join('')
  const rows = names.map((n, r) => `<div class="row" style="height:44px"><span class="rname" style="width:60px;font-size:14px;font-weight:600;white-space:nowrap">${n}</span>${pattern[r].map((v, i) => {
    const live = i === now
    const mark = v ? `<i style="width:${live ? Math.min(18, cell - 2) : Math.min(12, cell * .68)}px;height:${(live ? [0,14,26,38] : [0,9,20,32])[v]}px;border-radius:6px;background:${live ? 'var(--live)' : `color-mix(in srgb, ${t.pads[r]}, ${t.ivory} 45%)`}"></i>`
      : `<i style="width:${live ? 8 : i % 2 ? 3 : 5}px;height:${live ? 8 : i % 2 ? 3 : 5}px;border-radius:9px;background:${live ? 'var(--live)' : 'var(--dim)'};opacity:${live ? 1 : i % 2 ? .55 : .85}"></i>`
    return `<span class="cell" style="width:${cell}px;${live ? 'background:color-mix(in srgb, var(--live) 22%, transparent)' : ''}">${mark}</span>`
  }).join('')}</div>`).join('')
  return `<div style="padding:0 24px"><div class="row" style="height:${ch}px;padding-left:60px">${count}</div>${rows}</div>`
}
const pads = (p, t, names) => `<div style="padding:0 24px">${box(p.compact ? 26 : 32, ['1','&','2','&','3','&','4','&'].map((c, i) => `<span style="flex:1;text-align:center;font-size:${i % 2 ? 13 : 15}px;color:var(--${i % 2 ? 'dim' : 'ivory'})">${c}</span>`).join(''), 'display:flex;align-items:center')}
  <div style="height:264px;display:grid;grid-template-columns:1fr 1fr 1fr;grid-template-rows:1fr 1fr;gap:3px;border-radius:22px;overflow:hidden">${names.map((n, i) => `<div style="position:relative;background:linear-gradient(color-mix(in srgb, ${t.pads[i]} 34%, ${t.ground}), color-mix(in srgb, ${t.pads[i]} 14%, ${t.ground}))">
  <b style="position:absolute;left:13px;bottom:11px;font-size:18px;font-weight:600">${n}</b><span style="position:absolute;right:13px;top:0;bottom:0;display:flex;flex-direction:column;justify-content:space-around;align-items:center;opacity:.6">${[22,14,6].map(h => `<i style="width:6px;height:${h}px;border-radius:3px;background:var(--ivory)"></i>`).join('')}</span></div>`).join('')}</div></div>`

const transport = (p, t, playing) => {
  const num = t === themes.synthwave ? `font-family:Orbitron;font-weight:700;font-size:${(p.compact ? 76 : 112) * .86}px` : `font-weight:600;font-size:${p.compact ? 76 : 112}px`
  const size = p.compact ? 72 : 93
  return box(p.compact ? 4 : 15, '') +
    `<div class="row" style="height:${p.compact ? 60 : 96}px;padding:0 12px;font-size:34px"><span style="width:72px;text-align:center">−</span><span style="flex:1;text-align:center;line-height:1;letter-spacing:-.045em;${num}">96</span><span style="width:72px;text-align:center">+</span></div>` +
    box(p.compact ? 16 : 20, 'BPM', `margin-top:${p.compact ? 0 : 4}px;text-align:center;font-size:${p.compact ? 13 : 15}px;line-height:${p.compact ? 16 : 20}px;color:var(--dim)`) +
    box(p.compact ? 14 : 26, '') +
    `<div class="row" style="height:${size}px;padding:0 8px;font-size:20px;font-weight:600"><span style="flex:1;text-align:center">Tap</span>
    <span style="width:${size}px;height:${size}px;border-radius:50%;background:var(--live);color:var(--onLive);display:flex;align-items:center;justify-content:center;font-size:${size * .36}px">${playing ? '■' : '▶'}</span><span style="flex:1;text-align:center">○ Record</span></div>` +
    box(p.compact ? 8 : 12, '')
}

const panel = (p, kit, note) => {
  const rh = p.compact ? 44 : 52, fs = p.compact ? 20 : 22
  const word = (k, w) => `<span class="kit" style="width:${w}px;height:${rh}px;font-size:${fs}px"><span class="${k === kit ? 'sel' : 'dim'}">${k}</span></span>`
  return `<div class="panel" style="height:${p.top + (p.compact ? 136 : 148)}px;padding-top:${p.top}px">
    <div class="row" style="height:44px;padding:0 12px 0 24px;font-size:16px;font-weight:500"><span class="dim">Kit${note ? ': no pad uses it' : ''}</span><b class="done" style="margin-left:auto;font-size:18px;width:52px;text-align:center">Done</b></div>
    <div class="row" style="padding:0 24px">${word(kits[0], 148)}${word(kits[1], 122)}${word(kits[2], 57)}</div>
    <div class="row" style="padding:0 24px">${word(kits[3], 148)}${word(kits[4], 122)}</div></div>`
}

const screen = (id, label, { t = 'rosewood', p = 'l', kit = 'Tight', choosing = false, surface = 'steps', bars = 1, names = KITNAMES, note = false, name = 'Verse groove', edited = true, alt = false, playing = true, ipad = false } = {}) => {
  const P = phones[p], T = themes[t]
  const frame = status(P) + header() + preset(kit, name, edited, !alt) + sentence(P, bars) +
    box(P.compact ? 337 : 345, view(P, surface, bars, alt ? kit : null) + (surface === 'steps' ? steps(P, T, names, playing) : pads(P, T, names)), 'overflow:hidden', 'middle') +
    transport(P, T, playing) + box(P.bottom, '')
  return figure(id, label, `<div class="screen ${t}" style="${vars(T)};width:${P.w}px;height:${P.h}px">${frame}${choosing ? panel(P, kit, note) : ''}</div>`)
}
const figure = (id, label, inner) => `<figure id="${id}"><figcaption>${label}</figcaption>${inner}</figure>`

// Sheets.
const sheet = (title, body, back) => `<div class="screen" style="${vars(themes.rosewood)};width:393px;height:852px"><div class="row" style="height:59px"></div>
  <div class="row" style="height:44px;justify-content:center;position:relative;font-weight:600;font-size:17px">${back ? `<span style="position:absolute;left:20px">‹ ${back}</span>` : ''}${title}</div>${body}</div>`
const head = s => `<div class="dim" style="font-size:15px;font-weight:500;padding:20px 20px 6px">${s}</div>`
const li = (s, on, extra = '') => `<div class="row li"><span>${s}</span><span style="margin-left:auto">${on ? '✓' : extra}</span></div>`
const foot = s => `<div class="dim" style="font-size:13px;padding:6px 20px 0">${s}</div>`
const soundOld = figure('sound-old', 'A pad with an old Electronic sound', sheet('Sound',
  head('Old electronic sound') + li('Electronic kick', true) + foot('The 808 kit replaced these. This one keeps playing until you choose another.') +
  head('Modern rock kit') + ['Kick','Snare','Rimshot','Cross-stick','Closed hi-hat','Tight hi-hat','Half-open hi-hat','Open hi-hat'].map(s => li(s)).join('') + '<div class="dim" style="padding:6px 20px">⋮</div>', 'Pad 1'))
const soundClick = figure('sound-click', 'Click mode: Tight’s drums, credits below', sheet('Sound',
  head('Tight kit') + li('Kick') + li('Snare', true) + li('Rimshot') + '<div class="dim" style="padding:6px 20px">⋮</div>' + foot('In Click, drums always come from the Tight kit.') +
  head('Percussion') + '<div class="dim" style="padding:6px 20px">⋮</div>' + head('Click sounds') + li('Woodblock (high)') + li('Woodblock') + '<div style="height:20px"></div>' + li('Sound credits', false, '›'), 'Sounds'))
const cred = (h, lines, links) => head(h) + `<div style="padding:4px 20px 8px;font-size:15px;line-height:22px">${lines.join('<br>')}<div style="height:44px;line-height:44px;font-weight:600">${links}</div></div>`
const credits = figure('credits', 'Sound credits', sheet('Sound credits',
  cred('Gogodze Phu Vol II', ['By Karoryfer Samples', 'Tight and Boom bap kits', 'CC0 1.0'], 'Source &nbsp;&nbsp;&nbsp; License') +
  cred('Virtuosity Drums', ['By Versilian Studios and Karoryfer Samples', 'Jazz kit, and parts of Tight,', 'Boom bap and Modern rock', 'CC0 1.0'], 'Source &nbsp;&nbsp;&nbsp; License') +
  cred('MuldjordKit v1.0', ['By Lars Muldjord', 'SFZ port, mapped and converted by kinwie', 'Modern rock kit', 'Licensed CC BY 4.0', 'Changed for ClickPocket: [what was changed]'], 'Source &nbsp;&nbsp;&nbsp; License') +
  cred('VCSL', ['Versilian Community Sample Library,', 'by Versilian Studios', 'Percussion', 'CC0 1.0'], 'Source &nbsp;&nbsp;&nbsp; License'), 'Sound'))

// Large text: the preset row stacks and the kits go one to a line.
const big = (id, choosing) => figure(id, choosing ? 'Accessibility text size: choosing' : 'Accessibility text size: the preset row', `<div class="screen" style="${vars(themes.rosewood)};width:375px;height:667px">
  <div style="height:20px"></div>${header()}<div style="padding:4px 24px;font-size:26px;line-height:34px"><div class="row" style="min-height:44px;gap:8px">${icon('<path d="M3 5h11M3 10h11M3 15h6"/>')}<span>Verse groove</span></div><div class="dim" style="padding-left:30px">edited</div>
  <div class="row" style="min-height:44px"><span><b class="iv">Modern rock</b> <span class="dim">kit</span></span>${chev}</div></div>
  <div style="padding:8px 24px;font-size:28px;line-height:38px"><b>4/4</b> <span class="dim">in</span> <b>8ths</b><span class="dim">,</span> <b>1&nbsp;bar</b></div>
  <div style="position:absolute;left:0;right:0;bottom:0;height:172px;background:var(--ground)">${transport(phones.s, themes.rosewood, true)}</div>
  ${choosing ? `<div class="panel" style="height:495px;padding-top:20px"><div class="row" style="height:48px;padding:0 12px 0 24px;font-size:26px"><span class="dim">Kit</span><b style="margin-left:auto">Done</b></div>${kits.map(k => `<div class="row" style="height:64px;padding:0 24px;font-size:34px"><span class="${k === 'Modern rock' ? 'sel' : 'dim'}">${k}</span></div>`).join('')}</div>` : ''}</div>`)

const ipad = (id, choosing) => {
  const T = themes.rosewood, P = { w: 430, h: 1180, top: 24, bottom: 20, compact: false }
  const inner = header() + preset('Jazz', 'Verse groove', false) + sentence(P, 1) + box(759 - 414 + (P.h - P.top - P.bottom - 759), view(P, 'steps', 1) + steps(P, T, KITNAMES, true)) + transport(P, T, true)
  return figure(id, `iPad 820x1180: the iPhone frame, 430 wide, centered${choosing ? ', choosing' : ''}`, `<div class="screen" style="${vars(T)};width:820px;height:1180px;border-radius:18px"><div style="position:relative;width:430px;margin:0 auto;height:100%"><div style="height:24px"></div>${inner}${choosing ? panel(P, 'Jazz').replace('class="panel"', 'class="panel ip"') : ''}</div></div>`)
}

const groups = {}
for (const [p, name] of [['l', '393x852'], ['s', '375x667']]) for (const t of Object.keys(themes)) {
  groups[`main-${p}`] = (groups[`main-${p}`] ?? '') + screen(`${t}-${p}`, `${t} ${name}`, { t, p })
  groups[`choose-${p}`] = (groups[`choose-${p}`] ?? '') + screen(`${t}-${p}-choose`, `${t} ${name}, choosing`, { t, p, kit: 'Modern rock', choosing: true })
}
const long = { kit: 'Modern rock', name: 'Second line shuffle', bars: 2 }
groups.cases = screen('long-s', 'Longest kit name, long preset name, 2 bars, 375', { p: 's', ...long }) +
  screen('long-l', 'The same, 393', { t: 'midnight', ...long }) +
  screen('pads-choose', 'Pads, stopped: choose, then hit the pads', { p: 's', surface: 'pads', kit: 'Boom bap', choosing: true, playing: false }) +
  screen('perc', 'No pad uses a kit drum', { t: 'synthwave', p: 's', surface: 'pads', kit: 'Jazz', choosing: true, names: PERC, note: true, playing: false }) +
  screen('k808', '808, Pads, 1 bar', { t: 'midnight', surface: 'pads', kit: '808' })
groups.alt = screen('alt-steps', 'Alternative: view row, 2 bars', { p: 's', alt: true, ...long }) +
  screen('alt-pads', 'Alternative: Pads lose the hint', { p: 's', alt: true, surface: 'pads', kit: 'Modern rock' })
groups.sheets = soundOld + soundClick + credits
groups.large = big('big', false) + big('big-choose', true)
groups.ipad = ipad('ipad', false) + ipad('ipad-choose', true)

const css = `@font-face{font-family:Orbitron;src:url(../../../ClickPocket/Fonts/Orbitron.ttf)}
*{box-sizing:border-box;margin:0;padding:0}i{display:block;font-style:normal}
body{background:#777;font-family:'Avenir Next',sans-serif;padding:16px}
section{display:flex;gap:16px;flex-wrap:wrap;margin-bottom:24px;align-items:flex-start}
figcaption{font-size:14px;color:#fff;height:22px;white-space:nowrap}
.screen{position:relative;overflow:hidden;background:var(--ground);color:var(--ivory);border-radius:36px}
.screen.synthwave{background:linear-gradient(var(--ground) 55%,#2C0A3F 85%,#4A0D4A)}
.row{display:flex;align-items:center}.dim{color:var(--dim)}.iv{color:var(--ivory);font-weight:600}
.ic{width:44px;height:44px;display:flex;align-items:center;justify-content:center}
.preset{font-size:16px;font-weight:500;gap:12px}.lib{flex:1;min-width:0;gap:8px}.lib svg{flex:none}
.pname{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;min-width:0}.ed{flex:none}
.kitbtn{flex:none;gap:8px;height:44px;white-space:nowrap}
.cell{height:44px;display:flex;align-items:center;justify-content:center}
.bn{width:44px;text-align:center;font-size:18px;color:var(--dim)}.bn.on{color:var(--ivory);font-weight:700;text-decoration:underline;text-underline-offset:6px}
.panel{position:absolute;left:0;right:0;top:0;background:var(--surface);border-radius:0 0 28px 28px}
.panel.ip{padding-top:24px!important}
.kit{display:flex;align-items:center}.kit span{white-space:nowrap}
.sel{color:var(--ivory);font-weight:700;border-bottom:2px solid var(--ivory);line-height:1.25}.kit .dim{font-weight:500}
.li{min-height:44px;margin-left:20px;padding-right:20px;font-size:17px;border-bottom:1px solid color-mix(in srgb,var(--dim) 28%,transparent)}`

// ?g=<group> shows one group. The report on <body> is read with --dump-dom.
const js = `const g=new URLSearchParams(location.search).get('g');if(g)document.querySelectorAll('section').forEach(s=>s.hidden=s.id!==g),document.querySelectorAll('section[hidden]').forEach(s=>s.style.display='none')
document.fonts.ready.then(()=>{const out=[];document.querySelectorAll('figure').forEach(f=>{if(f.closest('section').hidden)return
const w=e=>Math.round(e.getBoundingClientRect().width*10)/10
const n=f.querySelector('.pname'),k=f.querySelector('.kitbtn');if(n&&k)out.push(f.id+': name '+w(n)+'/'+n.scrollWidth+', kit '+w(k))
f.querySelectorAll('.kit').forEach(c=>{const s=c.firstElementChild;if(w(s)>w(c))out.push(f.id+': '+s.textContent+' '+w(s)+' over '+w(c));else if(f.id.endsWith('l-choose')&&f.id.startsWith('rose'))out.push(s.textContent+' '+w(s)+' in '+w(c))})
const v=f.querySelector('.vrow');if(v&&v.scrollWidth>v.clientWidth)out.push(f.id+': view row '+v.scrollWidth+' in '+v.clientWidth)
const a=f.querySelector('.altkit');if(a)out.push(f.id+': alt kit '+w(a)+', view row used '+[...v.children].reduce((x,c)=>x+w(c),0))})
document.body.dataset.report=out.join(' | ')})`

writeFileSync(new URL('kits.html', import.meta.url), `<!doctype html><html lang="en"><meta charset="utf-8"><title>Choosing a kit: mockups</title><style>${css}</style><body>
${Object.entries(groups).map(([id, h]) => `<section id="${id}">${h}</section>`).join('\n')}<script>${js}</script></body></html>
`)

// Writes mockup.html, the setlist mockups. Run: node make.mjs   ?g=<group> shows one group.
import { writeFileSync, readFileSync } from 'node:fs'

const themes = {
  rosewood:  { ground: '#231915', surface: '#2E211B', ivory: '#F0E6D4', dim: '#AB9A88', live: '#D9A441', onLive: '#2A1C0E', danger: '#E2735C' },
  synthwave: { ground: '#14062B', surface: '#1D0A3B', ivory: '#FBEAFF', dim: '#B496DA', live: '#2DE2E6', onLive: '#14062B', danger: '#FF8C2A' },
  midnight:  { ground: '#0B0B0D', surface: '#141416', ivory: '#ECECF0', dim: '#8F8F98', live: '#7FA3F5', onLive: '#0B0B0D', danger: '#FF5F57' },
}
const phones = { l: { w: 393, h: 852, top: 59, bottom: 34, compact: false }, s: { w: 375, h: 667, top: 20, bottom: 0, compact: true } }
const orbitron = readFileSync(new URL('../../ClickPocket/Fonts/Orbitron.ttf', import.meta.url)).toString('base64')

const vars = t => Object.entries(t).map(([k, v]) => `--${k}:${v}`).join(';')
const box = (h, inner, style = '', cls = '') => `<div class="${cls}" style="height:${h}px;${style}">${inner}</div>`
const svg = (w, h, d, extra = '') => `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" fill="none" stroke="currentColor" stroke-width="2" ${extra}>${d}</svg>`
const chevR = `<span class="dim">${svg(10, 16, '<path d="M2 2l6 6-6 6"/>')}</span>`
const chevD = svg(12, 8, '<path d="M1 1l5 5 5-5"/>')
const status = p => box(p.top, p.top > 30 ? '<b>9:41</b>' : '<b style="font-size:12px">9:41</b>', 'padding:0 28px;display:flex;align-items:center;font-size:16px')
const figure = (id, label, inner) => `<figure id="${id}"><figcaption>${label}</figcaption>${inner}</figure>`
const scr = (P, T, inner, cls = '') => `<div class="screen ${cls}" style="${vars(T)};--lt:${P.top + 44}px;width:${P.w}px;height:${P.h}px">${inner}</div>`

// ---- sheets (Library's NavigationStack) ----
const nav = (back, title, right = '') => `<div class="row nav"><span class="nb">${back ? `<span class="dim">${svg(10, 16, '<path d="M8 2L2 8l6 6"/>')}</span> ${back}` : ''}</span><span class="nt">${title}</span><span class="nr">${right}</span></div>`
const hdr = (l, r = '') => `<div class="row dim hd"><span>${l}</span><span style="margin-left:auto">${r}</span></div>`
const foot = s => `<div class="dim ft">${s}</div>`
const li = (inner, h = 44) => `<div class="row li" style="min-height:${h}px">${inner}</div>`
const stageWord = (on = true) => `<span class="sw${on ? '' : ' off'}">Stage</span>`

const library = (P, T) => scr(P, T, status(P) + nav('', 'Library', '<b>Done</b>') + `<div class="list">
  ${li(`<span>Setlists</span><span class="r dim">4 ${chevR}</span>`)}
  ${hdr('In use')}
  ${li(`<div style="flex:1"><div style="font-size:22px;font-weight:600">Verse groove</div><div class="dim cap">Changed since it was saved</div></div><b style="font-size:18px">Save</b>`, 64)}
  ${li(`<span>Save as a new preset…</span><span class="r">+</span>`)}
  ${foot('96 BPM, 4/4 in 8ths')}
  ${hdr('Presets')}
  ${li(`<div><div>Verse groove</div><div class="dim cap">96 BPM, 4/4 in 8ths</div></div><span class="r">✓</span>`, 56)}
  ${li(`<div><div>Second line shuffle</div><div class="dim cap">112 BPM, 4/4 in 16ths, swung</div></div>`, 56)}
  ${li(`<div><div>Waltz</div><div class="dim cap">88 BPM, 3/4 in 8ths</div></div>`, 56)}
  ${foot('Hold a preset to rename, duplicate or delete it.')}</div>`)

const banner = (T, reason = 'The file couldn’t be saved') => `<div class="ban"><div><b class="dg">Not saved</b></div><div class="dim" style="font-size:15px;line-height:20px">Your last change couldn’t be saved (${reason}). What’s on screen is lost if you close the app.</div><div class="tr"><b>Try again</b></div></div>`

const setlistRows = [['Friday at the Rex', '12 songs'], ['Wedding, Saturday', '24 songs'], ['Rehearsal: the new material for the autumn tour', '5 songs'], ['Sunday jam', 'No songs']]
const setlists = (P, T, { error = false, saveError = false, rows = setlistRows } = {}) => scr(P, T, status(P) + nav('Library', 'Setlists') + `<div class="list">
  ${error ? `<div class="ban"><div class="dg" style="font-size:17px;line-height:24px">Your setlists couldn’t be read (The file is damaged). They’re kept in Library/setlists.json, and nothing will be saved over them.</div></div>` : ''}
  ${saveError ? banner(T) : ''}
  ${li(`<span${error ? ' class="dimmed"' : ''}>New setlist…</span><span class="r${error ? ' dimmed' : ''}">+</span>`)}
  ${error ? '' : hdr('Setlists') + rows.map(([n, c]) => li(`<div style="flex:1;min-width:0"><div>${n}</div><div class="dim cap">${c}</div></div>${stageWord(c !== 'No songs')}`, 56)).join('') + foot('Hold a setlist to rename, duplicate or delete it.')}</div>`)

const songs = [['Hold On', 96], ['Sweet Child O’ Mine', 125], ['Everybody Wants to Rule the World (extended)', 112, 3], ['Moon River', 88], ['Superstition', 100], ['Dreams', 120], ['Rolling in the Deep', 105], ['Valerie', 106], ['Mr. Brightside', 148]]
const songRow = (i, [n, b, c = 4], sel) => li(`<span class="dim idx">${i + 1}</span><div style="flex:1;min-width:0;padding-right:12px"><div class="trunc">${n}</div>${c !== 4 ? `<div class="dim cap">${c} beats</div>` : ''}</div><b class="bpm">${b}</b>`, c !== 4 ? 56 : 44).replace('class="row li"', `class="row li${sel ? ' sel' : ''}"`)
const addBar = (P, T, { name = '', bpm = '', count = 4, focus = '', editing = false } = {}) => {
  const ok = name !== '' || bpm !== '' ? +bpm >= 20 && +bpm <= 300 : false
  return `<div class="addbar"><div class="fld${focus === 'name' ? ' f' : ''}">${name || '<span class="dim">Song name</span>'}</div>
  <div class="row" style="height:48px;gap:8px"><div class="fld${focus === 'bpm' ? ' f' : ''}" style="width:88px">${bpm || '<span class="dim">BPM</span>'}</div><span class="tap">Tap</span>
  <span class="dim row cnt" style="gap:6px">${count} beats ${chevD}</span><b class="add${ok ? '' : ' off'}" style="margin-left:auto">${editing ? 'Save' : 'Add'}</b></div></div>`
}
const keypad = (h) => `<div class="kb" style="height:${h}px"><div class="keys">${['1','2','3','4','5','6','7','8','9','','0','⌫'].map(k => `<span${k ? '' : ' class="nk"'}>${k}</span>`).join('')}</div></div>`
const editor = (P, T, { list = songs, kbd = 0, draft, err = false, title = 'Friday at the Rex' } = {}) => {
  const bar = addBar(P, T, draft)
  const body = list.length ? list.map((s, i) => songRow(i, s)).join('') : `<div class="dim" style="padding:14px 0;font-size:17px">No songs yet. Add the first one below.</div>`
  return scr(P, T, status(P) + nav('Setlists', title, `<span class="dim2">Edit</span> <span class="sw${list.length ? '' : ' off'}" style="margin-left:14px">Stage</span>`) +
    `<div class="list" style="bottom:${(kbd ? kbd : P.bottom) + (P.compact ? 100 : 104)}px">${err ? banner(T) : ''}${hdr(list.length === 1 ? '1 song' : list.length ? `${list.length} songs` : 'Songs', 'BPM')}${body}</div>` +
    `<div class="barwrap" style="bottom:${kbd ? kbd : P.bottom}px">${bar}</div>` + (kbd ? keypad(kbd) : ''))
}

// ---- stage ----
const M = p => p.compact
  ? { top: 44, name: 60, nfs: 25, nlh: 30, tempo: 92, tfs: 100, unit: 20, seg: 34, next: 52, count: 44, play: 72, up: 8, inset: 8 }
  : { top: 44, name: 76, nfs: 28, nlh: 34, tempo: 120, tfs: 128, unit: 24, seg: 40, next: 56, count: 44, play: 93, up: 12, inset: 12 }
const numStyle = (t, fs) => t === themes.synthwave ? `font-family:Orbitron;font-weight:700;font-size:${fs * .86}px` : `font-weight:600;font-size:${fs}px`
const staged = [['Hold On', 96], ['Sweet Child O’ Mine', 125], ['Everybody Wants to Rule the World (extended)', 112, 3], ['Moon River', 88], ['Superstition', 100], ['Dreams', 120], ['Rolling in the Deep', 105], ['Valerie', 106], ['Mr. Brightside', 148], ['Take Me Out', 105], ['Seven Nation Army', 124], ['Dancing Queen', 101]]
const stage = (id, label, { t = 'rosewood', p = 'l', set = staged, at = 2, name = 'Friday at the Rex', playing = true, lit = 1, voice = true, voiceOn = false, ax = false, offset = 0, total = set.length } = {}) => {
  const P = phones[p], T = themes[t], m = M(P), cur = set[at], next = set[at + 1], n = cur[2] ?? 4
  const avail = P.h - P.top - P.bottom
  const fixed = m.top + m.name + m.tempo + m.unit + m.seg + m.next + (voice ? m.count : 0) + m.up + m.play + m.inset
  const listH = avail - fixed
  const seg = Array.from({ length: n }, (_, i) => `<i class="sg${i === 0 ? ' a' : ''}${playing && i === lit ? ' lit' : ''}"></i>`).join('')
  const rows = set.map((s, i) => `<div class="row li srow${i === at ? ' cur' : ''}" style="height:44px"><span class="idx dim">${i + 1 + offset}</span><span class="trunc" style="flex:1">${s[0]}</span><span class="bpm">${s[1]}</span></div>`).join('')
  const prevOff = at === 0, nextOff = at === set.length - 1
  const html = status(P) +
    `<div class="row stop" style="height:${m.top}px"><span class="trunc dim" style="flex:1;font-size:16px;font-weight:500;padding-left:24px">${name}</span><span class="nowrap" style="font-size:16px;font-weight:500;padding:0 8px 0 6px">${at + 1 + offset} of ${total}</span><b class="done">Done</b></div>` +
    box(m.name, `<div class="nm" style="font-size:${m.nfs}px;line-height:${m.nlh}px">${cur[0]}</div>`, 'display:flex;align-items:center;justify-content:center;padding:0 24px;text-align:center') +
    box(m.tempo, `<span class="nowrap" style="${numStyle(T, m.tfs)};letter-spacing:-.045em;line-height:1">${cur[1]}</span>`, 'display:flex;align-items:center;justify-content:center') +
    box(m.unit, `BPM${n !== 4 ? ` · ${n} beats` : ''}`, `text-align:center;color:var(--dim);font-size:${P.compact ? 15 : 17}px;font-weight:500;line-height:${m.unit}px`) +
    box(m.seg, `<div class="sgs">${seg}</div>`, 'padding:0 24px;display:flex;align-items:center') +
    box(m.next, next ? `<div class="dim" style="font-size:14px;font-weight:500;line-height:18px">Next</div><div class="row" style="justify-content:center;gap:10px;font-size:20px;font-weight:600"><span class="trunc">${next[0]}</span><span class="nowrap dim">${next[1]}</span></div>` : `<div class="dim" style="font-size:20px;font-weight:500;line-height:${m.next}px">Last song</div>`, 'text-align:center;padding:0 24px;display:flex;flex-direction:column;justify-content:center') +
    (voice ? box(m.count, `<span class="dim" style="font-size:16px;font-weight:500">Count with</span><span class="wc${voiceOn ? '' : ' on'}">Click</span><span class="wc${voiceOn ? ' on' : ''}">Voice</span>`, 'display:flex;align-items:center;gap:20px;padding:0 24px;border-top:1px solid color-mix(in srgb,var(--dim) 28%,transparent)') : '') +
    `<div class="slist" style="height:${listH}px"><div style="transform:translateY(-${Math.max(0, Math.min(set.length * 44 - listH, (at + .5) * 44 - listH / 2))}px)">${rows}</div></div>` +
    box(m.up, '') +
    `<div class="row" style="height:${m.play}px;padding:0 8px;font-size:20px;font-weight:600"><span class="pn${prevOff ? ' off' : ''}">‹ Previous</span><span class="pc" style="width:${m.play}px;height:${m.play}px;font-size:${m.play * .36}px">${playing ? '■' : '▶'}</span><span class="pn${nextOff ? ' off' : ''}">Next ›</span></div>` + box(m.inset + P.bottom, '')
  // Rows scroll so the current song sits in view: shift the list.
  return figure(id, label, scr(P, T, html, 'stage') ).replace('class="slist"', 'class="slist"') + `<!--${id}: list ${listH}, fixed ${fixed}, sum ${fixed + listH + P.top + P.bottom}-->`
}
const stageAX = (id, label) => {
  const P = phones.s, T = themes.rosewood
  return figure(id, label, scr(P, T, status(P) +
    `<div class="row" style="height:44px"><span class="trunc dim" style="flex:1;padding-left:24px;font-size:28px;font-weight:500">Friday at the Rex</span><b class="done" style="font-size:28px;width:auto;padding:0 20px 0 0">Done</b></div>
    <div style="position:absolute;left:0;right:0;top:64px;bottom:88px;overflow:hidden;padding:0 24px">
    <div class="nowrap" style="text-align:center;${numStyle(T, 100)};letter-spacing:-.045em;line-height:1;height:96px;padding-top:4px">112</div>
    <div class="dim" style="text-align:center;font-size:28px;line-height:34px;font-weight:500">BPM</div>
    <div class="sgs" style="margin:10px 0 14px"><i class="sg a"></i><i class="sg lit"></i><i class="sg"></i><i class="sg"></i></div>
    <div style="font-size:44px;line-height:50px;font-weight:600;text-align:center">Everybody Wants to Rule the World (extended)</div>
    <div class="dim" style="font-size:28px;margin-top:14px;text-align:center">Next</div><div style="font-size:36px;font-weight:600;text-align:center">Moon River</div></div>
    <div class="row" style="position:absolute;left:0;right:0;bottom:8px;height:72px;padding:0 8px;font-size:20px;font-weight:600"><span class="pn">‹ Previous</span><span class="pc" style="width:72px;height:72px;font-size:26px">■</span><span class="pn">Next ›</span></div>`, 'stage'))
}

// ---- groups ----
const L = phones.l, S = phones.s, R = themes.rosewood, W = themes.synthwave, N = themes.midnight
const groups = {}
groups.reach = figure('library', '1. Library sheet: the new first row', library(L, R)) + figure('setlists', '2. Setlists: Stage is one tap from here, so 3 taps from the main screen', setlists(L, R))
groups.edit = figure('editor', '3. A setlist being edited', editor(L, R)) +
  figure('adding', '4. Adding a song: name, then BPM on the number pad', editor(L, R, { kbd: 291, list: [...songs, ['Take Me Out', 105]], draft: { name: 'Seven Nation Army', bpm: '124', focus: 'bpm' } }))
groups.stage = stage('stage-l', '5. Stage, 393x852, playing', { at: 1 }) + stage('stage-s', '6. Stage, 375x667, playing, the longest kind of name, a song in 3', { p: 's', set: staged, at: 2 }) 
groups.more = stage('stage-w', '7. Synthwave, stopped, song 30 of 30 (Next dimmed, Voice chosen)', { t: 'synthwave', set: Array.from({ length: 6 }, (_, i) => [['Valerie', 106], ['Dancing Queen', 101], ['Superstition', 100], ['Dreams', 120], ['Take Me Out', 105], ['Encore: Hold On', 300]][i]), at: 5, playing: false, voiceOn: true, offset: 24, total: 30 }) +
  stage('stage-m', '8. Midnight, before Click or Voice ships: the list takes its row', { t: 'midnight', at: 0, voice: false, lit: 0 }) +
  stageAX('stage-ax', '9. Stage, 375x667, largest accessibility size (the rest scrolls below; Done and the transport stay)')
groups.cases = editor(S, N, { list: [], title: 'Sunday jam' }).replace(/^/, '') && figure('empty', '10. 0 songs: Stage dimmed (Midnight, 375)', editor(S, N, { list: [], title: 'Sunday jam' })) +
  figure('unsaved', '11. A save failed: the row stays until a save works (375)', editor(S, R, { err: true, list: songs.slice(0, 5), draft: {} })) +
  figure('unread', '12. Setlists couldn’t be read (Synthwave)', setlists(L, W, { error: true }))

const css = `@font-face{font-family:Orbitron;src:url(data:font/ttf;base64,${orbitron})}
*{box-sizing:border-box;margin:0;padding:0}i{display:block;font-style:normal}
body{background:#777;font-family:'Avenir Next',sans-serif;padding:16px}
section{display:flex;gap:16px;flex-wrap:wrap;margin-bottom:24px;align-items:flex-start}
figure{max-width:100%}figcaption{font-size:14px;color:#fff;min-height:22px;max-width:393px}
.screen{position:relative;overflow:hidden;background:var(--ground);color:var(--ivory);border-radius:36px}
.screen.synthwave{background:linear-gradient(var(--ground) 55%,#2C0A3F 85%,#4A0D4A)}
.screen.stage{background:#000}
.row{display:flex;align-items:center}.dim{color:var(--dim)}.dg{color:var(--danger)}.nowrap{white-space:nowrap}
.trunc{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;min-width:0}
.nav{height:44px;position:relative;font-size:17px;padding:0 20px}.nb{flex:1;display:flex;align-items:center;gap:6px}.nt{position:absolute;left:110px;right:120px;text-align:center;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.nr{flex:1;text-align:right;font-weight:700;white-space:nowrap}.dim2{font-weight:400}
.list{position:absolute;left:0;right:0;top:var(--lt);bottom:0;padding:0 20px;overflow:hidden}
.hd{font-size:15px;font-weight:500;padding:18px 0 6px}.ft{font-size:13px;padding:6px 0 0}.cap{font-size:12px;line-height:16px}
.li{font-size:17px;border-bottom:1px solid color-mix(in srgb,var(--dim) 28%,transparent);gap:8px}.li .r{margin-left:auto;display:flex;gap:8px;align-items:center}
.idx{width:24px;font-size:15px;font-variant-numeric:tabular-nums;flex:none}.bpm{font-variant-numeric:tabular-nums;font-weight:600;flex:none}
.sw{font-weight:700;font-size:17px}.sw.off,.dimmed{opacity:.4}
.ban{padding:12px 0;border-bottom:1px solid color-mix(in srgb,var(--dim) 28%,transparent)}.tr{padding-top:4px;height:44px;display:flex;align-items:center}
.barwrap{position:absolute;left:0;right:0;background:var(--ground);border-top:1px solid color-mix(in srgb,var(--dim) 45%,transparent);padding:4px 20px 0}
.fld{height:48px;display:flex;align-items:center;font-size:17px;border-bottom:1px solid color-mix(in srgb,var(--dim) 45%,transparent);white-space:nowrap;overflow:hidden}.fld.f{border-bottom:2px solid var(--ivory)}
.tap{min-width:44px;height:44px;display:flex;align-items:center;justify-content:center;font-weight:600;font-size:17px}.cnt{height:44px;font-size:15px;font-weight:500;padding:0 6px}
.add{font-size:18px;min-width:52px;height:44px;display:flex;align-items:center;justify-content:flex-end}.add.off{opacity:.4}
.kb{position:absolute;left:0;right:0;bottom:0;background:#1c1c1e;padding:8px 40px 0}.keys{display:grid;grid-template-columns:repeat(3,1fr);gap:8px 8px;height:220px}.keys span{background:#4a4a4c;border-radius:8px;display:flex;align-items:center;justify-content:center;font-size:26px;color:#fff}.keys .nk{background:#2a2a2c}
.stage .done{width:64px;font-size:18px;text-align:center}.nm{font-weight:700;max-height:${'72'}px;overflow:hidden;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical}
.sgs{display:flex;gap:6px;width:100%;align-items:flex-end}.sg{flex:1;height:12px;border-radius:6px;background:color-mix(in srgb,var(--dim) 35%,transparent)}.sg.a{height:20px}.sg.lit{background:var(--live)}
.slist{overflow:hidden;padding:0 24px 0 24px;border-top:1px solid color-mix(in srgb,var(--dim) 28%,transparent)}
.srow{font-size:17px;gap:10px;color:var(--dim);font-weight:500;position:relative;border:0}.srow.cur{color:var(--ivory);font-weight:700}.srow.cur:before{content:'';position:absolute;left:-12px;top:10px;width:3px;height:24px;border-radius:2px;background:var(--ivory)}
.wc{font-size:18px;font-weight:500;color:var(--dim);min-width:44px;line-height:44px}.wc.on{font-weight:700;color:var(--ivory)}
.pn{flex:1;text-align:center}.pn.off{opacity:.4}.pc{border-radius:50%;background:var(--live);color:var(--onLive);display:flex;align-items:center;justify-content:center;flex:none}
.sel{}`
const js = `const g=new URLSearchParams(location.search).get('g');if(g)document.querySelectorAll('section').forEach(s=>{if(s.id!==g)s.style.display='none'})
document.fonts.ready.then(()=>{const out=[];document.querySelectorAll('figure').forEach(f=>{if(f.closest('section').style.display==='none')return
const w=e=>Math.round(e.getBoundingClientRect().width*10)/10
f.querySelectorAll('.nm,.trunc').forEach(e=>{if(e.scrollWidth>e.clientWidth+1||e.scrollHeight>e.clientHeight+1)out.push(f.id+': cut '+e.textContent.slice(0,24))})
f.querySelectorAll('span.nowrap').forEach(e=>{const p=e.parentElement;if(e.scrollWidth>p.clientWidth)out.push(f.id+': wide '+e.textContent)})
const sl=f.querySelector('.slist');if(sl)out.push(f.id+': list '+sl.clientHeight)})
document.body.dataset.report=out.join(' | ')})`
writeFileSync(new URL('mockup.html', import.meta.url), `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Setlists: mockups</title><style>${css}</style><body>
${Object.entries(groups).map(([id, h]) => `<section id="${id}">${h}</section>`).join('\n')}<script>${js}</script></body></html>
`)

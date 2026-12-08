# ClickPocket on ztk: a second opinion

Notes from 2026-11-30, written by OpenCode (DeepSeek V4.1 Flash) after reading
<https://beetlebug.org/ztk/agents/> and the related ztk docs: overview, embed in
Zig, runtimes, iOS features, iOS limits, and `llms-full.txt`.

This is an independent read, not a replacement for
[`docs/ztk/ztk-port.md`](ztk-port.md) on the `doc/ztk-port` branch. That document
reaches the same conclusion; the updates here are noted below.

## Short version

As a fun UI/agent experiment, yes. As a replacement for the ClickPocket app
right now, probably not: ztk is a GUI toolkit with no audio layer, and audio is
the part of ClickPocket that actually matters.

The port is roughly 20% UI and 80% audio. ztk can draw the screens. It cannot
play the click.

## What is genuinely attractive

- **The agent workflow is real, and better than Xcode for UI iteration.**
  `ztk::snapshot`, `ztk::tree`, `ztk::inject`, `ztk::debug diff`, `--headless`,
  and `--mcp` let an agent build a screen, screenshot it, click it, and diff it
  with no simulator and no display. For ClickPocket's dense screens (step grid,
  beat dots, faders), that is a good test loop.
- **The UI maps well.** Canvas, CSS, animations, per-finger touch events
  (`<<TouchBegan>>`, `<<TouchMoved>>`, `<<TouchEnded>>`), and 60 fps are enough
  for the pads, the step grid, the hardware-key themes, the Synthwave glow, and
  the full-screen numeral. The themes are CSS-friendly.
- **One script runs on macOS, iOS, Android, and the web.** A desktop or web
  ClickPocket would be a genuinely nice extra, especially as a practice or
  design tool.
- **Files and lifecycle are covered.** `tk appdata`, `<<AppBackground>>`,
  safe-area insets, Dynamic Type, and VoiceOver are all there.

## The blocker

**Native ztk has no audio.** The docs list no audio capability; the full
`--allow` list is `package`, `interp`, `event`, `socket`, `exec`, `random`,
`env`, `sqlite`, and `thread`. The games on the site have sound only in the
browser, through the Web Audio API; the native host explicitly plays no sound
(`llms-full.txt`: "The native host plays no sound"). Tk's `bell` is the system
beep.

That is the hard 80% of ClickPocket:

- `Engine/Sequencer.swift` is a sample-accurate render thread: no allocation, a
  lock-try handoff, frame-exact scheduling, choke groups, the gap click, and a
  playhead clock.
- `Sounds/SoundBank.swift` decodes and resamples samples into a flat PCM table
  the render thread reads.
- `Sounds/Synth.swift` synthesizes the click sounds and the electronic kit.
- Plus `AVAudioSession`, background playback, interruptions, route changes, and
  lock-screen controls.

ztk's `after 16` UI loop is nowhere near a metronome clock. The only viable
shape is a native audio callback with its own clock, exposed to Tcl as commands
such as `click::start`, `click::setTempo`, and `click::position`. That is
doable, but it is writing a native module, not a Tk app.

Other realities:

- **A custom runtime is required.** The prebuilt iOS runtime is just `ztk`.
  Native commands need a runtime built from Zig (`it.register`), and the Zig API
  "can change in any release." `ztk bundle --runner FILE` can package a custom
  runtime, so this is possible, just fragile.
- **iOS background audio is unverified.** `--ios-plist` can add
  `UIBackgroundModes`, and a custom runtime could configure `AVAudioSession`,
  but the docs only say iOS may stop a background app. This is the
  make-or-break unknown for a practice tool.
- **Fonts.** On iOS, ztk draws text itself with bundled TrueType fonts; the
  system fonts are not available, and CFF/variable fonts are left out. Orbitron
  is fine; Gill Sans, Helvetica Neue, and Avenir would need file equivalents or
  design compromises.
- **A hybrid Swift engine is possible but awkward.** The existing Swift engine
  could be linked into a custom Zig runtime through a C ABI. That keeps the
  engine, but keeps an Xcode/Swift build, adds a fragile bridge, and helps only
  iOS, so it loses the desktop/web payoff.

## Options

| Option | What it is | Effort | Risk | Payoff |
| --- | --- | --- | --- | --- |
| **A. UI sketch** | Tcl/Tk port of the screens, no real audio (visual playhead, maybe system beep) | 1–2 days | Low | Fun; agent-checkable UI; desktop/web preview |
| **B. Real port** | Rewrite engine, bank, and synth in Zig over a cross-platform audio backend; expose native commands | 3–6 weeks | High | One codebase on Mac/iOS/web; a real click everywhere |
| **C. Hybrid iOS** | ztk UI + existing Swift engine through a C ABI in a custom runtime | 2–4 weeks | High | Keeps the engine, but iOS only and two build systems |
| **D. Leave it** | Keep Swift; use ztk for a separate toy or design lab | ~0 | None | No risk; no port |

**Recommendation:** do A first, time-boxed. It is cheap, fun, and tells you
whether the UI and the agent loop feel good. Treat B as a separate experiment
only if you are excited about rewriting the engine in Zig and ztk's audio story
improves. C is the worst of both worlds unless iOS-only is acceptable.

A useful side move: open a ztk Discussion asking for a native audio capability.
The project is explicitly AI-driven and fast-moving, and that is exactly the
kind of request its process is set up to consider.

## A concrete first spike

Without touching the app, scaffold `prototype/ztk/`:

- `clickpocket.tcl` — Rosewood tokens in CSS, the Click screen (meter, BPM,
  beat row, subdivision and swing, Tap and Play), a fake 60 fps playhead, and a
  canvas step grid and pad grid.
- `check.tcl` — drives it with `ztk::inject`, checks the tree, and writes
  headless screenshots.
- Run it on macOS first (`brew install beetlebugorg/tap/ztk`), then try
  `ztk --ios` in the Simulator.

That answers the practical questions — custom font loading, touch handling,
canvas performance, safe areas — in a day, and gives you something to look at.
If it feels good, the next decision is whether the audio engine gets ported to
Zig.

## Updates to the earlier assessment

The earlier `docs/ztk/ztk-port.md` said the docs had no audio capability, with the
caveat that only part of `llms-full.txt` had been read. This read is broader
and confirms it: there is no audio command, and the native game host plays no
sound — the web host uses the Web Audio API. This document also adds:

- the custom-runtime path (`it.register` plus `ztk bundle --runner`);
- the font constraint on iOS (bundled TrueType only, no system or CFF fonts);
- the iOS background-audio question as the key unknown;
- the agent workflow as a genuine reason to do the UI sketch anyway.

## Sources

- <https://beetlebug.org/ztk/agents/>
- <https://beetlebug.org/ztk/overview/>
- <https://beetlebug.org/ztk/embedding/>
- <https://beetlebug.org/ztk/runtimes/>
- <https://beetlebug.org/ztk/platforms/ios/>
- <https://beetlebug.org/ztk/platforms/ios/features/>
- <https://beetlebug.org/ztk/platforms/ios/limits/>
- <https://beetlebug.org/ztk/llms-full.txt>

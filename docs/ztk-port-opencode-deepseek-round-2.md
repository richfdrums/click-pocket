# ClickPocket on ztk: the audio module reply

A transcript of an exchange on 2026-12-01 between the ClickPocket project and
OpenCode (DeepSeek V4.1 Flash), after the ztk author pointed at
<https://beetlebug.org/ztcl/modules/audio/>.

The first message quotes an earlier assessment, written before the audio module
was known.

---

## You

Ok, you said this: "A useful side move: open a ztk Discussion asking for a
native audio capability. The project is explicitly AI-driven and fast-moving,
and that is exactly the kind of request its process is set up to consider."

Well, the author of ztk is a good friend of mine, so I opened a discussion with
him :-)

I pointed him at your MD file. This was his reply:
<https://beetlebug.org/ztcl/modules/audio/>

Thoughts?

---

## OpenCode (DeepSeek V4.1 Flash)

That link is not a rebuttal — it's the missing half of the port. I read the
module page **and** the design doc it points to (`docs/dev/audio-engine.md`).
The design is essentially ClickPocket's engine, generalized, and it says out
loud that it's for "apps such as a metronome or a practice app."

I was right about the blocker as of the docs I read. Your friend has already
designed past it.

### What the design actually is

The doc's own example is a 4/4 metronome with an accent, a tempo change exactly
on bar 9, and `-gap {4 2}` — play 4 bars, mute 2. That is ClickPocket's feature
list.

The mapping is almost embarrassing:

| ClickPocket | ztcl audio engine |
| --- | --- |
| `Pattern` / `Pattern.Event` | `pattern TRACKS` with `X`, `x`, `.`, numeric gains, per-step tick offsets |
| `Sequencer` frame clock | engine frame clock on the audio thread; 960 ticks/quarter, 32.32 fixed point, no drift |
| `setTempo` | `tempo P BPM -bar N` (exact at the downbeat) |
| Swing | `-swing` |
| `Gap` | `-gap {play mute}` |
| Basic-click accent/normal/ghost/mute | tracks + numeric step gains |
| `SoundBank` velocity layers + takes | `-layers {0.5 {soft1.wav soft2.wav} …}` with round-robin |
| Hi-hat choke | `-choke GROUP`, 8 ms fade |
| `currentPosition()` with output latency | `position -heard`, `-lead`, `{route …}` |
| `SequencerTests` | `-device offline` + `render` → deterministic bytes, hashable on every platform |
| `AVAudioSession`, interruptions, routes | `-session`, `{interruption …}`, `{route …}` |
| Lock screen / remote commands | `-nowplaying`, `{remote play}` (stage 4) |

It even keeps the things I assumed a Tk toolkit would get wrong: the audio
callback allocates nothing and takes no locks; commands go through an SPSC ring
and apply at an exact frame; pattern swaps apply at the next step without
replaying a hit; tempo changes are exact; the screen reads the *heard* frame,
not the event time. That is a more rigorous version of what ClickPocket already
does.

### What is implemented today

Be precise about "audio exists," because the module page is honest about this:

- **Stage 1 is here**: the offline engine (`configure -device offline`, `load`,
  `play -at FRAME`, `position`, `render`). It works everywhere, including tests,
  with no sound card. That's genuinely useful now.
- **Patterns and tempo changes are stage 2.** The `pattern`/`tempo` API in the
  design doc is not in the module's current command table yet.
- **iOS/macOS CoreAudio is stage 3.** Today the platforms table says iOS and
  macOS give `ZTCL AUDIO UNAVAILABLE`; Android has an OS `MediaPlayer` (fine for
  a ding, not for a click).
- **Background, Now Playing, interruptions, routes are stage 4.**
- **Desktops and web are stage 5.**

So the honest statement is: *the design is a direct fit, stage 1 is testable
now, and the iOS sound card is the critical path.* That is a scheduling
dependency, not a design dead end.

### What this does to the options

The hybrid Swift plan is dead — no C ABI, no two build systems. Option B
(rewrite the engine in Zig) is also dead: the engine is being written for us,
and better generalized.

The real option now is: **become the reference app for the engine.** Port the
UI and the Tcl pattern layer; let ztcl own the audio thread, clock, latency,
sessions, and tests. The work becomes:

- Tcl procs that turn `BasicClick` settings into `TRACKS` (levels → gains,
  grouping → accents, subdivisions → tracks, swing → `-swing`, gap → `-gap`).
- The step grid / pad grid editing that tracks list.
- The UI/themes in Tk/CSS (still the bulk of the work).
- Library (`ztcl::json`, `tk appdata`), file import, then network import later.
- Device testing on iPhone once stage 3 lands.

If stages 2–4 land, a faithful port is plausibly **1–2 weeks**, not 3–6. Today,
a UI + offline-test prototype is a few days and is worth doing because it
doubles as feedback on his API.

### What I'd ask him

The design is 95% there for ClickPocket. The gaps I'd raise:

1. **Two-bar patterns.** ClickPocket's grooves are a 1–2 bar cycle. Does
   `-loop BARS` or a longer `TRACKS` express a two-bar cycle as one pattern, or
   do we alternate two patterns?
2. **Per-track choke in patterns.** `play -choke` exists; the pattern tracks
   need the same for hi-hats.
3. **Sample formats.** The built-in kit is CAF today. Is `load` WAV-only on the
   engine path, or does the iOS host decode CAF/MP3/AAC too? Converting to WAV
   is easy, but worth knowing.
4. **Swing mapping.** ClickPocket stores 0.5–0.75 ("off-step ratio"); ztcl's
   `-swing` is 0–0.5 ("delay as a fraction of a step"). The mapping is
   `ztcl = cp - 0.5`, but I'd confirm 16th-note behavior (does it delay the 2nd
   and 4th 16ths within each 8th?).
5. **Display-frame callback.** The numeral wants `position -heard` at
   `CADisplayLink` rate; `after 16` is visually late. Section 11 already lists
   this as a separate item — just confirm it's on the list.
6. **Background bundle key.** Stage 4 says `allow audio` with `background`; I'd
   confirm `ztk bundle` writes `UIBackgroundModes` and that the session survives
   lock.
7. **Import.** `ztcl::json` helps `.stemstudio`; Bonjour discovery over
   `--allow socket` may not exist. I'd defer network import and ship file
   import first.

### My revised take

This turns "fun experiment" into "credible port with a clear dependency." If
he's building the engine anyway, ClickPocket is the ideal stress test: real
tempo range, odd meters, swing, gap, choke, layers, background audio, lock
screen, and a screen that must line up with the ear. Offer it to him as the
reference app.

The remaining risks are now ordinary port risks — theme fidelity, fonts (iOS
still has no system fonts; bundled TrueType only), display-frame smoothness,
background/lock-screen integration — not "the toolkit can't play a click."
That's a much better place to be.

---

## Update: the swing mapping is confirmed (2026-12-01)

Point 4 above is resolved. Jeremy's agent asked whether the conversion is
`2 × (r − 0.5)` or `r − 0.5`. The first is correct.

ClickPocket's stored value is `r`, the position of the off-step within its
pair, as a fraction of the pair: 0.5 straight, 0.667 triplet, 0.75 hard. So:

```
ztcl -swing = 2 × (r − 0.5)
```

`r − 0.5` would move the off-step only half as far.

Evidence from the code:

- `BasicClick.swing` defaults to `0.5`, and `BasicClick.swingRange` is
  `0.5...0.75` (`ClickPocket/Engine/BasicClick.swift`).
- `Steps.offset(_:of:swing:)` applies it directly as the off-step's position:
  - **2 steps (8ths):** `[0, swing]`, so the off-8th sits at `r` of the pulse.
  - **4 steps (16ths):** `[0, swing * 0.5, 0.5, 0.5 + swing * 0.5]`, so each
    adjacent pair of 16ths uses the same `r` within its 8th.
- The UI shows it as a percentage of the pair, `(swing * 100)%`: 50% straight,
  67% triplet, 75% hard (`SwingAmount`).

| ClickPocket `r` | ztcl `-swing` = `2(r − 0.5)` | off-step position = `0.5 + s/2` |
| --- | --- | --- |
| 0.500 | 0.000 | 0.500 (straight) |
| 0.583 | 0.167 | 0.583 |
| 0.667 | 0.333 | 0.667 (triplet) |
| 0.750 | 0.500 | 0.750 (hard) |

For 16ths, ztcl's steps land at `0`, `1/4 + s/4`, `1/2`, `3/4 + s/4`;
pair-relative that is `0.5 + s/2 = r` for both the 2nd and 4th 16th, which
matches ClickPocket's `[0, r/2, 0.5, 0.5 + r/2]`. One conversion covers both
8ths and 16ths.

If the issue's table says `r − 0.5`, it should say `2 × (r − 0.5)`.

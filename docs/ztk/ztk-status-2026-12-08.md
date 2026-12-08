# ClickPocket on ztk: status

**2026-12-08** · [ClickPocket tracker](https://github.com/richfdrums/click-pocket/issues)

A short status note on the three items we filed, what beta.14 changed, and where
the prototype stands.

## The three tickets

| Issue | What | State |
| --- | --- | --- |
| [#7](https://github.com/richfdrums/click-pocket/issues/7) | `ztcl::audio load -layers` (velocity layers + round-robin) | closed; done in beta.14 |
| [#8](https://github.com/richfdrums/click-pocket/issues/8) | `ztcl::audio cget -lead` | closed; done in beta.14 |
| [#9](https://github.com/richfdrums/click-pocket/issues/9) | ztk audio host table on iOS/macOS; background bundle key | closed; done in beta.14 |

All three were filed on Dec 5 with no replies. beta.14 implements them, we
verified the result on macOS and in the iOS Simulator, and closed them.

## Verified on beta.14

Homebrew caught up on Dec 8, so we upgraded both tools from beta.10 to
1.0.0-beta.14 and ran the spike:

- `ztcl --allow audio,event,file,channels prototype/ztk/check.tcl` → **27
  tests, 0 failed**, unchanged.
- `load -layers` with four WAVs: two soft hits differ (round-robin), and a
  hard gain picks the hard layer.
- `cget -lead`: 0 with `-device offline`; 11 ms with `-device default`
  (48 kHz, latency 11 ms).
- A 4/4 pattern played in real time on the default output, and
  `position -heard` reached 2198.5 ms.
- `ztk --headless --clock real --allow audio` opens the same device
  (`rate=48000 latency=11 lead=11`), so ztk fills the CoreAudio table.

## ztk#660 is closed

`ztk::game loop -draw SCRIPT` runs SCRIPT once at each display frame, from the
backend's frame callback, with no `after` timer. The screen reads the audible
beat there:

```tcl
proc draw {frac} {
    set at [ztcl::audio position -heard $::pattern]
    .c itemconfigure beat -text [dict get $at beat]
}
ztk::game loop -draw draw
```

So there is no upstream dependency left for the screen.

## The prototype now

- **The click**: `click.tcl` turns `BasicClick` into `TRACKS`; 27 offline tests
  cover the levels, exact beat frames, swing, gaps, a tempo change, and
  determinism.
- **The groove**: `groove.tcl` turns `Groove` into `TRACKS` — six pads, one
  resolution, one or two bars, and a velocity per hit. The velocity gain goes on
  the step (`load -layers` picks the layer), the pad volume on the track's
  `-gain`, and the pad's choke group on `-choke`. `groove-check.tcl` adds 79
  offline tests, including choke cut versus keep, and a quiet layered pad that
  still reaches 14, 74, and 254 crossings for its 300, 900, and 2,700 Hz
  layers.
- **The screen**: `screen.tcl` is the first ztk screen, a canvas with the beat
  numeral and a Start/Stop button. The numeral is the heard beat.
  `ztk --headless ... screen.tcl test` and the same test in the iPhone 17
  Simulator both read bar 2, beat 1 after 2.1 s. In the app,
  `--allow audio,event` is what turns on the engine.

The details and commands are in `prototype/ztk/README.md`.

## What is left

1. A physical iPhone: the Simulator path works, but an app on hardware needs an
   Apple Development identity and a provisioning profile, and the audio wants a
   real device test (latency, background session, route changes).
2. Samples: `SoundBank` decodes CAF; ztcl's `load` also reads WAV, and MP3/AAC
   or Ogg through the host decoder.
3. Editing: the velocity cycle and the meter/bar/resolution conversions are UI
   state in `Groove.swift`, not part of `pattern()`.

## Background

The spike is in `prototype/ztk/` in our repo. `click.tcl` turns ClickPocket's
`BasicClick` into the `TRACKS` list of `ztcl::audio pattern`, `groove.tcl` does
the same for `Groove`, and `screen.tcl` draws them with ztk. The earlier
write-ups are `docs/ztk/ztk-port-round-3.md` and the two round-2 notes.

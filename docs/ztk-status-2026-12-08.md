# ClickPocket on ztk: status

**2026-12-08** · [ClickPocket tracker](https://github.com/richfdrums/click-pocket/issues)

A short status note on the three items we filed, what beta.14 changed, and what
is left on our side.

## The three tickets

| Issue | What | State |
| --- | --- | --- |
| [#7](https://github.com/richfdrums/click-pocket/issues/7) | `ztcl::audio load -layers` (velocity layers + round-robin) | open; done in beta.14 |
| [#8](https://github.com/richfdrums/click-pocket/issues/8) | `ztcl::audio cget -lead` | open; done in beta.14 |
| [#9](https://github.com/richfdrums/click-pocket/issues/9) | ztk audio host table on iOS/macOS; background bundle key | open; done in beta.14 |

All three were filed on Dec 5 with no replies. beta.14 implements them, and we
verified the result on macOS; we can close them.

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
backend's frame callback, with no `after` timer. The shape for the beat numeral
is:

```tcl
proc draw {frac} {
    set at [ztcl::audio position -heard]
    .c itemconfigure beat -text [expr {int($at * $::bpm / 60.0) % 4 + 1}]
}
ztk::game loop -draw draw
```

So there is no upstream dependency left for the screen.

## Next on our side

1. Add `-layers` to the groove generator, for full `SoundBank.resolve` parity.
2. Build the first ztk screen on `ztk::game loop -draw`.
3. Test on an iPhone.

## Background

The spike is in `prototype/ztk/` in our repo. `click.tcl` turns ClickPocket's
`BasicClick` into the `TRACKS` list of `ztcl::audio pattern`, and `check.tcl`
asserts exact beat frames, swing, gaps, tempo changes, and determinism offline,
with no sound card. The earlier write-ups are `docs/ztk-port-round-3.md` and the
two round-2 notes.

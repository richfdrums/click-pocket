# ClickPocket on ztk: status

**2026-12-08** · [ClickPocket tracker](https://github.com/richfdrums/click-pocket/issues)

A short status note on the three items we filed, what beta.14 changed, and what
is left on our side.

## The three tickets

| Issue | What | State | Replies |
| --- | --- | --- | --- |
| [#7](https://github.com/richfdrums/click-pocket/issues/7) | `ztcl::audio load -layers` (velocity layers + round-robin) | open | none |
| [#8](https://github.com/richfdrums/click-pocket/issues/8) | `ztcl::audio cget -lead` | open | none |
| [#9](https://github.com/richfdrums/click-pocket/issues/9) | ztk audio host table on iOS/macOS; background bundle key | open | none |

All three were filed on Dec 5 and have had no comments since.

## beta.14 covers them

ztcl and ztk 1.0.0-beta.14 (Dec 8) implement the substance of all three:

- **#7** — `load -layers` is in, as designed:
  `-layers {0.5 {soft1.wav soft2.wav} 1.0 {hard1.wav hard2.wav}}`. The step's
  gain picks the layer, the recordings of a layer play in turn, and a track's
  `-gain` only scales the sound.
- **#8** — `cget -lead` gives the render lead, and `position -heard` subtracts
  it, so a beat on the screen lines up with the sound.
- **#9** — `ztcl::audio configure -device default` plays on macOS and iOS (ztk
  fills the CoreAudio host table), and `ztk bundle --background audio` writes
  `UIBackgroundModes = audio`.

So we are no longer blocked on the engine side. The remaining step is ours:
upgrade past beta.10 and re-verify.

## Homebrew is one release behind

As of today the tap has beta.13, not beta.14:

```
beetlebugorg/tap/ztcl  1.0.0-beta.13
beetlebugorg/tap/ztk   1.0.0-beta.13
```

The audio changes landed in beta.14, so a plain `brew upgrade` does not get
them yet. We will either wait for the tap or build beta.14 from source.

## Still open

- **ztk#660** — a callback at each display frame, for a script that draws from a
  clock. This is the one real remaining dependency, and it only matters for
  driving the on-screen beat numeral at display rate. `ztk::scene`'s
  `animate -fps` (beta.13) may be a workable interim.

## Next on our side

1. Move the spike from beta.10 to beta.14 and re-run the 27 offline tests.
2. Try live `-device default` playback and check `position -heard` / `-lead`.
3. Add `-layers` to the groove generator, for full `SoundBank.resolve` parity.
4. Build the first ztk screen once #660 (or the `animate` interim) is settled.

## Background

The spike is in `prototype/ztk/` in our repo. `click.tcl` turns ClickPocket's
`BasicClick` into the `TRACKS` list of `ztcl::audio pattern`, and `check.tcl`
asserts exact beat frames, swing, gaps, tempo changes, and determinism offline,
with no sound card. The earlier write-ups are `docs/ztk-port-round-3.md` and the
two round-2 notes.

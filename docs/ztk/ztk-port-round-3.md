# ClickPocket on ztk, round 3: the engine is real

Notes from 2026-12-05, after ztcl 1.0.0-beta.10. This replaces the "what is
implemented today" section of
[`ztk-port-opencode-deepseek-round-2.md`](ztk-port-opencode-deepseek-round-2.md).

## The release

The audio engine went from stage 1 to stages 1 and 2 in five days:

| Release | Date | Audio |
| --- | --- | --- |
| beta.6 | Dec 1 | First device APIs: `ztcl::audio` and the engine |
| beta.7 | Dec 2 | The sequencer: `pattern`, `tempo`, swing, gaps, per-track choke |
| beta.8 | Dec 3 | The CoreAudio device of macOS and iOS in the engine; WASAPI default; session events |
| beta.9 | Dec 4 | — |
| beta.10 | Dec 5 | — |

The module page now documents the whole surface: `configure`, `cget`, `load`,
`unload`, `play`, `pattern`, `tempo`, `stop`, `position -heard`, `render`, and
`info`, with `-tempo`, `-meter`, `-subdivision`, `-swing`, `-accent`, `-loop`,
`-gap`, `-countin`, `-in`, and `-at`.

What "released" means precisely:

- **Stage 1, the offline engine, works everywhere.** `configure -device
  offline`, `load`, `play`, `render`, `position`, `info`. No sound card.
- **Stage 2, the sequencer, works everywhere.** Patterns, tempo changes, swing,
  gaps, count-in, per-track choke, beat events.
- **The device `default` works on Windows only.** On macOS and iOS the engine
  has the CoreAudio device (beta.8), but the standalone `ztcl` program does not
  fill the host table. Checked on this Mac:

  ```
  $ ztcl --allow audio,event default-device.tcl
  ERROR: the audio device is not available on this platform
  OPTIONS: ZTCL AUDIO UNAVAILABLE
  ```

  ztk fills that table on iOS and macOS (design section 9), so this is a
  runtime dependency, not a design dead end.

- **The ztk side is plumbed for the offline engine.** Checked on this Mac:

  ```
  $ ztk --headless --allow audio,event ztk-audio.tcl
  ztcl::audio: ::ztcl::audio
  offline engine ok, rate 48000
  sound: sound1
  ```

  So a ztk app can grant `audio` and use `load`, `pattern`, and `render`
  today. What it cannot do yet is play on the sound card.

## What the spike proves

[`prototype/ztk/`](../prototype/ztk/) holds a Tcl port of `BasicClick`:

- `click.tcl` turns a `BasicClick`-shaped config into the `TRACKS` list of
  `ztcl::audio pattern`.
- `check.tcl` renders with `-device offline` and asserts the frames.

```sh
ztcl --allow audio,event,file,channels prototype/ztk/check.tcl
# 27 tests, 0 failed
```

`click::tracks` is the whole port of `BasicClick.pattern()`. There is no
translation layer in Swift or Zig.

The tests assert:

- The default levels of 4/4, 6/8, and 7/8 (2+2+3), and the ghost gain of 0.35.
- Exact beat frames at 120 BPM: 0, 24,000, 48,000, 72,000 at 48 kHz.
- The tick clock of 7/8 at 210 BPM: 0, 13,714, 27,428, 41,142, 54,857,
  68,571, 82,285.
- Straight and swung 8ths and 16ths, and that triplets stay straight.
- A tempo change exactly on the downbeat of bar 2.
- `-gap {1 1}`: four onsets in the playing bars, none in the muted ones.
- Two renders of the same script are byte-identical.

## The mapping, confirmed in code

| ClickPocket | ztcl |
| --- | --- |
| `meter.beats` / `meter.unit` | `-meter BEATS/UNIT` |
| `subdivision.stepsPerPulse` | `-subdivision N` |
| `swing` 0.5 to 0.75 | `-swing 2 × (r − 0.5)` |
| `levels[pulse]` | a numeric gain on the step at that pulse |
| `accent` / `beat` / `subdivisionVoice` | one track each |
| `ghostGain` 0.35 | the ghost step is `0.35 × beat.volume` |
| `Pattern.length` | the step count of the tracks, `-bars` for more |
| `Gap {play mute}` | `-gap {play mute}` |

Two details the spike settled:

- **Swing is one number for the whole grid.** `S = 2 × (r − 0.5)` gives
  ClickPocket's `[0, r/2, 0.5, 0.5 + r/2]` at `-subdivision 4`, and `[0, r]` at
  `-subdivision 2`. The rendered onsets match to the frame.
- **Triplets must not swing.** `Subdivision.swings` is true only for 2 and 4
  steps. The generator passes no `-swing` for 1 or 3, because ztcl would delay
  every second triplet.

One API detail cost an hour: `TRACKS` is a **flat** list of `SOUND STEPS`
pairs, as a dict (`SOUND STEPS SOUND STEPS ...`). A list of two-element lists
is rejected with `bad track "sound1 {...}"`. The docs' phrase "a list of SOUND
STEPS pairs, as a dict" is accurate but easy to read the other way.

## The seven questions

| # | Question | State |
| --- | --- | --- |
| 1 | Two-bar patterns | **Answered.** A track can hold several whole bars; a shorter track repeats inside the cycle of the longest one. One pattern, no alternation. |
| 2 | Per-track choke | **Answered.** `[list $open -choke 1 -gain 0.6] {. . . . . . . X}`. |
| 3 | Sample formats | **Answered by the reference, not by the release.** The reference says WAV is decoded in ztcl on every host, CAF on iOS and macOS, and MP3, AAC, and Ogg through the host decoder. Measured later, every released beta through beta.16 loads WAV only; the host decoder is on `main` (ztcl#2058). See [`ztk-status-2026-12-09.md`](ztk-status-2026-12-09.md). |
| 4 | Swing mapping | **Answered and tested.** `-swing = 2 × (r − 0.5)`. |
| 5 | Display-frame callback | **Open.** ztk#660. The numeral still wants `position -heard` at display rate. |
| 6 | Background bundle key | **Open.** Stage 4, ztcl#1141. `configure -nowplaying` is in the surface, but background audio and the `UIBackgroundModes` key are not. |
| 7 | Import | **Unchanged.** `ztcl::json` first; peer discovery later. |

## New gaps

- **`-layers` is not in the released `load`.** The design doc (section 4) has
  velocity layers with round-robin, which is exactly `SoundBank.resolve`. The
  module page's `load` takes `FILE`, `-data`, or `-wave`, and no `-layers`.
  Without it, a groove's soft/medium/hard hits map to gains but not to separate
  recordings.
- **`cget -lead` is missing.** The design's command table lists it, and
  `position -heard` depends on the render lead on a real device. The engine
  accepts `-command`, `-device`, `-interruption`, `-latency`, `-nowplaying`,
  and `-rate`, but not `-lead`.
- **`-nowplaying` is accepted but inert offline.** `configure -nowplaying
  {title T artist A}` stores the dict and `cget` gives it back, but stage 4
  does not set `MPNowPlayingInfoCenter` yet.
- **The bundle story is unverified.** A ztk app can grant `audio` today, but
  background play needs `UIBackgroundModes` `audio`. `ztk bundle --ios-plist
  FILE` can add the key by hand now; stage 4 is meant to write it from the
  project.
- **The standalone macOS host is not wired.** The CoreAudio device is in the
  engine, but only Windows fills the host table today.

## Tickets

Filed in this repository, for Jeremy and his agents to pick up with the access
they already have:

- [#7](https://github.com/richfdrums/click-pocket/issues/7) — ztcl `load -layers` (velocity layers and round-robin)
- [#8](https://github.com/richfdrums/click-pocket/issues/8) — ztcl `cget -lead`
- [#9](https://github.com/richfdrums/click-pocket/issues/9) — the ztk audio host table and the background bundle key

The bodies are also in [`ztk-issues/`](ztk-issues/).

## What this does to the plan

The port is now an ordinary port. The engine, clock, swing, gap, choke, tempo
map, and determinism are ztcl's; ClickPocket supplies the model and the
screens. The reference-app offer stands, and the spike is the first artifact
for it.

Next, in order:

1. A groove generator on the same `TRACKS` shape, with `-choke`, once
   `-layers` lands or with gains alone until then.
2. A ztk screen for the basic click, driven by `position -heard` when ztk#660
   lands.
3. A device test on an iPhone when ztcl stage 3 reaches the ztk runtime.

## Sources

- <https://beetlebug.org/ztcl/modules/audio/>
- <https://github.com/beetlebugorg/ztcl/blob/main/docs/dev/audio-engine.md>
- <https://github.com/beetlebugorg/ztcl/releases>
- <https://beetlebug.org/ztk/security/>

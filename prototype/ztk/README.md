# ClickPocket on ztk: the BasicClick spike

A Tcl port of ClickPocket's basic click, built on `ztcl::audio` (the offline
engine, the sequencer, and the live CoreAudio output). It exists to answer one
question: does ClickPocket's model fit the ztcl pattern API without a
translation layer in Swift or Zig?

It does. `click::tracks` is the whole port of `BasicClick.pattern()`.

## Run it

Install ztcl (beta.14 or later):

```sh
brew install beetlebugorg/tap/ztcl
```

Then, from the repository root:

```sh
ztcl --allow audio,event,file,channels prototype/ztk/check.tcl
```

The tests render with `-device offline`, so they need no sound card and give
the same frames on every platform. The output is one line per assertion and
`27 tests, 0 failed`.

## Hear it

On beta.14 the live device plays on macOS and iOS, so you can drive it
directly:

```tcl
ztcl::audio configure -device default
set s [ztcl::audio load -wave sine -freq 1000 -length 30 -decay 25 -sustain 0]
set p [ztcl::audio pattern [list $s {0.6 . 0.6 . 0.6 . 0.6 .}] \
    -tempo 120 -meter 4/4 -subdivision 2 -in 0]
after 2200
ztcl::audio stop $p
```

Or render a WAV and play it with `afplay` — this works on every platform, with
no sound card:

```sh
ztcl --allow audio,event,file,channels --tclsh prototype/ztk/demo.tcl /tmp/click.wav 4000
afplay /tmp/click.wav
```

`demo.tcl` builds a 4/4 click at 120 BPM with 8th subdivisions and triplet
swing. Pass a different length in milliseconds as the second argument. `--tclsh`
is what gives the script its arguments; plain `ztcl script.tcl ...` reads every
word as a script file.

## What it does

`click.tcl` turns a `BasicClick`-shaped config into the `TRACKS` list of
`ztcl::audio pattern`:

```tcl
source prototype/ztk/click.tcl
ztcl::audio configure -device offline -rate 48000

set accent [ztcl::audio load -wave sine -freq 1500 -length 30 -decay 25 -sustain 0]
set beat   [ztcl::audio load -wave sine -freq 1000 -length 30 -decay 25 -sustain 0]
set sub    [ztcl::audio load -wave noise -length 20 -decay 15 -sustain 0]

set cfg [click::config -meter {7 8} -grouping {2 2 3} -subdivision 2 \
    -swing 0.667 \
    -accent [list $accent 1.0] -beat [list $beat 0.8] -sub [list $sub 0.6]]

set p [click::play $cfg -tempo 210 -gap {4 2}]
```

`click::play` passes `-tempo`, `-meter`, `-subdivision`, `-swing`, `-gap`,
`-loop`, `-countin`, `-in`, `-at`, and `-command` through to
`ztcl::audio pattern`.

## The mapping

| ClickPocket (`BasicClick.swift`) | ztcl |
| --- | --- |
| `meter.beats` / `meter.unit` | `-meter BEATS/UNIT` |
| `subdivision.stepsPerPulse` | `-subdivision N` |
| `swing` (0.5 to 0.75) | `-swing 2 × (r − 0.5)` |
| `levels[pulse]` | a numeric gain on the step at that pulse |
| `accent` / `beat` / `subdivisionVoice` | one track each |
| `ghostGain` 0.35 | the ghost step is `0.35 × beat.volume` |
| `Pattern.length` (pulses) | the step count of the tracks, `-bars` for more |
| `Gap {play mute}` | `-gap {play mute}` |

Two details matter:

- **Swing is one number for the whole grid.** ClickPocket stores `r`, where the
  off-step falls in its pair. ztcl delays the second step by `S` of a step, so
  `S = 2 × (r − 0.5)`. At `-subdivision 4` the steps land at `0`,
  `1/4 + S/4`, `1/2`, and `3/4 + S/4`, which is ClickPocket's
  `[0, r/2, 0.5, 0.5 + r/2]` exactly. One conversion covers 8ths and 16ths.
- **Triplets do not swing.** `Subdivision.swings` is true only for 2 and 4
  steps, so `click::swingFor` returns 0 for 1 and 3. ztcl would otherwise
  delay every second triplet.

`TRACKS` is one flat list of `SOUND STEPS` pairs, as a dict:
`SOUND STEPS SOUND STEPS ...`. Nested pairs are rejected with
`bad track "sound1 {...}"`.

## What the tests prove

- The default levels of 4/4, 6/8, and 7/8 (2+2+3), and the ghost gain.
- Exact beat frames at 120 BPM (0, 24,000, 48,000, 72,000 at 48 kHz) and the
  tick clock of 7/8 at 210 BPM (0, 13,714, 27,428, ...).
- Straight and swung 8ths and 16ths, and that triplets stay straight.
- A tempo change exactly on the downbeat of bar 2.
- `-gap {1 1}`: four onsets in the playing bars and none in the muted ones.
- Two renders of the same script are byte-identical.

The onset detector reads the rise of the envelope, so it lands 1 to 3 frames
after the scheduled frame; the tests allow 8 frames (0.17 ms). The beat
callback and the frame positions are exact.

## Verified on beta.14

- The 27 tests pass unchanged.
- `load -layers` round-robins the recordings of a layer and picks the layer
  from the step's gain.
- `-device default` opens on macOS at 48 kHz with an 11 ms latency and
  `cget -lead` of 11; `-device offline` gives `lead` 0.
- A pattern plays in real time on the default device, and `position -heard`
  follows it.
- `ztk --headless --clock real --allow audio` opens the same device, so ztk
  fills the CoreAudio table. The real clock keeps the event loop alive, so a
  test script should end with `exit`.

## What is left

- **Grooves** (`Groove.swift`): 6 pads, 2 bars, 3 velocities, per-pad choke.
  The same `TRACKS` shape holds it, and beta.14 has both pieces it needed:
  `load -layers` for velocity layers and round-robin, and `-choke` on a track.
  What is left is the generator.
- **Samples**: `SoundBank` decodes CAF today. ztcl's `load` reads WAV on every
  host, CAF on iOS and macOS, and MP3/AAC/Ogg through the host decoder.
- **The screen**: this is the engine, not the UI. ztk#660 is closed, and
  `ztk::game loop -draw SCRIPT` calls a script at each display frame, so a beat
  numeral can read `ztcl::audio position -heard` there.
- **A phone**: `-device default` now plays on iOS as well as macOS (beta.14),
  and `ztk bundle --background audio` writes `UIBackgroundModes`. Still to do:
  a test on a device.

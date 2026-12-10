# ClickPocket on ztk: the click and groove spike

A Tcl port of ClickPocket's two pattern types, `BasicClick` and `Groove`, and
the first ztk screen on top, all built on `ztcl::audio` (the offline engine, the
sequencer, and the live CoreAudio output). It exists to answer two questions:
does ClickPocket's model fit the ztcl pattern API without a translation layer
in Swift or Zig, and can a ztk screen drive it?

It does. `click::tracks` is the whole port of `BasicClick.pattern()`,
`groove::tracks` is the whole port of `Groove.pattern()`, and `screen.tcl`
drives both from `ztk::game loop -draw`.

## Run it

Install ztcl (beta.16 or later):

```sh
brew install beetlebugorg/tap/ztcl
```

Then, from the repository root:

```sh
ztcl --allow audio,event,file,channels prototype/ztk/check.tcl
ztcl --allow audio,event,file,channels prototype/ztk/groove-check.tcl
ztcl --allow audio,event,file,channels prototype/ztk/click-edit-check.tcl
ztcl --allow audio,event,file,channels prototype/ztk/groove-edit-check.tcl
ztcl --allow audio,event,file,channels prototype/ztk/samples-check.tcl
ztk --headless --fake-native ios --allow audio,event,file,channels \
    prototype/ztk/screen-native-ios.tcl test
```

The tests render with `-device offline`, so they need no sound card and give
the same frames on every platform. The output is one line per assertion:
`27 tests, 0 failed` for the click, `79 tests, 0 failed` for the groove,
`62 tests, 0 failed` for the click's editing model, `111 tests, 0 failed`
for the groove's, `48 tests, 0 failed` for the sample loader, and `14 checks,
0 failed` for the native iOS click. The groove suite writes three small WAVs
for its velocity-layer test and removes them again; both editing suites are
pure and need no device; the sample check builds its WAVs in Tcl and needs
nothing else.

## Run it as a project

`ztcl.project` makes this folder a ztk app: `screen.tcl` is the main script,
with `click.tcl` and `groove.tcl`, and the capabilities are in the file, so no
command needs `--allow`. From `prototype/ztk`:

```sh
ztk run                 # the screen
ztk run groove          # open on the grid
ztk run test            # the smoke test: 32 checks, 0 failed
ztk bundle              # Click-pocket.app for this Mac
```

The first `ztk run` asks for the capabilities on the terminal; `a` keeps the
answer until the code changes. With no terminal, give them with `--allow`.

The project also asks for background audio on iOS (`targets {ios {background
audio}}`), which puts `UIBackgroundModes` `audio` in the Info.plist. For the
Simulator, bundle and install the app:

```sh
ztk bundle --target aarch64-ios-simulator --yes
xcrun simctl install booted Click-pocket.app
xcrun simctl launch booted org.ztk.clickpocket groove
```

Four limits of beta.16:

- `ztk --ios run` is not there yet: `--ios` reads `run` as a script name. The
  `--ios script.tcl` form in "The screen" still works, with `--allow`.
- A bundled app reads `test` and `run` as subcommands of ztk, not as words
  for the script, so the bundled app cannot run the smoke test; `groove` works.
- The Mac and the Simulator bundles have the same name. Remove
  `Click-pocket.app` before you build the other one, or codesign fails.
- `ztk test` gives a test file no `ztcl::audio`, so the suites stay ztcl
  scripts and the project has no `tests` key.

## On an iPhone

The project's id is `local.clickpocket.ztk`, so the app installs next to the
Swift ClickPocket (`local.clickpocket.app`) and does not replace it. Signing
uses the same Apple Development certificate as the Swift app, and a profile
that covers the id: building any Xcode app with that id once (automatic
signing, `xcodebuild -allowProvisioningUpdates`) makes one in
`~/Library/Developer/Xcode/UserData/Provisioning Profiles`. The team's
wildcard profile ("iOS Team Provisioning Profile: *") works, because the app
claims no special entitlement.

On beta.16 the bundled app does not start on our iPhone 15 Plus until its
segments are padded to whole pages (`pad-segments.py`, below;
[ztk#1926](https://github.com/beetlebugorg/ztk/issues/1926) has the details).
ztk `main` pads them in `ztk bundle` (ztk#1927); see "With ztk from source"
below. From `prototype/ztk`, with `PROFILE` the profile file and `DEVICE` the
phone's id from `xcrun devicectl list devices`:

```sh
ztk bundle --target aarch64-ios -o ClickPocket.ipa \
    --ios-identity "Apple Development" --ios-profile "$PROFILE" --yes
rm -rf build-ios && mkdir build-ios && unzip -q ClickPocket.ipa -d build-ios
python3 pad-segments.py build-ios/Payload/click-pocket.app/click-pocket
codesign -d --entitlements - --xml build-ios/Payload/click-pocket.app \
    > build-ios/entitlements.plist
codesign -f -s "Apple Development" --entitlements build-ios/entitlements.plist \
    build-ios/Payload/click-pocket.app
xcrun devicectl device install app --device "$DEVICE" build-ios/Payload/click-pocket.app
xcrun devicectl device process launch --device "$DEVICE" local.clickpocket.ztk
```

If the launch fails right after the install, unlock the phone and launch
again.

**On beta.16, turn Silent mode off.** Beta.16's ztcl plays in the audio
session the app has, and iOS's default session is muted by Silent mode; the
Swift app sets `.playback`, which is not. ztcl's stage 4 (ztcl#1141, on
`main`) plays in `playback` by default, so a build from source needs neither
this nor the padding.

### With ztk from source

The fixes after beta.16 (padded segments, the audio session, the host
decoder, and the native slider) are on ztk `main`. To build it (Zig 0.17 from
Homebrew, and Xcode), next to this repo, from the repo root:

```sh
git clone https://github.com/beetlebugorg/ztk ../ztk
(cd ../ztk && zig build -Doptimize=ReleaseFast &&
    zig build runtimes -Doptimize=ReleaseFast \
        -Druntime-targets=aarch64-ios,aarch64-ios-simulator)
```

`../ztk/zig-out/bin/ztk` finds the runtimes next to it, and the Homebrew
`ztk` stays as it is. The device app then needs no padding and no re-sign
(from `prototype/ztk`):

```sh
../../../ztk/zig-out/bin/ztk bundle --target aarch64-ios -o ClickPocket.ipa \
    --ios-identity "Apple Development" --ios-profile "$PROFILE" --yes
xcrun devicectl device install app --device "$DEVICE" ClickPocket.ipa
xcrun devicectl device process launch --device "$DEVICE" local.clickpocket.ztk
```

`screen.tcl` handles the events of the audio session as the Swift app does: a
call or an alarm, or the output going away (headphones out), stops the click
and says why in the status line; the lock screen's play, pause, and toggle
reach Start/Stop; and Now Playing shows "ClickPocket" and a line such as
`120 BPM · 4/4 · Click`. On beta.16 these calls are caught and do nothing.

## Hear it

On beta.16 the live device plays on macOS and iOS, so you can drive it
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
ztcl --allow audio,event,file,channels --tclsh prototype/ztk/groove-demo.tcl /tmp/groove.wav 4000
afplay /tmp/groove.wav
```

`demo.tcl` builds a 4/4 click at 120 BPM with 8th subdivisions and triplet
swing. `groove-demo.tcl` builds the default rock groove from synthesized
sounds. Both take a different length in milliseconds as the second argument.
`--tclsh` is what gives the script its arguments; plain `ztcl script.tcl ...`
reads every word as a script file.

## Samples

The app ships 286 recordings as ALAC CAF: three velocity layers of four takes
for each kit drum, two for the percussion. Every released beta through
beta.16 has a `load` that reads **WAV only**, on macOS and on iOS, even with
`-device default`:

| File | `-device offline` | `-device default` |
| --- | --- | --- |
| WAV PCM 8/16/24/32, float 32, mono or stereo | loads | loads |
| CAF (PCM or ALAC) | `not a WAV file of PCM or float, with 1 or 2 channels` | same |
| AIFF, MP3, AAC/M4A, Ogg | same | same |

The reference says `-device default` sends other formats to the host decoder
("MP3, AAC, CAF, and the other formats of Audio File Services"). Beta.16
does not: every one gives the WAV-only error above. The decoder is on `main`
now (ztcl#2058, commit bf6fa174d) and comes in the next release; the check
accepts either behaviour, so it stays green when that lands. Our `samples-check.tcl`
measures it, and the section prints `skip` when a machine has no output device.
This is filed as a note for the ztk author (`docs/ztk/` on `main`).

Until then, convert the kit once, losslessly:

```sh
./prototype/ztk/convert-samples.sh          # 286 files -> build/samples-wav
```

ALAC is Apple Lossless and `-d LEI16` writes the same 16-bit depth, so the WAV
holds the same samples; only the container changes.

Play the real kit — the offline run proves the layers, and `--play` sends two
bars to the default output:

```sh
ztcl --allow audio,file,channels,event --tclsh prototype/ztk/samples-demo.tcl
ztcl --allow audio,file,channels,event --tclsh prototype/ztk/samples-demo.tcl --play
```

```
Kick   kit.kick           vol 0.90 type sound frames 57600 gain 1 length 1200
...
one bar at 96 BPM renders 144000 stereo frames, peak 30501

kick, one recording per layer:
  soft   peak 6549
  medium peak 15899
  hard   peak 26670
```

The three peaks come from three different recordings, not one recording at
three gains, which is the three-layer case `SoundBank.resolve` already uses.

## The click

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

### The click mapping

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

## The groove

`groove.tcl` turns a `Groove`-shaped config into the same `TRACKS` list. Six
pads, one resolution for the whole grid, one or two bars, and a velocity on
each hit:

```tcl
source prototype/ztk/groove.tcl
ztcl::audio configure -device offline -rate 48000

set kick  [ztcl::audio load -layers {0.4 {kick-soft.wav} 0.7 {kick-med.wav} 1.0 {kick-hard.wav}}]
set snare [ztcl::audio load -layers {0.4 {snare-soft.wav} 0.7 {snare-med.wav} 1.0 {snare-hard.wav}}]
set hat   [ztcl::audio load -wave noise -length 30 -decay 25 -sustain 0]

set pads [list \
    [list $kick 1.0 0] [list $snare 0.9 0] [list $hat 0.7 1] \
    [list $hat 0.6 0] [list $hat 0.6 0] [list $hat 0.8 0]]

set cfg [groove::config -meter {4 4} -bars 1 -resolution 2 -swing 0.5 \
    -pads $pads]

set p [groove::play $cfg -tempo 120]
```

A pad is `{SOUND VOLUME ?CHOKE?}`, `CHOKE` being the choke group (0 or left
out for none). A hit is `.` for a rest, or `soft`, `medium`, `hard` (`s`, `m`,
`h` also work). With no `-hits`, a 4/4 one-bar 8th grid gets the rock beat:
kick on 1 and 3, snare on 2 and 4, hats on every 8th alternating hard and
medium. `groove::tracks` gives the flat `TRACKS` list; `groove::padTracks`
gives the six `{SOUND ?OPTIONS?} STEPS` pairs before they are flattened.

### The groove mapping

| ClickPocket (`Groove.swift`) | ztcl |
| --- | --- |
| `meter.beats` / `meter.unit` | `-meter BEATS/UNIT` |
| `stepsPerPulse` | `-subdivision N` |
| `swing` (0.5 to 0.75) | `-swing 2 × (r − 0.5)`, only for 2 and 4 steps |
| `Velocity.gain` 0.4 / 0.7 / 1.0 | the step's gain |
| `Pad.volume` | the track's `-gain` (scales, never picks a layer) |
| `Pad.sound.chokeGroup` | the track's `-choke` (0 or left out for none) |
| `Pattern.length` (pulses) | the step count, `beats × resolution × bars` |
| `bars` | one track of `beats × resolution × bars` steps |

Three details matter:

- **Velocity is the step, volume is the track.** `load -layers` picks the
  recording from the step's gain: soft, medium, and hard reach their own
  layer even when the pad is quiet. The groove test plays a layered pad at
  track gain 0.2 and still measures 14, 74, and 254 zero crossings for the
  300, 900, and 2,700 Hz layers. Without layers, the step gain just scales the
  one recording.
- **Choke is per track.** Every pad can name a group; `-choke 1` on two tracks
  makes a hit on either cut the other. The test holds a 400 ms sine and shows
  a later hit in group 1 cuts it to silence, while group 0 leaves it ringing.
- **The resolutions are ClickPocket's.** A unit of 4 or less offers 8ths,
  triplets, and 16ths; a unit of 8 offers 8ths and 16ths; a unit of 16 offers
  16ths only. A resolution the meter does not offer is refused.

`-loop N` counts bars, not cycles: a two-bar track needs `-loop 2` for one
full pass.

### Editing the grid

The step grid is the part of `Groove.swift` that is not `pattern()`: the
velocity cycle and the meter, bar, and resolution conversions. `groove.tcl`
ports them as plain functions that take a config and return a new one, so the
screen can edit a grid with no engine running:

```tcl
set cfg [groove::cycle $cfg $pad $step]     ;# empty → hard → medium → soft → empty
set cfg [groove::setHit $cfg $pad $step medium]
set cfg [groove::clearRow $cfg $pad]
set cfg [groove::setBars $cfg 2]            ;# 2 repeats bar 1; 1 keeps bar 1
set cfg [groove::setResolution $cfg 4]      ;# nearest step; harder wins a tie
set cfg [groove::setMeter $cfg {6 8}]       ;# keep bar and pulse; drop past the end
set cfg [groove::setPadVolume $cfg $pad 0.6]
set cfg [groove::setPadSound $cfg $pad $hat 1]
set cfg [groove::setSwing $cfg 0.667]
```

| ClickPocket (`Groove.swift`) | `groove.tcl` |
| --- | --- |
| `Velocity.after` | `groove::after V` |
| `hit` / `cycle` / `set` | `groove::hit` / `groove::cycle` / `groove::setHit` |
| `clear(pad:)` | `groove::clearRow` |
| `setBars` | `groove::setBars` |
| `setResolution` | `groove::setResolution` |
| `setMeter` | `groove::setMeter` |
| `Pad.volume` / `Pad.sound` | `groove::setPadVolume` / `groove::setPadSound` |
| `offset(ofStep:)` / `nearestStep(to:)` | `groove::stepOffset` / `groove::nearestStep` |
| `resolutions(for:)` / `resolutionLabel(_:in:)` | `groove::resolutions` / `groove::resolutionLabel` |

Three details match the Swift exactly:

- **The cycle** is empty → hard → medium → soft → empty, and a shorthand token
  (`H`) cycles the same way.
- **A resolution the meter does not offer becomes the nearest one it does**, and
  two hits that land on one step keep the harder; the two-hits-to-one case is
  tested, not just the lossless doubling.
- **A meter change keeps each hit's bar and pulse** and drops the ones past the
  new bar's end; going to two bars repeats bar 1, and going back keeps bar 1.

`groove-edit-check.tcl` adds 111 offline tests over those functions, including
the Swift rounding on a tie, the wrap of `nearestStep` at the end of the
cycle, and the pad volume and sound setters.

### Editing the click

`click.tcl` ports `BasicClick.swift`'s editing methods the same way:

```tcl
set cfg [click::cycleLevel $cfg $pulse]      ;# accent → normal → ghost → mute → accent
set cfg [click::setGrouping $cfg {3 2 2}]    ;# an order the meter offers
set cfg [click::setSubdivision $cfg 4]       ;# only one the meter offers
set cfg [click::setMeter $cfg {7 8}]         ;# defaults the grouping and levels
set cfg [click::setSwing $cfg 0.667]
```

A meter change resets the grouping and accents to its defaults and turns an
unoffered subdivision **off** — it does not pick the nearest one, which is what
the groove does with its resolution. The click's 62 tests pin that difference
and the rest of the labels and offer tables.

## The TRACKS shape

`TRACKS` is one flat list that alternates a sound and one steps list:
`SOUND STEPS SOUND STEPS ...`. The steps are one list element, not one word
per step. A sound may itself be a list that carries the track's options:

```tcl
ztcl::audio pattern [list \
    $kick  {1.0 . . . 1.0 . . .} \
    [list $hat -choke 1 -gain 0.7] {1.0 0.7000 1.0 0.7000}]
```

A three-element track such as `SOUND -gain G STEPS` is rejected with
`bad track`, which is what `groove::tracks` avoids by pairing the option list
with the steps.

## The screen

`screen.tcl` is a 360 by 640 canvas with two surfaces, a Click and a Groove,
switched from the top:

- **Click**: the beat numeral and a dot for each pulse. Tap a dot to cycle it
  accent → normal → ghost → mute; the dot the listener hears lights up. The
  meter button cycles the common signatures, the subdivision button cycles the
  ones the meter offers, and a grouping button appears for 5, 7, and 9 (and the
  other odd /8 and /16 meters) to change the 2s and 3s.
- **Groove**: the six-pad step grid. Tap a step to cycle it empty → hard →
  medium → soft → empty; the meter, resolution, and bars buttons edit the grid
  through `groove.tcl`. The playhead outlines the column the listener hears.
  With two bars, tap the bars button again to show Bar 2. Tap a pad's name to
  choose the pad (twice to clear its row), then its sound button and volume
  fader edit that pad.
- Under both: a swing fader when the steps can swing, tempo `− BPM +`, Tap, and
  Start/Stop.

```sh
ztk --allow audio,event,file,channels prototype/ztk/screen.tcl
ztk --allow audio,event,file,channels prototype/ztk/screen.tcl groove  ;# open on the grid
```

The numeral, the lit dot, and the playhead are the audible beat, not the
scheduler's: `ztk::game loop -draw` reads `ztcl::audio position -heard $pattern`
on each display frame, which gives `bar`, `beat`, and `step` after the device's
render lead. A tempo change while playing uses `ztcl::audio tempo … -bar 1`.

An edit while playing goes to the running pattern without a restart when the
step count stays the same:

- a step, a beat level, a pad sound or volume, or swing is a
  `ztcl::audio configure $pattern -tracks …` (the reference applies `-tracks` at
  the next step, with no hit played twice) or `-swing` (the next bar);
- a meter, resolution, or bars change changes the step count, which a live
  `-tracks` refuses, so that case stops the pattern and starts the new one on
  the next bar.

A headless smoke test, with no sound card:

```sh
ztk --headless --allow audio,event,file,channels prototype/ztk/screen.tcl test
# 32 checks, 0 failed
```

It starts the click offline and checks bar 2 beat 1; makes a live level edit
and checks the pattern id and tracks; changes the meter, subdivision, and
swing; cycles and edits a groove step; changes the resolution, swing, pad
sound, pad volume, and tempo; starts the groove and reads the playhead; makes a
live step edit and a next-bar resolution edit; switches back to Click, which
stops; feeds the events of the audio session by hand (a call, headphones out
and an interruption after it, a new output, and the lock screen's toggle,
play, and pause); and clears a pad row.

In the iPhone Simulator:

```sh
ztk runtime install aarch64-ios-simulator          # once
ztk --allow audio,event --ios --device "iPhone 17" --yes \
    prototype/ztk/screen-ios-groove.tcl \
    prototype/ztk/screen.tcl prototype/ztk/click.tcl prototype/ztk/groove.tcl
```

The app's default capabilities are `file`, `channels`, and `clock`, so
`--allow audio,event` is what turns on the engine; without it, `ztcl::audio`
does not exist in the app. `--ios` takes files after the script, not script
arguments, so the wrappers supply the argument: `screen-ios-test.tcl` runs the
smoke test, and `screen-ios-groove.tcl` opens on the grid.

```sh
ztk --allow audio,event --ios --device "iPhone 17" --yes \
    prototype/ztk/screen-ios-test.tcl \
    prototype/ztk/screen.tcl prototype/ztk/click.tcl prototype/ztk/groove.tcl
# 32 checks, 0 failed
```

The 360 by 640 canvas scales to the phone with `game view -fit letterbox`.

## Native iOS controls

ztk ships UIKit views: `ztk::ios::Screen`, `Label`, `Button`, `Segmented`,
`Switch`, `Picker`, `TextField`, `TextView`, `Image`, `Stack`,
`NavigationStack`, `TabScreen`, `ListScreen`, `Alert`, `DatePicker`, and
`TkScreen` to put the Tk window under a native bar. ztk `main` adds `Slider`
(ztk#1911, after beta.16). They exist only in an iOS
app; `--fake-native ios` gives fake views for a desktop test.

`screen-native-ios.tcl` is the click on those views: a label for the beat
numeral, segmented controls for meter and subdivision, a slider for swing, tempo
`−`/`+` buttons, Tap, Start/Stop, and a status label. It drives the same
`click.tcl` model and the same live-swap rule as the canvas.

```sh
# Fake views, on the desktop:
ztk --headless --fake-native ios --allow audio,event,file,channels \
    prototype/ztk/screen-native-ios.tcl test
# 14 checks, 0 failed

# Real UIKit, in the Simulator:
ztk --allow audio,event --ios --device "iPhone 17" --yes \
    prototype/ztk/screen-native-ios-test.tcl \
    prototype/ztk/screen-native-ios.tcl prototype/ztk/click.tcl
# 14 checks, 0 failed
```

The slider needs ztk `main` (see "With ztk from source"); beta.16 has no
`slider` kind.

The two limits were these; one is gone:

- **A slider, since beta.16.** `ztk::ios::Slider`
  ([ztk#1911](https://github.com/beetlebugorg/ztk/issues/1911), on `main`)
  wraps `UISlider`. Swing is a slider from 0.5 to 0.75 now, as on the canvas,
  and the groove's pad volume could be one too.
- **No step grid.** There is no view for a six-row by eight-column grid of
  velocity cells. It would be a custom view either way.

So the canvas stays the supported portable path — one script runs on macOS,
iOS, and Android — and the native views are a companion for the click. A
future app could use `ztk::ios::TkScreen` to keep the grid on a canvas under a
native navigation bar.

One test detail: in the fake native backend, `invoke` queues the `-command` to
the event loop, so a test calls `update` before it reads the model.

## What the tests prove

The click suite:

- The default levels of 4/4, 6/8, and 7/8 (2+2+3), and the ghost gain.
- Exact beat frames at 120 BPM (0, 24,000, 48,000, 72,000 at 48 kHz) and the
  tick clock of 7/8 at 210 BPM (0, 13,714, 27,428, ...).
- Straight and swung 8ths and 16ths, and that triplets stay straight.
- A tempo change exactly on the downbeat of bar 2.
- `-gap {1 1}`: four onsets in the playing bars and none in the muted ones.
- Two renders of the same script are byte-identical.

The groove suite adds:

- The rock default, all six tracks, the track volumes, and the hat's choke
  group.
- Every resolution a meter offers, and a refusal for the ones it does not.
- 1 and 2 bars, 7/8, and 6/8 step counts.
- Validation of pads, volumes, choke groups, meter, bars, swing, row lengths,
  hit tokens, and unknown options.
- Straight and swung 8ths and 16ths, triplets, and a 7/8 grid at 210 BPM.
- Two bars of 8ths: sixteen hits, bar 2 at 96,000 frames, the last at 180,000.
- Choke: a 400 ms hit is cut by a later hit in its group, and kept without it.
- Velocity layers by step gain at a quiet pad, and byte-identical renders.

The groove editing suite adds:

- The velocity cycle in both directions, plus `setHit` and `clearRow`.
- Every resolution label a meter can show.
- Bars: 2 repeats bar 1, back to 1 keeps bar 1, 3 is refused.
- Resolution: lossless doubling, the lossy collapse that keeps the harder hit,
  triplets, and the refusals.
- Meter: shorten (drop past the end), lengthen (new steps empty), and a meter
  that forces the nearest resolution.
- Pad volume and pad sound, with their refusals and the track's gain and choke.
- Step offsets for straight and swung 8ths and 16ths and for triplets, the
  nearest step with its wrap at the end of the cycle, and `stepAt` clamping.

The click editing suite adds:

- The level cycle accent → normal → ghost → mute → accent.
- Every subdivision label and the options each meter offers.
- Groupings: 6/8 as 3+3, 9/8 and 7/8 as every order of 2s and 3s, and the
  refusals.
- Subdivision changes and refusals.
- Meter: defaults reset, carrying a subdivision only when the new meter offers
  it, and an unoffered one turning **off** (not the nearest).
- Swing range, and that every edited click still spans the right step count.

The sample suite adds:

- WAV PCM at 8, 16, 24, and 32 bits, 32-bit float, mono and stereo, and an
  empty file.
- Resampling: a 22.05, 44.1, 48, and 96 kHz second becomes the device rate
  (48000 frames at 48 kHz, 44100 at 44.1 kHz), with the length kept.
- The bytes, not the name: a WAV named `.dat` loads, a CAF named `.wav` is
  refused, and the refusal is the same sentence for CAF, AIFF, MP3, AAC, and
  Ogg on the default host.
- `-gain` after the file, its range, `load -data`, and `-layers` (the longest
  recording, ascending tops, the round-robin takes).
- The edges: three channels, an ADPCM tag, a truncated file (it loads its whole
  frames only), and a missing file.

The native suite adds:

- The 12 views of the click screen, and the empty beat label.
- The heard clock in the position label (`bar 2 · step 1` at 2.1 s).
- A swing drag swaps the running pattern and names the feel; a meter change
  restarts on the next bar and rebuilds the subdivision control.
- Tempo, subdivision, and Start/Stop.

The onset detector reads the rise of the envelope, so it lands 1 to 3 frames
after the scheduled frame; the tests allow 8 frames (0.17 ms). The beat
callback and the frame positions are exact.

## Verified on beta.16

- The 27 click tests pass unchanged, the 79 groove tests pass, the 62
  click-editing and 111 groove-editing tests pass, and the 48 sample tests
  pass.
- `load -layers` round-robins the recordings of a layer and picks the layer
  from the step's gain, independent of the track's `-gain`.
- `-choke GROUP` cuts a sustained hit when a later hit shares the group.
- `load` decodes WAV only, on macOS and in the Simulator, through beta.16:
  CAF, AIFF, MP3, AAC, and Ogg all give
  `not a WAV file of PCM or float, with 1 or 2 channels` with `-device
  default`, contrary to the reference's host-decoder sentence. The decoder is
  on `main` (ztcl#2058). The 286 ALAC CAF in `ClickPocket/Sounds/Samples`
  convert to WAV losslessly with `afconvert`, and the converted kit plays
  (peak 30501 on a bar at 96 BPM).
- `-device default` opens on macOS at 48 kHz with an 11 ms latency and
  `cget -lead` of 11; `-device offline` gives `lead` 0.
- A pattern plays in real time on the default device, and `position -heard`
  follows it.
- `ztk --headless --clock real --allow audio` opens the same device, so ztk
  fills the CoreAudio table. The real clock keeps the event loop alive, so a
  test script should end with `exit`.
- `screen.tcl` runs on macOS with the headless backend, and in the iPhone 17
  Simulator (iOS 27): the 32-check smoke test passes in both.
- A live `configure $pattern -tracks …` applies at the next step and keeps the
  pattern's clock; a cycles-of-different-length swap is refused
  (`bad tracks: a cycle of 16 steps must stay 8 steps`).
- In the Simulator the script needs `--allow audio,event`; without it the app
  has no `ztcl::audio`.
- On an iPhone 15 Plus (iOS 27), with the stopgaps of "On an iPhone": the
  click's timing sounds right by ear, and plugging headphones in or pulling
  them out while it plays moves the sound with no stop or glitch.

## Verified on ztk main (3363ad30)

Built from source on 2026-12-10 (ztcl pinned at 3d0a2a15):

- Every suite passes: 27, 79, 62, 111, and 48 tests; the canvas smoke test
  (32 checks) headless and in the iPhone 17 Simulator; the native click (14
  checks) on fake views and on real UIKit in the Simulator, where the swing
  slider draws.
- The host decoder (ztcl#2058): a kit CAF, an M4A, and an AIFF load with
  `-device default`, and the CAF gives the frames of its WAV (168000).
- `ztk bundle --target aarch64-ios` writes whole-page segments (ztk#1927), so
  the app starts on the iPhone 15 Plus with no `pad-segments.py` and no
  re-sign.
- The audio session (ztcl#1141) on the iPhone 15 Plus (iOS 27): the click
  plays with Silent mode on and with the screen locked; pulling headphones out
  stops it; a phone call stops it, and the status says "stopped by a call or
  an alarm"; the lock screen shows Now Playing, and its play and pause work.

## What is left

- **Native iOS controls**: `screen-native-ios.tcl` proves the click on the
  `ztk::ios` views (14 checks on real UIKit), with a native swing slider on
  ztk `main`. The canvas stays the supported portable path because there is no
  step grid; see "Native iOS controls".
- **A phone**: the app runs and plays on an iPhone 15 Plus (see "On an
  iPhone"). On beta.16 it needs two stopgaps, padded segments and Silent mode
  off; ztk `main` needs neither. Timing, headphones, Silent mode, the locked
  screen, a phone call, and the lock screen's controls pass. After the next
  release, `pad-segments.py` and its step go.
- **Samples**: `SoundBank` decodes CAF today. Every released beta's `load`
  reads WAV only, so the shipped ALAC CAF convert to WAV
  (`convert-samples.sh`), and the kit plays. The host decoder for CAF, MP3,
  AAC, and Ogg is on `main` (ztcl#2058) and comes in the next release; after
  that, the conversion becomes optional.
- **Live shape edits**: a meter, resolution, or bars change restarts on the next
  bar because a live track must keep its step count. A true crossfade of a
  different-length cycle would need an engine addition.

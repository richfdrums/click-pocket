# ClickPocket on ztk: beta.16 and the two open questions

**2026-12-09** · [ClickPocket tracker](https://github.com/richfdrums/click-pocket/issues)

A short note on the beta.16 run: what passes, what we found in the sample
loader, and what the native iOS views can and cannot do.

## beta.16

Both tools upgraded from beta.14 to 1.0.0-beta.16, and every check was re-run.

| Check | Result |
| --- | --- |
| `check.tcl` (the click) | 27 tests, 0 failed |
| `groove-check.tcl` (the groove) | 79 tests, 0 failed |
| `click-edit-check.tcl` (the click's editing model) | 62 tests, 0 failed |
| `groove-edit-check.tcl` (the groove's editing model) | 111 tests, 0 failed |
| `samples-check.tcl` (the loader) | 47 tests, 0 failed |
| `screen.tcl test` (the canvas screen) | 25 checks, 0 failed |
| `screen.tcl test` (the canvas screen, iPhone 17 Simulator) | 25 checks, 0 failed |
| `screen-native-ios.tcl test` (fake views) | 13 checks, 0 failed |
| `screen-native-ios.tcl test` (iPhone 17 Simulator) | 13 checks, 0 failed |

Nothing from beta.14 regressed: the click, the groove, the live `configure
-tracks` swap, the next-bar restart for a shape change, and the heard clock all
behave the same.

## The sample loader: the fix is on `main`, not in a release

The reference says that with `-device default`, `ztcl::audio load` sends a
non-WAV file to the host decoder (MP3, AAC, CAF, AIFF). On beta.16 it does not:

```text
$ ztcl --allow audio,file,channels,event --tclsh probe.tcl
tone.wav       ok type sound frames 4800 gain 1 length 100
pcm.caf        ERROR not a WAV file of PCM or float, with 1 or 2 channels
tone.aiff      ERROR not a WAV file of PCM or float, with 1 or 2 channels
tone.m4a       ERROR not a WAV file of PCM or float, with 1 or 2 channels
tone.mp3       ERROR not a WAV file of PCM or float, with 1 or 2 channels
```

The same happens in the iPhone 17 Simulator, and through `ztk --headless`, so
it is not the CLI host table. ztcl#2058 ("Decode MP3, AAC, and CAF in
`ztcl::audio load` on macOS") closed on 2026-12-09 at 12:19 UTC with commit
`bf6fa174d`. The beta.16 release was published at 12:28 UTC, but its tag
(`8db04a9be9`, built at `d773f98`) predates that commit: `src/device.zig` in
the release has no `Host.audio_decode`, and the extracted binary refuses the
same files. So every **released** beta through beta.16 is WAV-only; the next
release should decode.

This matters to ClickPocket because all 286 built-in sounds ship as 16-bit ALAC
CAF. The workaround is lossless: `afconvert -f WAVE -d LEI16` writes the same
16-bit samples in a WAV container (`prototype/ztk/convert-samples.sh`), and the
converted kit loads and plays. `samples-check.tcl` accepts either the WAV-only
error or a working host decoder, so it stays green when the next release lands
and reports which build it saw.

## Native iOS views

`ztk::ios` has `Screen`, `Label`, `Button`, `Segmented`, `Switch`, `Picker`,
`TextField`, `TextView`, `Image`, `Stack`, `NavigationStack`, `TabScreen`,
`ListScreen`, `Alert`, `DatePicker`, and `TkScreen`. The click maps well:
`screen-native-ios.tcl` is a native screen with a label for the beat numeral,
segmented controls for the meter, subdivision, and swing presets, tempo
buttons, Tap, and Start/Stop. It passes 13 checks on real UIKit in the
Simulator, and the layout is clean.

Two gaps make the canvas the supported path rather than the native one:

- **No slider.** `UISlider` exists, but `ztk::ios` has no wrapper in beta.16,
  so a swing fader and the groove's pad-volume fader become presets. Tracked
  upstream as [ztk#1911](https://github.com/beetlebugorg/ztk/issues/1911).
- **No step grid.** A six-row by eight-column grid of velocity cells has no
  view; it is a custom view on either path.

`ztk::ios::TkScreen` is the bridge: the canvas can sit under a native
navigation bar, which is the shape a shipped app would likely take.

Two small things for the reference while they are fresh: `ztk::ios::Segmented`
and `Button` say `invoke` runs `-command`, but with `--fake-native ios` the
command is queued to the event loop, so a test needs `update`. And a native
slider wrapper would remove the first gap above.

## Where the work is

- `feat/ztk-port`: the prototype and its tests. Not proposed for merge; this
  stays an exploration.
- The screenshots are `click3.png` / `groove3.png` (canvas, macOS) and a
  Simulator capture of the native screen, kept out of the repo.

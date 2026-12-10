# ClickPocket on ztk: the port plan

**2026-12-10** · [ClickPocket tracker](https://github.com/richfdrums/click-pocket/issues)

On 2026-12-09 we chose a real port of ClickPocket to ztk, not a prototype only.
This note compares the Swift app with the prototype on `feat/ztk-port`, and
with what ztk and ztcl can do. It gives an order for the work. The facts about
ztk come from its docs and from a build of `main` at `3363ad30`
([status](ztk-status-2026-12-10.md)).

## What the prototype proves

- **The engine.** `click.tcl` and `groove.tcl` compile the click and the groove
  to `ztcl::audio pattern`, one to one with `BasicClick.swift` and
  `Groove.swift`: meters, groupings, the four accent levels, subdivisions,
  swing, the gap click (`-gap`), six pads, three velocities, choke groups, one or
  two bars, and the sampled kit's velocity layers and takes (`load -layers`).
  The suites have 327 tests, and the screens add 46 checks; all pass.
- **Live edits.** An edit while the click plays goes to the running pattern at
  the next step. A change of shape restarts the pattern at the next bar, as the
  Swift app does.
- **A screen.** `screen.tcl` is a canvas screen for the click and the groove:
  tempo, Tap, meter, subdivision, grouping, accents, swing, the step grid, pad
  sounds and volumes, a beat light, and a playhead.
- **The device.** The app runs on an iPhone 15 Plus. It plays with Silent mode
  on and with the screen locked, it stops for a phone call and when
  headphones come out, and it shows Now Playing. The timing sounds right by ear.

## What is not ported yet

| Feature of the Swift app | In the prototype | What ztk gives | Work |
| --- | --- | --- | --- |
| Tempo 20–300, Tap (the last 4 taps) | Yes (the start tempo is 120, not 100) | | Small |
| Any N/D meter (`MeterSheet`) | A fixed list of seven (4/4 to 12/8) | Canvas or `ztk::ios::Picker` | Small |
| Groupings of odd /8 meters | Yes | | None |
| Accents per beat (accent, normal, ghost, mute) | Yes | | None |
| A sound and volume per subdivision (`SoundsSheet`) | No: three fixed synth sounds | `load -data` takes Tcl-made WAV | Medium |
| Synth click sounds (beep, woodblock, rim, cowbell, hi-hat tick; `Synth.swift`) | Sine and noise only | `load -wave`, or render the PCM in Tcl as `samples-check` does | Medium |
| Gap click (X bars on, Y off) | In `click.tcl`, not on the screen | `-gap` | Small |
| Full screen: the beat number, the downbeat flash, dark in the gap | No | Canvas | Medium |
| Keep the screen awake in full screen (`isIdleTimerDisabled`) | No | Not yet: [ztk#2148](https://github.com/beetlebugorg/ztk/issues/2148) | Waits on ztk |
| The sampled kit and percussion in the groove (`SoundBank`) | In `samples-demo.tcl`, not on the screen | `load -layers`, and CAF with the decoder | Medium |
| A sound list that plays what you tap | No | | Small |
| Live pad recording with quantize | No (`groove::nearestStep` is there) | `position -heard` | Medium |
| The electronic kit (synthesized) | No | As the synth click sounds | Small |
| Library: save, load, rename, duplicate, delete presets | No | `ztcl::json`, files in `tk appdata` | Medium |
| The last state restored on launch | No | The same | Small |
| `presets.json` in the Files app | No | `tk appdata` is `Library/Application Support/app`, which the Files app does not show. A Documents folder: [ztk#2149](https://github.com/beetlebugorg/ztk/issues/2149) | Waits on ztk |
| Five themes, each with its own controls and fonts | One dark look | Canvas drawing, CSS for widgets, `@font-face` for Orbitron | Large |
| Your own samples: import files and folders | No | `tk_getOpenFile -multiple 1` picks several files. A folder pick: [ztk#2150](https://github.com/beetlebugorg/ztk/issues/2150) | Medium; folders wait on ztk |
| Your own samples: copied in with the Files app | No | Needs the Documents folder above ([ztk#2149](https://github.com/beetlebugorg/ztk/issues/2149)) | Waits on ztk |
| Stem Studio import from a `.stemstudio` file | No | `tk_getOpenFile`, `zipfs`, `ztcl::json` | Medium |
| Stem Studio import from the network (Bonjour, then HTTP) | No | `package require http` with `--allow socket,package`; no Bonjour browse yet ([ztcl#2183](https://github.com/beetlebugorg/ztcl/issues/2183)) | Large, and blocked on Bonjour |
| The bar picker of an import (`DrumImport.swift`) | No | Pure Tcl | Medium |
| Audio session: Silent mode, background, calls, headphones, lock screen | Yes, on ztk `main` | ztcl#1141 | None: all five checks pass |
| iPad layout | No | Canvas `-fit` | Backlog, as in Swift |

Stem Studio import is off by default in the Swift app (`CLICKPOCKET_STEM_STUDIO`)
because Stem Studio is not released. It can come last.

## The screen: the canvas (decided 2026-12-10)

The prototype has two screens. The plan needs one:

- **The canvas (`screen.tcl`).** One script for iOS, macOS, and Android. It can
  draw the themes, which are custom controls, not only colors: Synthwave's
  glow, and the hardware keys of TG12345 and Portastudio 244. It can draw the
  step grid and the full screen. Its controls are drawn, so we write the touch
  handling and the accessibility ourselves.
- **Native `ztk::ios` views (`screen-native-ios.tcl`).** Real UIKit controls,
  but only on iOS. They cannot take the themes, and there is no step grid.
- **Both.** `ztk::ios::TkScreen` puts the canvas under a native navigation bar.
  The main screens stay canvas, and the sheets (library, sounds, meter) can be
  native lists and pickers.

**Decision: the canvas.** The goal is a port as close to the Swift app as
possible. The Swift app's main screens are custom, themed controls, and only
the canvas can draw them. Its sheets (meter, sounds, library, themes) are iOS
lists and forms tinted with the theme, with swipe actions and touch-and-hold
menus. `ztk::ios::ListScreen` has swipe actions, so the sheets may become
native lists; we decide that when we build them.

## The order of the work

Each step ends with an app that installs on the phone, as in the Swift plan.

1. **The app shell.** The canvas screen. Start at 100 BPM, take any N/D meter,
   and restore the last state on launch (`ztcl::json` in `tk appdata`).
2. **Sounds.** Port `Synth.swift` (click sounds and the electronic kit) to Tcl.
   Load the sampled kit and percussion with `load -layers`. Add the sound per
   subdivision and per pad, with a list that plays what you tap.
3. **Gap click and full screen.** The `-gap` on the screen, and the full screen
   with the downbeat flash, dark during the gap.
4. **Live recording.** The Record button, and pad taps written on the nearest
   step.
5. **Library.** Presets in the same `presets.json` format as the Swift app, so
   a library can move between the two apps.
6. **Themes.** Rosewood first (the default), then the other four.
7. **Your own samples.** Import with the document picker, and the Files app
   folder.
8. **Stem Studio import.** The `.stemstudio` file first; the network when ztcl
   can browse Bonjour.
9. **iPad.** The backlog, as in Swift.

Steps 1 to 5 need nothing new from ztk, except that the full screen of step 3
cannot keep the screen awake until ztk#2148. In step 5 the library lives in
`tk appdata`; it shows in the Files app after ztk#2149. Step 7 imports single
files and groups of files now; folders and the Files app wait on ztk#2150 and
ztk#2149.

## Questions for Jeremy

Filed as [ztk#2140](https://github.com/beetlebugorg/ztk/issues/2140) on
2026-12-10. Jeremy answered the same day:

1. **Keep the screen awake.** Not in ztk yet. Tracked in
   [ztk#2148](https://github.com/beetlebugorg/ztk/issues/2148).
2. **The Files app.** `tk appdata` on iOS is `Library/Application Support/app`,
   which the Files app does not show. A Documents folder and the keys
   `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` are tracked in
   [ztk#2149](https://github.com/beetlebugorg/ztk/issues/2149).
3. **The document picker.** `tk_getOpenFile -multiple 1` picks several files on
   iOS now. A folder pick for `tk_chooseDirectory` is tracked in
   [ztk#2150](https://github.com/beetlebugorg/ztk/issues/2150).
4. **Bonjour.** `ztcl::device services` does not exist yet. DNS-SD browse is
   tracked in [ztcl#2183](https://github.com/beetlebugorg/ztcl/issues/2183).
5. **HTTP.** The `http` package is built in, but it needs the capability
   `package`: run with `--allow socket,package --net any` (or a narrower
   `--net` list). On `main`, `package require http` gives 2.9.8. The local
   network also needs `NSLocalNetworkUsageDescription` and
   `NSAllowsLocalNetworking`, which `--ios-plist` can add.

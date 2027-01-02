# ClickPocket on ztk: the port plan

**2026-12-10, updated 2027-01-02** · [ClickPocket tracker](https://github.com/richfdrums/click-pocket/issues)

On 2026-12-09 we chose a real port of ClickPocket to ztk, not a prototype only.
This note compares the Swift app with the prototype on `feat/ztk-port`, and
with what ztk and ztcl can do. It gives an order for the work. The facts about
ztk come from its docs, from a build of `main` at `3363ad30`
([status](ztk-status-2026-12-10.md)), and from Jeremy's answers on ztk#2140,
which are in beta.30 ([status on 2027-01-02](ztk-status-2027-01-02.md)).

On 2027-01-02 the table was brought up to date with the Swift app on `main`:
the "Quiet" redesign (`docs/redesign/`), the five drum kits (`docs/kits/`), and
setlists (`docs/setlists/`).

## What the prototype proves

These results are from 2026-12-10, on beta.16 and on ztk `main` at `3363ad30`.
They are not re-run on beta.30 yet.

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
  sounds and volumes, a beat light, and a playhead. It follows the Swift layout
  of before the redesign.
- **The device.** The app runs on an iPhone 15 Plus. It plays with Silent mode
  on and with the screen locked, it stops for a phone call and when
  headphones come out, and it shows Now Playing. The timing sounds right by ear.

## What is not ported yet

| Feature of the Swift app | In the prototype | What ztk gives | Work |
| --- | --- | --- | --- |
| The "Quiet" frame: header, preset row, the settings sentence and its panel, the transport (`docs/redesign/spec.md`) | No: the layout of before the redesign | Canvas | Medium |
| Click: the big count, in rows, and the tempo fader | A beat light only | Canvas | Medium |
| Tempo 20–300, Tap (the last 4 taps), − and + that repeat when held | Yes, without the repeat (the start tempo is 120, not 100) | | Small |
| Any N/D meter | A fixed list of seven (4/4 to 12/8) | Canvas or `ztk::ios::Picker` | Small |
| Groupings of odd /8 meters | Yes | | None |
| Accents per beat (accent, normal, ghost, mute) | Yes | | None |
| A sound and volume per subdivision (click Sounds) | No: three fixed synth sounds | `load -data` takes Tcl-made WAV | Medium |
| Synth click sounds (`Synth.swift`) | Sine and noise only | `load -wave`, or render the PCM in Tcl as `samples-check` does | Medium |
| Gap click (X bars on, Y off) | In `click.tcl`, not on the screen | `-gap` | Small |
| Full screen: the beat number, the downbeat flash, dark in the gap | No | Canvas | Medium |
| Keep the screen awake (full screen and the stage) | No | `ztk::ios::app configure -keepawake 1` | Small |
| Five drum kits: Tight, Boom bap, Jazz, Modern rock (recorded), 808 (synthesized); the kit button and panel (`docs/kits/spec.md`) | One sampled kit in `samples-demo.tcl`, not on the screen | `load -layers`, and CAF with the decoder | Medium |
| The 808 kit and the 808 clap (synthesized) | No | As the synth click sounds | Small |
| Percussion (recorded) | No | `load -layers` | Small |
| A sound list that plays what you tap, with Sound credits | No | | Small |
| Live pad recording with quantize | No (`groove::nearestStep` is there) | `position -heard` | Medium |
| Library, Presets tab: save, load, rename, duplicate, delete | No | `ztcl::json` | Medium |
| Library, Setlists tab: the editor, and `setlists.json` (`docs/setlists/spec.md`) | No | `ztcl::json`, canvas or `ztk::ios::ListScreen` | Medium |
| The stage: song by song, count-in, Next and Previous, its own click sound, the screen stays on | No | Canvas, `-keepawake` | Medium |
| The last state restored on launch | No | `ztcl::json` in `tk appdata` | Small |
| `presets.json` and `setlists.json` in the Files app (ClickPocket › Library) | No | Build with `--documents`; the files go in `tk documents` | Small |
| Three themes: Rosewood, Synthwave, Midnight (colors and type) | One dark look | Canvas drawing, CSS for widgets, `@font-face` for Orbitron | Medium |
| Your own samples: import files and folders | No | `tk_getOpenFile -multiple 1`; `tk_chooseDirectory` copies a folder into `ztk-files` | Medium |
| Your own samples: copied in with the Files app (ClickPocket › Samples) | No | `--documents` and `tk documents` | Small |
| Stem Studio import from a `.stemstudio` file | No | `tk_getOpenFile`, `zipfs`, `ztcl::json` | Medium |
| Stem Studio import from the network (Bonjour, then HTTP) | No | `ztcl::device services browse`/`resolve` with `device` and `--services-allow`; `package require http` with `--allow socket,package` | Large |
| The bar picker of an import (`DrumImport.swift`) | No | Pure Tcl | Medium |
| VoiceOver labels (each spec has a section) | No | Not checked for the canvas | Ask Jeremy when we get there |
| Audio session: Silent mode, background, calls, headphones, lock screen | Yes, on ztk `main` | ztcl#1141 | None: all five checks pass |
| iPad layout | No | Canvas `-fit` | Backlog, as in Swift |

Stem Studio import is off by default in the Swift app (`CLICKPOCKET_STEM_STUDIO`)
because Stem Studio is not released. It can come last.

## The screen: the canvas (decided 2026-12-10)

The prototype has two screens. The plan needs one:

- **The canvas (`screen.tcl`).** One script for iOS, macOS, and Android. It can
  draw the themes and the "Quiet" controls: the settings sentence, the big
  count, the step grid, the pads, the fader, and the full screen. Its controls
  are drawn, so we write the touch handling and the accessibility ourselves.
- **Native `ztk::ios` views (`screen-native-ios.tcl`).** Real UIKit controls,
  but only on iOS. They cannot take the themes, and there is no step grid.
- **Both.** `ztk::ios::TkScreen` puts the canvas under a native navigation bar.
  The main screens stay canvas, and the sheets (library, setlists, sounds) can
  be native lists.

**Decision: the canvas.** The goal is a port as close to the Swift app as
possible. The Swift app's main screen is custom, themed drawing, and only the
canvas can draw it. The redesign removed the TG12345 and Portastudio 244 themes
and their hardware keys on 2026-12-23, but the main screen is still custom.
The sheets (library, setlists, sounds, kit list) are iOS lists tinted with the
theme, with swipe actions and touch-and-hold menus. `ztk::ios::ListScreen` has
swipe actions, so the sheets may become native lists; we decide that when we
build them.

## The order of the work

Each step ends with an app that installs on the phone, as in the Swift plan.
Before step 1, run the prototype's checks on beta.30 (see the
[2027-01-02 status](ztk-status-2027-01-02.md)).

1. **The app shell.** The "Quiet" frame on the canvas: header, preset row, the
   settings sentence and panel, the BPM, and the transport. Start at 100 BPM,
   take any N/D meter, and restore the last state on launch (`ztcl::json` in
   `tk appdata`).
2. **Click and groove screens.** The big count and the tempo fader for Click;
   the step grid and the pads for Groove.
3. **Sounds.** Port `Synth.swift` (the click sounds, the 808 kit and the 808
   clap) to Tcl. Load the four recorded kits and the percussion with
   `load -layers`. Add the kit button and panel, the sound per subdivision and
   per pad, and a list that plays what you tap.
4. **Gap click and full screen.** The gap on the screen, and the full screen
   with the downbeat flash, dark during the gap, with `-keepawake`.
5. **Live recording.** The Record button, and pad taps written on the nearest
   step.
6. **Library.** Presets in the same `presets.json` format as the Swift app, so
   a library can move between the two apps. Build with `--documents`, so the
   Files app shows it.
7. **Setlists.** The Setlists tab, the editor, and the stage, with
   `setlists.json` in the same format as the Swift app.
8. **Themes.** Rosewood first (the default), then Synthwave and Midnight.
9. **Your own samples.** Import files and folders with the document picker, and
   the Files app folder.
10. **Stem Studio import.** The `.stemstudio` file first, then the network.
11. **iPad.** The backlog, as in Swift.

Nothing in this order waits on ztk now.

## Questions for Jeremy

Filed as [ztk#2140](https://github.com/beetlebugorg/ztk/issues/2140) on
2026-12-10. Jeremy answered the same day, and on 2026-12-20 he closed the
issue with each item in ztk and ztcl, on `main` and in beta.30:

1. **Keep the screen awake.** `ztk::ios::app configure -keepawake 1`
   ([ztk#2148](https://github.com/beetlebugorg/ztk/issues/2148)).
2. **The Files app.** Build with `--documents`; the Files app then shows the
   app's `Documents` folder, at `tk documents` in Tcl. `tk appdata` is
   `Library/Application Support/app`, which Files does not show
   ([ztk#2149](https://github.com/beetlebugorg/ztk/issues/2149)).
3. **The document picker.** `tk_getOpenFile -multiple 1` picks several files.
   `tk_chooseDirectory` picks a folder and copies it into `ztk-files` of
   `tk appdata` ([ztk#2150](https://github.com/beetlebugorg/ztk/issues/2150)).
4. **Bonjour.** `ztcl::device services browse` and `resolve`, with the
   capability `device` and the service type in `--services-allow`
   ([ztcl#2183](https://github.com/beetlebugorg/ztcl/issues/2183)).
5. **HTTP.** The `http` package is built in, but it needs the capability
   `package`: run with `--allow socket,package --net any` (or a narrower
   `--net` list). On `main`, `package require http` gives 2.9.8. The local
   network also needs `NSLocalNetworkUsageDescription` and
   `NSAllowsLocalNetworking`, which `--ios-plist` can add.

None of these was tried in the prototype yet. If one does not work as the plan
needs, a comment on ztk#2140 is enough.

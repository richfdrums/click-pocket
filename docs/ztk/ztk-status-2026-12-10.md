# ClickPocket on ztk: a build of `main` on the phone

**2026-12-10** · [ClickPocket tracker](https://github.com/richfdrums/click-pocket/issues)

The fixes after beta.16 were on ztk `main` but not in a release, so we built
ztk from source and tested them on the iPhone. Every open item from the
[12-09 note](ztk-status-2026-12-09.md) is fixed on `main`. The next step is the
port itself: see [the port plan](ztk-port-plan.md).

## The build

- ztk `main` at `3363ad30`, which pins ztcl at `3d0a2a15`. That ztcl has the
  host decoder (ztcl#2058) and stage 4 of the audio engine (ztcl#2097,
  ztcl#2102).
- Zig 0.17.1 from Homebrew, and Xcode. `zig build -Doptimize=ReleaseFast`
  takes about 5 minutes, then `zig build runtimes` for `aarch64-ios` and
  `aarch64-ios-simulator`.
- The clone is in `../ztk`, next to this repo. The Homebrew `ztk` stays at
  beta.16. `prototype/ztk/README.md` ("With ztk from source") has the commands.

## The checks

| Check | beta.16 | `main` |
| --- | --- | --- |
| `check.tcl` (the click) | 27 tests, 0 failed | 27 tests, 0 failed |
| `groove-check.tcl` (the groove) | 79 tests, 0 failed | 79 tests, 0 failed |
| `click-edit-check.tcl` | 62 tests, 0 failed | 62 tests, 0 failed |
| `groove-edit-check.tcl` | 111 tests, 0 failed | 111 tests, 0 failed |
| `samples-check.tcl` (the loader) | 48 tests, 0 failed (WAV only) | 48 tests, 0 failed (decodes CAF) |
| `screen.tcl test` (canvas, headless) | 32 checks, 0 failed | 32 checks, 0 failed |
| `screen.tcl test` (canvas, iPhone 17 Simulator) | not re-run | 32 checks, 0 failed |
| `screen-native-ios.tcl test` (fake views) | no slider | 14 checks, 0 failed |
| `screen-native-ios.tcl test` (iPhone 17 Simulator) | no slider | 14 checks, 0 failed |

The canvas smoke test grew from 25 to 32 checks: they cover the events of the
audio session. `samples-check.tcl` now accepts the decoder's own refusal of a
stub file, and it loads one real CAF of the kit.

## The fixes, one by one

| Issue | What we saw on `main` |
| --- | --- |
| [ztk#1926](https://github.com/beetlebugorg/ztk/issues/1926): the device app does not start | Fixed by ztk#1927. `ztk bundle` writes whole-page segments, and the app starts on the iPhone 15 Plus with no `pad-segments.py` and no re-sign. |
| [ztcl#2058](https://github.com/beetlebugorg/ztcl/issues/2058): `load` reads WAV only | Fixed. A kit CAF, an M4A, and an AIFF load. The CAF gives the same 168000 frames as its WAV. |
| [ztcl#1141](https://github.com/beetlebugorg/ztcl/issues/1141): the audio session | All five checks pass on the phone: Silent mode, a locked screen, a phone call (the click stops, and the status says "stopped by a call or an alarm"), headphones out, and the lock screen's Now Playing and play/pause. |
| [ztk#1911](https://github.com/beetlebugorg/ztk/issues/1911): no native slider | Fixed by ztk#2027. The native screen's swing is a `ztk::ios::Slider` now, and it draws in the Simulator. |
| [ztk#1921](https://github.com/beetlebugorg/ztk/issues/1921): four project bugs | Fixed by ztk#1925. `ztk --ios run test` runs the project in the Simulator. A bundled app gives `test` and `run` to its script. The Mac and Simulator bundles have different names (`click-pocket.app` and `click-pocket-ios-simulator.app`). `ztk test --allow audio` and a `#: allow audio` line give `ztcl::audio` to a test file. |

We reported the results on #1926, #1141, and #1911.

## The prototype's changes

On `feat/ztk-port` (commit `3eb627f`):

- `screen.tcl` handles the events of the audio session as the Swift app
  does. A call or a lost output stops the click and says why in the status line.
  The lock screen's play, pause, and toggle reach Start/Stop. Now Playing shows
  "ClickPocket" and a line such as `120 BPM · 4/4 · Click`. On beta.16 these
  calls are caught and do nothing.
- `screen-native-ios.tcl` uses a slider for swing in place of the four presets.

## What is left

- **The next release.** Then `pad-segments.py` and its README step go, and the
  build from source becomes optional.
- **The port itself:** [ztk-port-plan.md](ztk-port-plan.md).

# ClickPocket on ztk: assessment

Notes from 2026-11-30 on whether ClickPocket could be ported to
[ztk](https://beetlebug.org/ztk/). Nothing has been built yet.

## What ztk is

ztk is Tk rebuilt in Zig. One Tcl/Tk script runs as a native app on macOS, Linux, Windows,
the web, iOS and Android. Scripts run on the ztcl interpreter and are styled with CSS. It is
BSD-2-Clause, marked experimental, and written by AI agents on purpose.

The [agents page](https://beetlebug.org/ztk/agents/) is not a porting spec. It describes the
tools that agents use to build ztk apps:

- `ztk --headless`, with screenshots: run a script with no display.
- `ztk::tree`, `ztk::inject` and `ztk::debug`: inspect the widgets and drive the app.
- `ztk --mcp`: the same debug tools, served over MCP.
- An agent skill (`skills/ztk-app/SKILL.md`), `llms.txt`, `llms-full.txt` and `api.json`.

With these, an agent can build and check screens without Xcode or a simulator.

## What fits

- **Screens.** The canvas can draw the groove pad and step grid. Multitouch gives one event
  per finger (`<<TouchBegan>>`, `<<TouchMoved>>`, `<<TouchEnded>>`).
- **Themes.** CSS styling maps onto the theme system.
- **Presets.** Saved files go under Application Support, so the library carries over.
- **Platforms.** One script also gives desktop and web versions, which ClickPocket does not
  have today.

## What does not fit

1. **No audio.** The docs we read have no sample playback, synth or audio capability. The full
   `--allow` list is `package`, `interp`, `event`, `socket`, `exec`, `random`, `env`, `sqlite`
   and `thread`. Tk's `bell` is the system beep. On iOS the only feedback is haptics.
   Caveat: only part of `llms-full.txt` was read, so this is "none found", not proven absent.
2. **No sample-accurate timing.** ClickPocket's core (about 1,700 lines in `Engine/` and
   `Sounds/`) renders audio on the AVAudioEngine render thread, timed against the audio clock.
   ztk has only Tk's `after` timer, with no stated precision.
3. **No native calls from an iOS app.** `ztk bundle` ships a prebuilt iOS runtime. Native
   commands need a custom runtime built against the Zig embedding API (`it.register`), and the
   docs say that API "can change in any release".
4. **No background play.** The docs do not cover background audio, and iOS can end a
   background app at any time without an event.

## Options

- **A) Pocket sketch.** A desktop/web ztk prototype of the groove pad UI with no real audio,
  maybe visual flashes only. A weekend toy that shows what ztk can do.
- **B) Real port.** A custom ztk runtime in Zig with a native `click::` command that wraps the
  sequencer and audio code.
- **C) Leave ClickPocket alone** and try ztk on something with no audio.

## Estimate for option B

About 10–20 hours of Claude's working time over several sessions, plus device testing. Each
check on a real device needs a person (signing, unlocking, listening for timing), so expect
3–5 days on the calendar.

| Step | Time | Risk |
| --- | --- | --- |
| 1. Proof of concept: build ztk from source with Zig 0.17, add one native `click::start` command, bundle it for iOS, hear a beep on the iPhone | 1–3 h | High. The docs do not say whether `ztk bundle` accepts a custom runtime. If it does not, B stops here. |
| 2. Audio engine: expose the existing Swift `Sequencer`, `Synth` and `SoundBank` through a small C API and link it into the runtime, rather than rewriting them in Zig | 2–4 h | Medium. A full rewrite in Zig adds about 4 h. |
| 3. Screens in Tcl/Tk: basic click, groove pad, step grid, meter, sounds, library, themes, full screen (about 4,000 lines of SwiftUI as canvas drawing and widgets) | 5–8 h | Medium. Touch handling and visual polish take the time. |
| 4. Stem Studio import: zip reader, network browser, drum import | 3–5 h | Drop at first. |
| 5. Fixes after testing on the phone | 2–4 h | Depends on what testing finds. |

What could make it longer:

- **ztk is experimental.** Bugs in its iOS build or embedding API would mean debugging the
  toolkit, not the app.
- **Zig 0.17 may be newer than what Claude knows well.** That slows the Zig parts.
- **Background audio and interruptions** (calls, headphones unplugged) may not be possible
  inside ztk's iOS app shell.

## Next step

Do step 1 alone first, as a 1–3 hour proof of concept. It either plays a click on the iPhone
or shows that B cannot work.

## Sources

- <https://beetlebug.org/ztk/agents/>
- <https://beetlebug.org/ztk/overview/>
- <https://beetlebug.org/ztk/embedding/>
- <https://beetlebug.org/ztk/runtimes/>
- <https://beetlebug.org/ztk/platforms/ios/> (and its `features/` and `limits/` pages)
- <https://beetlebug.org/ztk/llms-full.txt> (partly read)
- <https://beetlebug.org/ztk/api.json>

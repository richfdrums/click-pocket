# ClickPocket: build plan

ClickPocket (working name; it was MagiClick) is a click app for drummers, for iPhone first and then iPad.
Its main feature is a groove pad: a small drum machine whose only job is to be a more
musical click to practice with. When you only want a plain click, it gives you a plain click.

It is a personal tool. It is not for the App Store and has no monetization. The repo is private.
Bandmates build from source, as they do with Stem Studio. It is used in the practice room, and on stage
through setlists, to count songs in.

## Decisions so far

| Topic | Decision |
| --- | --- |
| Stack | Swift, SwiftUI, AVAudioEngine. One universal iOS target with an iPhone-first layout. |
| Tempo | 20–300 BPM. Default 100 BPM on a fresh install. Tap tempo averages the last 4 taps. |
| Subdivisions | 8ths, triplets, 16ths. Each one has its own sound and volume. In /8 meters the click plays every 8th, with accents on the group starts, and 16ths is the only subdivision offered. |
| Swing | A slider. It applies to 8th and 16th subdivisions and has no effect on triplets. |
| Time signatures | Any N/D, with no fixed list. Odd /8 meters (5/8, 7/8, 9/8, 11/8, …) have grouping options, e.g. 2+3 or 3+2 for 5/8, and 2+2+3, 2+3+2 or 3+2+2 for 7/8. 12/8 has none. |
| Accents | Each beat is accent, normal, ghost or mute. The default is an accent on beat 1. |
| Gap click | Play X bars, then mute everything for Y bars. The unit is one bar of the current time signature. Full screen goes dark during the gap. |
| Full screen | Beat number only, in the Stem Studio click visualizer's style. It flashes or changes color on the downbeat. In /8 meters it counts every 8th (1–7 in 7/8). No count-in. |
| Groove pad | 6 pads with swappable sounds, as dark tiles in subtle tints of the theme's colors (enough for a musical click; it isn't meant to rival a drum machine). Step grid and live pad recording with quantize, as iMaschine does. One resolution per pattern. Patterns are 1 or 2 bars. No variations, fills or "chance". The groove *is* the click: there is no separate guide click on top of it. |
| Velocity | 3 levels on the grid (soft, medium, hard). Live recording records velocity and stores it as one of the 3 levels. |
| Sounds | Synthesized click sounds made in code (beep, woodblock, rim, cowbell, hi-hat tick). For the groove pad, five kits, one per groove (Tight, Boom bap, Jazz and Modern rock sampled from CC0 and CC BY libraries, and an 808 made in code with no samples), and plenty of percussion (VCSL, CC0). The sampled sounds have soft, medium and hard layers and takes that play in turn. There is also an 808 clap, made in code. The 808 replaced a basic electronic kit. The user can import their own samples, paid packs included; they stay on the phone, not in the repo. |
| Look | Stem Studio's design language and themes: Rosewood (the default), Synthwave and Midnight, which share the same controls and differ mainly in color; Synthwave keeps its own numeral font. |
| Library | A simple library of saved presets (name, tempo, time signature, pattern, sounds). Imports go into it. |
| .stemstudio import | (a) a preset from the song's BPM and time signature, and (b) a groove pattern when the song has a drum transcription. Imports come from Stem Studio servers found on the network, or from a file picked in Files. |
| Tempo detection | None. Tap tempo covers it: tapping along to the music is as quick as letting the microphone listen. |
| Audio session | Plays alone: it doesn't mix with other apps' audio. It keeps playing with the screen locked or in the background. |
| Visualizer code | Copy the look (fonts, colors, the numeral and pulse) from Stem Studio's `appleshared/ClickView.swift` and `Theme.swift`. Don't share the code: Stem Studio's view is tied to its `Song` and `StemPlayer` types. |
| Signing | A paid Apple Developer Program account (it started on a free one). Builds last a year; the `iphone-install` script, like Launch Control's and Spotimine's, reinstalls them. |

## Priorities

**P1: first build**
- Basic click: tempo, tap tempo, time signatures with groupings, accents, subdivisions, swing
- Background and lock-screen playback
- Gap click
- Full-screen visualizer
- Groove pad: grid, live recording, velocity, 1–2 bars, sample kit
- Library of saved presets
- .stemstudio import, from the network and from Files
- Setlists: a gig's songs in order, each with a tempo and a count of beats, and a stage screen to step through them
  (`docs/setlists/spec.md`). A song lives in its setlist and is not a preset. The stage plays its own tempo and count
  through the same engine and leaves the main setup alone. Saved in `Library/setlists.json`. On the stage a song can also say its
  count aloud, "one, two, three, four" in tempo, with TyLean's recording or Apple's Samantha (Click or Voice). That is
  the setlist's own feature: the main screen still has no count-in.

**P2: later**
- Random-dropout trainer: how often it drops out, and an option to keep beat 1 as an anchor
- Apple Watch haptic pulse
- iPad pass (backlogged milestone 8, below)
- Syncing between iPhone and iPad. This needs a paid account for iCloud, or something else.

**Not planned:** tempo detection (from the microphone or a URL), count-in on the main screen (a song on the setlist stage can count itself in with a voice, see Setlists), tempo ramps or a speed trainer, Ableton
Link and MIDI clock, MIDI out, pattern variations and fills, "chance" per step.

## Architecture

### One engine for both modes

Every sound the app plays comes from a **Pattern**. The basic click is a Pattern that the app
generates from the current settings (time signature, grouping, accents, subdivision, click
sounds), and the groove pad edits a Pattern directly. Swing, the gap click, full screen and the
library therefore work the same way in both modes. "Advanced mode" is a different screen on the
same engine.

```
Pattern
  meter: TimeSignature (numerator, denominator, grouping?)
  bars: 1 | 2
  resolution: .eighth | .triplet | .sixteenth  // steps per beat
  swing: 0.5 ... 0.75                           // ratio for the off step
  pads: [Pad] (6)                               // sound + volume (+ pitch later)
  steps: [[Velocity?]]                          // [pad][step]; nil = no hit
```

A preset holds its tempo, its Pattern, its gap setting, and whether it's in basic mode (in which
case it also holds the basic settings the pattern is generated from).

### Audio

- `AVAudioEngine` with one `AVAudioSourceNode`. The render callback schedules hits to the exact
  sample from a running sample counter. No timers and no `AVAudioPlayerNode` scheduling per
  hit.
- Sounds are decoded or synthesized into PCM buffers ahead of time. The render callback only mixes
  buffers that are already in memory: no allocation, no locks, no Swift objects.
- The UI publishes an immutable snapshot of the Pattern and the engine swaps it in atomically. A
  change to the tempo applies right away. A change to the pattern applies on the next step, and a
  change to the time signature on the next bar.
- The visualizer finds the current beat from the engine's sample time and the output latency,
  so the flash lines up with what you hear, not with when the hit was scheduled.
- Audio session: `.playback` without `.mixWithOthers`, `UIBackgroundModes: audio`. It handles
  interruptions (phone calls) and route changes (headphones unplugged), and stops cleanly on
  either.

### Modules (folders in one app target)

- `Engine/`: Pattern model, generating the basic pattern, the render-callback sequencer, swing,
  gap logic, the sound bank
- `Sounds/`: click synthesis, the sound catalog, the sound bank (decoding samples for the
  render thread) and the user's own samples
- `UI/Basic/`, `UI/Groove/`, `UI/FullScreen/`, `UI/Library/`, `UI/Import/`
- `Import/`: .stemstudio reader, Stem Studio network client, turning drum hits into a Pattern
- `Store/`: library persistence (JSON files in the app's Documents folder)

## Stem Studio import

What we read, from `../stem-studio/docs/stemstudio-file-format.md` and Stem Studio's API:

| Need | From a .stemstudio file | From a Stem Studio server |
| --- | --- | --- |
| Find songs | n/a (Files picker) | Bonjour `_stemstudio._tcp`, then `GET /api/songs` |
| Title, BPM, beats, downbeats, sections | `manifest.json` → `song.analysis`, `song.sections_edit` | `GET /api/songs/{id}` |
| Drum hits | `drums.json` (`hits: [{t, piece, db}]`) | `GET /api/songs/{id}/drums.mid` (GM notes, real timing and velocity) |

- **File import** reads only `manifest.json` and `drums.json` from the ZIP and never extracts the
  audio. It follows the spec's rules for untrusted archives: only `ZIP_STORED`, no path traversal,
  no links, a size limit, and `version` must be 1 or 2.
- **Network import** needs no changes to Stem Studio for now. We turn `drums.mid` back into hits
  (note → piece, velocity → level), so both import paths feed one function. If the MIDI loses
  something we need, we'll add a small `GET …/drums.json` to Stem Studio in a separate PR.
  iOS needs `NSLocalNetworkUsageDescription`, `NSBonjourServices`, and an ATS exception for
  local networking, because the server speaks plain http.
- **Making the preset (a):** BPM from `analysis.bpm`. Time signature from the most common number
  of beats between downbeats, over a quarter note. The title becomes the preset's name. When
  Stem Studio detected a swing feel, the swing slider is set from it.
- **Making the groove (b):** cut the song into bars with its beat map. In each bar, snap every
  hit to the grid, using 16ths or triplets, whichever gives the smaller snapping error over the
  whole song. Map DrumSep's pieces (kick, snare, toms, hh, ride, crash) onto pads and their
  sounds, and each hit's `db` onto one of the 3 velocity levels. Transcribed bars rarely repeat
  exactly, so bars are compared by the hits they share, and the one most like the rest of the
  song is picked automatically. A bar picker then shows the song's
  bars by section ("Verse", "Chorus") so you can choose another one or a 2-bar pair.

## Milestones

Each milestone ends with something you can install and use.

0. **Skeleton.** Xcode project (iOS 18+, universal), `Base.xcconfig` + `Local.xcconfig` for the
   team ID as in Stem Studio, an `iphone-install` script for a free account, an empty app on the phone.
1. **Click engine + basic screen.** Tempo, tap tempo, time signature with groupings, accents,
   subdivisions with their own sounds and volumes, swing, synthesized sounds, background playback.
   *Done when:* it stays tight against a reference metronome for 10 minutes with the screen locked.
2. **Full screen.** The visualizer look copied from Stem Studio. Downbeat flash.
3. **Gap click.** X on / Y off. Full screen goes dark during the gap.
4. **Groove pad.** Grid editor, 6 pads, velocity, 1–2 bars, resolution, sound per pad, a sample
   kit, live recording with quantize.
   *Added after:* sampled sounds. The kit and the percussion from CC0 libraries
   (`tools/make_samples.py`), velocity layers and takes, a sound list that plays what you tap,
   and the user's own samples, imported or copied in with the Files app.
5. **Look and feel.** Stem Studio's design language, with theming. Themes: Rosewood (the new
   default), Synthwave and Midnight, ported from Stem Studio's `appleshared/Theme.swift`: each
   theme's colors, backgrounds, controls (Synthwave's glow), fonts and readouts, adapted for
   touch. A theme picker. TG12345 and Portastudio 244 were ported too; Rich removed them on
   2026-12-23.
   *Changed after:* the redesign (`docs/redesign/spec.md`) gave the themes the same controls, with
   no glow. Synthwave keeps its own numeral font and its background gradient.
6. **Library.** Save, load, rename, delete presets. The last state is restored on launch.
7. **Import.** Files picker, Bonjour browser, bar picker.
8. **iPad pass** *(backlog: not in the first PR)*. Layouts that use the bigger screen. The groove
   pad benefits most. The app already installs and runs on an iPad, with the iPhone layout.

## Risks

- **Free account (resolved):** builds expire every 7 days, and a free account allows only 3 apps
  installed on a device at once (which affects you if Stem Studio's iPad app is on the same iPad).
  The account is now a paid Apple Developer Program one, so builds last a year and that limit is gone.
- **Free samples:** licenses vary even for a private repo. We keep `Sounds/LICENSES.md`
  listing each pack's source and license, and use only CC0 ones, or CC BY ones with credit in
  the app and there, in the repo. Paid or other packs come in as the user's own samples, on the
  phone only.
- **Timing in the render callback:** this is the hardest part to get right. Milestone 1 gets
  soak testing before anything is built on top of it.


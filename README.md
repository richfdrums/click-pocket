# ClickPocket

A click app for drummers, for iPhone and iPad. Its main feature is a groove pad: a small drum
machine whose job is to be a more musical click to practice with. It can also be a plain click.
See [docs/plan.md](docs/plan.md) for the plan and the decisions behind it.

<table>
  <tr>
    <td align="center" valign="top" width="25%"><img src="docs/screenshots/steps.png" alt="The groove's step grid, with six rows of hits, in the Rosewood theme"><br>Build a groove in steps</td>
    <td align="center" valign="top" width="25%"><img src="docs/screenshots/pads.png" alt="The six pads, in the Synthwave theme"><br>Or play it on the pads</td>
    <td align="center" valign="top" width="25%"><img src="docs/screenshots/kits.png" alt="The list of five drum kits open above the groove, in the Midnight theme"><br>Choose one of five kits</td>
    <td align="center" valign="top" width="25%"><img src="docs/screenshots/click.png" alt="The plain click, counting four beats with 8th notes, in the Rosewood theme"><br>Or keep to a plain click</td>
  </tr>
</table>

## What you need

- A Mac with Xcode, and an Apple ID signed in to it (**Xcode → Settings → Accounts**). A free
  account works, but the app then stops opening after 7 days and must be installed again.
- iOS 18 or later.

## Install it on your iPhone

1. **Signing, once.** Copy `Local.xcconfig.example` to `Local.xcconfig` and fill it in: your
   Team ID and your own bundle id prefix, such as `com.yourname.clickpocket`. Set the team
   there, not in Xcode's Signing pane, which would change the shared project file.
2. **Connect the iPhone** to the Mac with a cable, or pair it over Wi-Fi in
   **Window → Devices and Simulators**. On the iPhone, turn on
   **Settings → Privacy & Security → Developer Mode** when Xcode asks.
3. **Install.** Run `./iphone-install`. It builds the app, installs it and opens it. The iPhone
   must be unlocked. With no argument it picks the one paired iPhone; with several, name one:
   `./iphone-install "My iPhone"`. The first time on a free account, trust the developer on the
   iPhone: **Settings → General → VPN & Device Management**.

   Run `./iphone-install` again every 7 days on a free account.

The app also runs on an iPad, in the iPhone's layout (a proper iPad layout is in the backlog):
install it from Xcode, choosing the iPad as the run destination.

## Library

The row under **Click** and **Groove** at the top opens the library. **Save as a new preset** saves everything about
the click in use: the mode, tempo, time signature, accents, subdivision and swing, the groove
and its pads' sounds, and the gap click. Tap a preset to switch to it; if the click is playing
it carries on, with the new pattern from the next bar. That row shows the name of the preset in
use, with **edited** when it has changed; **Save** in the library writes the changes to it. Touch
and hold a preset to rename, duplicate or delete it, or swipe it to rename or delete it.

The app always opens as you left it. Presets are kept in **ClickPocket › Library** in the Files
app (`presets.json`), so you can back them up or copy them to another device.

## Setlists

**Library › Setlists** holds the songs of a gig, in order. A song is a name, a tempo (20 to 300) and a count of
2 to 8 beats. It belongs to its setlist and is not a preset. Tap a setlist to add songs (type a name and tempo, or
tap the tempo in), tap a song to change it, and use **Edit** to reorder or remove them.

**Stage** opens a black screen at song 1, stopped, with the tempo big and the beat lit. **Play** counts the song
in; **Next**, **Previous** or a tap on the list starts that song on beat 1 at its own tempo if the click is playing,
and stays stopped if it isn't. Beat 1 uses your accent sound and the other beats your beat sound. **Done** stops the
click. The click's own setup is the same as before, and the screen stays on. Setlists are kept in
`setlists.json` beside `presets.json`.

**Count with** (on the stage) chooses the click or a voice. With **Voice**, each song counts itself in, "one, two,
three, four" to its own count, in tempo, in place of the click; tap the voice's name to try the others (TyLean's
recording, or Apple's Samantha if the phone has her; the phone makes her words, they are not in the app). Until a
voice's words are ready the click plays. This is only on the stage: the main Click screen has no count-in.
**Adding a voice:** run `python3 -I tools/make_voice.py recording.wav --id name --cuts "start-end,..."` (eight
words, in seconds; needs ffmpeg) and add one entry to `CountVoice.all` in `ClickPocket/Sounds/CountVoice.swift`.

## Importing from Stem Studio

Stem Studio isn't public yet, so this feature is off unless you turn it on. Add
`CLICKPOCKET_STEM_STUDIO = YES` to your `Local.xcconfig` and build again. Without it, the import
isn't part of the app, and the library has no **Import a song** section.

In the library, **Import a song** brings a song in from Stem Studio as a new preset, in its
tempo and time signature:

- **From Stem Studio on the network:** with Stem Studio running on a computer on the same Wi-Fi,
  it shows up by name (or type its address, which Stem Studio's Settings show). The first time,
  iOS asks to allow ClickPocket on the local network. Pick a song.
- **From a .stemstudio file:** a song exported from Stem Studio, picked in the Files app. Only
  its tempo, beats, sections and drums are read, never its audio.

When the song's drums were transcribed in Stem Studio (♫ in the list), the preset is a groove
made from one of its bars: the bar most like the rest of the song is picked, and the list of
bars, by section, lets you choose another, or two in a row. The pads get the kit pieces that bar
plays, and a swung song sets the swing. Without a transcription, the preset is a click.

## Themes

Tap the half-filled circle at the top right to pick a theme. They come from Stem Studio: **Rosewood**
(the default), **Synthwave** and **Midnight**. Each has its own colors, and the theme is saved on each
device.

## Sounds

The groove pad has five kits, chosen with the kit button above the groove and saved with it:
**Tight**, **Boom bap**, **Jazz**, **Modern rock** and **808**. The first four are recordings.
The 808 kit, the **808 clap** in Percussion and the click sounds are made in code, with no
samples. The rest of the percussion (shakers, congas, bongos, cajón, cowbell and more) is
recorded. The recordings come from Gogodze Phu Vol II,
Virtuosity Drums and VCSL (CC0), and MuldjordKit by Lars Muldjord (CC BY 4.0). Credits are in
the app (**Sound credits**, at the end of a sound list) and in
[ClickPocket/Sounds/LICENSES.md](ClickPocket/Sounds/LICENSES.md).

**Your own samples.** Any pad or click voice can play your own audio files (WAV, AIFF, CAF,
MP3, M4A or FLAC), paid packs included. In a sound list, tap **Import samples…** and pick files
or whole folders. Or copy them into **ClickPocket › Samples** in the Files app (under **On My
iPhone**), or with Finder when the phone is connected. Each folder shows as its own group. They
stay on the phone and are never part of the repo.

**Rebuilding the built-in samples.** `python3 -I tools/make_samples.py` downloads the source
files (pinned to a commit) and writes `ClickPocket/Sounds/Samples`. It needs ffmpeg. Change the
`SOUNDS` list there to add a sound or pick other layers.

## Building without a device

```bash
xcodebuild -project ClickPocket.xcodeproj -scheme ClickPocket -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' build
```

## The project file

`ClickPocket.xcodeproj` is generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`), and both are committed. Source folders are synced, so adding or
removing a Swift file needs no project change. Run `xcodegen` only after changing targets or
settings in `project.yml`. Build settings live in `Base.xcconfig`.

## License

ClickPocket is free software under the GNU General Public License v3.0. See [LICENSE](LICENSE).
The bundled samples, icon and font keep their own licenses, listed under Credits.

## Credits

- The drum kit and percussion samples: see [ClickPocket/Sounds/LICENSES.md](ClickPocket/Sounds/LICENSES.md)
  (CC0, and CC BY 4.0 for MuldjordKit).
- The TyLean count voice: "Counting_1_to_10" by TyLean Tuijl, CC BY 3.0, changed (cut, trimmed, leveled); see
  [ClickPocket/Sounds/LICENSES.md](ClickPocket/Sounds/LICENSES.md).
- Synthwave's Orbitron font is under the SIL Open Font License (`ClickPocket/Fonts`).
- The app icon is drawn by `tools/make_icon.py` (`python3 -I tools/make_icon.py`, needs Pillow).

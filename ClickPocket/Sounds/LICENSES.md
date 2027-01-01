# Sound licenses

The sampled sounds in `Samples/` come from four libraries. `tools/make_samples.py` downloads them
from the commits below, decides which kit takes what, and builds the files.

| Library | Gives sounds to | License | Source |
|---|---|---|---|
| Gogodze Phu Vol II, by Karoryfer Samples | Tight and Boom bap kits | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | [sfzinstruments/karoryfer.gogodze-phu-vol-ii @ 69a0274](https://github.com/sfzinstruments/karoryfer.gogodze-phu-vol-ii/tree/69a0274cdc39c99c3098cde1bc3789690de86d62) |
| Virtuosity Drums, by Versilian Studios and Karoryfer Samples | Jazz kit, and parts of Tight, Boom bap and Modern rock | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | [sfzinstruments/virtuosity_drums @ 9f04cf9](https://github.com/sfzinstruments/virtuosity_drums/tree/9f04cf9a734527edfbb0a4eee1f674e45bbf71bc) |
| MuldjordKit v1.0, by Lars Muldjord; SFZ port, mapped and converted by kinwie | Modern rock kit | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | [sfzinstruments/DrumGizmo.MuldjordKit @ fc16571](https://github.com/sfzinstruments/DrumGizmo.MuldjordKit/tree/fc165714974aa843125ce88597f341b31376e1d5) |
| VCSL, the Versilian Community Sample Library, by Versilian Studios | Percussion (`perc.*`) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | [sgossner/VCSL @ c1ea7bc](https://github.com/sgossner/VCSL/tree/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e) |

MuldjordKit is changed for ClickPocket: microphones mixed to mono, hits trimmed, faded and
leveled, loudest peaks softly clipped, low rumble removed, snare brightened, some hi-hats
shortened, retuned or filtered, and the rimshot made from the snare with a Virtuosity Drums
cross-stick.

The rest is made in code, with no samples: the click sounds (`Synth.swift`), the 808 kit and
the 808 clap (`Synth808.swift`), and the old electronic sounds the 808 ones replaced
(`Synth.swift`), which grooves saved earlier still play.

## Count voices

The setlist stage can count a song in with a voice instead of the click (`Voices/`, not in the sound lists).

| Voice | License | Source |
|---|---|---|
| **TyLean**: "Counting_1_to_10", by TyLean Tuijl | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) | [freesound.org/people/TyLean/sounds/390514](https://freesound.org/people/TyLean/sounds/390514/) |

Credit: TyLean Tuijl. The recording is changed for ClickPocket: `tools/make_voice.py` cuts "one" to "eight" out of it,
each as its own mono 48 kHz file with a short fade at both ends and one gain for all eight, and the app trims the
silence around each word and levels the eight words to one loudness when it loads them (`CountWords.swift`).
The files in `Voices/` were cut from the preview MP3 that Freesound serves without a login; cut the original WAV
the same way with `python3 -I tools/make_voice.py Counting_1_to_10.wav` to replace them.

**Samantha** is Apple's voice, and none of her audio is in the app or this repo. The phone makes the eight words when
the voice is chosen (`AVSpeechSynthesizer.write`), keeps them in memory, and lists her only if the phone has her.

Your own samples (imported in the app or copied in with the Files app) stay on your phone, in
the app's Documents folder. They are never part of this repo, so paid packs are fine to use.

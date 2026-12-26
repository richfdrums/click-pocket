# Choosing a drum kit: spec

For [issue 16](https://github.com/richfdrums/click-pocket/issues/16). Drawn in `mockups/kits.html`
(`node mockups/make.mjs` rewrites it). Where the two differ, this file wins. It adds to the "Quiet"
design (`docs/redesign/spec.md`), whose colors, type, targets and motion apply. Sizes are points.

Kits, in this order: **Tight** (default), **Boom bap**, **Jazz**, **Modern rock**, **808**.

## 1. The kit button

In Groove, the preset row also shows the kit, at its right end: **Tight** kit ⌄. It's in the same place
in Steps and Pads, with 1 or 2 bars. In Click the row is as now.

| Part | Look |
|---|---|
| Name | 16 semibold ivory (callout) |
| " kit" | 16 medium dim |
| Chevron | `chevron.down`, 16 medium dim, in a 22 frame, 8 after the words; right edge at the margin, under the sentence's chevron |
| Target | 44 tall, from 12 before the name to the right edge of the screen |

**What gives way:** no height. Only the preset name's width. The row is: library button (takes the rest,
at least 12 before the kit's words), then the kit button. The name truncates; "edited" and the kit never do.

| Room for the preset name, "edited" showing | 393 wide | 375 wide |
|---|---|---|
| "Modern rock kit" | about 100 | about 82 |
| "Boom bap kit" | about 115 | about 98 |
| "808 kit", "Jazz kit", "Tight kit" | about 155 or more | about 135 or more |

So on a small iPhone, "Modern rock" leaves about 8 characters of an edited preset's name. The full name
is one tap away in the library.

## 2. The kit panel

Tapping the button slides a panel down from the top, like the settings panel (`surface`, bottom corners
28, background into the top safe area, 0.3 s; Reduce Motion: 0.15 s cross-fade). It covers the header,
preset row and sentence, and **nothing else** (one large-text exception, section 7). The view row, grid or
pads, tempo and transport stay in sight and in use.

| Row | 393x852 and iPad | 375x667 |
|---|---|---|
| "Kit" (16 medium dim, at the margin), "Done" (18 bold, 52 wide, 12 from the edge) | 44 | 44 |
| Tight, Boom bap, Jazz | 52 | 44 |
| Modern rock, 808 | 52 | 44 |
| Spare | 0 | 4 |
| **Total, below the safe area** | **148** | **136** |
| Header + preset row + sentence, which it covers | 44+44+60 = 148 | 44+44+48 = 136 |

- Columns are 148, 122 and 57 wide from the left margin (327 in all, the width at 375). Extra width stays
  at the right. Each word is left aligned and its whole cell is the target, so the smallest is 57x44.
- Words are 22 (compact 20), scaling as title3. Chosen: bold ivory with a 2 pt underline. Others: medium dim.
- Widest words at 22 bold in Avenir Next: "Modern rock" about 137 in 148, "Boom bap" 106 in 122.
- On iPad the panel is as wide as the frame (430 at most).
- No grabber: there's no room. An upward swipe anywhere on the panel closes it (but see section 7).

**Choosing.** A tap chooses the kit and saves it with the groove. The underline and the kit button change
at once, and the preset shows "edited". The kit sounds once it has loaded; until then the previous one
plays on. The panel stays open, so the next kit is one tap away. The last tap wins.

| When | What happens on a tap |
|---|---|
| Playing (a gap click's silent bars too) | The next hit after the kit has loaded uses it. Nothing restarts; tempo, gap and Record are untouched. No preview. |
| Stopped | A short preview, once the kit has loaded (never with the previous kit): the kit drums that are on pads, in pad order, 0.2 s apart, hard, at each pad's volume. With none on a pad: kick, snare, closed hi-hat. |
| Stopped, tapping the chosen kit again | The preview again |

A later kit tap or Play cancels a preview, whether it's still waiting for the load or already sounding. A
preview is never recorded. The pads stay live, so with Pads showing you can try a kit by hand.

**Leaving.** Done, a swipe up (section 7), or VoiceOver's escape. Opening a pad sheet closes it too. Play, Stop,
tempo, Tap, Record, Steps/Pads, steps and pads don't.

**No pad uses a kit drum** (all percussion, own samples or old electronic sounds): the title row reads
**"Kit: no pad uses it"**. Choosing still works and is saved, for when a drum goes on a pad.

## 3. The sound list for a pad

Sections, in order: Import, My samples, Old electronic sound (only as below), the kit, Percussion, Click
sounds, Sound credits. The **Electronic** section is gone.

- The kit section is titled with the groove's kit: **"Tight kit"**, **"Boom bap kit"**, **"Jazz kit"**,
  **"Modern rock kit"**, **"808 kit"**. Its rows are that kit's pieces, named as now, with no kit name.
- Every kit offers the same pieces (the present `kit.*` ids), so a pad keeps its piece when the kit
  changes, and row, pad and sheet names don't change.
- Percussion also offers **"808 clap"** (`808.clap`, short name the same), a new synthesized sound, right
  after "Hand claps", in every sound list and with every kit. It's saved as itself and changing the kit
  leaves it alone. A pad that uses it shows it selected there.
- "Old electronic sound" means any `elec.*` sound, including `elec.clap`, "Electronic clap" (short name
  "E clap"). None is offered unless a pad or voice already uses it.
- A pad that uses an old electronic sound keeps playing it, whatever the kit. If the pad had one when the
  list opened, a section **"Old electronic sound"** sits just above the kit section: one row, the sound's
  name ("Electronic kick"), with the checkmark. Footer: **"808 sounds replaced these. This one keeps
  playing until you choose another."** The row stays while the list is open, so you can go back to it.

## 4. Click mode's Sounds

The same list, with these differences: the kit section is **"Tight kit"** whatever the groove uses, with
the footer **"In Click, drums always come from the Tight kit."** "808 clap" is in Percussion here too, and
a voice on an old electronic sound shows it as in section 3. The names under "Sounds" on the transport don't change.

## 5. Sound credits

The last row of every sound list, **"Sound credits"**, pushes a page with that title. It's reached from a
pad (name, Sound, Sound credits) and from Click (Sounds, Sound, Sound credits), after a scroll. It's next
to the sounds it credits, and adds nothing to the main screen.

One section per source library, headed by the library's name, in the order below. Each has its lines, then
two links, **Source** and **License**, each 44 tall, which open in the browser.

| Section | Lines | Source link |
|---|---|---|
| Gogodze Phu Vol II | "By Karoryfer Samples" / "Tight and Boom bap kits" / "CC0 1.0" | https://github.com/sfzinstruments/karoryfer.gogodze-phu-vol-ii |
| Virtuosity Drums | "By Versilian Studios and Karoryfer Samples" / "Jazz kit, and parts of Tight, Boom bap and Modern rock" / "CC0 1.0" | https://github.com/sfzinstruments/virtuosity_drums |
| MuldjordKit v1.0 | "By Lars Muldjord" / "SFZ port, mapped and converted by kinwie" / "Modern rock kit" / "Licensed CC BY 4.0" / "Changed for ClickPocket: *(what the sample script really does)*" | https://github.com/sfzinstruments/DrumGizmo.MuldjordKit |
| VCSL | "Versilian Community Sample Library, by Versilian Studios" / "Percussion" / "CC0 1.0" | https://github.com/sgossner/VCSL |

License links: https://creativecommons.org/publicdomain/zero/1.0/ for CC0,
https://creativecommons.org/licenses/by/4.0/ for CC BY.

MuldjordKit here is the old v1.0, taken from that port, so the credit is what the port's README and LICENSE
give: CC BY 4.0. They ask for no credit line of their own. (The "DrumGizmo.org" line is what the current
kit's page asks for.)

Which kit takes what from which library is decided by `tools/make_samples.py`. The 808 kit and the other
synthesized sounds need no credit. Big Rusty Drums leaves the list with its sounds.

## 6. Words and VoiceOver

| Element | Label / value / hint |
|---|---|
| Kit button | "Kit" / the kit's name / "Chooses the drum kit" |
| Library button | As now ("Preset Verse groove, edited") |
| Panel | A container labeled "Kit" |
| Each kit | Its name; `.isSelected` on the chosen one |
| "Kit: no pad uses it" | Read as written |
| "808", everywhere | Spoken "eight oh eight" |
| Credit links | The library, then the link: "MuldjordKit source", "VCSL license", and so on |

When the panel opens, focus goes to the chosen kit; closing returns it to the kit button. What the panel
covers is `accessibilityHidden` and not hit-testable. A change isn't announced: it would talk over the sound.

## 7. Large text

- At the default size and below: exactly sections 1 and 2.
- Above it, the preset row keeps one line only while the preset name gets at least 96. Otherwise the kit
  button moves to its own 44 row under it, at the margin. At accessibility sizes the name and "edited"
  stack as now, with the kit button below them. The frame scrolls then, so the rows may grow.
- The kit button and panel grow without a cap, like the preset row and the settings panel.
- In the panel, when a column is too narrow for its word, list the kits one per line. When the list doesn't
  fit in the usual cover (header, preset row and sentence), the panel may cover more, down to the top of the
  tempo and no further. When it's taller than that, the list scrolls under a fixed title row.
- While the list scrolls, a swipe up on it scrolls it, and swiping to close works only on the title row.
  Done and VoiceOver's escape always work. The tempo and transport stay reachable.

## 8. Build notes

| File | Change |
|---|---|
| `UI/Frame/Header.swift` | `PresetRow`: in Groove, the library button and the kit button side by side (section 1), stacking per section 7. |
| `UI/Groove/KitPanel.swift` (new) | Section 2. |
| `UI/RootView.swift` | Owns whether the kit panel is open. Don't reuse the settings panel's `opacity(0)` on all of `upper`: only `top(metrics)` is covered, and `middle` stays visible and hittable. Close it when a pad sheet, library, sounds, theme or full screen opens (the pad sheet is raised in `StepGrid`, so pass that up). Add `-sheet kit` for screenshots. |
| `UI/Groove/StepGrid.swift` | `SoundList` takes the kit to show and an optional footer; drop the Electronic section; add the old-sound section (any `elec.*`, `elec.clap` included) and the credits row. `PadSheet` passes the groove's kit. |
| `Sounds/SoundID.swift`, `Synth.swift`, `Synth808.swift`, `SoundBank.swift` | `808.clap` listed under Percussion after `perc.clap`; `elec.clap` keeps its id and sound as "Electronic clap" / "E clap". Done in 6f048a9 on `feat/drum-kits-808`. |
| `UI/Basic/SoundsSheet.swift` | Passes Tight and the footer. |
| `UI/Groove/SoundCredits.swift` (new) | Section 5, from a list in code. |
| `AppModel.swift` | Set the groove's kit; the stopped preview, after the load, cancelable. |
| `README.md`, `Sounds/LICENSES.md` | They say all samples are CC0 and name the old libraries; list those in section 5. |

- **Don't stall the groove.** Sounds are decoded on the main thread the first time they're needed. Load the
  new kit before switching the sound to it: the old one keeps playing until then, while the underline and kit
  button change at once (section 2).
- Stem Studio imports and new grooves use Tight.

## 9. Alternative not taken

The kit button in the view row, between "Pads" and the bar switch, would keep it beside the grid, but
it doesn't fit: at 375 with 2 bars and "Modern rock" the row is about 450 wide in 375, and Pads would lose
"Top is hard, bottom is soft".

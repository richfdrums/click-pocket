# Setlists: spec

For [issue 19](https://github.com/richfdrums/click-pocket/issues/19). Drawn in `mockup.html` (`node make.mjs` rewrites it).
Where the two differ, this file wins. It follows `docs/redesign/spec.md`: colors, type, targets, motion. Sizes are points.
iPhone, iOS 18+, 375x667 and 393x852 portrait. iPad: the iPhone layout, centered, at most 430 wide. The Engine's timing and the presets' saved format don't change.

## 1. Decisions
| Question | Decision | Why |
|---|---|---|
| Reaching setlists | A first row in the Library sheet: **Setlists**, with the count. Each setlist there has a **Stage** button. | The header has no room, and the Library is where saved things already live. Cost: 3 taps to the stage (preset row, Setlists, Stage), 2 to the list. |
| Next at the last song, Previous at the first | Dimmed and do nothing. | A wrap-around would restart the set on a mis-tap. |
| Editor and stage | Two screens. The editor is pushed inside the Library; the stage is a full-screen cover over it. | The stage is read-only, black and has one job. A stray tap there must not edit anything. |
| Stage ground | Black, flat, in every theme. Text keeps the theme's `ivory` and `dim`; `live` is only Play/Stop and the beat. | Like full screen. Rosewood and Synthwave lose their tint, which is right on a dark stage. Midnight is almost black already. |
| Opening the stage | Stopped, at song 1, whatever was playing is stopped. Leaving stops the click. | Picking a song is one tap. Nothing is remembered, so nothing can go stale. |

**A song** = name (up to 60 characters), tempo 20 to 300, count 2 to 8 (default 4). It lives in its setlist and shares nothing with presets. It plays a plain click at the user's beat sound with **beat 1 accented** using the user's accent sound, no subdivision, no gap click, or the voice count (section 5). The main screen's setup is never read or written.

## 2. Where things live
| Thing | Home |
|---|---|
| Open setlists | Library sheet, first row "Setlists", 4 dim, chevron. |
| New, rename, duplicate, delete a setlist | Setlists list. "New setlist…" row with `+`; swipe: Delete, Rename; hold: Rename, Duplicate, Delete. As presets. |
| Songs: add, edit | The add bar, pinned at the bottom of the editor. |
| Songs: reorder, remove | Edit in the toolbar (native handles); swipe to delete a row. |
| Play | **Stage**: on each setlist row, and bold in the editor's toolbar. |
| Click or Voice | Stage, a row under the next song. |

Confirmation for Delete is the Library's: "Delete {name}?" / "This can't be undone." Duplicate names it "{name} 2", as `freeName` does. Deleting a song asks nothing.

## 3. The editor (pushed: Back "Setlists", title = name, Edit, **Stage**)
- List: header "12 songs" and "BPM" at right (`SectionHeader`). Row: number 24 wide (15 dim), name (17 ivory, one line, truncates), tempo (17 semibold, tabular, right). A count other than 4 adds "3 beats" under the name (12 dim) and the row is 56 tall, else 44.
- **Add bar**, above the keyboard, `ground` with a dim 45% hairline on top. Row 1: name field, full width. Row 2 (48): BPM field (88 wide), **Tap**, "4 beats ⌄", **Add** at right (bold 18). No boxes: fields have a 1 pt underline, dim 45%, 2 pt ivory when focused.
- Name: keyboard Next moves to BPM. BPM: number pad, 3 digits; over 300 or under 20 shows in `danger`, and Add stays dimmed.
- **Add**: the song joins the end, the list scrolls to it, name and BPM clear, count goes back to 4, focus returns to the name. The keyboard never closes. A blank name becomes "Song {n}".
- **Tap** fills the BPM field by the transport's rule (average of the last taps). It needs its own tap timing: the transport's `tap()` changes the main tempo and must not be used.
- **Count** is a native `Menu`: 2 to 8, checkmark on the chosen one. It is dim and small so most people never touch it.
- **Tapping a row** loads it into the bar: the button says **Save**, a dim **Cancel** appears before it, and the row is marked like the stage's current row. Save and Cancel leave the bar empty.
- Keyboard budget (list keeps at least 3 rows of 44): 393x852: 852 - 59 - 44 - 104 bar - 291 pad = 354. 375x667 with the letter keyboard (about 300): 667 - 20 - 44 - 100 - 300 = 203.
- Without the keyboard, the bar is 104 (100 at 375) plus the bottom inset. The list is the row that gives way.

## 4. The stage
Black. Top to bottom, in the safe area; the list is the only row that grows:

| Row | 393x852 | 375x667 |
|---|---|---|
| Top: setlist name (16 dim, truncates), "3 of 12" (16 ivory, never truncates), **Done** (bold 18, 64 wide) | 44 | 44 |
| Song name: 28 bold (25 compact), up to 2 lines, centered, shrinks to .7 then truncates | 76 | 60 |
| Tempo: numeral 128 (100), the theme's tempo face, fixed size | 120 | 92 |
| Unit: "BPM", or "BPM · 3 beats" when the count isn't 4 (17 / 15 dim) | 24 | 20 |
| Beat: one segment per count beat, see below | 40 | 34 |
| Next: "Next" 14 dim over name 20 semibold and tempo 20 dim; at the last song "Last song" 20 dim | 56 | 52 |
| Count with: "Count with" 16 dim, **Click** **Voice** (`WordButton` 18); hairline above. Second pull request. | 44 | 44 |
| **Song list** | 238 | 213 |
| Gap | 12 | 8 |
| Previous, Play/Stop, Next | 93 | 72 |
| Bottom inset | 12 + 34 | 8 + 0 |
| **Total** | **852** | **667** |

- Safe area: 59 above and 34 below at 393, 20 and 0 at 375. Regular vs compact is `FrameMetrics`'s rule (725).
- **Without Click or Voice** (first pull request) the row isn't drawn and the list takes its 44: 282 and 257. Nothing else moves.
- **Beat:** segments 12 tall, 6 apart, across the margins, dim 35%. Beat 1 is 20 tall, so the accent shows at rest. The beat playing turns `live` with no fade-in and fades out in 0.12 s. Never shown lit when stopped.
- **List row** (44): number (15 dim, 28 wide), name (17 medium dim, one line, truncates), tempo (17 semibold dim, tabular). **Current**: name and tempo ivory, bold, and a 3x24 ivory capsule at left. The whole row is the target; it scrolls so the current song sits mid-list. Picking a song while playing carries on at its tempo.
- **Transport**: Play/Stop is the main screen's 93 (72) `live` circle. Previous and Next fill the space beside it at the full row height (136 x 93), words at 20 semibold with a chevron, dimmed to 40% when they can't act. While playing, Next and Previous start the new song on beat 1 at its tempo. Stopped, they stay stopped.
- Done stops the click and returns to the editor or list you came from. No swipe down: the list scrolls. The screen stays awake (`isIdleTimerDisabled`, as full screen). The main setup is untouched.
- Contrast on black, calculated (ivory / dim / live / danger): Rosewood 17.0 / 7.7 / 9.3 / 6.8; Midnight 17.8 / 6.6 / 8.5 / 7.0; Synthwave 18.3 / 8.3 / 13.1 / 9.0. The resting segment is 1.6 to 1.8 against black, and lit `live` is 5.1 to 7.2 against it.

## 5. Click or Voice (second pull request)
One choice for the whole app, remembered, on the stage only. **Voice** says "one, two, three…" to the song's count, in tempo, in place of the click sound; beat 1 is not accented by sound then. Not on the main Click screen. Not per song. Selected word: ivory, bold; the other dim, medium.

## 6. Limits and cases
- **0 songs**: the editor says "No songs yet. Add the first one below." Stage, in the toolbar and on the setlist row, is dimmed at 40%, with "No songs" under that setlist's name. You can't open an empty stage.
- **1 song**: Previous and Next dimmed, the Next row says "Last song".
- **30 songs**: the list scrolls; numbers go to two digits in a 28 wide column; the setlist has no cap, and 100 rows are fine.
- **Long names**: in rows they truncate; on the stage two lines at scale .7 hold 60 characters; the Setlists list and the current name at accessibility sizes wrap in full. The title truncates. "Everybody Wants to Rule the World (extended)" is the test.
- **Widest numeral**: "300" in Orbitron at 128 x .86 is about 255 wide, in 345.
- **Large text.** The frame above is for Large and below. From xLarge, or when it doesn't fit: the top row and transport stay pinned (their text capped at xxxLarge, one line, minimum scale .7), and everything between scrolls as one view, so the list is no longer its own scroller. At accessibility sizes the order is tempo, beat, then the song name, so the number is in sight without scrolling. Numerals are fixed size; names and words scroll.
  - Editor rows stack the tempo under the name (`SheetRow`). The add bar leaves the bottom and becomes the last rows of the list, so the keyboard doesn't fill the screen.
  - Count with: Click and Voice go one to a line.

## 7. States
| State | What shows |
|---|---|
| Stage stopped | Play triangle, no segment lit, tempo in ivory |
| Stage playing | Stop square, beat lit |
| Couldn't play | The main screen's alert "Couldn't play", on the stage |
| Setlists couldn't be read | On the Setlists list: the reason in `danger`, "Your setlists couldn't be read ({reason}). They're kept in Library/setlists.json, and nothing will be saved over them." New setlist is dimmed. The list is empty. |
| A save failed | An alert "Couldn't save" / "Your changes to {name} couldn't be saved ({reason}). They're on screen, but not kept." **And** a row at the top of the editor and of the Setlists list: **Not saved** (bold `danger`), the same sentence shortened ("Your last change couldn't be saved ({reason}). What's on screen is lost if you close the app."), and **Try again**. The row stays until a save works. Nothing says "Saved" otherwise. |

No save ever shows as done before the file is written.

## 8. Words
Setlists · New setlist… · Name (alert field) · New setlist / Rename setlist (alert titles) · Stage · Edit · Done · Songs · 12 songs · 1 song · No songs · No songs yet. Add the first one below. · Song name · BPM · Tap · 4 beats · Add · Save · Cancel · Next · Previous · Last song · Count with · Click · Voice · Not saved · Try again · Couldn't save · Delete {name}? · This can't be undone. · Hold a setlist to rename, duplicate or delete it.

## 9. VoiceOver
| Element | Label / value / hint or action |
|---|---|
| Library row | "Setlists" / "4" |
| Setlist row | "{name}" / "12 songs" / "Opens the songs"; its Stage button "Stage {name}" |
| Song row | "Song 3, {name}" / "112 BPM, 3 beats" / "Edits this song"; actions Move up, Move down, Delete |
| Fields | "Song name", "Tempo" (value "124", and "must be 20 to 300" when not) |
| Tap | "Tap tempo". Count: "Beats counted" / "4". Add, Save, Cancel as read |
| Stage song | "Now playing, {name}" / "112 BPM, 3 beats" |
| Stage next | "Next, {name}, 88 BPM"; at the end "Last song" |
| Segments | Hidden. The beat is never announced |
| Play/Stop | "Play" / "Stop", as the transport |
| Previous, Next | "Previous song", "Next song"; dimmed ones are `.notEnabled` |
| List row | "Song 3 of 12, {name}" / "112 BPM"; `.isSelected` on the current; hint "Goes to this song" |
| Count with | A container "Count with"; Click, Voice with `.isSelected` |
| Done | "Done" / "Stops the click and leaves the stage" |
| Not saved row | One element, "Not saved. {reason}", with the action "Try again" |

After Next, Previous or a picked song, post one polite announcement: "Song 4 of 12, Moon River, 88 BPM". It does not talk over the click, which is not speech.

## 10. Motion
Beat: as the main screen (no fade-in, 0.12 s out). Scrolling the list to the current song takes 0.2 s ease-out; with Reduce Motion it jumps. No scaling anywhere. Press: 60% opacity.

## 11. Build notes
New: `UI/Setlists/SetlistsView.swift`, `SetlistEditor.swift`, `StageView.swift`. Changed: `LibrarySheet` (the first row). Add `-sheet setlists` for screenshots.
The stage needs a tempo and count of its own that the Engine plays without going through `model.bpm` or the main setup; Orrin decides how. Not drawn: the editing state of the add bar, Edit mode, the editor at accessibility sizes, Reduce Motion.

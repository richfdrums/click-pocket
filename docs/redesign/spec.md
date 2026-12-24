# ClickPocket "Quiet": build spec

Drawn in `mockups/final.html`. Where the two differ, this file wins. Sizes are points.
The Engine, Sounds, Import logic and saved data don't change.

## 1. Rules
1. **Gold ("live") is only Play/Stop and the beat playing now.** Everything else is `ivory` or `dim`. Record is the one exception, in `danger`.
2. No boxes, outlines, shadows, glows or raised keys on controls. Selected = ivory, bold, and in the settings panel and bar switch a 2 pt underline. Not selected = dim, medium.
3. Every tap target is at least 44x44, except a step cell's width. A target may be much bigger than its ink.
4. The transport never moves between modes, and nothing covers it except native sheets and full screen.

## 2. Color
Add two stored values to `Palette` (`live`, `onLive`) and two computed ones on `Theme` (`ground`, `surface`).

| Role | Source | Used for |
|---|---|---|
| ground | `wood`; Portastudio `wood2` | page, sheets |
| surface | `wood2`; Portastudio `wood3` | settings panel |
| ivory, dim | existing | text and icons; labels, inactive choices, rules |
| live, onLive | new | Play fill and glyph, live beat |
| danger | existing; Portastudio changes | Record while on; destructive text in sheets |
| pads[i] | existing | tints, below |

| Theme | live | onLive | danger |
|---|---|---|---|
| Rosewood | D9A441 (= brass) | 2A1C0E | unchanged |
| Midnight | **7FA3F5** new | 0B0B0D | unchanged |
| Synthwave | 2DE2E6 (= playhead) | 14062B | unchanged |
| TG12345 | **FF8F86** new | 1C2226 | unchanged (amber) |
| Portastudio 244 | **9A4200** new | FFFFFF | C8281E becomes **B3211A** |

Contrast, calculated. Each cell is on ground / on surface; the pad columns are the lowest of the six pads.

| Theme | ivory | dim | live | danger | onLive on live | Pad name at rest | Pad name in flash | Flash against resting pad |
|---|---|---|---|---|---|---|---|---|
| Rosewood | 13.9 / 12.6 | 6.3 / 5.7 | 7.6 / 6.9 | 5.6 / 5.1 | 7.4 | 5.9 | 7.0 | 3.6 |
| Midnight | 16.7 / 15.6 | 6.1 / 5.7 | 7.9 / 7.4 | 6.6 / 6.2 | 7.9 | 7.0 | 7.7 | 4.2 |
| Synthwave | 16.8 / 15.8 | 7.6 / 7.2 | 12.0 / 11.3 | 8.3 / 7.8 | 12.0 | 7.1 | 5.7 | 3.4 |
| TG12345 | 11.2 / 9.5 | 5.6 / 4.8 | 5.9 / 5.0 | 6.4 / 5.5 | 7.3 | 5.1 | 5.7 | 3.1 |
| Portastudio | 12.9 / 14.4 | 5.6 / 6.3 | 5.0 / 5.6 | 5.0 / 5.6 | 6.7 | 8.4 | 6.2 | 3.5 |

At the bottom of Synthwave's gradient, dim is 5.7, live 9.1, danger 6.2. Don't put text on any other pair, and never lower text opacity except for disabled controls and while a button is pressed.

- **Ground** is flat, except Synthwave: `wood` to 55%, 2C0A3F at 85%, 4A0D4A at 100%. Remove the Portastudio hairlines and the other gradients.
- **Step mark**: `pad.mixed(with: ivory, 0.45)`. **Pad face**: vertical gradient, `ground.mixed(with: pad, 0.34)` to `ground.mixed(with: pad, 0.14)`; text ivory. **Pad flash**: the full `pad` color with `ground` text; Portastudio `pad.mixed(with: .black, 0.35)` with white text.
- **Hairline**: dim at 45%. **Fader track**: dim at 60%.

## 3. Type
Text scales. Add `Font.ui(size: CGFloat, relativeTo: Font.TextStyle, _ weight:)`, which returns `Font.custom(Theme.family, size:, relativeTo:)`; the present `Font.ui` stays for sheets. Numerals use fixed sizes.

| Item | Size | Scales with | Weight |
|---|---|---|---|
| Click / Groove | 26 | title | bold on, medium off |
| Settings sentence | 20, line 28 (compact 18, line 22) | title3 (compact headline) | values semibold ivory, linking words regular dim |
| Steps / Pads, bar switch | 18 | headline | bold on, medium off |
| Tap, Record, Sounds | 20 | title3 | semibold |
| Pad name | 18 | headline | semibold |
| Panel choices | 17 | body | bold on, medium off |
| Preset name, "edited"; panel labels | 16 | callout | medium |
| BPM unit | 15 (compact 13) | subheadline (compact footnote) | medium dim |
| Row name; pads hint | 14 | footnote | semibold ivory; medium dim |
| Sound names under Sounds | 13 | footnote | medium dim |

**Numeral faces.** Multiply every numeral size by the factor.

| Theme | Heavy (accent) | Medium (others) | BPM | Factor |
|---|---|---|---|---|
| Rosewood, Midnight | Avenir Next Heavy | Avenir Next Medium | Avenir Next DemiBold | 1 |
| Synthwave | Orbitron ExtraBold | Orbitron Medium | Orbitron Bold | beats .74, BPM .86 |
| TG12345 | Gill Sans Bold | Gill Sans | Gill Sans SemiBold | 1.06 |
| Portastudio | Helvetica Neue Bold | Helvetica Neue | Helvetica Neue Bold | 1 |

BPM: 112 regular, 76 compact, tracking -4.5%, monospaced digits, one line, minimum scale .7. Drop `legendCaps`.

## 4. The frame, both modes
Regular when the safe area is at least 725 tall, else compact. Side margin 24. Heights top to bottom, in the safe area (393x852: 59 above, 34 below, 759 left; 375x667: 20 above, 0 below, 647 left):

| Row | 393x852 Groove | 393x852 Click | 375x667 Groove | 375x667 Click |
|---|---|---|---|---|
| Header: Click, Groove (20 apart); full screen, theme icons 44x44 | 44 | 44 | 44 | 44 |
| Preset row | 44 | 44 | 44 | 44 |
| Settings sentence, full width, chevron at right | 60 | 60 | 48 | 48 |
| **Middle**: view row | 44 | | 44 | |
| count row | 32 | | 26 | |
| grid or pads | 264 | | 264 | |
| beat count | | 301 | | 293 |
| tempo fader | | 44 | | 44 |
| spare | 5 | | 3 | |
| Gap (min 8 regular) | 15 | 15 | 4 | 4 |
| BPM, gap, unit; − and + beside | 96+4+20 | 96+4+20 | 60+0+16 | 60+0+16 |
| Gap (min 16 regular) | 26 | 26 | 14 | 14 |
| Transport: Tap, Play/Stop circle, Record or Sounds | 93 | 93 | 72 | 72 |
| Bottom inset (min 0 regular) | 12 | 12 | 8 | 8 |
| **Total** | **759** | **759** | **647** | **647** |

- The Middle is the only row that grows: 345 and 337 here. Groove needs 340 regular, 334 compact, aligned to the top.
- 725 is regular Groove with every gap at its minimum. When there's less than 754, shrink the bottom inset first, then the lower gap, then the upper one. A 375x812 iPhone with 728 is regular. Screens too short for compact Groove (644) use the scrolling layout in section 9.
- − and + are 72 tall (compact 64), thin glyphs without circles; tap for 1, hold to repeat as `RepeatButton` does now.
- Play is centered. Tap and the right slot fill the space on each side, the full height of the row.
- Right slot: **Click**: "Sounds" over the short names of accent, beat, and subdivision unless it's off ("Blk Hi, Block, Tick"), up to 2 lines. **Groove**: ring + "Record"; on: filled dot + "Recording" in `danger`.
- Unit label, exactly: /4 "BPM"; /2 "BPM, counting half notes"; /8 "BPM, counting 8th notes"; /16 "BPM, counting 16th notes".
- Preset row: SF Symbol `music.note.list`, name (one line, truncates), "edited" (never truncates). With no preset it says "Library". Opens the library.
- iPad or any wide window: center the content, at most 430 wide.

**The sentence.** Line 1 is rhythm, line 2 is gap. Bold parts are ivory.
- Click: **{meter}** [as **{grouping}**] , in **{subdivision}** [, swung **{n}%** | , straight]. Off: ", beats only". Triplets have no swing part.
- Groove: **{meter}** in **{resolution}**, **{1 bar | 2 bars}** [, swung **{n}%** | , straight], swing only if `groove.swings`.
- Grouping is given for /8 and /16 with 2 or more groups. Five or more equal groups read "8 × 2".
- "Swung" from .505 up, as `SwingAmount` does now.
- Gap: "Gap click off", or "Gap: play **3** bars, mute **1**".

**Fitting it.** Text width is the screen less 82 (311 at 393, 293 at 375); in the panel beside Done, less 96 (297 and 279).
- **Click:** if line 1 fits at full size, use it. If not, break it into two lines, never shrinking: "15/8 as 2+2+2+2+2+2+3," then "in 16ths, swung 62%" (or "beats only"). The gap is then line 3. Use `ViewThatFits(in: .horizontal)` with the two versions.
- A third line makes the row 28 taller (compact 22), taken from the beat count. Three rows of beats still fit (section 5).
- **Groove:** always one line, minimum scale .8, because the grid has no height to give. (Worst case: beside Done on a 375x812 phone, .83.)
- The panel applies the same rule by itself; its extra line makes the panel taller.

Longest real strings, measured in every theme's typeface (Avenir Next / Gill Sans / Helvetica Neue):

| String | At 20 | At 18 | Result |
|---|---|---|---|
| 15/8 as 2+2+2+2+2+2+3, in 16ths, swung 75% | 441 / 387 / 424 | 397 / 348 / 382 | breaks |
| 15/16 as 2+2+2+2+2+2+3 (longest first line) | 252 / 219 / 234 | 226 / 197 / 210 | fits everywhere |
| 7/8 as 2+2+3, in 16ths, swung 75% | 326 / 287 / 321 | 294 / 259 / 289 | breaks where it doesn't fit |
| Groove: 16/2 in quarters, 2 bars, swung 75% | 333 / 301 / 336 | 300 / 271 / 302 | scale .93 at worst, .88 beside Done |
| Gap: play 16 bars, mute 16 | 249 / 218 / 243 | 224 / 197 / 218 | fits everywhere |

## 5. Click: the count
The Middle holds the count, vertically centered, and the tempo fader (44 tall) at its bottom.

**Rows.** Up to 8 beats: one row. More: break only at a group start (any beat in /2 and /4), using the fewest rows of 8 or fewer, then the most even, then the longer row first. The results:

| Beats | /2 and /4 | /8 and /16, default grouping |
|---|---|---|
| 9 | 5+4 | 6+3 |
| 10 | 5+5 | 6+4 |
| 11 | 6+5 | 6+5 |
| 12 | 6+6 | 6+6 |
| 13 | 7+6 | 6+7 |
| 14 | 7+7 | 8+6 |
| 15 | 8+7 | 6+6+3 |
| 16 | 8+8 | 8+8 |

Other groupings of 9, 11, 13 and 15 follow the same rule: 15 as 2+2+2+2+2+2+3 is 8+7.

**Widths.** `n` = beats in the longest row, `g` = the most gaps in a row (between groups; in /2 and /4 every beat is its own group). Margin 24, or 14 when n = 7, 6 when n = 8. `gap = g == 0 ? 0 : min(16, (width - 44n) / g)`, `cell = (width - gap*g) / n`. Rows align left. Every meter and grouping gives cells of at least 44 at 375 and 393 wide.
**Row height:** `(Middle - 44) / rows`, where 44 is the fader; at most 150 for one row, 112 for more. Center the rows in what's left.

Three rows, worst case (15 beats in 3s, with a three-line sentence, so the Middle has lost 28 or 22). A row needs 1.15A for a lit accent, 8 + 20 for the syllable, and 6 for the beam:

| | Middle | Rows get | A | A row needs |
|---|---|---|---|---|
| 393x852 | 345 - 28 = 317 | (317 - 44) / 3 = 91 | 43.9 | 84.5 |
| 375x667 | 337 - 22 = 315 | (315 - 44) / 3 = 90 | 41.5 | 81.7 |

**A cell**, top to bottom: numeral, syllable, beam. The whole cell is the target.
- `A = min(96, cell * 1.2, rowHeight * .62)`; use `cell * .8` in place of 1.2 when the meter has 10 or more beats.
- **Widths never touch.** Lit (1.15), the widest number in the meter, at its own level's size and in the theme's typeface, is at most `cell - 4` wide. If it isn't, shrink A for the whole meter until it is, so accents stay one size. Two neighbors are both enlarged while one fades, and must still read as two numbers.
- **Accent**: A, heavy, ivory. **Normal**: .74A, medium, ivory. **Ghost**: .5A (min 16), medium, dim. **Mute**: no numeral; a dim bar .36A wide (min 12), .09A tall (min 4). All sit on one baseline.
- **Syllable**, centered under its own numeral, 16 to 24, dim: 2 = "&", 3 = "& a", 4 = "e & a", off = none (keep no space). Shrink to fit the cell. In /8 the same signs mark its 16ths.
- **Beam**: 2 pt hairline, inset 4 at each end, one per group.
- **Lit**: numeral or bar in `live`, scaled 1.15 from the baseline, plus a 6 pt `live` beam under that cell. The beam is the same size at every level, so ghosts and mutes still show the beat.

Tap cycles accent, normal, ghost, mute. Fader: 20 to 300.

## 6. Groove
**View row** (44): Steps, Pads; at right in Steps with 2 bars, "Bar **1** 2"; in Pads, "Top is hard, bottom is soft".
Bar switch: the bar shown is bold and underlined; the bar playing has its number in `live`.

**Count row** (32, compact 26), both views: "1 & 2 &", or "1 e & a" for four steps, "1 & a" for three. It follows the beat in whichever bar plays. The live step is bold, `live`, 30 (compact 26); others 15 semibold ivory on the beat, 13 dim off it. Below a 16 pt column, show only beat numbers; on an off-beat step, the beat it belongs to stays lit.

**Steps**: 6 rows of 44. Names are 60 wide and stay put. `cell = max(14, (width - 108) / steps)`; wider patterns scroll sideways with their count row.
- Hit: capsule 12 wide (at most 68% of the cell); hard 32, medium 20, soft 9 tall.
- Empty: dot 5 at dim 85% on a beat, 3 at dim 55% off it.
- **Playhead**, only when the bar shown is playing. The live column differs in size and brightness, not only hue:
  - a full-height column wash, `live` at 22%;
  - its hits turn `live` and grow to the cell's width less 2 (at most 18), corners 6, and to 38, 26 or 14 tall;
  - its empty dots turn `live` and grow to 8;
  - its number in the count row grows to the live size above.
- Tap a name for its pad sheet. Tap a step: empty, hard, medium, soft.

**Pads**: 3x2, 3 apart, filling the same 264 tall area, outer corners 22. Name bottom left. Three marks at right (22, 14, 6 tall) at the centers of the hard, medium and soft thirds. Flash on hit; no scaling.

## 7. Settings panel
Replaces `MeterSheet` and the inline subdivision, resolution, bars, swing and gap controls. It's an overlay owned by `RootView`, not a `.sheet`: a sheet would cover the transport.

- **Opens** by tapping the sentence. Slides from the top edge in 0.3 s, `surface`, bottom corners 28, background into the top safe area.
- **Under it**, above the tempo, sits the count row (section 6) so the beat stays visible. In Click it adds 12 at each group start. It appears only with the panel.
- **Closes** with Done, an upward swipe on the grabber, or VoiceOver's escape. Tapping the transport doesn't close it. It also closes when the library, sounds or full screen opens.
- Changes apply at once; the sentence at the top of the panel updates.
- Height: at most 408 below the safe-area top (compact 396), plus 28 (22) with a three-line sentence. The tempo starts 508 below it (compact 477), so 72 (59) or more is left for the count row, centered there. If content is taller, it scrolls inside with the sentence and Done fixed.
- Done's target is 52 wide, 12 from the edge.

Rows are 44 tall, the sentence 60 (compact 48); add 4 after rows 3 to 6, and 24 at the bottom for the grabber:

| Row | Click | Groove |
|---|---|---|
| 1 | Sentence, Done | same |
| 2 | Meter: 7 common meters | same |
| 3 | Beats: − n +, / 2 4 8 16 (drop the slash at 375) | same |
| 4 | Grouping, when `groupings.count > 1`; scrolls sideways, chosen one in view | Steps: `Groove.resolutions` |
| 5 | Subdivide: `Subdivision.options`; hidden with one option | Length: 1 bar, 2 bars |
| 6 | Swing: fader, "Straight" or "62%"; double tap = straight | same |
| 7 | Gap click: Off, On | same |
| 8 | Play − n +, Mute − n + (1 to 16); only when on | same |

Swing stays in place but disabled at 40% when nothing swings. If none of the common meters matches, none is marked. Steppers disable at their limits and repeat while held.

## 8. Sheets and full screen
Keep every sheet native, with its present content, order, swipe and hold actions, alerts and navigation. Shared style:
- `themedList()`: `ground`, plain list style. `themedRows()`: clear row background, separators dim at 28%. Headers 15 dim.
- Tint `ivory` (was `brassHi`), checkmarks ivory, Done bold, volume uses the new fader.

| Sheet | Change |
|---|---|
| Library | Current preset 22 semibold with its saved state; Save bold ivory when edited, dim and disabled when not. Empty state and load error keep their words. Add the footer "Hold a preset to rename, duplicate or delete it." Stem Studio section stays behind its flag. |
| Sounds | Detents `.fraction(0.65)`, `.large`. Content as now. |
| Pad, Sound list, Theme | Style only. Swatch: ground, "120" in ivory, a live dot. |
| Import, Stem Studio browser | Style only. "Two bars" becomes a native `Toggle`. `GroovePreview` uses step-mark tints; velocity by height. |
| Full screen | As now; no glow. Downbeat uses `live`, or `brass` for Portastudio (its live is too dark on black). |

## 9. States

| State | What shows |
|---|---|
| Stopped | Play triangle; nothing lit |
| Playing | Stop square; beat lit |
| Gap silence | Stop square; no beat, playhead or bar number lit; full screen dark |
| Recording | Filled dot, "Recording". Stays armed when stopped, as now |
| Edited | "edited" beside the name |
| No preset | "Library" in the preset row |
| Playback error | Same alert, moved to `RootView` |
| 1 or 2 bars | Bar switch only with 2 |

**Large text.** The frame in section 4 is only for text sizes up to Large (the default); smaller settings use the Large sizes. From xLarge up, or when the frame doesn't fit:
- Tempo and transport stay pinned at the bottom, at the heights in section 4, with their text capped at xxxLarge, one line, minimum scale .7.
- Everything above them becomes one `ScrollView`, so any row may grow. **Exception: the pads never go in a scroll view**, because it delays hits. In Pads, the view row, count row and pads stay fixed above the tempo, and only the rows above them scroll. The scroll gives way, not the controls. The Middle takes its natural height: 264 for the grid or pads, 150 (112 a row) for the count.
- The sentence, preset row, panel and sheets grow without a cap. Sentence lines wrap freely.
- Header, view row, row names and pad names are capped at xxxLarge, minimum scale .7, with `.accessibilityShowsLargeContentViewer`. The pads hint moves below its row.
- At accessibility sizes the panel stacks labels above choices.
- With Display Zoom (320 wide), beat cells may drop under 44 wide.

## 10. Motion
- Beat: lights with no fade-in, so it never reads late; fades out in 0.12 s. Use one paused-when-stopped `TimelineView` per count, as now.
- Selection 0.12 s ease-out. Press: 60% opacity, no scaling.
- BPM: keep `numericText`. Pad flash: 0.3 s fade.
- **Reduce Motion:** no 1.15 scale (color and beam remain), panel cross-fades in 0.15 s, no `numericText`.

## 11. VoiceOver
Keep every existing label, value and action. New or changed:

| Element | Label / value / hint or action |
|---|---|
| Sentence | "Settings" / the sentence in words, "7/8, grouped 2 2 3" / "Opens settings" |
| Beat | "Beat 6, mute"; "of 7" in the value; syllables and beams hidden |
| Count rows | Hidden; the live beat is never announced |
| Sounds | "Sounds" / full names: "Accent Woodblock (high), beat Woodblock…" |
| Preset row | as now; "Library" with no preset |
| Panel choices | Text, `.isSelected`, in a container labeled as its row. Meters read "7/8" |
| Steppers | "Beats per bar", "Bars played", "Bars muted": adjustable, with the number as value |
| Tempo fader | Existing label; value "116 BPM" |
| Swing | value "Straight" or "62 percent" |
| Bar switch | "Bar 1", `.isSelected` |

When the panel opens, focus goes to its sentence; closing returns focus to the sentence. Content it covers is `accessibilityHidden` and not hit-testable. The transport stays reachable.

## 12. Where the code goes

| Now | Becomes |
|---|---|
| `RootView` | Owns the frame, panel, sheets, full screen and error alert |
| `BasicClickView`, `BeatRow`, `BeatDot` | Middle of Click: `BeatCount` + fader |
| `TempoControl`, `TransportBar` | One shared `Transport` |
| `RepeatButton` | Kept, no background |
| `SubdivisionControl`, `GapControl`, `MeterSheet`, `SwingAmount`, `MeterLabel` | Deleted; in `SettingsPanel` |
| `GrooveView`, `StepGrid`, `PadGrid` | Middle of Groove, restyled |
| `KeySegmented` | `WordChoice` |
| `Fader` | 2 pt track, 6x28 ivory marker, 44 tall; same gestures |
| `KeyButtonStyle`, `KeyToggleStyle`, `KeyBackground`, `KeyFace`, `Legend`, `Readout`, `QuadrantWindow`, `Look`, `key*` colors | Deleted in the last slice |
| `LibraryMusic` asset | Deleted |

Keep every launch argument (`-mode`, `-surface`, `-theme`, `-sheet library`, and in debug Stem Studio builds `-importServer` and `-importSong`), and add `-sheet settings` and `-sheet sounds` for screenshots. Themes still rebuild the root by `id`.

**Homes for the contract:** mode, theme, full screen: header. Library, preset, edited: preset row. Play, BPM, −/+, Tap, unit, Record, click sounds: transport. Tempo fader, beat levels: Click's Middle. Meter, grouping, subdivision, resolution, bars, swing, gap: panel, with values in the sentence. Steps/Pads, bar shown, pad sheets: Groove's Middle. The rest: section 8.

## 13. Build order
Each slice builds, passes the existing tests, and keeps every function reachable. New files go under `ClickPocket/UI`; source folders are synced, so the Xcode project needs no change.

1. **Colors and frame.** New tokens; header, preset row, shared transport. The old middle controls stay, meter button included, in a temporary arrangement:
   - Groove: the Steps/Pads switch and the pattern (up to 324 with its bar switch) stay fixed. Meter, resolution, bars, swing and gap move to a `ScrollView` below them. With no sentence yet, the Middle is 405 (compact 385), so 81 (61) or more shows. Don't put the pads in a scroll view: it would delay hits.
   - Click: meter, beats, subdivision, swing, gap and fader go in one `ScrollView`.

   *Files:* `Theme/Theme.swift`, `Theme/Controls.swift`, new `Frame/Header.swift`, `Frame/Transport.swift`, `RootView`, `BasicClickView`, `GrooveView`, `ClickPocketApp` (tint becomes `ivory`). *Check:* every old control reachable, transport in the same place in both modes, five themes, 375x667.
2. **Settings.** Sentence, panel, count row; delete the controls it replaces and both temporary scroll views. The old pattern (324) then fits Groove's 334 or more. *Files:* new `Settings/SettingsSentence.swift`, `Settings/SettingsPanel.swift`, `Frame/CountRow.swift`, `RootView`, `BasicClickView`, `GrooveView`; delete `MeterSheet`, `GapControl`. *Test:* sentence text for every subdivision, unit, gap and swing case; the long strings in section 4 at 375 and 393.
3. **The count.** *Files:* new `Basic/BeatCount.swift`, `Basic/BeatLayout.swift` (pure), `BasicClickView`. *Test:* row breaks for 1 to 16 beats, every grouping, including one beat and 3/8; cells at least 44 at 375 and 393 wide.
4. **Groove.** *Files:* `GrooveView`, `StepGrid`, `PadGrid`. *Check:* 7/8, 4/4 16ths with 2 bars, 12/8 16ths scrolling, recording, gap silence.
5. **Sheets, cleanup, accessibility.** *Files:* the sheets in section 8, `Theme.swift`, `Controls.swift`, `FullScreenClickView`, `Import/ImportGrooveView`, `Import/StemStudioBrowser`, assets; delete unused types. *Check:* VoiceOver, largest text, Reduce Motion, five themes, build with `STEM_STUDIO` on and off.

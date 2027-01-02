# Functionality contract

Everything here must still work, and be findable, after the redesign.

**Global:** switch Click/Groove; open the library; choose a theme (3: Rosewood, Synthwave, Midnight; Rich removed TG12345 and Portastudio 244 on 2026-12-23);
current preset name and "edited" state, tapping it opens the library; playback error alert.

**Transport, both modes:** Play/Stop; BPM 20–300; − and + (tap for 1, hold to repeat); Tap tempo. The unit label names the note when the meter's unit isn't a quarter.
Click mode also has a tempo slider.

**Meter sheet:** common meters; beats per bar; note unit; in Click mode, grouping for odd /8 meters (shown on the meter button, e.g. 2+2+3).

**Click mode:** one mark per pulse, spaced by group, tap to cycle accent/normal/ghost/mute, current beat lights (not in gap silence);
subdivision choice (options depend on meter); swing amount when the subdivision swings; sounds sheet with a sound and volume for accent, beat and subdivision.

**Gap click, both modes:** on/off; bars played; bars muted.

**Groove mode:** resolution; 1 or 2 bars; swing when it applies; Steps and Pads views.
- Steps: 6 rows, a column per step, bar 1/bar 2 switch when there are 2; tap cycles empty/hard/medium/soft; three visibly different velocities; beat starts distinguishable; playhead; tap a row's name for its pad sheet (sound, volume, clear row).
- Pads: 6 pads, velocity from where you touch (top hard, bottom soft), flash on hit; Record on/off, only in Groove. Record is on the transport in both views.

**Full screen:** the beat number, downbeat distinct, dark in gap silence; tap plays/stops; × or swipe down closes. Reachable from both modes.

**Sound list:** import samples; own samples by folder with delete; kit, percussion, electronic, click; tap to choose and hear.

**Library:** preset in use with Save when edited; save as new; load; rename; duplicate; delete with confirmation; empty state; load error.
Behind the STEM_STUDIO build flag: import from the network or a file, and the bar picker.

**Accessibility:** every control keeps its VoiceOver label, value and action. Large text must not break a screen.

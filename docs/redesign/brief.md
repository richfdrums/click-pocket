# Redesign brief

The user, a drummer, likes what ClickPocket does and dislikes how it looks: it "feels crowded and busy".
Redesign the whole UI. Keep all of the functionality in `functionality.md`.

**Used:** in a practice room, phone on a stand or music desk, often at arm's length with sticks in hand.
**Platform:** iPhone, iOS 18+, SwiftUI. Portrait first.

## What makes it feel busy now
- Groove has three stacked rows of segmented buttons before the pattern begins.
- The gold accent is on nearly every control, so nothing stands out, Play included.
- Nearly every control has its own filled, outlined box.
- Things set once (meter, resolution, bars, gap, swing) weigh as much as things used constantly (Play, tempo, the beat).
- Click and Groove put the same controls in different places.
- Empty space sits between groups by accident instead of framing what matters.

## A direction succeeds when
- At arm's length you see at once: whether it's playing, the tempo, and where the beat is.
- Play/Stop, tempo and Tap are always on screen, in the same place in both modes.
- Everything else is at most one obvious tap away, and its current value is visible without opening anything.
- Touch targets are at least 44 pt; body text meets 4.5:1 contrast.

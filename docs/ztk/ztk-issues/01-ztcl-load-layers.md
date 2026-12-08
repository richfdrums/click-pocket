Upstream: `beetlebugorg/ztcl`, `docs/dev/audio-engine.md` section 4 ("Sounds"). Filed here so Jeremy and his agents can pick it up from the ClickPocket tracker; move it upstream if that is easier.

`docs/dev/audio-engine.md` gives `load` velocity layers:

```tcl
-layers {0.5 {soft1.wav soft2.wav} 1.0 {hard1.wav hard2.wav}}
```

"A drum has velocity layers, each with several recordings of one hit: `-layers {0.5 {soft1.wav soft2.wav} 1.0 {hard1.wav hard2.wav}}` gives each layer its highest gain and its recordings; a hit plays the layer of its gain, and the recordings of a layer in turn (round-robin)."

The released `load` (1.0.0-beta.10) takes `FILE`, `-data BYTES`, or `-wave SHAPE`, with `-freq`, `-length`, `-attack`, `-decay`, `-sustain`, and `-release`. `-layers` is not in the option list, and it is parsed as a boolean:

```tcl
$ cat layers.tcl
ztcl::audio configure -device offline
ztcl::audio load -layers {0.5 {a.wav b.wav}}

$ ztcl --allow audio,event layers.tcl
value for "0.5 {a.wav b.wav}" missing
```

## Why it matters

A drum app does not just scale one recording by gain. Soft, medium, and hard hits are separate recordings of the same drum, and repeated hits of one velocity rotate through several takes so a fast roll does not sound like a machine gun. ClickPocket's `SoundBank.resolve` does exactly this today, and a port loses it without `-layers`.

The pattern side already has the selector: a step is a gain from 0 to 1, so the layer can be the step's gain and the round-robin can be per layer.

## Questions

- Is `-layers` planned for a follow-up to stage 2, or later?
- If later, is the intended workaround one `load` per layer and one track per layer, with the gains in the steps? That is portable but loses the round-robin.
- When `-layers` lands, does a hit choose its layer from the step's gain, the track's `-gain`, or their product?

I can test it with WAVs on a build of `main` when it is ready.

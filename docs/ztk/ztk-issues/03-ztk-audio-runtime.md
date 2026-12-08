Upstream: `beetlebugorg/ztk` for the runtime and the bundle, with `beetlebugorg/ztcl` for the engine stages. Filed here so Jeremy and his agents can pick it up from the ClickPocket tracker.

References:

- https://github.com/beetlebugorg/ztcl/issues/1140 (stage 3: the sound devices)
- https://github.com/beetlebugorg/ztcl/issues/1141 (stage 4: background, bundle keys, Now Playing)
- https://github.com/beetlebugorg/ztk/issues/660 (a callback at each display frame)

Close this if the upstream issues already cover it; the point is that no ztk issue covers the runtime and bundle side.

## What works today (ztk 1.0.0-beta.10, macOS)

The capability is plumbed, and the offline engine runs headless:

```tcl
$ cat app.tcl
puts "ztcl::audio: [info commands ztcl::audio]"
ztcl::audio configure -device offline -rate 48000
puts "offline engine ok, rate [ztcl::audio cget -rate]"

$ ztk --headless --allow audio,event app.tcl
ztcl::audio: ::ztcl::audio
offline engine ok, rate 48000
```

## What does not

```tcl
$ cat play.tcl
ztcl::audio configure -device default

$ ztk --allow audio,event play.tcl
ERROR: the audio device is not available on this platform
OPTIONS: ZTCL AUDIO UNAVAILABLE
```

The same happens with `ztcl` on macOS. The CoreAudio device is in the ztcl engine (1.0.0-beta.8), but the standalone host does not fill `Interp.device_host.audio_open`. Design section 9 says ztk fills it on iOS and macOS.

## What a click or practice app needs

1. `ztk` and a bundled app fill `audio_open` and `audio_close` on iOS and macOS, so `configure -device default` plays.
2. A bundled app keeps the `audio` capability and the audio module (worth a test), and a project can ask for background audio so `ztk bundle` writes `UIBackgroundModes` `audio` (ztcl#1141). `ztk bundle --ios-plist FILE` can add the key by hand today.
3. `position -heard` is readable at display rate (ztk#660).

## A reference app

ClickPocket is a click and metronome app (SwiftUI) that is testing a port to `ztcl::audio`. Its `BasicClick` model is now a Tcl `TRACKS` generator, and 27 offline tests assert exact beat frames, swing, gap, tempo changes, and determinism. It is a useful stress test for the engine: odd meters, swing, gap click, per-track choke, tempo changes, background audio, and a lock screen.

The generator and tests are in `prototype/ztk/` of this repository.

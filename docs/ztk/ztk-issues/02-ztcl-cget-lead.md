Upstream: `beetlebugorg/ztcl`, `docs/dev/audio-engine.md` section 4. Filed here so Jeremy and his agents can pick it up from the ClickPocket tracker; move it upstream if that is easier.

The design's command table has:

```text
ztcl::audio cget -device|-rate|-latency|-lead|-session|-command
```

On 1.0.0-beta.10, `cget` accepts `-command`, `-device`, `-interruption`, `-latency`, `-nowplaying`, and `-rate`:

```tcl
$ cat lead.tcl
ztcl::audio configure -device offline -rate 48000
ztcl::audio cget -lead

$ ztcl --allow audio,event lead.tcl
bad option "-lead": must be -command, -device, -interruption, -latency, -nowplaying, or -rate
```

`cget -session` is also absent, though the `session` subcommand covers the same ground, so that one may be on purpose.

## Why `-lead` matters

`-lead` is the render lead: the time from a frame in `render` to the ear. `position -heard` subtracts it. A metronome screen that draws its numeral from `position -heard` needs the lead to line the screen up with the ear; without it, the only option is to read `position` and guess a constant.

With `-device offline` the answer is presumably 0, which is a fine value to have now.

## Question

Is `-lead` meant to arrive with stage 3, when a device has a real latency, or should it be readable now (0 with `-device offline`)?

# Tickets for the ztk and ztcl work

These are filed in this repository so Jeremy and his agents can pick them up
with the access they already have. Each issue names its upstream repo.

| Issue | Upstream | What |
| --- | --- | --- |
| [#7](https://github.com/richfdrums/click-pocket/issues/7) | `beetlebugorg/ztcl` | `load -layers`: velocity layers with round-robin, in the design but not the command |
| [#8](https://github.com/richfdrums/click-pocket/issues/8) | `beetlebugorg/ztcl` | `cget -lead`: in the design's command table but not an option |
| [#9](https://github.com/richfdrums/click-pocket/issues/9) | `beetlebugorg/ztk` | Fill the audio host table on iOS and macOS; write the background bundle key |

The markdown files are the bodies as filed. To move one upstream:

```sh
gh issue create --repo beetlebugorg/ztcl \
    --title '[ztcl] load -layers (velocity layers with round-robin) is in the design but not the command' \
    --body-file docs/ztk/ztk-issues/01-ztcl-load-layers.md
```

The third one overlaps ztcl#1140 and ztcl#1141 by design: those track the engine
stages, and #9 tracks the ztk runtime and bundle side, which has no issue of its
own.

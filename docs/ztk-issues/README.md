# Tickets for the ztk and ztcl repos

These are ready to file, but this account has read-only access to
`beetlebugorg/ztcl` and `beetlebugorg/ztk`, and the REST API answers 404 for a
new issue. File them with an account that can, or hand them to Jeremy.

| File | Repo | Title |
| --- | --- | --- |
| `01-ztcl-load-layers.md` | beetlebugorg/ztcl | `ztcl::audio: load -layers (velocity layers with round-robin) is in the design but not in the command` |
| `02-ztcl-cget-lead.md` | beetlebugorg/ztcl | `ztcl::audio: cget -lead is in the design but not an option` |
| `03-ztk-audio-runtime.md` | beetlebugorg/ztk | `ztcl::audio on ztk: fill the audio host table on iOS and macOS, and write the background key` |

Each file is the body only. The first line is not a title.

```sh
gh issue create --repo beetlebugorg/ztcl \
    --title 'ztcl::audio: load -layers (velocity layers with round-robin) is in the design but not in the command' \
    --body-file docs/ztk-issues/01-ztcl-load-layers.md

gh issue create --repo beetlebugorg/ztcl \
    --title 'ztcl::audio: cget -lead is in the design but not an option' \
    --body-file docs/ztk-issues/02-ztcl-cget-lead.md

gh issue create --repo beetlebugorg/ztk \
    --title 'ztcl::audio on ztk: fill the audio host table on iOS and macOS, and write the background key' \
    --body-file docs/ztk-issues/03-ztk-audio-runtime.md
```

The third one overlaps ztcl#1140 and ztcl#1141 by design: those track the engine
stages, and this one tracks the ztk runtime and bundle side, which has no issue
of its own.

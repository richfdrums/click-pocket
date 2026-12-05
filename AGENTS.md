# Project instructions

## Commit attribution

Every commit authored by the AI agent ends with this trailer, as the last line of
the message, after a blank line:

```text
Co-Authored-By: DeepSeek V4.1 Flash Free <noreply@opencode.ai>
```

This follows the older Claude commits in this repository, which use
`Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

- Add it to every commit the agent creates, including small docs and chore
  commits.
- Keep it as the final trailer. If a commit has other trailers (`Fixes:`,
  `Refs:`), put them before it.
- Do not add it to commits the user authors by hand.

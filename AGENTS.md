# Project instructions

## Commit attribution

Every commit authored by an AI agent ends with a `Co-Authored-By:` trailer that
names the model and agent that actually wrote the commit, as the last line of the
message, after a blank line. Use the name and noreply address of the model in use
at the time, not one copied from an earlier commit. For example:

```text
Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
Co-Authored-By: DeepSeek V4.1 Flash Free <noreply@opencode.ai>
```

(One line per commit, for whichever model wrote it. The two lines above are
separate examples, not a pair.)

- Add it to every commit the agent creates, including small docs and chore
  commits.
- Keep it as the final trailer. If a commit has other trailers (`Fixes:`,
  `Refs:`), put them before it.
- Do not add it to commits the user authors by hand.

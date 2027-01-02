# ClickPocket on ztk: status and handoff

**2027-01-02** · [ClickPocket tracker](https://github.com/richfdrums/click-pocket/issues)

This note gives the state of the ztk port on 2027-01-02, for the team that takes
it over. The work so far was done in Claude Code sessions, whose memory the
team cannot see. This note holds what that memory held. Read it with
[the port plan](ztk-port-plan.md) and [the 12-10 note](ztk-status-2026-12-10.md).

## In short

- On 2026-12-09 Rich chose a **real port** of ClickPocket to ztk, not a
  prototype only. On 2026-12-10 he chose **the canvas** for the screen, because
  he wants the port as close to the Swift app as possible.
- The prototype is on `feat/ztk-port`, in `prototype/ztk/`. It has not changed
  since 2026-12-10 (`af494eb`).
- Every upstream issue that the port waited on is closed, and the fixes are in
  ztk and ztcl **1.0.0-beta.30** (2026-12-28). Nothing in the plan is blocked
  by ztk now.
- The Swift app on `main` changed a lot after 2026-12-10: a redesign
  ("Quiet"), five drum kits, and setlists. The port plan now lists them.
- Nothing was tested on beta.30 yet. That is the first job.

## Upstream

ztk and ztcl are by Jeremy (`beetlebugorg` on GitHub). He ships betas often,
and he uses Rich's iPhone results as device tests. Comments on his issues are
welcome; keep them short and factual.

| Issue | State | What it gives the port |
| --- | --- | --- |
| [ztk#1926](https://github.com/beetlebugorg/ztk/issues/1926) | Closed (ztk#1927) | `ztk bundle` writes whole-page segments, so a device app starts with no `pad-segments.py` |
| [ztcl#2058](https://github.com/beetlebugorg/ztcl/issues/2058) | Merged | `ztcl::audio load` uses the host decoder; a kit CAF, an M4A and an AIFF loaded (tested on the Mac) |
| [ztcl#1141](https://github.com/beetlebugorg/ztcl/issues/1141) | Closed | The audio session: Silent mode, background, calls, route changes, Now Playing, remote play/pause |
| [ztk#1911](https://github.com/beetlebugorg/ztk/issues/1911) | Closed (ztk#2027) | `ztk::ios::Slider` |
| [ztk#1921](https://github.com/beetlebugorg/ztk/issues/1921) | Closed (ztk#1925) | `ztk --ios run test`, bundle names, `ztk test --allow audio` |
| [ztk#2140](https://github.com/beetlebugorg/ztk/issues/2140) | Closed 2026-12-20 | The five questions of the port; answers below |
| [ztk#2148](https://github.com/beetlebugorg/ztk/issues/2148) | Closed | Keep the screen awake |
| [ztk#2149](https://github.com/beetlebugorg/ztk/issues/2149) | Closed | A Documents folder that the Files app shows |
| [ztk#2150](https://github.com/beetlebugorg/ztk/issues/2150) | Closed | A folder pick |
| [ztcl#2183](https://github.com/beetlebugorg/ztcl/issues/2183) | Closed | Bonjour browse |

Jeremy's answers on ztk#2140 (2026-12-20), which are in beta.30:

1. **Keep the screen awake:** `ztk::ios::app configure -keepawake 1`;
   `-keepawake 0` gives the system rules back. Docs: `docs/commands/ios/app.md`.
2. **The Files app:** build with `--documents`. The Info.plist then has
   `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace`, the Files app
   shows the app's `Documents` folder, and Tcl reaches it at `tk documents`.
   (`tk appdata` is `Library/Application Support/app`, which Files does not
   show.) Docs: `docs/platforms/ios/develop.md`, `features.md#files`.
3. **Several files, or a folder:** `tk_getOpenFile -multiple 1` picks several
   files. `tk_chooseDirectory` picks a folder and copies it, with its
   subfolders, into `ztk-files` of `tk appdata`.
4. **Bonjour:** `ztcl::device services browse` and `resolve`. The app needs
   the capability `device`, and each service type in `--services-allow`.
5. **HTTP:** `package require http` with `--allow socket,package --net ...`.
   On ztk `main` at `3363ad30` this gave `http` 2.9.8.

None of these five was tried in the prototype yet.

## The tools on this Mac

- **Homebrew `ztk`:** 1.0.0-beta.16 is installed; beta.30 is available
  (`brew upgrade ztk`).
- **ztk from source:** a clone in `../ztk` (next to this repo), built at
  `3363ad30`, which is behind `main` now. Zig 0.17.1 from Homebrew.
  `prototype/ztk/README.md` ("With ztk from source") has the commands. With
  beta.30, the build from source should not be needed.
- **Devices:** Rich's iPhone 15 Plus (iOS 27), and the iPhone 17 Simulator.
  The signing identity is "Apple Development", with Rich's development
  profile. The phone must be unlocked for a launch; if a launch fails with
  FBSOpenApplicationErrorDomain error 7, ask Rich to open the app.
- **Tests that need a person:** a phone call, headphones out, and the lock
  screen can only be tested by Rich on the phone. Give him a short numbered
  list of checks and the result each should give.

## The prototype's tests (2026-12-10)

On beta.16 and on ztk `main` at `3363ad30`:

| Check | Result |
| --- | --- |
| `check.tcl` (the click) | 27 tests, 0 failed |
| `groove-check.tcl` (the groove) | 79 tests, 0 failed |
| `click-edit-check.tcl` | 62 tests, 0 failed |
| `groove-edit-check.tcl` | 111 tests, 0 failed |
| `samples-check.tcl` (the loader) | 48 tests, 0 failed |
| `screen.tcl test` (canvas; headless and Simulator) | 32 checks, 0 failed |
| `screen-native-ios.tcl test` (fake views and Simulator) | 14 checks, 0 failed (`main` only: it needs the slider) |

On the phone (ztk `main`), all five audio-session checks of ztcl#1141 passed.

## What to do first

1. `brew upgrade ztk` to beta.30, and run every check above on it, headless
   and in the Simulator.
2. Bundle for the phone with beta.30, with no `pad-segments.py` and no
   re-sign. If the app starts, remove `pad-segments.py` and its README step,
   make the "With ztk from source" README section optional, and check if
   `convert-samples.sh` is still needed (the decoder reads CAF now).
3. Check that the prototype's sample code still finds its files:
   `ClickPocket/Sounds/Samples` was rebuilt for the five new kits on `main`
   (653 files, names such as `bap.crash-v1-1.caf`). This was not checked.
4. Merge `main` into `feat/ztk-port` before the port starts, then begin step 1
   of [the port plan](ztk-port-plan.md).

## How Rich works

These rules come from Rich's instructions and from the earlier sessions:

- If a request is ambiguous, ask at least one question first.
- Change only what he asked for.
- Rich often answers in parts (1, then 2, then 3). Wait for every numbered
  answer before acting.
- Commit and push only when he asks. "Merge main into feat/ztk-port" and "push
  it" are usually separate requests.
- Conventional Commits for commits and PR titles. Branches: `feat/`, `fix/`,
  `doc/`.
- Each agent commit ends with a `Co-Authored-By:` trailer for the model that
  wrote it (see `AGENTS.md`).
- Before a comment goes on GitHub or another outside service, show Rich the
  text and get his approval, unless he says to post it.
- Never put Rich's email address in anything sent outside.
- Docs in `docs/ztk/` are written in short, plain sentences (Simplified
  Technical English, about 80%).
- Stem Studio is private only because it is not released. Its format and API
  may show in ClickPocket.

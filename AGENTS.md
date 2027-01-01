# AGENTS.md - ii-ren

ii-ren is [ii-p3drovfx](https://github.com/P3DROVFX/ii-p3drovfx) (P3DROVFX's Material 3
Expressive shell, built on end-4's illogical-impulse) with the owner's design and features
layered on top as patches, the way Helium layers its patches on Chromium. This repo holds
no copy of p3: it pins one commit of p3's `main` and stores only what we change.

The old ii-ren, a full fork of ii-vynx edited in place, is the `legacy` branch, checked out
at `~/Code/ii-ren-legacy`; the `iiren` command still runs from there. It is what features
are ported from, never merged back.

## Layout

| Path | What |
|---|---|
| `upstream/` | p3, a submodule pinned to one commit of its `main` (never `dev`). Never edit it |
| `patches/series` | the order the patches apply in |
| `patches/<group>/<name>.patch` | edits to p3's files, one patch per feature |
| `overlay/` | files p3 does not have, at the path they take in p3's tree (absent while empty) |
| `build/` | gitignored: p3 at the pin, one `ren: overlay` commit, then one commit per patch |
| `ren` | the tool. `tools/check-ren.py` is its gate |
| `.github/DESIGN.md`, `TASTE.md`, `M3.md` | the design spec every patch follows |
| `.github/PERFORMANCE.md`, `PERFORMANCE-LAB.md` | what keeps the shell light; how to measure it |

## Commands

- `./ren build`: assemble `build/`. Patches go on with `git am -3`, so a patch whose
  surroundings p3 changed is 3-way merged instead of rejected. Refuses to overwrite work
  `export` has not written back; `--force` discards it
- `./ren status`: the pin, how far p3's `main` has moved since the last fetch, build/'s state
- `./ren export`: write build/'s commits back. A commit with subject `<group>: <title>`
  becomes `patches/<group>/<title>.patch`; files p3 does not have go to `overlay/`;
  `series` is rewritten in commit order
- `./ren bump [ref]`: fetch p3, move the pin to its newest `main` (or `ref`), build, export
- `./ren which <path>`: the patches and overlay files that touch a path, directory or file name
- `./ren install [--fresh] [-- args]`: deploy build/ with p3's own installer,
  `setup-ii-p3drovfx.sh update --local build` (`install` with `--fresh`). It replaces the
  running shell: run it only when the owner asks. It refuses while the screen is locked, as
  the shell draws the lock screen. While another Quickshell than p3's patched one is in place,
  it offers to build that first. It leaves `.active-ren` in the shell: which commit this is, and
  which `patches/`, `overlay/` and pin it holds
- `./ren update [-- args]`: `git pull --ff-only`, build and install in one go; the Update button in
  Settings runs it. Run it only when the owner asks, as `install`
- `python3 tools/check-ren.py`: after any change to `ren`. A toy p3, no network
- `python3 tools/probe-load.py [seconds]`: what the running shell costs. It only watches

## Changing a patch

1. `./ren build`, then edit the files in `build/`.
2. A new patch is a new commit there, subject `<group>: <what it does>` (`design`,
   `features`, `fixes`...). To change an existing one: `git commit --fixup <its commit>`,
   then `git rebase -i --autosquash refs/ren/pin`.
3. `./ren export`, read `git diff`, commit in this repo.

Never hand-edit a `.patch`: export overwrites it, and a hand edit breaks the blob ids that
`am -3` merges with.

## Bumping p3

`./ren bump`. If a patch no longer applies, it stops there with conflict markers in
`build/`: fix them, `git -C build add <files>`, `git -C build am --continue` (which applies
the rest), then `./ren export`. Commit `upstream` and `patches` together. To back out:
`git submodule update upstream` (back to the committed pin), then `./ren build --force`.

## Rules

- One patch per feature, touching as few of p3's files as it can. Design goes into the
  shared places first (`Appearance.qml`, `modules/common/widgets/`), so p3's surfaces
  inherit it without a patch each.
- Files p3 does not have live in `overlay/`, never inside a patch; export puts them there
  itself. If p3 starts shipping a path the overlay has, the build stops: rename ours or
  make it a patch.
- Patch p3's Rust helper sources (`scripts/**/*_src/`) only when there is no other way:
  its installer recompiles every helper whose source hash changed, with `cargo`, on
  each install.
- Quickshell is p3's package plus our `scripts/quickshell-build/patches/01*.patch` (overlay). When
  a bump changes `quickshell-build/`, check that ours still apply: `qs-build.sh build` in `build/`.
- `scripts/privacy_probe.cpp` and its Python twin say the same thing; change both, then run
  `scripts/tests/test_privacy_probe_twin.py`. p3's CI has no binary of ours, so installing compiles it.
- p3's apps (`apps/*.qml`: Files, Calculator, Notes...) are programs of their own that share our
  widgets by symlink. After changing a token in `Appearance.qml`, run
  `scripts/apps/sync_app_appearance.py` and keep its output in
  `design/the-standalone-apps-take-our-tokens`. A name a shared widget reads from `GlobalStates`
  or `Config` must exist in `apps/` too.
- p3 runs Settings as a program too (2-3 s to a window). Ours opens it inside the shell
  (`SettingsHost.qml`), so what p3 adds under `apps/settingsApp/` does not reach us by itself:
  look at it on each bump.
- The periodic table's data is generated: `tools/gen-periodic-table.py` (network), then `./ren build`
  and `tools/check-periodic-table.py`. Never edit `elements/periodic_table.js` by hand.
- Nothing goes to p3 (a PR, a push to the fork, a comment) except by "Pull requests to p3" below.
  No bot bumps the pin.
- Nothing is ported from `legacy` until the owner says so, one feature at a time. The sidebar's
  agent came over on 2026-12-31; the `iiren` CLI waits for the go.
- The agent (`services/AgentService.qml`, `scripts/agent/`) runs the owner's own signed-in program:
  never an API key, never reading a login. Antigravity is Google's ACP server, never the `agy` CLI
  wrapped. It takes no voice of its own, as the shell's dictation types into its box. After a change,
  run every `tools/check-agent-*.py`, and `check-read*`, `check-mark-clock` and
  `check-speech-highlight` for reading aloud; they read `build/`.
- The screen translator (`services/ScreenTranslation.qml`, `scripts/screenTranslator/`) gets its keys from
  the keyring and hands them to the helper on stdin. After a change, run `tools/check-screen-translator.py`.
- The wallpaper's subject (`services/DepthEffect.qml`, `OwnCutout.qml`, `scripts/depth/`) is p3's for stills; videos,
  one's own cutouts, widgets in front and the lock are ours. While it is on, the shell plays the video itself instead
  of mpvpaper. After a change, run `tools/check-subject-depth.py`.
- Multi-output keeps its devices in step (`services/MultiOutputSync.qml`, `scripts/audio/multi-output-sync.py`):
  what a Bluetooth device does not report goes into its own latency offset, which WirePlumber keeps. After a
  change, run `tools/check-multi-output-sync.py`; it has a PipeWire of its own and makes no sound.
- The login screen (`services/LoginScreen.qml`, `scripts/login/login_theme.py`, `login/`, `modules/ii/login/`) is the
  lock's own QML packed into an SDDM theme; `login/standins/` stands in for Quickshell and the services. Its look has
  the lock's names (`LoginLook.qml`), so the lock's Settings pages edit it through `LockTarget.lock`: write that there,
  never `Config.options.lock`, and `!LockTarget.login ? tr(lock's) : tr(login's)`. After a change here or in what it
  shares with the lock, run `tools/check-login.py`; `tools/login-greeter.py THEME` shows a theme in SDDM's own greeter.
- Its Always On Display is the lock's (`AodClockFace`, `AodLens`); `LoginRest.qml` says when, `login.aod` holds its own
  settings, and screens wake each other through `sddm.objectName`. Draw nothing after the password is accepted on X11
  before a Wayland session: SDDM leaves that VT at once, a frame begun there never ends, and the greeter stays for good.
- About & Updates compares what is installed with the remote by content, not by commit
  (`scripts/updates/checkout_commits.py`), so docs commits and a rewritten history are no update. It moves
  no ref in the checkout. After a change to it or to `.active-ren`, run `tools/check-ren-updates.py`.
- Shell commands: never splice a value into `sh -c` text; pass it as `"$1"` after the
  script (`["sh", "-c", 'cmd "$1"', "sh", value]`).

## Pull requests to p3: the strictest job here

It is someone else's repository, and the owner's name is on every PR. A wrong one costs more than
none: in doubt, there is no PR. There is no room for a mistake, and no hurry.

1. **Discuss it first, one PR at a time.** Show the owner the problem, how to see it on their own
   screen, why it is worth p3's time, the full diff, the exact title and text, and what could go
   wrong. Push and open only after the owner has confirmed the problem and said yes to that PR.
   A yes to an idea or a list is not a yes to each PR.
2. **Prove it on today's `dev`.** Fetch first. The problem is reproduced there and gone with the
   fix, in a running shell for anything seen or pressed (a separate instance or the VM; installing
   is the owner's call). Reading the code, or the patch working in our build, is not proof.
   Not reproduced: no PR.
3. **Look for what it breaks.** Read every caller, try the neighbouring cases and the settings that
   change them, and run p3's tests on `dev` with and without the fix, on that branch alone.
4. **Check it is still wanted.** Not fixed in `dev`, not in an open PR or issue or another branch,
   and not something p3 did on purpose. A matter of taste is not a fix.
5. **Keep it clean.** From the owner's fork onto `dev`: one fix, one commit, the smallest diff, in
   p3's style and PR template. Nothing of ours in it: look, legacy features, wording, AI trailers.
6. **Write only what was checked.** Short and plain: the problem, the change, how it was tested.
   Each sentence is a fact the owner can defend. If it would have to say "not tested", it is not ready.
7. **Afterwards**, bring reviews to the owner with a proposed answer, and reply, push or close only
   on their yes. A merged fix leaves `patches/` at the bump that brings it.

## Performance: only for code the shell runs

**Before adding, redesigning, changing or removing anything the shell runs** (QML, a service, a
helper program, a key bind), read `.github/PERFORMANCE.md`: §1, then only the sections its table
names for the job. Skip it for questions, docs, wording, colours, `ren` itself and bumps that
apply cleanly. `.github/PERFORMANCE-LAB.md` is for hunting a lag, measuring, or changing
Quickshell, nothing else.

## Prose budget

Comments say why, not what. Ceilings for what you write or touch: a code comment 3 lines;
a file or component header about 8; a check's docstring about 8; a commit body 5 short
bullets. What needs more room belongs in the matching `.github/*.md`.

## Design law: applies to every patch and overlay file, unasked

This shell imitates Android 16 / Material 3 Expressive. That is the standing spec for
everything ii-ren adds or changes in p3, not a feature request fulfilled once.

**Before writing or changing any QML that draws, moves, or responds to input, read
`.github/DESIGN.md`**: motion tokens, interaction specs, shape and spacing scales, effect
budget, per-component recipes, every number traced to AOSP. **Before designing a feature
or restructuring a surface, read `.github/TASTE.md`** as well: what a surface should be,
and the calls the owner has already made. **`.github/M3.md` is Material 3 itself**, mapped
onto this shell. Precedence: TASTE §9 > DESIGN > M3.

Those docs were written against the legacy tree: a path in them names the file in the
assembled `build/` tree, which p3 may have moved. The design tooling (`check-design.py`,
`check-m3-tokens.py`, the `design-check` and `m3` skills) stays on `legacy` until patching
starts, then comes back reading what the patches add.

1. **Reuse first.** A button is `RippleButton`, a list is `StyledListView`; look in
   `modules/common/widgets/` before writing a widget.
2. **Never invent a number.** Durations and curves from `Appearance.animation.*` /
   `Appearance.animationCurves.*`, radii from `Appearance.rounding.*`, colours from
   `Appearance.colors.*`, sizes from `Appearance.sizes.*`. No literal `duration:`, no hex,
   no literal radius.
3. **Spatial vs effects.** Position/size/shape animate on a spatial spec and may
   overshoot. Opacity/colour animate on an effects spec and never overshoot.
4. **Enter and exit are asymmetric.** Enter decelerating on default spatial, exit
   accelerating on fast effects at about half the duration. Both required.
5. **Transform origin is deliberate.** A surface grows out of whatever opened it.
6. **Four states, always.** Hover 0.08, focus 0.10, pressed 0.10, dragged 0.16, via
   `colLayerNHover`/`colLayerNActive` or `StateOverlay`. Disabled is `opacity: 0.4`.
7. **Spacing on the 4dp grid**; child radius smaller than parent radius.
8. **Effects are a budget**: integrated graphics is the target. One layer/effect per
   widget, never inside a repeated delegate.
9. **Do not apply a spec globally to a shared base widget** without checking every caller.
10. **Measure motion at 60fps.** Never eyeball a timing change.
11. **No separator bars or dividers.** Separate sections with whitespace on the 4dp grid
    (12-16dp) and container layer cards (`colLayer1`/`colLayer2`).
12. **The cursor says what a press will do.** Pointing hand on clickables, open hand on
    things that only drag, closed hand through the whole of any drag (even off the item),
    I-beam on text, resize/split shapes on edges. DESIGN §3.9.

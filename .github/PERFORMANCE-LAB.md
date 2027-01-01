# PERFORMANCE-LAB.md: finding a lag, measuring, Quickshell itself

Only for that work. To write or change code, [PERFORMANCE.md](PERFORMANCE.md) is enough. This is
what the optimisation of 22-24 December 2026 left behind. It took 28 hours; the next one should
not.

| You want to | Read |
|---|---|
| find out why something lags | §1, §2 |
| measure a change | §3, §4 |
| a desktop to test in, out of the owner's way | §5 |
| try an idea | §6 (tried and dropped), §7 (what is left) |
| change, build or roll back Quickshell | §8 |
| know what is normal | §9 |
| check whether a fault or a trade-off is known | §10 |

One section: `sed -n '/^## 4\./,/^## 5\./p' .github/PERFORMANCE-LAB.md`.

## 1. The short way

1. Ask which action lags, then watch it happen: `python3 tools/probe-load.py 60` while the
   owner does it. It is passive, needs no root, and names each program that started and each
   stretch that cost a frame.
2. Look for the kind in §2. Nearly everything was one of those.
3. One suspect, one change, the same measurement before and after, in the same session.
4. Release it alone: commit, export, install, look at it. Then the next.
5. Stop when the owner no longer feels it. What turned up on the way is a list for them, not
   more work.

Where the hours went: milliseconds measured beside a running game, all useless (§4). Building
a test desktop (§5 has it now). One big batch held back for a quiet moment, instead of
small releases. Bugs of "made ahead" found late, by comparing pictures (PERFORMANCE.md §9 lists
them). Ideas after the goal was met (§6).

## 2. What it was

| Kind | What was found, in ms on power-saver |
|---|---|
| programs on a daily path | a workspace switch started 13, eight of them `hyprctl`; every Super press and every copy started a second Quickshell, 76-105; a held brightness key took 3.7 s of CPU per second |
| polls | the idle shell used 79 ms/s, now 2-4. Two thirds of it was the screen-share chip (`pw-dump`, `jq`, `awk` every 1.6 s); then the camera check, keyboard light, `ps`, `adb`, the browser index |
| radio | an endless Fast Pair search: 0.45 W, a tenth of an idle laptop |
| motion nobody sees | a tile's covered face at `opacity: 0` kept the open sidebar at 60 fps |
| one animation wakes every window | eleven windows drawn for one hover, until `WindowRest` |
| building on the click | Settings: 130 without a picture; a settings page up to 180; a tile's dialog 40-140; a bar popup 28-100, for a pointer that only crossed it |
| the first picture of a window | its render thread loads fonts, glyphs and shaders while the interface waits: Settings 160, the cheat sheet 115, sidebars and launcher 200 |
| one long block | `gc()` during a closing motion 50; the settings search index 75; a text with terminal icons 250; the clipboard list read again at every panel 22; a saved setting 8-17; one list copied out of the config ten times per key 12 |
| recolouring | the lock's palette crossfade re-read every coloured binding per step: 40-200 a frame, for 8 frames |
| GPU | a blur pass while blur was off, 2.9 → 1.4 a frame; a software cursor, 12x; five passes for the clock popup, now one shader; a loading bar painted by the CPU |

## 3. Tools

| Tool | Tells | Needs |
|---|---|---|
| `tools/probe-load.py [s] [pid]` | the live shell: CPU/s, wakeups, programs, long stretches, memory | nothing |
| `QT_LOGGING_RULES="qt.scenegraph.time.renderloop=true"` | each frame split into sync, render and swap | a test copy |
| `wf-recorder -r 60`, then the difference between frames | what reached the screen: stalls, jumps | the screen |
| `insn.py`, `insnfirst.py`, `insnhover.py` | instructions per action, true even beside a game | §5 |
| `bench.py` | first frame, lost frames, CPU and GPU per action | §5, `perf` and root for the frames |
| `gearsum.py`, `firstframe.py` | from a click to the first picture of the new window, the longest standstill, lost frames | §5, `perf` and root |
| `stretch.py`, `allfirst.sh` | every long stretch of the interface thread, first and second opening of everything | §5, `perf` |
| `firstprof.py`, then `firstrt.py` | what a window's render thread does for its first picture | §5, `perf` |
| `jsword.sh`, then `jsline.py`, `jsshow.py` | which JavaScript a typed word runs | §5, `perf` |
| `launchstills.py`, `setstills.py` | the same pictures of two versions, to compare | §5 |
| `livestall.py`, `execlog.py` | hours of the live shell: every long stretch with its stack, every program | `perf` |
| `suite.sh`, `smokes.sh` | p3's own tests, one line per file | nothing |

All but the first three are in `~/.cache/ren-perf-tools`, outside the repo; its `README.md` lists
the rest. `perf` was removed again after the job (`pacman -S perf`, `kernel.perf_event_paranoid`).

## 4. What makes a measurement wrong

- **Milliseconds lie** beside a game or a compile. Count instructions: 1 M is about 0.3 ms at
  full speed and 1 ms on power-saver.
- Compare old and new in the same session, taking turns, and check that the test really runs your
  version: one whole result came from an old binary.
- Wait 90 s after a start before measuring rest: sidebars, popups, selectors and Settings are
  made in that time.
- The first opening after a start and the second are two different numbers.
- A pause between two actions and a blinking caret count as lost frames in a list of gaps.
- Everything stands still and the interface thread is idle: it waits for the render thread of a
  new window. Profile that one.
- The QML profiler's own time of a `Component.onCompleted` is nonsense. `perf` knows the names with
  `QV4_PROFILE_WRITE_PERF_MAP=1 QV4_JIT_CALL_THRESHOLD=0` in the environment.
- `wf-recorder` without compression halves the frame rate of the test desktop.
- `perf record` starts about 1.5 s late, and with `-p` it follows started programs too.
- In a profile of Settings opening, `JSON.parse` and the garbage collection are the search
  index that comes in 1.2 s later.
- PSS, not RSS: the shared font files count 93 times in RSS.
- `wtype` brings its own keymap with every call, which typing does not. Send key events. In that
  keymap `v` sits where Escape is: its Ctrl+Shift+V opened the task manager.
- The test desktop reads the real lid switch: with the laptop shut, the lock skips its animation.
- An older shell resets a setting whose value it does not know, for the newer one as well.
- A test copy run with `qs -p` needs its own `XDG_CACHE_HOME`, and `QS_DISABLE_FILE_WATCHER=1`.
- Editing a file under the running shell reloads it and pins it for 25-100 s. An install
  restarts it in about 6 s.
- p3's suite sends a real notification: run it through `suite.sh` with `quietbin` first on
  `PATH`. Normal is 138 files that pass and 36 that fail, all p3's own.
- `/tmp` is RAM. Build trees belong on the disk.
- Tests with windows or a pointer go to workspace 9, and wait while the owner works or plays.
- What an agent's shell starts ends with its turn. Start long jobs through Hyprland:
  `hyprctl eval "hl.exec_cmd('...')"`.

## 5. The test desktop

A headless Hyprland on the GPU inside `bwrap`. The home folder is a copy in memory; the message
bus, the process space, `systemctl`, `sudo` and `notify-send` are its own. `$D` is a scratch folder
outside the home.

```sh
cp -a ~/.cache/ren-perf-tools "$D/lab" && bash "$D/lab/setup.sh"
taskset -c 3,7 chrt --idle 0 "$D/lab/nest/up.sh" &   # beside a game: two cores, last in line
"$D/lab/nest/n" "$D/lab/sync.sh"                     # build/ becomes its config `iidev`
"$D/lab/nest/shell.sh" start                         # then: nest/n "python3 $D/lab/insn.py settings"
```

`nest/n 'script'` runs a command inside, `nest/n -i 'move 900 500'` moves its pointer. The setup and
the seals were checked again on 23 December 2026, after the clean-up; the compositor was not
started again, as a game was running. Keep the seals: before them a test left 255 crash dumps
of kdeconnectd and changed the owner's cursor theme.

## 6. Tried or weighed, and dropped

| Idea | Why not |
|---|---|
| Vulkan (`QSG_RHI_BACKEND=vulkan`) | shell CPU -15 %, but Hyprland +6 % and GPU +3-6 %; the video wallpaper needs OpenGL; suspend and lock untested |
| a depth buffer | GPU +22 % |
| `GALLIUM_THREAD=0` | no difference |
| keeping settings pages once visited | their timers run on, and every saved setting updates them |
| a collection in small steps | only through Qt's private C++; `gc()` is always one piece |
| thinner base widgets than now, lighter tooltips | a button is already 26 % cheaper, a section 53 %; the rest is text |
| the window title's motion in the bar | 57 titles in two hours |
| no wallpaper parallax behind windows | it would jump behind a translucent terminal |
| connect mode's width motion | 2-3 ms per toggle |
| the stopwatch's 10 ms tick (`services/TimerService.qml`) | 22 ms/s while one runs, but many readers for a rare thing |
| not reading back the settings the shell itself saved | 12 ms a save, but every place that changes a list in place has to be checked first |
| icon names looked up ahead, an icon cache in the home | one miss per new app, ~5 ms; such a cache goes stale |
| another allocator setting (`MALLOC_CONF=narenas:8`, no decay) | CPU -4 %, but +150 MB and growth that trips the memory warning at 1500 MB |
| an opaque wallpaper window | no difference: 132.7 against 130.5 ms of GPU per workspace switch |
| keeping the Settings window instead of building the next | search, place, menus and sub-pages would all have to be put back by hand |
| asking less often for Fast Pair devices | 0.75 ms/s |

## 7. What is left

Longest standstill in ms at full speed; one frame is 16.7. Nobody has noticed these yet.

| | ms |
|---|---|
| Settings in the first 3 s after a start, while its files are still being compiled | 3 s without a page |
| Settings again at once after closing it; the next one is built 10 s later | 49, 21, 75 |
| Settings from the sidebar, first time after a start; later | 39; 25 |
| the first volume or brightness display | 39 |
| the resources popup | 36 |
| the wallpaper selector again within 15 s | 105 to its first picture |
| a new window, first; later; one of a new app in the dock | 19; 9.5; 16 |
| a dialog of a sidebar tile | 14-22 |

## 8. Our Quickshell

p3's patched package, `quickshell-ii-git`, with eight patches of ours after its own 19. All are in
`scripts/quickshell-build/patches/`; ours are `0101` and up, and p3's `qs-build.sh` takes them along.
p3's README there explains its patches: the import scan, compiled QML kept on disk, memory given
back at rest.

| Patch | Does |
|---|---|
| `keep-windows` | a closed panel keeps its window and render thread. `QS_NO_WINDOW_REUSE=1` turns it off |
| `lay-out-hidden`, `draw-hidden` | `layOutHidden()` and `drawHidden()` of a window: laid out, and drawn once off screen, before it is shown. Drawing needs a render thread: the window's own, or that of a window that is gone. `LayOutAhead` sees to all of it |
| `keep-gbm-device` | the previews' GPU device outlives the last preview |
| `cheap-fonts`, `cheap-settings`, `cheap-icons` | fewer font look-ups; a saved setting wakes only the readers of what changed; a missing icon costs half |
| `pipewire-registry-gone` | no crash when PipeWire stops: nothing is bound on a connection that is gone |

Against our package of before (v0.3.2, nine patches), same shell: 0.90 GB resident at rest, not
1.12; windows open as fast.

- `./ren install` offers it while another Quickshell is in place. A changed patch is noticed by
  its stamp, and the next install rebuilds: about 4 minutes. By hand: `qs-build.sh install`, `status`.
- The shell runs on any other Quickshell too, only slower. Back to ours of before:
  `sudo pacman -U` with r1-16 from `~/.cache/ii-p3drovfx/pkgbuild/illogical-impulse-quickshell-git/`.
- To change a patch: a clone at the commit in `revision`, the patches applied in order, one commit
  each for ours; build with the options of `write_pkgbuild`, then write the commit's diff back.
- The config runs from `~/.cache/quickshell/filevfs/`, a mirror of links. `Qt.resolvedUrl` gives a
  path in it: fine to open, wrong to store. `~/.cache/quickshell/qmlunits` is no longer used.
- After a Qt update it has to be rebuilt: `scripts/quickshell-guard/qs-rebuild.sh` offers it.
- `~/.config/fontconfig/fonts.conf` holds a rule for the shell alone (terminal icons without the
  250 ms). `ren install` does not copy it.

## 9. What is normal

i7-1185G7 with Iris Xe, 1920x1080 at 60 Hz, power-saver. At rest 2-4 ms CPU/s and 12-26
wakeups/s; up to 10 ms/s with a phone attached. Memory 0.85 GB (PSS) after a start, about 1 GB
in use, flat over nine rounds of opening everything.

Opening and closing once, everything involved, before and after the job:

| | CPU ms | GPU ms |
|---|---|---|
| Settings | 1800 → 737 | 227 → 166 |
| right sidebar | 596 → 308 | 324 → 200 |
| left sidebar | 385 → 276 | 277 → 210 |
| clipboard | 788 → 480 | 271 → 194 |
| emoji | 702 → 498 | 340 → 257 |
| launcher | 330 → 251 | 223 → 176 |
| overview | 259 → 241 | 200 → 161 |
| session screen | 210 → 185 | 202 → 112 |
| wallpaper selector | 296 → 288 | 163 → 142 |
| a new window | 534 → 347 | 257 → 192 |
| a workspace switch and back | 408 → 317 | 370 → 262 |

What 24 December added, in ms at full speed:

| | before | after |
|---|---|---|
| Settings from the sidebar, first time after a start: to its first picture; standstill | 233; 163 | 89; 39 |
| the same later on | 89; 27 | 74; 25 |
| clipboard, first opening: longest standstill | 450 | 19 |
| launcher, first opening: longest standstill | 219 | none |
| cheat sheet, wallpaper selector: to the first picture | 115, 70 | 19, 17 |
| a word typed in the launcher, M instructions | 280-384 | 182 |

The first frame comes after 12 ms in Settings by its key, 4 in the right sidebar, 2-32 elsewhere.

## 10. Known already

**Trade-offs to keep.** The Fast Pair card comes up to 20 s later (`bluetooth.fastPair.scanRest`;
0 searches without a pause). A `,` search lists the best 500. Device searches pause after two
minutes without input. Smart devices are looked for every 5 minutes while there are none.
The memory warning starts at 1500 MB (`health.thresholds.shellMemoryMb`).
The AOD's ball turns at 30 fps for as long as it is up: per second 25 ms GPU and 47 ms CPU in the
shell, 90 and 27 in Hyprland (plain black: under 10 each).

**Left as it is.** `wpctl` on the volume keys (~27 ms a step), the `adb` check every 30 s, the health
watcher, the screenshot's region search (~1.5 s in the background), one `gc()` after a preset
switch (`services/PresetTransition.qml`).

**Faults of p3 or Qt, seen and not fixed.**
- `TasksAccountsConfig.qml` can save empty TickTick credentials when the keyring answers late.
- A deep link to a Hyprland settings tab moves the page, not the highlight.
- The launcher loses the keyboard when the workspace changes under it.
- A program with several tray icons leaves all but one behind when it ends.
- Qt 6.12 greys the edges of text that was changed in place.
- `fadeRipple is not a function` in the log, when a click removes its own button: harmless.

# PERFORMANCE.md: keeping the shell light

For work on code the shell runs: a surface, a widget, a list, motion, a timer, a service, a
helper program, a key bind. Not for questions, docs, wording, colours or spacing.
Read §1, then only the sections that match the job:

| The job | Read |
|---|---|
| a new feature, panel, popup, dialog, page or widget | §2, §3 |
| a redesign, or new motion | §4 |
| changing how something behaves | §5 |
| removing something | §6 |
| a timer, a service, a helper, a key bind, reading system state | §7 |
| a long list, a search, a lot of data | §8 |
| making something before it is opened, keeping it, hiding it | §9 |
| finishing any of these | §10 |
| hunting a lag, measuring, Quickshell itself | [PERFORMANCE-LAB.md](PERFORMANCE-LAB.md) |

One section: `sed -n '/^## 4\./,/^## 5\./p' .github/PERFORMANCE.md`. Paths are in
`build/dots/.config/quickshell/ii/`; `widgets/` is `modules/common/widgets/` there.

## 1. The law

The target is an integrated GPU on the power-saver profile, on battery. That is how this
laptop is used, so "plug it in" is never the answer.

1. **Closed costs nothing.** No timer, animation, program, scan or capture runs while nobody
   can see what it is for.
2. **A click shows, it does not build.** Big trees are made ahead, kept, or built between frames.
3. **No program starts on a daily path**: a key press, a workspace switch, a new window, a
   copy, a panel opening.
4. **Events, not polls.** Poll only what has no event, slowly, and only while it is looked at.
5. **Move the picture, not the layout.** Animate `x`, `y`, `scale`, `opacity`, `Translate`; not
   the width, height or spacing of something with content.
6. **Hidden is `visible: false`.** At `opacity: 0` an item still animates and its window draws.
7. **Shared widgets stay thin.** One more child in `RippleButton` or `StyledText` is paid
   hundreds of times.
8. **Memory may be spent; CPU, GPU and battery may not.** The owner's call.
9. **Speed takes nothing away**: no feature, no motion, no look. Ask before a trade-off the
   owner can see.

What things cost here, in ms of CPU on power-saver:

| | ms |
|---|---|
| one frame, for everything on screen together | 16.7 |
| start `hyprctl` | 10-16 |
| start `qs ... ipc call` | 57-105 |
| start Python; bash | 80+; 3 |
| `gc()` | 50-130 in one piece |
| a font family, size or weight nothing used before | ~5 |
| an icon name no theme has (the first time) | ~5 |
| build one button; icon button; slider row; settings switch row | 1; 2; 3.4; 4.2 |

So a click that builds a page of 40 settings rows drops ten frames.

## 2. A new feature

Settle these before the code, next to the **Cost** line of TASTE's brief:

1. **When is it alive?** Name the property that says somebody sees it. Everything binds to that.
2. **Where does the data come from?** A service that already has it (§7) before a new one.
3. **What does opening it build?** Pick its row in §3.
4. **How often does it repeat?** The cost of one row times the rows. What only some rows need
   (menu, buttons, password field) waits behind a `Loader` that the need switches on.
5. **What if there is nothing?** No device, account or network: it rests until the event, it
   does not ask again and again.
6. **Its off switch stops the work**, not only the picture.

Prefer a surface that exists over a new window: each window has its own render thread and
caches, and Qt redraws all of them when an animation starts in one.

## 3. How a surface is made

| Surface | Use | See |
|---|---|---|
| bar popup | `PopupLoader`: built once, kept | `modules/ii/bar/widgets/clock/ClockWidget.qml` |
| dialog of a sidebar tile | `DialogHostLoader`; list it in `quietDialogs` if making it starts nothing | `modules/ii/sidebarDashboard/SidebarDashboardContent.qml` |
| settings page | nothing to do: it is made while the pointer rests on its button. If making it scans, plays, runs a helper or goes online, add its id to the exceptions at `pageAhead.aim` | `SettingsWindow.qml` |
| something reopened within minutes | `RetainedLoader`: kept 2 min, then let go | `modules/ii/cheatsheet/Cheatsheet.qml` |
| a big overlay | a `Loader` with `ahead`, made at rest | `modules/ii/wallpaperSelector/WallpaperSelector.qml` |
| a window that waits hidden | `LayOutAhead`: laid out at rest; with `draw: true` its first picture is drawn too, off screen | `modules/ii/cheatsheet/Cheatsheet.qml` |
| the same for one that needs its real size, a sidebar | `FirstDrawAhead` | `modules/ii/sidebarDashboard/SidebarDashboard.qml` |
| an always-visible window that stands still | `WindowRest`; `watch` names all that changes its picture | `modules/ii/bar/core/BarWindow.qml` |
| a live window preview | `PacedScreencopy`, never `ScreencopyView { live: true }` | `modules/ii/overview/OverviewWindow.qml` |
| anything small or rare | a `Loader` bound to the open flag | |

A big tree that is let go calls `MemoryTrim.request()`. Anything made ahead or kept has to pass §9.

## 4. A redesign

1. **Carry the guards over.** `./ren which <path>` names the patches that touched a file. A guard
   is a `visible:`, `running:`, `active:` or `Loader`, a `layer.enabled` that is on only while
   something moves, or a comment about milliseconds, frames or "at rest". Lost guards are how
   a redesign gets slow.
2. A surface that grows gets its final size at once and is uncovered by a clip or a transform
   (`widthLimit`, `heightLimit` in `modules/ii/overview/SearchPanelHost.qml`).
3. A big panel moves as one picture: `layer.enabled: root.sliding`, off at rest
   (`SidebarDashboardContent.qml`).
   A change of the whole screen does too: a still over everything, the change under it at once,
   one shader to uncover it on the render thread (`LockReveal.qml`).
4. Endless motion redraws its window for as long as it is on. Tie it to `visible`, draw it in a
   fragment shader instead of a `Canvas` or `Shape` (`widgets/shaders/wavyProgress.frag`), and
   step it slower than 60 fps where nobody sees the difference (`clockRim.frag`: 25).
   Compile: `/usr/lib/qt6/bin/qsb --glsl '100 es,120,150' --hlsl 50 --msl 12 -o X.frag.qsb X.frag`.
5. Layers, masks, blur: the budget is DESIGN §8 and TASTE §7. With blur off nothing may blur.
6. Text sizes, weights and families come from `Appearance.font`: a new one has a price (§1).
7. Pictures through `ThumbnailImage`, or `asynchronous: true` with a `sourceSize`. Never the
   original for a small one.
8. Compare pictures of before and after; a drifted detail does not show in the code.

## 5. A change of behaviour

1. Find the readers first: `grep -rnw name --include=*.qml .`; the tablet and waffle families
   read the same services.
2. **`x = value` cuts the binding on `x` for good.** A timer stopped with `running = false` never
   comes back. Put the condition into the binding.
3. A fresh array or object wakes every reader, even an equal one; the same object wakes none.
   Compare before assigning (`resortDeviceLists` in `services/BluetoothStatus.qml`).
4. One change outside arrives as a group of events: wait 10 ms, ask once (`_ask` in
   `services/HyprlandData.qml`).
5. **`Component.onCompleted` is not "it was opened".** Pages, dialogs and popups are made before
   that. Scans, sounds, downloads and writes start when it is shown.
6. Save once, at the end of a gesture; not with every step of a slider or every key.

## 6. Removing something

1. Exactly what the owner named, nothing like it.
2. **Unhook p3's part, leave its files.** Take out what loads it (`panelFamilies/`, `shell.qml`, a
   registry entry, a `Loader`): QML that nobody loads costs nothing, and the next bump finds
   nothing to conflict with. Ours leave `overlay/`.
3. **A singleton starts at its first mention** and runs until the shell ends. One leftover
   `SomeService.x` keeps its timers and programs alive: grep until only its own file is left.
4. Follow the chain: `dots/.config/hypr/hyprland/keybinds.lua`, `GlobalShortcut`, `IpcHandler`,
   helper scripts, config keys, settings rows and `modules/common/SettingsPageRegistry.qml`,
   `qmldir` lines, tests.
5. At rest the shell now costs the same or less (§10).

## 7. Timers, services, helpers, key binds

| You need | Take |
|---|---|
| windows, workspaces, monitors, layers | `HyprlandData`; it asks Hyprland's socket, not `hyprctl` |
| to tell Hyprland something | `Hyprland.dispatch("hl.dsp...")` |
| a key that reaches the shell | `hl.dsp.global("quickshell:name")` with a `GlobalShortcut`, not `qs ... ipc call` |
| the compositor's state inside a bind | Lua: `hl.get_layers()`, `hl.get_active_monitor()` (`ifShellIsDown` in `keybinds.lua`) |
| Wi-Fi networks | hold `Network.setWifiScanHolder(key, true)` while a list is on screen; `NetworkCommands.readWifiDetails(mayScan, callback)`. A plain `nmcli device wifi` scans by itself |
| the time | `DateTime`: ticks by the minute; seconds only where they show |
| camera, microphone, screen share, location | `Privacy`: one probe that follows PipeWire |
| a file, a sysfs value | `FileView { watchChanges: true }`; poll only if the driver sends no event |
| a sound | `SoundService` |
| to know whether anything is open, before work at rest | `MemoryTrim.surfaceOpen` |

- `running:` of a timer names who is looking. Without a device, an account or a viewer it rests.
- Asking a webcam anything, even what it is (`VIDIOC_QUERYCAP`), powers it up for 2 s: ask once
  per plugged device. Its `power/runtime_status` costs 20 us and tells a stream 200 ms ahead.
- A burst is waited out only for an end. A beginning is told with the first event that is complete
  (`described()` in `scripts/privacy_probe.py`).
- `gdbus monitor --dest NAME` starts the service it listens to; `dbus-monitor` with match rules
  does not (`LocationWatch` in `scripts/privacy_probe.py`).
- Radio searches go in rounds with pauses, and stop after two minutes without input
  (`IdleMonitor` in `services/Network.qml`).
- Data that keeps coming: one helper that sleeps and prints a line when something changed, not
  a program per question. Python in `overlay/`, started at first need, gone with the shell;
  with numpy, `OPENBLAS_NUM_THREADS=1`.
- Never a program per list item: one call takes all paths. A program that fails is tried
  again later and later.

## 8. Lists, searches, big data

- `ListView`/`StyledListView` for anything that can grow; a `Repeater` makes every row at once.
- Rows that come and go while typing are handed on, not rebuilt: `rowStock` in
  `modules/ii/overview/SearchWidget.qml`, or `ScriptModel` with an `objectProp`.
- While letters come, a list makes only the rows that show: its final width from the start and
  a small `cacheBuffer` until the typing stops (`rowsSettled` there).
- Rank and build only what is shown; cap the rest (a `,` search lists the best 500).
- What every key compares is prepared once, with the data, not per key: names in lower case,
  joined texts (`keybindEntries()` in `services/LauncherSearch.qml`).
- **Reading a list out of `Config.options` copies it.** Read it once into a property, not in a
  loop or a key handler: that was 12 ms of every key press.
- Big JSON: a helper prepares it line by line and the shell takes 2 ms at a time
  (`services/SearchRegistry.qml`). One `JSON.parse` of all of it stops every animation.
- No new arrays or objects per frame. The engine collects them in the middle of a motion.
- Never call `gc()`: ask `MemoryTrim`, which waits until the shell is at rest.

## 9. Made ahead, kept or hidden: the traps

Each of these was a real bug, and most were found only by comparing pictures.

**While it is being built between frames**
- A `Repeater` makes its rows last first. Sums and neighbours are wrong until the end: work
  them out once more in `Qt.callLater`.
- `count` changes before the items exist and `itemAt()` announces nothing: bump a counter in
  `onItemAdded` and read that in the binding.
- `Connections` inside it do not listen yet, so a signal is lost. A binding loses nothing.
- In a `Loader`, `asynchronous` stands above `active` and `source`: one change flips all, and
  bindings run in the file's order.
- `TabBar` and `SwipeView` shift `currentIndex` when a tab is inserted in front: trust it once
  all tabs are there.
- A page loaded by path finds no type beside it while the shell or an app starts, unless a file
  that is itself imported imports its folder (p3's Calculator opened empty).
- Do not destroy a `Loader` that is still loading; it has crashed the shell
  (`SettingsPageAhead.letGo()`).

**While it is hidden**
- Qt lays out a hidden window only when it is first shown, all in one go: `LayOutAhead`. A
  hidden `ListView` makes its rows then too: `forceLayout()` at rest
  (`widgets/NotificationListView.qml`).
- Drawn ahead is only what stands as it will first show. A page waits in the pose its motion
  starts from, and does not play that motion unseen: a scaled `MaterialSymbol` is another glyph
  (`posed` in `SettingsWindow.qml`).
- `itemAtIndex()` read while hidden stays null. A list woken while its surface still grows
  scrolls to the wrong place.
- Items in a hidden window still read `visible: true`. Bind to the open flag.
- A closed panel keeps its window, so its content must go `visible: false` itself. Otherwise
  entrances do not play again and timers run on.
- An Overlay-layer window left mapped, even a clear 1x1 one, keeps a fullscreen game from going
  straight to the display: hide it while `GameMode.clears(screen.name)`. What is in the way:
  `solitaryBlockedBy` in `hyprctl monitors -j`.
- `render:direct_scanout` ties a game to the refresh rate even without V-Sync (GPU 94% -> 49% in
  Cinnabar, 60 Hz): it is game mode's own switch, off until asked for.
- Uncovered like that, a window with an `immediate` rule tears, and this laptop's driver refuses
  each torn frame: the picture freezes (`PAGE_FLIP_ASYNC` in `hyprland.log`). `allow_tearing` is
  off while game mode is on. No virtual display shows it; test on the real one.
- `WindowRest`: a change that `watch` does not name stays off the screen. The last such window
  stays awake on purpose, as Qt runs all animations off a lone window's frames.

**When it comes back**
- It remembers its scroll position, text, selection and open menu. Reset them on closing
  (`putBack()` in `modules/ii/overview/ClipboardPanel.qml`), or build it anew after use
  (`PopupLoader`, `DialogHostLoader.wasShown`).
- "Now" and "5 min ago" made ahead are stale: read `visible` in that binding.
- Making it must start nothing, and `Component.onDestruction` gives back only what was taken.
- A window replaced under a `HyprlandFocusGrab` ends the grab, and the popup closes at once.
- A `ScreencopyView` refused once is dead until its `captureSource` changes.
- On a still screen Hyprland draws no frame: a capture, `frameSwapped` and `FrameAnimation` wait for
  the next change, a caret's blink. Keep one pixel changing meanwhile (`LockRevealPicture.qml`).

**QML that bites anywhere**
- `PropertyAction` takes its value when the animation starts; for a later one use `ScriptAction`.
- Two handlers for one signal in the same object: the file does not load.
- A `Process` started again while its last run still prints mixes both answers: empty the buffer
  and note what was asked in `onStarted` (`decodeProc` in `ClipboardPanel.qml`).
- QML's JavaScript has no `flat`, `flatMap`, `at`, `replaceAll`, `Object.fromEntries`,
  `structuredClone`, `trimStart`, `\p{L}` in a regex (matches nothing, no error) or `async`.
- An `IdleMonitor` is not switched off inside its own `onIsIdleChanged`; use `Qt.callLater`.
- Next to one of p3's hand-written `qmldir` files, a new type has to be listed there.

## 10. Before it is done

1. `python3 tools/probe-load.py 30` with everything closed: as before the change. Normal is
   2-4 ms CPU/s and 12-26 wakeups/s; up to 10 ms/s with a phone attached.
2. The same while it is opened and closed twice, on workspace 9 and not while the owner works or
   plays: no new program, no longer stretch than before. Past 16 ms a frame is lost.
3. `qs -c ii log | tail -50`: no new warning from your files.
4. Look at it opened the first time, the second time, at once, and after resting the pointer on
   its button. All four are the same.
5. Switch it off in Settings: what it started has ended.
6. A new trap or number goes in here or into the lab, in one line. What stopped being true goes out.

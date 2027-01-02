<div align="center">

<img src="assets/banner.webp" width="100%" alt="" />

<br><br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/subtitle-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="assets/subtitle-light.png" />
  <img src="assets/subtitle-dark.png" width="692" alt="A material 3 expressive desktop that moves like butter" />
</picture>

</div>

https://github.com/user-attachments/assets/f85c1fbe-9ef6-44c9-99e8-905606fffd9a

This is my Hyprland desktop. It is [ii-p3drovfx](https://github.com/P3DROVFX/ii-p3drovfx) with my own design and features added on top as patches. The look is Material 3 Expressive, the animations follow Android's, and the shell runs on [Quickshell](https://quickshell.org/).

This page only covers what I added or changed. For the rest, see [p3's README](https://github.com/P3DROVFX/ii-p3drovfx#readme).

<img src="assets/lock.webp" width="100%" alt="Video wallpaper depth, lock tiles, 31 clocks, the glass ball and the login screen" />

| Lock screen and wallpaper | |
|---|---|
| **Lock screen** | Pick one of 31 clocks or make your own, choose a weather style, and add tiles, media and notifications. Everything can be moved in Edit Mode. Locking and unlocking use Android's fingerprint circle animation |
| **Always-on display** | The wallpaper shrinks into a rotating glass ball and the screen brightness goes down |
| **Login screen** | An SDDM theme that matches the lock screen, with the same always-on display |
| **Video wallpapers** | The clock can sit behind the subject of a video, and you can use your own cutout. The shell takes its colours from the video, and the wallpaper pickers play a preview. Dropping a picture on the desktop sets it as the wallpaper |

<img src="assets/tiles.webp" width="100%" alt="The new quick tiles, 15 battery styles and five tile dialogs" />

| Tiles, battery, bar and dock | |
|---|---|
| **Quick tiles** | I added DNS, hotspot, location, Comfort view, reading mode, floating windows and tiles that run your own commands. Game mode has its own menu now, and Keep awake can stop when an app closes. Right-click a tile for its options |
| **Battery** | 15 icon styles from Evolution X and Iconify, a charge limit if your laptop supports one, time until full, a charging ripple, and hibernate when the battery is critical |
| **Bar** | Shows which app is using the camera, mic or location, and a timer while you share the screen. Lyrics, a visualizer and a spacer are there if you want them |
| **Dock** | Window previews, folders, app menus, and lyrics in the media widget |

<img src="assets/agent.webp" width="100%" alt="The agent, the screen translator, text faces, the periodic table and dictation" />

| Agent, voice and search | |
|---|---|
| **Agent** | Claude Code, Codex or Antigravity in the sidebar, using your own account instead of an API key. It can look at the screen and use the desktop, and it asks before it does. It can also read answers aloud |
| **Voice typing** | Speak and the text goes where your cursor is. It runs locally or through Groq, and can also transcribe audio and video files |
| **Screen translator** | Shows the translation on top of the original text. There is an offline option |
| **Search** | Recognize a song, scan a QR code on the screen, find text faces, or look up an element in the periodic table |

<img src="assets/desk.webp" width="100%" alt="Privacy chips, lyrics, volume, Fast Pair, notifications, menus, floating windows, the power menu and window previews" />

| Popups, sound and windows | |
|---|---|
| **Popups** | Fast Pair for nearby earbuds, a small card when you copy something, and notifications you can swipe away, with a history you can search |
| **Sound** | Android-style volume and brightness sliders and sound theme. You can play on several speakers in sync, or combine several mics into one |
| **Windows** | A floating mode with title bars and a side rail for minimized windows. The desktop, dock, tray and power menus are redesigned |
| **Recording** | Record a window or a region, then trim and crop it |
| **Other** | Calendar and timers, to-dos saved in a Markdown note, pull to refresh, Wi-Fi power saving, shake the mouse to find the pointer, and an easter egg |

I also spent some time on performance, mostly so the shell does less while idle and panels open sooner. The notes are in [PERFORMANCE.md](PERFORMANCE.md).

## Install

> [!WARNING]
> ii-ren is vibe coded, meaning AI writes most of the code. I change it all the time, and an update can break something that worked the day before.
>
> I also maintain it alone, so I miss bugs, and fixes can take a while. If you need a desktop you can rely on every day, this may not be for you. Install it at your own risk, and read [Going back](#go-back) first so you know how to undo it.

Arch only. You need **git**, **python** and a running **NetworkManager**. `--fresh` installs everything else. If you already have Hyprland or Matugen, they need to be at least 0.56.1 and 4.1.0.

```bash
git clone --recursive https://github.com/kagiyanagi/ii-ren.git && cd ii-ren
./ren build
./ren install --fresh    # already on illogical-impulse? leave out --fresh
```

A full install can take up to an hour because it compiles Quickshell. It checks your versions before it changes anything.

1. When it asks whether to confirm every command, answer `n`. It backs up what it replaces, see [Going back](#go-back).
2. **Reboot** when it is done.
3. Log in to **Hyprland**, not the uwsm one. If you have no login screen, run `sudo pacman -S sddm && sudo systemctl enable sddm`, or type `start-hyprland`.

To update, run `./ren update` or use the button in Settings, About & Updates.

| Keys | | Keys | |
|---|---|---|---|
| `Super` `L` | Lock | `Super` `Shift` `E` | Edit Mode |
| `Super` `Shift` `G` | Ask about the screen | `Super` `Shift` `T` | Translate the screen |
| `Super` `Shift` `D` | Type by voice | `Ctrl` `Super` `Space` | Float every window |
| `Ctrl` `Alt` `Del` | Power menu | `Super` `/` | All the others |

<details>
<summary><strong>How it is put together</strong></summary>

<br>

`upstream/` is p3's shell at a fixed commit, `patches/` has my changes to it, and `overlay/` has the files I added. `./ren build` puts them together in `build/`.

| Command | |
|---|---|
| `./ren update` | Pull, build and install the newest ii-ren |
| `./ren status` | The pin, and how far p3 has moved since |
| `./ren bump` | Move to p3's newest `main` and rebuild |
| `./ren export` | Write commits made in `build/` back as patches |
| `./ren which <path>` | The patches that touch a file |

The workflow is in [AGENTS.md](../AGENTS.md), and the design rules are in [DESIGN.md](DESIGN.md) and [TASTE.md](TASTE.md). My older fork of ii-vynx is on [`legacy`](https://github.com/kagiyanagi/ii-ren/tree/legacy).

</details>

<a id="go-back"></a>
<details>
<summary><strong>Going back</strong></summary>

<br>

If you installed the login screen, remove it first, in Settings, Lock screen. Then move ii-ren's Hyprland config and shell aside and copy yours back. After a `--fresh` install:

```bash
mv ~/.config/hypr ~/.config/hypr.ii-ren; mv ~/.config/quickshell ~/.config/quickshell.ii-ren
cp -a ~/ii-original-dots-backup/. ~/
```

Without `--fresh`, every install keeps the shell and the Hyprland config it replaced in `~/.local/state/ii-p3drovfx/backups/`, in folders starting with `ii_` and `hyprland_` and ending in the date. Copy the ones you want to `~/.config/quickshell/ii` and `~/.config/hypr`.

`./build/setup-ii-p3drovfx.sh quickshell restore` puts the stock Quickshell back. Then log out and in.

</details>

<details>
<summary><strong>Common issues</strong></summary>

<br>

- **The shell stopped starting after a Qt update.** Quickshell has to be rebuilt against the new Qt: `./build/setup-ii-p3drovfx.sh quickshell rebuild`
- **Colours don't follow the wallpaper.** Check that `matugen --version` says 4.1.0 or newer.
- **`./ren build` refuses to run.** There is work in `build/` that was not exported. Save it with `./ren export`, or drop it with `./ren build --force`.
- **`./ren install` refuses to run.** The screen is locked, and the shell draws the lock screen. Unlock it first.
- **No networks in the shell.** They come from NetworkManager: `sudo systemctl enable --now NetworkManager`
- **Boxes instead of Japanese, Chinese or Korean.** `sudo pacman -S noto-fonts-cjk`
- **Anything else.** `./build/setup-ii-p3drovfx.sh doctor` reports paths, state and tools.

</details>

## Credits

[P3DROVFX](https://github.com/P3DROVFX) for the shell this is built on, [end-4](https://github.com/end-4) for [illogical-impulse](https://github.com/end-4/dots-hyprland), which that shell is based on, [vaguesyntax](https://github.com/vaguesyntax) for [ii-vynx](https://github.com/vaguesyntax/ii-vynx), and [Quickshell](https://quickshell.org/) and [Hyprland](https://hypr.land/).

Licensed under [GPL-3.0](../LICENSE), same as the shells it is based on.

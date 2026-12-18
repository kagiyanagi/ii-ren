<div align="center">

# ii-ren

**Hyprland that moves like butter**

[ii-p3drovfx](https://github.com/P3DROVFX/ii-p3drovfx) with my own design on top: Material 3 Expressive, genuine AOSP motion.

</div>

## how it works

This repo doesn't carry a copy of the shell. It pins one commit of p3's `main` and keeps
only my changes as patches, the way [Helium](https://github.com/imputnet/helium) builds on
Chromium. Every p3 feature comes along; my patches decide how it looks and moves.

```
upstream/   p3, pinned (a git submodule)
patches/    my edits to p3's files, applied in the order patches/series gives
overlay/    files p3 doesn't have
build/      p3 + overlay + patches, assembled by ./ren build
```

Work in progress: the base is in place and no patches are applied yet, so a build is
plain p3 for now. The ii-ren before this, a full fork of ii-vynx, is on the
[`legacy`](https://github.com/kagiyanagi/ii-ren/tree/legacy) branch.

## install

```bash
git clone --recursive https://github.com/kagiyanagi/ii-ren.git && cd ii-ren
./ren build      # assemble build/
./ren install    # deploy it with p3's own installer (--fresh for a new machine)
```

`./ren status` shows the pin and the patches; `./ren bump` moves to p3's newest `main`.

## credits

Built on [ii-p3drovfx](https://github.com/P3DROVFX/ii-p3drovfx) by [P3DROVFX](https://github.com/P3DROVFX), which comes from [illogical-impulse](https://github.com/end-4/dots-hyprland) by [end-4](https://github.com/end-4), the absolute madman, by way of [ii-vynx](https://github.com/vaguesyntax/ii-vynx) by [vaguesyntax](https://github.com/vaguesyntax). Runs on [Quickshell](https://quickshell.org/) and [Hyprland](https://hypr.land/).

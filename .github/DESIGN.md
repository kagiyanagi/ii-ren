# DESIGN.md — Android 16 / Material 3 Expressive design law for ii-ren

The shell imitates Android 16's system UI. This file is the spec: what a new
widget should look like, how it should move, how it should answer a pointer, how
far apart things sit. It applies to **every** change that draws, moves, or
responds to input — not only when someone asks for "Android animations".

Read this before writing QML. Cited numbers are transcribed from AOSP; the
"Sources" section says how to re-fetch each one. What a surface should *be* (its one
primary action, what to delete, its edge states, the owner's recorded calls) is in
`.github/TASTE.md`. Read both before designing anything.

What Material 3 itself specifies — every component's measurements, the colour
roles, the type scale, the transition patterns, the writing rules — is distilled in
`.github/M3.md`, mapped onto this shell's tokens and widgets, with the places this
shell departs from it on purpose. This file wins over M3.md; TASTE.md §9 wins over
both. Where this file is silent, M3.md is the default.

---

## 0. The four rules that outrank everything else

1. **Reuse before you build.** `modules/common/widgets/` has ~140 widgets. A new
   button is `RippleButton`, a new panel is `PanelLoader` + an existing content
   component. Building a fresh one is the last resort, not the first move.
2. **Never invent a number.** Durations, curves, radii, opacities and state
   colours all exist as tokens in `Appearance`. If a number is not in
   `Appearance` and not in this file, fetch it from AOSP and cite the file in a
   comment. A hand-picked `duration: 180` is a bug even if it looks fine.
3. **Spatial overshoots, effects never do.** Anything that moves, resizes or
   reshapes may overshoot. Anything that fades or tints must not — opacity and
   colour clip at their bounds, so an overshoot is a visible flash.
4. **Measure motion, don't eyeball it.** Record at 60fps and count frames. A
   change that "feels snappier" and a change that is snappier are different
   things.

---

## 1. Sources of truth

Every number below comes from one of these. Re-fetch with:

```sh
curl -s "<url>?format=TEXT" | base64 -d
```

| What | Path |
|---|---|
| Spring scheme (ζ, stiffness) | `frameworks/support` → `compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/tokens/ExpressiveMotionTokens.kt` |
| Non-expressive scheme | same dir → `StandardMotionTokens.kt` |
| Duration + easing ladder | same dir → `MotionTokens.kt` |
| State layer opacities | same dir → `StateTokens.kt` |
| Corner radii | same dir → `ShapeTokens.kt` |
| Elevation levels | same dir → `ElevationTokens.kt` |
| Button metrics | same dir → `ButtonSmallTokens.kt`, `ButtonMediumTokens.kt`, … |
| Long-press popup motion | `packages/apps/Launcher3` → `src/com/android/launcher3/popup/ArrowPopup.java` |
| Icon hover/press scale | `packages/apps/Launcher3` → `src/com/android/launcher3/icons/FastBitmapDrawable.java` |

Host is `https://android.googlesource.com/platform/<repo>/+/refs/heads/main/<file>`
(`androidx-main` instead of `main` for `frameworks/support`).

Everything else Google publishes for M3 — guidelines, component specs, and the
`md.sys.*` / `md.comp.*` token database the Compose files above are generated from —
is on m3.material.io. `python3 tools/m3-docs.py` mirrors it as text into
`~/.cache/m3-docs/<version>/` (`pages/*.md`, `tokens/*.txt`); `.github/M3.md` is the
distilled version.

### Checking a change against this file

**`/design-check`** is the entry point. It runs the script below for the
mechanical rules, then reads the diff for the ones no regex can see — transform
origin, enter/exit pairing, layer nesting, effects inside repeated delegates, a
widget that should have been reused. Pass it a git ref or a
path; bare, it reviews uncommitted changes.

Underneath:

- `tools/check-design.py` — literals where a token exists, animation types that
  do not match their property, the crash and shadowing patterns. `--diff` scopes
  it to added lines and exits non-zero on an error; a bare run audits everything
  and counts legacy debt too. `--rule <id>` expands one rule.
- `tools/check-m3-tokens.py` — asserts the Hyprland spring curves, the
  `Appearance` bezier curves and the state layer mix factors still match AOSP and
  M3. Run after touching any of them.
- `tools/check-button-states.py`, `tools/check-text-primitives.py` — the shared
  roots' own contracts, for the defaults that are invisible when broken: all four
  button states, and the elide/no-elide split between `StyledText` and
  `MaterialSymbol`.

---

## 2. Motion

### 2.1 Spatial vs effects — pick this first

| | What it animates | Damping | Feel |
|---|---|---|---|
| **Spatial** | position, size, shape, scale, rotation | ζ 0.6–0.8, underdamped | settles with a small overshoot |
| **Effects** | opacity, colour, blur, elevation | ζ 1.0, critically damped | no overshoot, ever |

Then pick a speed by **travel distance and element size**, not by taste:

- **fast** — small element, short distance, or direct response to a click.
- **default** — the normal case. A panel sliding, a list reflowing.
- **slow** — large surface crossing a lot of screen.

### 2.2 The token table

Source values are `ExpressiveMotionTokens.kt`. Qt has no usable spring
(see 2.9), so the repo ships bezier fits at fixed durations.

| Scheme token | ζ | stiffness | Qt curve (`Appearance.animationCurves`) | duration | Hyprland curve |
|---|---|---|---|---|---|
| Fast spatial | 0.6 | 800 | `expressiveFastSpatial` | 350 | `m3FastSpatial` |
| Default spatial | 0.8 | 380 | `expressiveDefaultSpatial` | 500 | `m3DefaultSpatial` |
| Slow spatial | 0.8 | 200 | `expressiveSlowSpatial` | 650 | `m3SlowSpatial` |
| Fast effects | 1.0 | 3800 | `expressiveEffects` | 130 | `m3FastEffects` |
| Default effects | 1.0 | 1600 | `expressiveEffects` | 200 | `m3DefaultEffects` |
| Slow effects | 1.0 | 800 | `expressiveEffects` | 280 | `m3SlowEffects` |

The spatial curves and durations are M3's own published conversions
(m3.material.io → Motion → Specs, "Web: convert springs to curves"). The effects
rows are not: M3 gives fast effects its own curve `0.31, 0.94, 0.34, 1.00` at
150ms and slow effects `0.34, 0.88, 0.34, 1.00` at 300ms, where `Appearance`
reuses the default-effects curve at 130 and 280. That is an open owner decision
(M3.md §1.2), not something to correct in one widget.

Hyprland wants a damping *coefficient*, AOSP publishes a *ratio*:
`dampening = 2·ζ·√(stiffness·mass)`. That derivation is what
`tools/check-m3-tokens.py` guards.

The non-expressive ("standard") scheme is ζ 0.9 at stiffness 1400/700/300
spatial. It is not used here — the shell is deliberately expressive — but reach
for it if something reads as too playful for its job (a destructive
confirmation, a system error).

### 2.3 Ready-made specs — use these, not raw numbers

`Appearance.animation.*` are `AnimSpec` objects carrying duration + curve plus
prebuilt `Component`s:

```qml
Behavior on x     { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
```

| Spec | Scheme | Use for |
|---|---|---|
| `elementMove` | default spatial | the default for position and size |
| `elementMoveSmall` | fast spatial | small widgets, radius morphs, chips |
| `elementMoveEnter` | default spatial | something appearing |
| `elementMoveExit` | fast effects | something leaving |
| `elementMoveFast` | default effects | colour, opacity, tint |
| `elementResize` | fast spatial | implicit size changes |
| `clickBounce` | fast spatial | press feedback springing back |
| `scroll` | `standardDecel` @200 | programmatic scrolling |

When a `Behavior` will not do, spell out the three properties — never a bare
number:

```qml
NumberAnimation {
    duration: Appearance.animation.elementMoveSmall.duration
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
}
```

`modules/ii` currently holds 188 hand-written durations against 27 tokenised
ones. That is legacy debt, not a precedent. Do not add to it; convert the ones
you touch.

### 2.4 Curve-based motion, and when it is right

Springs belong to *components reacting to input*. Whole surfaces moving on a
fixed trip — a window opening, a workspace sliding, a page transition — are
curve-based in AOSP too. For those use the emphasized/standard curves with an
official duration:

| Curve | Points | Use |
|---|---|---|
| `emphasized` | AOSP `fast_out_extra_slow_in` | a surface entering and leaving in one move |
| `emphasizedDecel` | 0.05, 0.7, 0.1, 1 | entering, appearing, expanding |
| `emphasizedAccel` | 0.3, 0, 0.8, 0.15 | leaving, dismissing, collapsing out of view |
| `standard` | 0.2, 0, 0, 1 | small utilitarian moves |
| `standardDecel` / `standardAccel` | | in / out of the utilitarian kind |

A container that collapses and stays on screen (a notification stack) is not
leaving: it collapses shorter but decelerating. Its target height often moves
mid-flight, and an accelerating curve restarted there stalls, then slams shut.

Duration ladder from `MotionTokens.kt` — snap to these, do not interpolate:

```
Short   50  100  150  200
Medium 250  300  350  400
Long   450  500  550  600
XLong  700  800  900 1000
```

Rule of thumb: ≤200ms for a widget, 300–500ms for a panel, 500ms+ only for
something screen-sized.

M3's suggested pairs, for when nothing more specific applies: emphasized 500ms
(begins and ends on screen), emphasizedDecel 400ms (enters), emphasizedAccel
200ms (exits for good), standard 300 / standardDecel 250 / standardAccel 200 for
small utility moves. A surface that leaves **temporarily** and can be called
back — a sidebar, a drawer — exits on plain `emphasized`, coming to rest off
screen; `emphasizedAccel`, ending at full speed, says "gone for good".

Surfaces on a routine trip do not bounce: M3 rules out "overt style effects like
bouncy springs" for common transitions. Overshoot is for components reacting to
input. Which *pattern* a surface change uses — container transform, forward and
backward, lateral, top level, enter and exit, skeleton — is M3.md §3.3.

### 2.5 Enter and exit are not symmetric

Entering is slower and decelerating — the user is waiting to see the thing.
Leaving is faster and accelerating — the user has already decided. In practice:
enter on default spatial or `emphasizedDecel`, exit on fast effects or
`emphasizedAccel`, at roughly half the enter duration. Every new appearing
surface must specify **both**; a component that fades in over 500ms and
disappears instantly is the most common motion bug here.

Clean fades (M3): when one content replaces another, fade the old one fully out
before the new one fades in. A crossfade, if unavoidable, is short and hidden in
the fastest part of the move. Never slowly fade a whole panel in or out over
other content — the half-transparent frames are the defect.

### 2.6 Transform origin

A scale animation without a deliberate origin looks wrong even with perfect
timing. Growth starts where the thing came from:

- Popup or menu → the corner or edge nearest the thing that opened it.
  `ArrowPopup.setPivotForOpenCloseAnimation()` puts it on the corner nearest the
  touch point, so the card grows out of the finger.
- Panel anchored to a screen edge → that edge (`Item.Bottom` for a bottom dock,
  `Item.Left` for a left sidebar).
- Press feedback → `Item.Center`.

### 2.7 Interruption

Motion here is interruptible. `alwaysRunToEnd` defaults to `true` in `AnimSpec`,
and `elementMove`/`elementMoveSmall`/`elementMoveEnter` deliberately set it
`false` so a reversal cuts in immediately. Anything driven by hover or a toggle
must be reversible mid-flight; only a one-shot acknowledgement (a bounce, a
ripple) may run to completion.

Reset on hide. A surface that keeps its final scale/opacity while invisible will
animate from stale values next time it opens.

### 2.8 Stagger

When several siblings enter together, offset each by ~25–50ms, capped at about
6 items — past that the tail feels broken rather than choreographed. Do not
stagger inside a scrolling delegate; the offsets fire on recycle.

### 2.9 Traps that have actually bitten

- **`SpringAnimation` is not a Compose spring.** Qt integrates with dt left out
  of the velocity update, so the effective stiffness is roughly `k/62.5`, it
  caps at 62fps, and it goes unstable at effects-level stiffness. That is why
  this repo uses bezier fits. Do not "improve" it back to `SpringAnimation`.
- **Match the animation type to the property type.** `colorAnimation` on a real
  property, or `numberAnimation` on a colour, silently snaps instead of
  animating.
- **`Behavior on <bound property>` breaks the binding.** Animating `scale`
  directly kills a `scale:` expression. Animate a helper property and compose:
  `scale: hoverScale * pressScale` (see `DockButton`).
- **`animationMultiplier`** exists (`Appearance.animMultiplier`,
  `Config.options.appearance.animationMultiplier`) but `AnimSpec` does not apply
  it. When a component's motion is long enough to be worth disabling, follow the
  androidStyle toggles: treat `<= 0.25` as "animations off". "Off" means what M3's
  reduced-motion setting means: short fades instead of slides and scales, and no
  parallax or shape morph — not a jump cut.
- **Async `Loader` + `Connections`** whose target is not a live QObject
  segfaults in `QQmlConnections::connectSignalsToMethods()`. Guard with
  `target: foo ?? null`, or keep the loader synchronous.
- **Do not animate `x`/`y` of an anchored item.** Animate the anchor margin, or
  drop the anchor.
- **A `Behavior` cannot read its own direction from a binding.** The obvious way
  to give one property an enter spec and an exit spec is
  `duration: shown ? enter.duration : exit.duration`. It does not work. The
  Behavior bakes duration and curve at the instant the binding that *writes* its
  property runs, and the other bindings on `shown` have not necessarily been
  re-evaluated by then — so the exit runs on the enter's spec. Declaration order
  does not fix it: traced in `PagePlaceholder`, `opacity`'s binding beat a spec
  property declared above it, while the same shape in `Revealer` happened to
  come out the other way. Assign the spec **from inside the binding that drives
  the animation**, which by construction runs first:

  ```qml
  property AnimSpec fadeSpec: Appearance.animation.elementMoveFast
  opacity: {
      root.fadeSpec = root.shown ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit
      return root.shown ? 1 : 0
  }
  Behavior on opacity { NumberAnimation { duration: root.fadeSpec.duration; /* … */ } }
  ```

  Setting it from a `ScriptAction` inside the animation does not work either —
  the job is built from the declarative object before the script runs, so the
  values land one trigger late. `Revealer` and `PagePlaceholder` are the worked
  examples; `tools/check-scaffold-containers.py` guards the shape.

### 2.10 Hyprland side

`dots/.config/hypr/hyprland/general.lua` is the source of truth; the six
`m3*` curves are declared there and every animation leaf references one.
Notes that cost time to rediscover:

- Springs are Lua-only: `hl.curve(name, {type="spring", mass=, stiffness=, dampening=})`,
  then `spring="name"` in `hl.animation`. `speed` is ignored for springs, and
  mass/stiffness/dampening must each be ≥ 0.5.
- `hyprctl keyword` is rejected under the Lua parser. The runtime path is
  `hyprctl eval '<lua>'`.
- `layer_rule` can override an animation *style* but never its speed. There is
  no per-layer animation speed.
- `shellOverrides/repo-defaults.lua` and `sdata/cli/lib/hyprset.lua` also write
  animation leaves. Change a leaf in `general.lua` and check both, or they clobber it.

---

## 3. Interaction

### 3.1 State layers

A translucent film of the content colour over the container, from
`StateTokens.kt`:

| State | Opacity |
|---|---|
| Hover | 0.08 |
| Focus | 0.10 |
| Pressed | 0.10 |
| Dragged | 0.16 |

Three ways to apply it, in order of preference:

1. `Appearance.colors.colLayerNHover` / `colLayerNActive` — already the right
   mix for that layer, transparency-aware. Use these on a solid background.
2. `StateOverlay` — composites each state independently, so hover → press →
   release stays continuous, and it reads correctly over a photo or video.
3. `StateLayer` — one layer, if you are driving states yourself.

Never mix your own tint. `ColorUtils.mix(base, on, 0.92)` is hover and `0.90` is
pressed (mix keeps `p` of the base), and that arithmetic already lives in
`Appearance`.

Every interactive element needs **hover, focus, pressed and disabled** covered.
Disabled is `opacity: 0.4` on the whole control (what `RippleButton` does), not
a greyed-out colour. (M3's own split is content at 0.38 and container at 0.10;
0.4 on the whole is this shell's simplification. A disabled control takes no
hover, press or drag, and no focus — except a disabled menu item, which still
focuses.)

From M3's state rules:

- The film is always the **content** colour of what it covers — the `on-` colour
  of the container — and an element shows **one** state layer at a time.
- **Containers don't take states; their items do.** A whole bar, panel, menu,
  dialog or sheet never lights up on hover — the rows and buttons in it do
  (M3.md §4.2 has the per-component table).
- Selection reads by **two cues, never colour alone**: fill the icon (or go
  semibold), add a check, change the shape — as well as the colour.

### 3.2 Ripple

Compose `RippleAnimation`, as implemented in `RippleButton`:

- Fade in over **75ms linear**.
- Radius from **60% to 100%** of the distance to the furthest corner, over
  **225ms** on `standardDecel`.
- Fade out over **150ms linear**, starting on release.
- Origin is the actual press point, not the centre.
- Clipped to the container's shape (`OpacityMask` against the same radii).

Ripple is for a container that accepts a click. Do not put one on a whole row
that is really a layout, and do not add a second ripple inside a rippled parent.
Where the press already reads through a scale (dock icons), set
`rippleEnabled: false`.

### 3.3 Press and hover scale

Launcher3 `FastBitmapDrawable`: `HOVERED_SCALE` 1.1 over 300ms on
`PathInterpolator(0.05, 0.7, 0.1, 1.0)` — which is `emphasizedDecel` —
and `PRESSED_SCALE` 1.1 over 200ms.

Both being 1.1 means that on a pointer, which is always hovering before it
clicks, the press would be invisible. `DockButton` solves it by keeping the
hover growth and multiplying a press *squish* on top:

```qml
scale: root.hoverScale * root.pressScale   // 1.1 on hover, 0.88 on press
```

Copy that composition for anything icon-sized. For a filled button, prefer the
state layer plus the shape morph over a scale — a growing rectangle reads as a
layout glitch.

### 3.4 Hit targets

AOSP's minimum touch target is 48dp, and M3's pointer target is 44dp, 8dp
apart. This is a dense pointer-driven desktop shell, so: **32px minimum** hit
area, 40px where a mis-click is costly. The visual can be smaller than the hit
area — expand the `MouseArea`, do not inflate the paint.

The cursor for each of these is §3.9.

### 3.5 Button conventions in this shell

| Input | Meaning |
|---|---|
| Left click | primary action, fires on **release** |
| Right click | contextual menu, or the inverse action (remove, unpin) |
| Middle click | close / dismiss |
| Long press | drag start, or the launcher-style popup |
| Scroll | value adjustment on a slider-like widget |

`RippleButton` exposes `downAction`, `releaseAction`, `altAction` (right) and
`middleClickAction`. Use them rather than adding another `MouseArea`, which
would fight the ripple's.

### 3.6 Drag, dismiss, overscroll

- Swipe-to-dismiss in a list: `SwipeDismissible` — 70px confirm threshold or a
  500dp/s fling the way it was going, neighbours follow at 0.3 and 0.1 of the
  drag. It locks to the x axis past the touch slop and keeps the grab, so a
  hand that drifts vertically mid-swipe does not hand it to the list; a fling
  back towards the start puts the row back. It leaves at the speed it was
  thrown, and `fadeOnDismiss` fades it as it goes where nothing clips it (the
  notification popup).
- Swipe-to-dismiss on a floating card: `SwipeToDismiss` — AOSP `SwipeHelper`,
  0.6 of the card's width or a 500dp/s fling, leaves at the speed it was thrown.
  The clipboard toast, the Fast Pair card and the screenshot preview are the
  callers; the other corner popups get it through `CornerPopupFrame`.
- Corner cards share corners through `services/CornerStack.qml` (owner,
  2026-12-22): the newest takes the corner and the others glide away from it
  on `elementMove`, and all follow a sidebar's animated width frame by frame,
  never closing for it. Each one's corner and timeout is a setting, gathered
  on Bar > Floating popups. A new corner popup uses `CornerSlot` or
  `CornerPopupFrame`, never its own edge maths.
- Scroll overscroll: **none. Do not build one.** A drag past the end is Qt's own
  `DragOverBounds` rubber-band and a wheel turn at a bound does nothing at all.
  The Android stretch was built here — a `Scale` on `contentItem` fed by
  `WheelScrollHandler`'s accumulator and by `verticalOvershoot` — and removed on
  2026-09-20 after it was finally watched on a real desktop: glitchy, whichever
  edge it was anchored to. This is the one place this shell does not imitate
  Android 16, and it is a deliberate exception, not an oversight to be corrected
  by the next row that reads §2.6. `check-scaffold-containers.py` fails if either
  flickable scales its content again.
- Drag state gets the 0.16 layer, and the dragged item should lift (elevation),
  not fade. Fading belongs to the leave, never to the drag.

### 3.7 Keyboard

Everything reachable by mouse should be reachable by keyboard. Escape closes any
popup, dialog or menu. `Enter` accepts a text field. A focused control shows the
0.10 focus layer — visibly, not just as an `activeFocus` boolean nothing renders.

The M3 keyboard model, which new surfaces follow:

- **Tab** moves between components; **arrow keys** move *inside* one (a button
  group, a list, a menu, tabs, a chip set); **Space/Enter** activate.
- **Initial focus** is defined: a dialog's first interactive element, a menu's
  first item, a list's selected item. A group's container is never a tab stop.
- Closing a dialog or menu **returns focus** to whatever opened it.
- Escape in a text field drops the caret, never the typed text.
- M3 also draws a keyboard focus *ring* — 3dp, in `secondary`, 2dp outside the
  control. The ii family has none yet; that is an open decision (M3.md §1.2), so
  do not hand-roll one per widget.

Popups that need typing (search, rename) require
`WlrKeyboardFocus.OnDemand` on their own `PanelWindow`; an xdg popup on a layer
surface cannot take focus. `DockFolderPopup` is the worked example.

### 3.8 Haptics

Android pairs press feedback with a haptic tick. There is no equivalent here.
Do not compensate by exaggerating the motion — the visual spec stands as-is.

### 3.9 Cursor

The pointer always says what a press will do, on every surface, unasked.

| Under the pointer, or happening | Cursor |
|---|---|
| Something clickable: button, row, chip, tile, link, toggle, menu row | `PointingHandCursor` |
| The same, disabled | arrow (`ArrowCursor`, or leave it unset) |
| Something that is dragged, and nothing else, on hover | `OpenHandCursor` |
| Clickable *and* long-press draggable (a dock app, a desktop icon) | `PointingHandCursor` on hover |
| Any drag in progress: reorder, move, pan, slider knob, swipe | `ClosedHandCursor`, **for the whole drag** |
| Text that takes typing or selection | `IBeamCursor` |
| A resize edge or grip | `SizeHor`/`SizeVer`/`SizeFDiag`/`SizeBDiag` |
| A split handle between panes | `SplitHCursor`/`SplitVCursor` |
| Picking a point or region (colour picker, screenshot) | `CrossCursor` |
| A surface nobody interacts with | arrow, unset |

Busy cursors only while a press is actually being processed, never as decoration.

**The drag cursor must survive the pointer leaving the item.** Qt shows the
cursor of whatever is under the pointer, not of the grab, so a `ClosedHandCursor`
set on the dragged item is lost the moment the drag wanders off it. Hold it with
an overlay over the whole surface, shown only during the drag (the worked
example is the dock's, `Dock.qml`):

```qml
MouseArea {
    anchors.fill: parent
    visible: content.dragging
    acceptedButtons: Qt.NoButton
    cursorShape: content.dragging ? Qt.ClosedHandCursor : undefined // unset re-reads on drop
}
```

Shared widgets set the cursor so callers inherit it: `RippleButton`
(`pointingHandCursor`), `PointingHandInteraction` as the drop-in for any other
clickable, the text fields' I-beam. A new widget that draws, moves or takes
input sets its cursor for hover, press and drag, or it is not done.

---

## 4. Shape

### 4.1 The scale

`ShapeTokens.kt` ↔ `Appearance.rounding`:

| AOSP | dp | Repo token | px |
|---|---|---|---|
| CornerExtraSmall | 4 | `unsharpenmore` (6) | 6 |
| CornerSmall | 8 | `verysmall` | 8 |
| CornerMedium | 12 | `small` | 12 |
| CornerLarge | 16 | `normal` | 16 |
| CornerLargeIncreased | 20 | `largeIncreased` | 20 |
| CornerExtraLarge | 28 | `large` | 28 |
| CornerExtraLargeIncreased | 32 | `verylarge` | 32 |
| CornerExtraExtraLarge | 48 | — | |
| CornerFull | pill | `full` | 9999 |

Plus `windowRounding` 18 (matches the Hyprland decoration radius) and
`screenRounding`.

The px column is the roundness slider's default, `appearance.roundingValue` 28; other
values scale every row by `roundingValue / 28` (owner's call, 2026-12-19). Always go
through `Appearance.rounding.*`: it carries that `scale`, which 0 (sharp mode) zeroes —
a literal radius ignores both and looks broken there.

### 4.2 Which radius

| Surface | Radius |
|---|---|
| Screen-level panel, sheet, sidebar | `verylarge` |
| Card, popup, dialog, menu | `large` or `verylarge` |
| Content block inside a card | `normal` |
| List row, tile, chip | `small` or `normal` |
| Small badge, inline indicator | `verysmall` |
| Button, pill, toggle, FAB | `full` |
| Progress track, tiny divider | `unsharpen` |

The nesting rule: a child's radius is smaller than its parent's, by roughly the
padding between them — M3's "optical roundness", inner = outer − padding. Equal
radii on nested surfaces reads as a rendering error.

A surface flush against a screen edge or another panel rounds only its free
corners — use `topLeftRadius`/`topRightRadius`/`bottomLeftRadius`/`bottomRightRadius`
rather than a uniform `radius` plus a clip.

### 4.3 Shape morph on press — opt in, never globally

AOSP does morph a pressed button toward a smaller radius, but the target scales
with the button: `ButtonSmallTokens.PressedContainerShape` is `CornerSmall` (8),
`ButtonMediumTokens` is `CornerMedium` (12). There is no single universal value.

The full per-size table (resting square, pressed, selected, for XS–XL buttons,
plus list-item and menu-item morphs) is M3.md §7.3.

`RippleButton.buttonRadiusPressed` defaults to `buttonRadius` — no morph —
because 58 buttons in this repo rest at `rounding.full` or `height/2`, and
squaring a pill or a circle reads as a glitch, not feedback. Opt in per widget,
on rectangular buttons only, and pick the value from the button's size.

Selection is the other legitimate morph: a selected/toggled control may change
shape (`SelectedContainerShape`), animated on `elementMoveSmall`. That is the
M3 Expressive signature and it is worth using on toggles and tabs.

### 4.4 Beyond rounded rectangles

`MaterialShape`, `MaterialShapeWrappedMaterialSymbol` and the vendored `shapes`
library (rounded-polygon-qmljs) cover cookie/clover/pill shapes, and
`MaterialCookie`/`SineCookie` are the ready-made ones. Use them for decorative
containers — loading indicators, avatar frames, expressive badges — not for
anything the user has to read text out of.

---

## 5. Spacing and layout

### 5.1 The grid

Multiples of **4**. The de-facto ladder in this repo, by frequency, is
4 / 8 / 12 / 16, with 6 and 10 also common. Use 6 or 10 only where a sibling in
the same surface already does. Never 3, 5, 7, 9, 11 — except a deliberate
optical nudge with a comment saying why.

This is M3's spacing scale (`md.sys.measurement.space*`, base 8): 0, 2, 4, 6, 8,
10, 12, 14, 16, 20, 24, 32, 36, 40, 48, 56, 64, 72, where 2, 6, 10 and 14 are its
"nested units". Put padding and gaps on the **parent** (a `Layout`'s `spacing`, a
container's padding); margins on children are rarely uniform and are a smell.

### 5.2 Padding by container

| Container | Padding |
|---|---|
| Screen-level panel | 16–20 |
| Card, popup, dialog | 12–16 |
| List row | 8–12 horizontal, 4–8 vertical |
| Compact chip, badge | 4–6 |
| Icon-only button | 0 (size the button, not the padding) |

Text buttons keep AOSP's asymmetry: 16 leading / 16 trailing on a small button,
24 / 24 on a medium one, and **8** between an icon and its label.

### 5.3 Gaps

| Between | Gap |
|---|---|
| Sections in a panel | 12–16 |
| Rows in a list | 4–8 |
| Items in a toolbar or chip row | 4–6 |
| Grid tiles | 2–4 |
| A popup and the thing it anchors to | 10 |
| Any floating surface and the screen edge | 8 minimum |

### 5.4 Sizing

- Prefer `implicitWidth`/`implicitHeight` so parents can lay out; use
  `Layout.preferredWidth`/`fillWidth` inside a `Layout`. Hard `width`/`height`
  only when the number is genuinely fixed.
- Reserve room for shadows: `Appearance.sizes.elevationMargin` (10). A surface
  with a shadow and no margin gets its shadow clipped.
- Shared dimensions belong in `Appearance.sizes`, not scattered as literals.
  That is where `sidebarWidth`, `dockButtonSize`, `notificationPopupWidth` and
  friends live.
- Icons: 20 inline/compact, 24 standard, 40–48 for an app icon or tile.
- Text: never a hard height. Set `elide`; long strings are
  the norm here (app names, notification bodies, MPRIS titles).

### 5.5 No decorative dividers or separator lines

Material 3 Expressive surfaces rely on **whitespace on the 4dp grid** (12–16dp
gaps between sections) and **tonal layer nesting** (`colLayer1`, `colLayer2`) to
establish visual hierarchy and separation.

Do not insert hairline divider lines or separator bars between section
headers and controls or around content groups. Separator lines clutter dialog surfaces, fight with container rounding,
and frequently lead to brittle negative-margin hacks (e.g. `topMargin: -22`) to
close the gap. Let whitespace and background layer cards do the work.

This applies to **dialogs too**, not just settings pages. A `WindowDialog`
groups its content with `ContentSubsection` (header + card run) exactly like a
settings page, and a dialog whose body is a list puts that list inside one
`colSurfaceContainerHigh` card with `radius: rounding.large` and `clip: true`,
rather than bleeding the rows to the dialog edges between separator lines. The
quick-settings popups (Wi-Fi, Bluetooth, audio, Eye protection, Hotspot) are
the worked examples.

### 5.6 Grouped rows: the card owns the row's geometry

`ContentGroup` (via `ContentSection` / `ContentSubsection`) draws a card behind
each row that opts in with `wantsCard: true`. Rules that fall out of that:

- **Run ends get `rounding.large`, seams get `rounding.verysmall`.** A run is a
  stretch of adjacent carded rows; a bare row ends the run. Never `rounding.full`
  for a run end — a pill radius looks fine on a collapsed row and turns into a
  giant arc that eats the content the moment the row is tall or expands
  (`ConfigListViewEntry` shipped this bug).
- **The card is wider than its row** (`horizontalBleed`, 8 each side). Any row
  that paints its own background — hover, pressed, checked — must therefore take
  *both* the card's corner radii and its per-side bleed, or its fill stops short
  of the card's edges and squares off corners the card rounds. `ContentGroup`
  hands these over automatically; build the row on `RippleButton` (which exposes
  `topLeftRadius`…`bottomRightRadius`, `backgroundBleedLeft`/`Right`) and it
  works with no per-row code.
- **Only the outermost tile of a row touches an edge.** In a `ConfigRow` the
  card spans the whole row, so the first child takes the left corners and left
  bleed, the last takes the right, and anything between keeps `innerRadius` and
  no bleed. Edge position is judged against the row's full child list, so a
  switch followed by a button group fills leftwards while the buttons stay
  pills.
- **Propagation must reach through containers.** A row can be a container
  (`ConfigRow`) whose *children* are the things that paint. A fix applied only
  to `ContentGroup`'s direct children silently misses every wrapped row.

### 5.7 Labels next to controls

- **A fixed-width label cell must elide.** Text longer than its cell keeps
  drawing past it, and the neighbouring control paints over the overflow —
  `elide: Text.ElideRight` plus `Layout.minimumWidth: 0`, always.
- **A slider gets its own line.** Label (and icon) above, track below at full
  width. Side by side, the track only gets whatever the label leaves over, and
  a long label squeezes it to a stub. `ConfigSlider` is a column for this reason.
- **Never `spacing: 0` between a label group and its control.** 8 minimum, with
  the label group on `Layout.fillWidth` so the control right-aligns like every
  other row instead of hugging the text.

---

## 6. Colour, layers, elevation

### 6.1 The layer system

`Appearance.colors.colLayer0` … `colLayer4`, background to foreground, each with
`colOnLayerN`, `colLayerNHover` and `colLayerNActive`. Nest by depth: a panel on
layer 0 puts its cards on layer 1 and their inner blocks on layer 2. Skipping a
level, or reusing the parent's layer for a child, flattens the hierarchy.

Take the `Hover`/`Active` sibling of whatever layer you painted with. They are
computed through `solveOverlayColor` so they stay correct when transparency is
on — a hand-mixed tint will not.

Never write a hex literal. `Appearance.m3colors.*` is the generated palette
(it is rewritten by the wallpaper theming pipeline); `Appearance.colors.*` is
the semantic layer. Use the semantic one.

Roles: `colPrimary` for the single most important action per surface,
`colSecondary`/`colTertiary` for accents, `colError` for destructive and
failure, `colSurfaceContainer*` for neutral surfaces, `colOutlineVariant` for
decorative edges, `colOnSurfaceVariant` for secondary text.

M3's pairing rules (all 26 roles and what each is for: M3.md §5.2):

- Text and icons on X are on-X. A container role is never a text or icon colour.
- `colOutline` for an edge someone has to find (a field, a control's border);
  `colOutlineVariant` only for decoration, or around a control whose contents
  already carry the contrast.
- A container on a container must be **more than one step** up the surface ladder
  to stay visible.
- Inverse surface (`colTooltip`/`colOnTooltip`) is for tooltips and toasts.
- Error and success never become dynamic or content-derived colour.
- Contrast: 4.5:1 small text, 3:1 large text and clustered controls.

### 6.2 Elevation

`ElevationTokens.kt`: 0, 1, 3, 6, 8, 12 dp. Resting levels per M3's component
table:

| Level | dp | What |
|---|---|---|
| 0 | 0 | flush content, cards and chips on the page, lists, tonal/filled buttons |
| 1 | 1 | an elevated card or button, a modal sheet or drawer |
| 2 | 3 | a menu, a popup, a toolbar, a rich tooltip |
| 3 | 6 | a dialog, a FAB, a search surface, a floating toolbar |
| 4 | 8 | never at rest: a hovered level-3 item, a dragged item |
| 5 | 12 | never at rest |

Hover raises a component one level; levels 4 and 5 exist only for interaction.
By default M3 separates surfaces by **tone**, not shadow; a shadow is for an
element over a busy background or one being lifted.

`StyledRectangularShadow` renders it (`blur: 0.9 * elevationMargin`, offset
(0, 1), `cached: true`) and `StyledDropShadow` covers the non-rectangular case.
Elevation *changes* — hover lifting a card, a drag picking an item up — animate
on an effects spec, never a spatial one.

A modal surface dims what is behind it with `colScrim` (50%), faded on
`elementMoveFast`. A surface that takes the whole screen (the power menu) dims
further, `m3scrim` at 65%, so what is behind it recedes more than under a dialog.
M3 says 32% for both; this is the owner's call (2026-10-03, M3.md §1.1).

---

## 7. Typography

`Appearance.font.pixelSize.*` only — never a literal. The shell keeps its own
px scale (M3.md §1.1); this is where each M3 style lands on it:

| M3 style (size/line) | Repo token | Notes |
|---|---|---|
| display large 57/64 | `displayLarge` 57 | a page's hero number only: the battery level, the keep-awake readout, the temperature |
| display small 36/44 | `display` 36 | one per page at most (the agent greeting), short text or numerals |
| headline small 24/32 | `hugeass` 23 | `font.family.title`; dialog titles |
| title large 22/28 | `huge` 22 | `font.family.title`; page and panel titles |
| title medium 16/24, title small 14/20 | `large` 17 / `normal` 16, `small` 15 | title family, wght 550; section heads, tabs. `larger` 19 sits between title medium and large — only where a sibling already uses it |
| body large 16/24 | `normal` 16 | list labels, input text |
| body medium 14/20 | `small` 15 | paragraphs, supporting text, dialog body |
| body small 12/16, label medium 12/16 | `smaller` 12 | tooltips, captions, nav labels |
| label large 14/20 | `smallie` 13 | buttons, chips, menu items |
| label small 11/16 | `smallest` 10 | badges only |

Display medium and headline medium/large have no token: nothing in a shell this
dense earns them. Don't add one for a single surface. `displayLarge` exists because
three surfaces each invented a hero number size (45, 66, 69); they share it now.

M3's **emphasized** styles — same size, heavier — mark selection, unread items,
the primary action. Here that is `font.variableAxes.title` (wght 550) on text
that is otherwise `main` (450); don't jump a size to emphasize. Line height runs
≈1.2× for titles and ≈1.5× for body and labels. Never shrink type to make a
label fit: elide, wrap, or shorten the copy.

Families: `main` for UI, `title` for headings, `numbers` for anything tabular or
counting, `monospace` for code and paths, `reading` for long text, `expressive`
for the deliberately decorative, `iconMaterial` for symbols.

Weight goes through `font.variableAxes` (`wght`), not `font.bold`. Use
`StyledText` — it wires up the family, rendering and hinting; a bare `Text` will
not match.

Icons are `MaterialSymbol`, sized by `iconSize` (which also feeds the `opsz`
axis). Its `fill` axis animates 0 → 1, and that is the idiomatic way to show
selection on an icon-only control — animate `fill`, not colour alone. M3's icon
rules: an icon matches the size and weight of the text beside it; never below
weight 200 at 24; a toggle goes outlined → filled; an icon-only control's
tooltip names the action ("Add to favourites"), not the glyph.

---

## 8. Effects and shaders

This shell targets integrated graphics. Effects are a budget, not a garnish.

**Cheap** — opacity, `scale`/`rotation`/`Translate`/`Scale` transforms, colour
animation, gradients, `RectangularShadow` with `cached: true`.

**Expensive** — `layer.enabled` (an extra framebuffer per item),
`OpacityMask`, `MultiEffect` blur (`blurMax` above 32 most of all — 64 and
100 build the same number of internal blur levels, so both cost the same), anything
recomputed in JS per frame.

Rules:

- At most one layer/effect per interactive widget.
- Never an effect inside a delegate that can appear more than ~20 times. Cache
  it at the container, or drop it.
- Prefer native per-corner radii over an `OpacityMask` clip.
- Blur: `StyledBlurEffect` is the wallpaper-backed one. Blur the *source*, once,
  and sample it — do not stack blurs per panel.
- `FlutedGlass` and `WallpaperFilter` are the shipped shaders. Adding a shader
  needs a real reason: write the `.frag`, compile with
  `modules/common/widgets/shaders/build.sh`, commit the `.qsb`, and verify with
  `tools/shaders/check.sh`. Do not write a shader for something a `MultiEffect` or
  a `Gradient` already does.
- A transition between images is `widgets/transitions/` (Crossfade, Radial,
  Wave, Wipe, …) via `TransitionImage`. Do not hand-roll another.

---

## 9. Component recipes

The short answer to "how should this look". Reuse the named widget. M3's full
spec for each — sizes, padding, type, colour roles, states, keyboard — is M3.md
§11; read the entry before building or changing one of these.

**Button** — `RippleButton` (`RippleButtonWithIcon`, `RippleButtonWithShape`).
Height 30 compact / 40 standard. `full` radius for pills, `small` for
rectangular. State layer + ripple; no scale. Icon 20, gap 8, side padding 16.
Label 1–3 words, sentence case, one line, never narrower than its text; icon
leading, never two. One filled button per surface.

**Icon button** — `RippleButton` sized square, `rounding.full`, `padding: 0`,
hit area ≥ 32. `IconToolbarButton` and `ToolbarButton` for toolbar rows.

**Toggle / quick-settings tile** — `full` radius, `colPrimary` fill when on,
`colSurfaceContainer` when off, colour on `elementMoveFast`, shape morph on
`elementMoveSmall` if it changes shape when selected. The `androidStyle` quick
toggles are the reference.

**Popup / context menu** — `ArrowPopup` motion, transcribed:
open scale 0.5 → 1.02 over 200ms `emphasizedDecel`, then 1.02 → 1 over 200ms on
`[0.3, 0, 0.33, 1]`; alpha 0 → 1 linear 83ms. Close scale 1 → 0.5 over 233ms
`emphasizedAccel`; alpha 1 → 0 over 83ms after a 150ms delay. Origin at the
corner nearest the click. Radius `verylarge`, elevation 2 (M3's menu level), gap
10 from the anchor, 8 from the screen edge. Dismiss on any outside click and on
Escape. `DockFolderPopup` and `DesktopMenu` are the worked examples. Menu items
follow M3's expressive menu (M3.md §11.12): icon 20, 12 between icon and label,
grouped by space rather than lines, focus on the first item, arrows move,
selection shown by a check as well as colour.

**Dialog** — `WindowDialog` and its `WindowDialogTitle`/`Paragraph`/
`SectionHeader`/`ButtonRow` parts. Scrim behind, elevation 3, radius `large`
(28, M3's dialog corner), padding 24, actions 8 apart. Enter `surfaceEnter`
(400ms `emphasizedDecel`), exit `surfaceExit` (200ms `emphasizedAccel`).
At most two actions: confirming on the right, dismissive to its left, destructive
in `colError`; a single action only as an acknowledgement. The dismissive action
is never disabled; the confirming one is disabled until there is something to
confirm. The title is a specific statement or question — never "Are you sure?".

**Sheet / sidebar** — slides from its edge on default spatial, `verylarge`
radius on the free corners only, scrim if modal.

**List** — `StyledListView` (overscroll stretch and `WheelScrollHandler` come
with it). Rows 40–56 tall, 4–8 apart, radius `small`/`normal`, whole row
hoverable. `StyledScrollBar` for the bar, `ScrollEdgeFade` where content runs
under a header. Empty state is `PagePlaceholder`, not blank space.

**Tabs** — `SecondaryTabBar`/`ToolbarTabBar`. Indicator moves on
`elementMoveSmall`; the label crossfades on `elementMoveFast`.

**Switch / slider** — `StyledSwitch`, `StyledSlider`, `ConfigSlider`. Thumb on
fast spatial, track colour on default effects. M3 Expressive sliders squeeze the
thumb on press; keep the value text tabular (`font.family.numbers`). In a
settings row the label sits *above* a full-width track, never beside it (5.7).

**FAB** — `FloatingActionButton`. `full` radius, `fabShadowRadius` 5 at rest and
`fabHoveredShadowRadius` 7 on hover, animated on an effects spec.

**Tooltip** — `StyledToolTip`/`PopupToolTip`. `colTooltip` (inverse surface)
background, 500ms delay in, fade only (200ms in, 130ms out), no scale or grow.

**Notification** — `NotificationItem`/`NotificationGroup`/`NotificationListView`.
Swipe to dismiss via `SwipeDismissible`, group expansion on default spatial,
`NotificationActionButton` for actions.

**Progress** — `StyledProgressBar`, `ClippedProgressBar`,
`CircularProgress`, `MaterialLoadingIndicator` (the morphing-shape M3
Expressive one) and `StyledIndeterminateProgressBar`. Indeterminate only when
the duration is genuinely unknown. By expected wait (M3): under 200ms show
nothing, 200ms–5s `MaterialLoadingIndicator`, over 5s a progress bar; one
indicator for a group, never one per row.

**Dock / taskbar item** — `DockButton`. Hover 1.1 over 300ms `emphasizedDecel`,
press squish 0.88 multiplied in, ripple off, radius `normal`.

---

## 10. Anti-patterns

Each of these has actually shipped and had to be reverted.

1. Applying a spec globally to a shared base widget. AOSP's pressed shape is
   per-size; forcing one value on `RippleButton` squared 58 pills and circles
   into rectangles.
2. Replacing a bezier fit with `SpringAnimation` (see 2.9).
3. `colorAnimation` on a real property, or the reverse — it snaps silently.
4. `Behavior on scale` on top of a `scale:` binding — the binding dies.
5. Async `Loader` plus a `Connections` whose target is not a live QObject —
   segfault.
6. Overshooting opacity or colour — clips, flashes.
7. Hex literals, literal durations, literal radii.
8. Animating `x`/`y` of an anchored item.
9. Shadowing `state` or `focus` with a custom property — breaks the QML state
   machine and keyboard focus respectively. `StateLayer` uses `layerState` and
   `StateOverlay` uses `focused` for exactly this reason.
10. An enter animation with no exit animation.
11. An effect inside a repeated delegate.
12. Adding a second `MouseArea` over a `RippleButton` instead of using its
    action properties.
13. A row painting its own background at a different radius or width than the
    card behind it — hover then reads as a slab floating inside the card, or as
    corners poking past it (see 5.6).
14. Anchoring opposite edges *and* the centre while also setting an explicit
    size. That is an over-constraint; placement then depends on which binding
    wins and drifts with orientation. Position with `x`/`y` and a size, or with
    anchors — not both.
15. `Binding { target: obj; someProperty: value }`. `Binding` takes
    `property:` + `value:` (or a fully qualified `obj.someProperty:` form);
    the invalid one fails at load and takes the whole config down with it.
16. A settings control bound to a config key nothing reads. Before adding a
    toggle, grep the key; before keeping one, grep it again.
17. Text in a fixed-width cell without `elide`.

---

## 11. Before calling a UI change done

- [ ] Reused an existing widget where one fit.
- [ ] Anything M3 defines (button, menu, dialog, list, slider…) checked against
      its M3.md §11 entry; any difference is either a §1 departure or fixed.
- [ ] A surface change uses the right M3 transition pattern (M3.md §3.3).
- [ ] Selection and state shown by two cues, never colour alone.
- [ ] Every duration and curve comes from `Appearance`.
- [ ] Spatial vs effects chosen correctly; nothing that fades overshoots.
- [ ] Enter **and** exit both specified, exit faster.
- [ ] Transform origin set on anything that scales.
- [ ] Hover, focus, pressed and disabled all render.
- [ ] Hover fills its card edge to edge and matches its corners — checked on a
      lone row, on the first and last of a run, and inside a `ConfigRow`.
- [ ] Every label that can outgrow its cell elides.
- [ ] Hit area ≥ 32px; the cursor follows §3.9 on hover, press, drag and text,
      and a drag keeps the grabbing hand off the item.
- [ ] Radii from `Appearance.rounding`, nested smaller than the parent, sharp
      mode still correct.
- [ ] Spacing on the 4dp ladder.
- [ ] Colours from `Appearance.colors`, on the right layer, transparency on and
      off both checked.
- [ ] Keyboard reachable — Tab between, arrows within, Escape closes, focus
      returns to the opener.
- [ ] Copy follows M3.md §12: sentence case, no period on one line, ellipsis
      only for "in progress".
- [ ] No new effect inside a repeated delegate.
- [ ] `qs -c ii` starts with no new warnings.
- [ ] Motion changes measured at 60fps, not eyeballed.
- [ ] `/design-check` clean.
- [ ] `tools/check-m3-tokens.py` passes if tokens were touched.

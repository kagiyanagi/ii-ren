pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Wayland

/**
 * Android's unlock ripple: a ring of sparkles that bursts out of where the
 * unlock came from to the edges of the screen, over the desktop coming back.
 * Here it comes out of the password field. Every number is AOSP's
 * AuthRippleView.startUnlockedRipple / AuthRippleController and the
 * RippleShader it drives (SparkleRipple); none were tuned.
 *
 * Its own overlay rather than part of the lock surface, as on the phone where
 * it lives in the shade window: the lock surface is gone a fade after the
 * password is right, and the ripple outlives it by most of its length.
 * Click-through, so the desktop is usable the moment the lock lets go.
 */
Scope {
    id: root
    required property LockContext context

    // AOSP AuthRippleController.RIPPLE_ANIMATION_DURATION
    readonly property int duration: 800
    // AuthRippleView.setLockScreenColor: wallpaperTextColorAccent (system
    // primary90 on the dark keyguard) at alpha 62.
    readonly property color color: Qt.alpha(Appearance.m3colors.m3primaryFixed, 62 / 255)
    // LockReveal's circle has sparkles of its own.
    readonly property bool wanted: !GlobalStates.lockReveals && (Config.options.lock.rippleEffect ?? true)

    // At the release, not at the start of the fade: the compositor hands out no frames
    // under a session lock, so a ripple begun there appears already a fifth grown.
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked)
                life.stop();
            else if (GlobalStates.screenLockExiting && root.wanted)
                life.start();
        }
    }

    // How long the window stays. The ripple itself runs on the render thread and may
    // start a few frames in, when the interface thread is through the unlock's work.
    Timer {
        id: life
        interval: root.duration + 300
    }

    // Mapped, and drawing nothing, from the lock on: made at the unlock, the window
    // came 250ms into the ripple.
    LazyLoader {
        active: life.running || ((GlobalStates.screenLocked || GlobalStates.screenLockExiting) && root.wanted)

        Variants {
            model: Quickshell.screens

            PanelWindow {
                id: win
                required property ShellScreen modelData
                readonly property real dpr: modelData.devicePixelRatio
                readonly property point origin: root.context.unlockOrigins[modelData.name] ?? Qt.point(width / 2, height / 2)

                screen: modelData
                color: "transparent"
                WlrLayershell.namespace: "quickshell:unlockRipple"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusionMode: ExclusionMode.Ignore
                anchors {
                    left: true
                    right: true
                    top: true
                    bottom: true
                }
                mask: Region {}

                SparkleRipple {
                    id: ripple
                    anchors.fill: parent
                    duration: root.duration
                    origin: win.origin
                    // AuthRippleView.radius: 0.9 of the farthest edge from the origin.
                    reach: 0.9 * Math.max(win.origin.x, win.origin.y, width - win.origin.x, height - win.origin.y)
                    dpr: win.dpr
                    color: root.color
                    // AuthRippleView.updateRippleFadeParams; the sparkle ring keeps RippleShader's default.
                    fillFade: Qt.vector4d(0, 0.15, 0.15, 0.56)
                    ringFade: Qt.vector4d(0, 0.2, 0.2, 1)
                }

                UniformAnimator {
                    target: ripple
                    uniform: "t"
                    from: 0
                    to: 1
                    duration: root.duration
                    running: life.running
                }
            }
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import Qt5Compat.GraphicalEffects as Classic
import qs.modules.common
import qs.modules.common.functions
import qs.modules.ii.oledSaver
import qs.services

/**
 * One screen of the login: the wallpaper under the lock's own treatments, the surface over it,
 * and the way in. Once the password is right, the lock's circle opens from the field onto the
 * bare wallpaper, which is what the desktop then starts with. Left alone, it goes dark but for a
 * clock and the wallpaper as a turning ball: the Always On Display (LoginRest.qml says when).
 */
Item {
    id: root

    required property LoginContext context
    property var look: Config.options.lock
    // { path, video, frame, subject }, or null for the plain colour.
    property var picture: null
    property alias withForm: surface.withForm
    property alias interactive: surface.interactive
    readonly property alias surface: surface
    property bool playing: true
    // The screen's pixels to one of ours.
    property real density: Screen.devicePixelRatio

    property var aod: Config.options.oledSaver
    // Settings shows it dark.
    property bool resting: false
    LoginRest {
        id: rest
        context: root.context
        conf: root.aod
        live: surface.interactive
        held: surface.leaving
        resting: root.resting
    }
    readonly property bool ball: root.aod.wallpaperLens && !Appearance.reducedMotion && (root.picture?.path ?? "") !== ""
    // Nothing of the picture is to be seen.
    readonly property bool covered: root.ball && wallpaper.ready ? (lens.item?.cover ?? 0) >= 1 : rest.progress >= 1

    // Settings tries a look on: { blur, desaturate, colorWash, vignette }, 0 for off.
    property var trying: null

    // The circle has opened and only the wallpaper is left.
    signal opened

    readonly property real blur: root.trying ? root.trying.blur : root.look.blur.enable ? Math.max(0, Math.min(50, root.look.blur.radius)) : 0
    readonly property real desaturation: root.trying ? root.trying.desaturate : root.look.desaturate.enable ? root.look.desaturate.amount : 0

    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colLayer0
    }
    LoginPicture {
        id: wallpaper
        anchors.fill: parent
        picture: root.picture
        // A video that starts at rest still has its first frame to give.
        playing: root.playing && !(rest.resting && wallpaper.seen)
        property bool seen: false
        onReadyChanged: Qt.callLater(() => wallpaper.seen = wallpaper.ready)
        opacity: wallpaper.ready ? 1 : 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveSlow.numberAnimation.createObject(this)
        }
    }

    Item {
        id: dressed
        anchors.fill: parent

        Item {
            id: treated
            anchors.fill: parent
            visible: !root.covered

            // Half size, and the real Gaussian: the reasons are LockBlur's.
            ShaderEffectSource {
                id: small
                anchors.fill: parent
                sourceItem: root.blur > 0 || root.desaturation > 0 ? wallpaper : null
                textureSize: root.blur > 0 ? Qt.size(Math.max(1, Math.round(width / 2)), Math.max(1, Math.round(height / 2))) : Qt.size(0, 0)
                smooth: true
                visible: false
            }
            Classic.GaussianBlur {
                id: blurred
                anchors.fill: parent
                source: small
                radius: root.blur
                samples: Math.max(3, Math.round(root.blur * 2 + 1))
                transparentBorder: false
                cached: root.picture?.video !== true
                visible: root.blur > 0 && root.desaturation === 0
            }
            MultiEffect {
                anchors.fill: parent
                source: root.blur > 0 ? blurred : small
                autoPaddingEnabled: false
                saturation: -root.desaturation
                visible: root.desaturation > 0
            }
            Rectangle {
                anchors.fill: parent
                color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.7)
                visible: root.blur > 0
            }
            Rectangle {
                anchors.fill: parent
                color: Appearance.colors.colPrimary
                opacity: root.trying ? root.trying.colorWash : root.look.colorWash.enable ? root.look.colorWash.amount : 0
                visible: opacity > 0
            }
            Canvas {
                id: vignette
                anchors.fill: parent
                opacity: root.trying ? root.trying.vignette : root.look.vignette.enable ? root.look.vignette.amount : 0
                visible: opacity > 0
                onPaint: {
                    const ctx = vignette.getContext("2d");
                    const reach = Math.hypot(vignette.width / 2, vignette.height / 2);
                    ctx.clearRect(0, 0, vignette.width, vignette.height);
                    const fade = ctx.createRadialGradient(vignette.width / 2, vignette.height / 2, reach * 0.35, vignette.width / 2, vignette.height / 2, reach);
                    fade.addColorStop(0, "rgba(0, 0, 0, 0)");
                    fade.addColorStop(0.5, "rgba(0, 0, 0, 0.3)");
                    fade.addColorStop(0.8, "rgba(0, 0, 0, 0.7)");
                    fade.addColorStop(1, "rgba(0, 0, 0, 0.95)");
                    ctx.fillStyle = fade;
                    ctx.fillRect(0, 0, vignette.width, vignette.height);
                }
                onWidthChanged: vignette.requestPaint()
                onHeightChanged: vignette.requestPaint()
            }
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: root.ball && wallpaper.ready ? 0 : rest.progress
            visible: opacity > 0
        }
        // Up until it has opened again.
        Loader {
            id: lens
            anchors.fill: parent
            property bool up: rest.resting
            active: root.ball && lens.up
            sourceComponent: AodLens {
                shown: rest.resting
                instant: rest.progress >= 1
                overLock: true
                running: root.playing && rest.watched
                screenName: Screen.name
                density: root.density
                picture: wallpaper
                pictureReady: wallpaper.ready
                shiftX: rest.shiftX
                shiftY: rest.shiftY
                onDrawingChanged: if (!drawing && !rest.resting)
                    lens.up = false
            }
            Connections {
                target: rest
                function onRestingChanged(): void {
                    if (rest.resting)
                        lens.up = true;
                }
            }
        }

        LoginSurface {
            id: surface
            anchors.fill: parent
            context: root.context
            look: root.look
            rest: rest
            ball: root.ball
            seen: root.playing
            subject: root.look.depth.enable && root.picture?.subject ? subject : null
        }
    }
    Component {
        id: subject
        LoginSubject {
            subject: root.picture.subject
            picture: wallpaper
            dim: root.look.dim
            desaturation: root.desaturation
        }
    }

    // ── The way in ──────────────────────────────────────────────────────────
    Connections {
        target: root.context
        function onAcceptedChanged(): void {
            if (!root.context.accepted)
                return;
            surface.closeMenus();
            still.scheduleUpdate();
            reveal.active = true;
        }
    }
    ShaderEffectSource {
        id: still
        anchors.fill: parent
        sourceItem: reveal.active ? dressed : null
        hideSource: true
        live: false
        visible: false
    }
    Loader {
        id: reveal
        anchors.fill: parent
        active: false
        sourceComponent: ShaderEffect {
            id: circle
            readonly property point origin: surface.fieldCentre()
            property var source: still
            property real t: 0
            property real duration: Math.round(800 * Appearance.animMultiplier)
            property real inside: 0
            property real softness: height * 0.22
            property real reach: Math.hypot(Math.max(circle.origin.x, width - circle.origin.x), Math.max(circle.origin.y, height - circle.origin.y))
            property vector2d resolution: Qt.vector2d(width, height)
            property vector2d center: Qt.vector2d(circle.origin.x, circle.origin.y)
            property color color: Qt.alpha(Appearance.m3colors.m3primaryFixed, 62 / 255)
            vertexShader: Qt.resolvedUrl("../../common/widgets/shaders/lockReveal.vert.qsb")
            fragmentShader: Qt.resolvedUrl("../../common/widgets/shaders/lockReveal.frag.qsb")

            UniformAnimator {
                target: circle
                uniform: "t"
                from: 0
                to: 1
                duration: circle.duration
                running: true
                onFinished: {
                    root.playing = false;
                    root.opened();
                }
            }
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Qt5Compat.GraphicalEffects as Classic
import qs.modules.common
import qs.modules.common.functions
import qs.services

/**
 * One screen of the login: the wallpaper under the lock's own treatments, the surface over it,
 * and the way in. Once the password is right, the lock's circle opens from the field onto the
 * bare wallpaper, which is what the desktop then starts with.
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
        playing: root.playing
        opacity: wallpaper.ready ? 1 : 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveSlow.numberAnimation.createObject(this)
        }
    }

    Item {
        id: dressed
        anchors.fill: parent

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

        LoginSurface {
            id: surface
            anchors.fill: parent
            context: root.context
            look: root.look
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

import QtQuick
import QtQuick.Window

/**
 * SystemUI's RippleShader (CIRCLE, shaders/unlockRipple.frag) as RippleView
 * plays it: one linear `t` from 0 to 1, everything else derived from it in
 * unlockRipple.vert the way the Kotlin does. UnlockRipple (AuthRippleView) and
 * ChargingRipple (WiredChargingRippleController) differ only in what they set
 * here; the defaults are RippleShader's own.
 */
ShaderEffect {
    id: root

    // Linear play fraction; the ValueAnimator's currentPlayTime over duration.
    property real t: 0
    property real duration
    // Logical px, in this item's coordinates.
    property point origin: Qt.point(width / 2, height / 2)
    // The radius at progress 1 (in_size.x * 0.5), logical px.
    property real reach
    property real dpr: Screen.devicePixelRatio
    property color color
    // FadeParams: fadeInStart, fadeInEnd, fadeOutStart, fadeOutEnd on the eased fraction.
    property vector4d sparkleFade: Qt.vector4d(0, 0.1, 0.4, 1)
    property vector4d ringFade: Qt.vector4d(0, 0.1, 0.3, 1)
    property vector4d fillFade: Qt.vector4d(0, 0, 0, 0.6)
    // RippleView.startRipple distorts the ring; AuthRippleView runs its own
    // animator and never does.
    property bool distorted: false

    vertexShader: Qt.resolvedUrl("../../widgets/shaders/unlockRipple.vert.qsb")
    fragmentShader: Qt.resolvedUrl("../../widgets/shaders/unlockRipple.frag.qsb")

    property vector2d resolution: Qt.vector2d(width * dpr, height * dpr)
    property vector2d center: Qt.vector2d(origin.x * dpr, origin.y * dpr)
    property real maxRadius: reach * dpr
    property real pixelDensity: dpr
    // RippleShader.RIPPLE_SPARKLE_STRENGTH
    property real sparkleStrength: 0.3
    property real distortion: distorted ? 1 : 0
}

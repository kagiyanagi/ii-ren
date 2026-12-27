#version 450

// What RippleShader.kt and RippleView.kt derive from the play fraction, once per
// corner. In a shader rather than in QML so that `t` alone can be animated on the
// render thread, which goes on while the interface thread rebuilds the desktop.
// Apache 2.0, (C) 2021 The Android Open Source Project.

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
layout(location = 1) flat out vec4 vRing;
layout(location = 2) flat out vec4 vFade;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;              // linear play fraction, all that moves
    float duration;       // ms
    float maxRadius;      // physical px, the radius at progress 1 (in_size.x * 0.5)
    vec2 resolution;      // item size, physical px
    vec2 center;          // physical px
    vec4 color;           // straight RGBA
    vec4 sparkleFade;     // FadeParams: in start, in end, out start, out end
    vec4 fillFade;
    vec4 ringFade;
    float pixelDensity;   // displayMetrics.density; here the screen's scale
    float sparkleStrength;
    float distortion;     // distortionStrength's scale: 1 for RippleView, 0 for AuthRippleView
};

// Interpolators.STANDARD, PathInterpolator(0.2, 0, 0, 1). x(u) only rises, so halving
// the interval finds u to well under a pixel in 16 steps.
float standard(float x) {
    float lo = 0., hi = 1.;
    for (int i = 0; i < 16; i++) {
        float u = (lo + hi) / 2.;
        if (0.6 * u * (1. - u) * (1. - u) + u * u * u < x) lo = u; else hi = u;
    }
    float u = (lo + hi) / 2.;
    return 3. * u * u - 2. * u * u * u;
}

float sub(float raw, float a, float b) {
    return a == b ? (raw > a ? 1. : 0.) : (clamp(raw, a, b) - a) / (b - a);
}

// RippleShader.getFade: linear in, linear out.
float fade(float raw, vec4 f) {
    return min(sub(raw, f.x, f.y), 1. - sub(raw, f.z, f.w));
}

void main() {
    // The ValueAnimator sets no interpolator, so it is Android's default,
    // AccelerateDecelerate, which is InOutSine.
    float raw = 0.5 - cos(3.1415926535897932384626 * t) / 2.;
    float progress = standard(raw);
    // RippleView.startRipple's distortionStrength is 1 - raw, in physical px as on the phone.
    vRing = vec4(maxRadius * progress, mix(1.25, 0.5, progress),
                 distortion * 75. * raw * (1. - raw), distortion * 75. * (1. - raw));
    vFade = vec4(fade(raw, sparkleFade), fade(raw, fillFade), fade(raw, ringFade), t * duration);
    qt_TexCoord0 = qt_MultiTexCoord0;
    gl_Position = qt_Matrix * qt_Vertex;
}

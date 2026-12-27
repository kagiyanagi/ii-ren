#version 450

// SystemUI's RippleShader (CIRCLE) with its sparkle noise: the ring Android
// bursts out of the fingerprint sensor on unlock (AuthRippleView) and out of
// the charger port when the cable goes in (WiredChargingRippleController).
// SparkleRipple.qml drives it. Ported line for line from AOSP frameworks/base,
// packages/SystemUI/animation/src/com/android/systemui/surfaceeffects/:
// ripple/RippleShader.kt (SHADER_CIRCLE_MAIN), shaderutil/ShaderUtilLibrary.kt
// (distort, triangleNoise, sparkles) and shaderutil/SdfShaderLibrary.kt
// (CIRCLE_SDF, soften, subtract). RippleShader's progress and fades are in
// unlockRipple.vert.
// Apache 2.0, (C) 2021 The Android Open Source Project.
//
// Every uniform below is the AGSL one minus `in_`, and all lengths are
// physical pixels, as on the phone.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 1) flat in vec4 vRing;    // radius, blur, distort radial, distort xy
layout(location = 2) flat in vec4 vFade;    // sparkle, fill, ring, time in ms
layout(location = 0) out vec4 fragColor;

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

const float PI = 3.1415926535897932384626;

vec2 distort(vec2 p, float time, float distort_amount_radial, float distort_amount_xy) {
    float angle = atan(p.y, p.x);
    return p + vec2(sin(angle * 8. + time * 0.003 + 1.641),
                    cos(angle * 5. + 2.14 + time * 0.00412)) * distort_amount_radial
        + vec2(sin(p.x * 0.01 + time * 0.00215 + 0.8123),
               cos(p.y * 0.01 + time * 0.005931)) * distort_amount_xy;
}

float triangleNoise(vec2 n) {
    n = fract(n * vec2(5.3987, 5.4421));
    n += dot(n.yx, n.xy + vec2(21.5351, 14.3137));
    float xy = n.x * n.y;
    // compute in [0..2[ and remap to [-1.0..1.0[
    return fract(xy * 95.4307) + fract(xy * 75.04961) - 1.0;
}

float sparkles(vec2 uv, float t) {
    float n = triangleNoise(uv);
    float s = 0.0;
    for (float i = 0.0; i < 4.0; i += 1.0) {
        float l = i * 0.01;
        float h = l + 0.1;
        float o = smoothstep(n - l, h, n);
        o *= abs(sin(PI * o * (t + 0.55 * i)));
        s += o;
    }
    return s;
}

float soften(float d, float blur) {
    float blurHalf = blur * 0.5;
    return smoothstep(-blurHalf, blurHalf, d);
}

float subtract(float outer, float inner) {
    return max(outer, -inner);
}

float sdCircle(vec2 p, float r) {
    return (length(p) - r) / r;
}

float circleRing(vec2 p, float radius) {
    float thicknessHalf = radius * 0.25;
    float outerCircle = sdCircle(p, radius + thicknessHalf);
    float innerCircle = sdCircle(p, radius);
    return subtract(outerCircle, innerCircle);
}

void main() {
    float radius = vRing.x, blur = vRing.y, time = vFade.w;
    float fadeSparkle = vFade.x, fadeFill = vFade.y, fadeRing = vFade.z;
    vec2 p = qt_TexCoord0 * resolution;
    float r = max(radius, 1e-3);   // progress 0 is radius 0, which AGSL let divide
    vec2 pDistorted = distort(p, time, vRing.z, vRing.w);
    float sparkleRing = soften(circleRing(pDistorted - center, r), blur);
    float inside = soften(sdCircle(pDistorted - center, r * 1.25), blur);
    // Not AOSP's: outside the ring the sum below is 0, and the noise is most of the cost.
    if (sparkleRing >= 1. && inside >= 1.) {
        fragColor = vec4(0.);
        return;
    }
    float sparkle = sparkles(p - mod(p, pixelDensity * 0.8), time * 0.00175)
        * (1. - sparkleRing) * fadeSparkle;

    float rippleInsideAlpha = (1. - inside) * fadeFill;
    float rippleRingAlpha = (1. - sparkleRing) * fadeRing;
    float rippleAlpha = max(rippleInsideAlpha, rippleRingAlpha) * color.a;
    vec4 ripple = vec4(color.rgb, 1.0) * rippleAlpha;
    // Already premultiplied, which is what Qt composites. The clamp is Skia's:
    // sparkle sums four octaves, so the mix can overshoot 1.
    fragColor = clamp(mix(ripple, vec4(sparkle), sparkle * sparkleStrength), 0.0, 1.0) * qt_Opacity;
}

#version 450

// Android's wake-and-unlock (AuthRippleController): a soft circle of light opens over the still
// picture, with RippleShader's sparkles along its edge. One pass, one texture read.
// The noise is AOSP's ShaderUtilLibrary, as in unlockRipple.frag.
// Apache 2.0, (C) 2021 The Android Open Source Project.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 1) flat in float vRadius;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;              // linear: 0 the lock, 1 the open desktop
    float duration;       // ms
    float reach;          // logical px, the radius that clears the farthest corner
    float softness;       // logical px, the width of the edge
    float inside;         // 1: the picture is what the circle uncovers. 0: what it opens in
    vec2 resolution;      // logical px
    vec2 center;          // logical px
    vec4 color;
};
layout(binding = 1) uniform sampler2D source;

const float PI = 3.1415926535897932384626;

float triangleNoise(vec2 n) {
    n = fract(n * vec2(5.3987, 5.4421));
    n += dot(n.yx, n.xy + vec2(21.5351, 14.3137));
    float xy = n.x * n.y;
    return fract(xy * 95.4307) + fract(xy * 75.04961) - 1.0;
}

float sparkles(vec2 uv, float time) {
    float n = triangleNoise(uv);
    float s = 0.0;
    for (float i = 0.0; i < 4.0; i += 1.0) {
        float l = i * 0.01;
        float o = smoothstep(n - l, l + 0.1, n);
        o *= abs(sin(PI * o * (time + 0.55 * i)));
        s += o;
    }
    return s;
}

void main() {
    vec2 p = qt_TexCoord0 * resolution;
    float d = distance(p, center);
    float outside = smoothstep(vRadius - softness, vRadius, d);
    float shown = mix(outside, 1. - outside, inside);
    vec4 c = shown > 0. ? texture(source, qt_TexCoord0) * shown : vec4(0.);

    // The noise is most of the cost, and only the edge has any.
    float x = (d - vRadius + softness * 0.5) / (softness * 0.33);
    float band = exp(-x * x) * (1. - t);
    if (band > 0.01) {
        float s = clamp(sparkles(p - mod(p, 0.8), t * duration * 0.00175), 0., 1.);
        float a = band * color.a * (1. - s) + band * s * 0.7;
        c = c * (1. - a) + vec4(mix(color.rgb, vec3(1.), s) * a, a);
    }
    fragColor = c * qt_Opacity;
}

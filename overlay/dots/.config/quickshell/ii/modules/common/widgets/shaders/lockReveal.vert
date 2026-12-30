#version 450

// Where the circle of lockReveal.frag stands, once per corner. In a shader rather than in QML
// so that `t` alone moves, on the render thread, while the interface thread changes the desktop.

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
layout(location = 1) flat out float vRadius;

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

// Interpolators.LINEAR_OUT_SLOW_IN, PathInterpolator(0, 0, 0.2, 1), by halving.
float decelerate(float x) {
    float lo = 0., hi = 1.;
    for (int i = 0; i < 16; i++) {
        float u = (lo + hi) / 2.;
        if (0.6 * u * u * (1. - u) + u * u * u < x) lo = u; else hi = u;
    }
    float u = (lo + hi) / 2.;
    return 3. * u * u - 2. * u * u * u;
}

void main() {
    // Closing at an even pace: run backwards, the curve spends half its time off screen.
    vRadius = (reach + softness) * mix(decelerate(t), t, inside);
    qt_TexCoord0 = qt_MultiTexCoord0;
    gl_Position = qt_Matrix * qt_Vertex;
}

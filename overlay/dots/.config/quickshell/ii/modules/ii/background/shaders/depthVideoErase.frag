#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // How much of the subject is in front: 0..1.
    float strength;
    // The canvas's own opacity and saturation, which its texture comes without.
    float canvasOpacity;
    float saturation;
    float holeOn;
    float outline;
    vec2 texel;
    // Uncovered rectangles in uv (x0, y0, x1, y1).
    vec4 hole0;
    vec4 hole1;
};

// The widgets, the subject (white where it is), and the widgets in front of it.
layout(binding = 1) uniform sampler2D canvas;
layout(binding = 2) uniform sampler2D subject;
layout(binding = 3) uniform sampler2D front;

float inRect(vec2 uv, vec4 r) {
    return step(r.x, uv.x) * step(r.y, uv.y) * (1.0 - step(r.z, uv.x)) * (1.0 - step(r.w, uv.y));
}

float bare(vec2 uv, float x, float y) {
    return 1.0 - step(0.02, texture(canvas, uv + vec2(x, y) * texel).a);
}

// The widgets are cleared where the subject is, so the wallpaper itself, playing in the
// window below, is what shows there: no second picture that could be another shade.
void main() {
    vec2 uv = qt_TexCoord0;
    vec4 color = texture(canvas, uv);
    float grey = dot(color.rgb, vec3(0.2126, 0.7152, 0.0722));
    color.rgb = mix(vec3(grey), color.rgb, saturation);

    // The mask is a compressed video: its black and white are only nearly so.
    float cover = clamp((texture(subject, uv).r - 0.04) / 0.92, 0.0, 1.0) * strength;
    cover *= 1.0 - max(inRect(uv, hole0), inRect(uv, hole1));
    cover *= 1.0 - holeOn * step(0.02, texture(front, uv).a);
    if (outline > 0.0 && cover > 0.0) {
        float edge = max(max(bare(uv, 1.0, 0.0), bare(uv, -1.0, 0.0)), max(bare(uv, 0.0, 1.0), bare(uv, 0.0, -1.0)));
        edge = max(edge, max(max(bare(uv, 0.7, 0.7), bare(uv, -0.7, 0.7)), max(bare(uv, 0.7, -0.7), bare(uv, -0.7, -0.7))));
        cover *= 1.0 - edge * outline;
    }
    fragColor = color * (1.0 - cover) * canvasOpacity * qt_Opacity;
}

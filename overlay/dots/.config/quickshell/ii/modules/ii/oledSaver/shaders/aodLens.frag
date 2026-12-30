#version 440

// The Always On Display's glass ball: the wallpaper through a round lens, blurred, shaded
// and turning, black around it. Lengths are in units of the screen's short side, y down.
// One pass on purpose: the blur, whose width changes every frame of the way in and out,
// is read from the picture's mipmaps instead of being rendered.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;      // of the ball
    float bend;        // the lens's distortion; 0 with a radius over 0.5 is plain glass
    float sigma;       // of the blur, in the picture's pixels
    float shade;       // 0..1
    float shadeAngle;  // radians
    float turn;        // of the picture, radians
    float light;       // 1 is undimmed
    float cover;       // 1 hides what is behind the ball, 0 shows it
    vec2 area;         // this item's size
    vec2 centre;       // of the ball
    vec2 pictureSize;  // pixels
} ubuf;

layout(binding = 1) uniform sampler2D picture;

const float PIVOT = -0.1645;       // the picture turns about a point above its centre
const float EDGE = 0.002;
const float SPLINE_SIGMA = 0.65;   // of one B-spline lookup, in texels of its level

// A cubic B-spline over one mipmap level, in four bilinear reads.
vec3 spline(vec2 uv, float level)
{
    vec2 size = max(floor(ubuf.pictureSize / exp2(level)), vec2(1.0));
    vec2 p = uv * size - 0.5;
    vec2 f = fract(p);
    vec2 base = p - f;
    vec2 g = 1.0 - f;
    vec2 w0 = g * g * g / 6.0;
    vec2 w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
    vec2 w3 = f * f * f / 6.0;
    vec2 w2 = 1.0 - w0 - w1 - w3;
    vec2 a = (base - 0.5 + w1 / (w0 + w1)) / size;
    vec2 b = (base + 1.5 + w3 / (w2 + w3)) / size;
    vec2 wa = w0 + w1;
    vec2 wb = w2 + w3;
    return (textureLod(picture, a, level).rgb * wa.x + textureLod(picture, vec2(b.x, a.y), level).rgb * wb.x) * wa.y
        + (textureLod(picture, vec2(a.x, b.y), level).rgb * wa.x + textureLod(picture, b, level).rgb * wb.x) * wb.y;
}

vec3 blurred(vec2 uv)
{
    float widths = ubuf.sigma / SPLINE_SIGMA;
    if (widths < 1.0) {
        vec3 sharp = textureLod(picture, uv, 0.0).rgb;
        return widths > 0.0 ? mix(sharp, spline(uv, 0.0), widths) : sharp;
    }
    float level = log2(widths);
    float lower = floor(level);
    return mix(spline(uv, lower), spline(uv, lower + 1.0), level - lower);
}

// How dark the shade is, by the distance from the ball's lit corner.
float shadeAt(float r)
{
    return r < 1.5 ? 0.205 * clamp((r - 1.0) / 0.5, 0.0, 1.0)
        : r < 2.05 ? mix(0.205, 0.596, (r - 1.5) / 0.55)
        : mix(0.596, 0.796, clamp((r - 2.05) / 0.3642, 0.0, 1.0));
}

void main()
{
    float unit = min(ubuf.area.x, ubuf.area.y);
    vec2 d = (qt_TexCoord0 * ubuf.area - ubuf.centre) / unit;
    float r = length(d);
    if (r >= ubuf.radius) {
        fragColor = vec4(0.0, 0.0, 0.0, ubuf.qt_Opacity);
        return;
    }

    vec2 q = d * (2.0 - ubuf.bend / ubuf.radius * r * r) / (4.0 * min(ubuf.radius, 0.5));
    float c = cos(ubuf.turn);
    float s = sin(ubuf.turn);
    q.y -= PIVOT;
    q = vec2(c * q.x - s * q.y, s * q.x + c * q.y);
    q.y += PIVOT;
    vec3 colour = blurred(q * unit / ubuf.area + 0.5);

    float luma = dot(colour, vec3(0.2125, 0.7154, 0.0721));
    colour = clamp(mix(vec3(luma), colour, 1.0 + 0.5 * ubuf.shade), 0.0, 1.0);

    c = cos(ubuf.shadeAngle);
    s = sin(ubuf.shadeAngle);
    vec2 lit = vec2(c * d.x - s * d.y, s * d.x + c * d.y) / ubuf.radius;
    colour *= 1.0 - shadeAt(distance(lit, vec2(1.0))) * ubuf.shade;

    float inside = 1.0 - smoothstep(ubuf.radius - EDGE, ubuf.radius, r);
    float seen = ubuf.light * inside;
    fragColor = vec4(colour * ubuf.cover * seen, 1.0 - (1.0 - ubuf.cover) * seen) * ubuf.qt_Opacity;
}

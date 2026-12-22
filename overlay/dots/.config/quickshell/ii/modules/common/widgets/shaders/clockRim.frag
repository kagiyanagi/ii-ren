#version 440

// The clock popup's face: a disc with 90 turning ticks, frosted towards the card's
// top-left corner and clipped to the card's rounding. One pass on purpose: built from
// layers and a masked blur, each step of the rim redrew the card five times over.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float turn;        // of the rim, radians
    float faceRadius;  // pixels, like everything below
    float corner;      // the card's rounding
    vec2 area;         // this item's size
    vec2 centre;       // of the disc
    vec2 frost;        // where the blur is strongest
    vec4 face;
} ubuf;

const float TICK = 0.06981317;     // 4 degrees
const float HALF_WIDTH = 1.25;
const float TICK_ALPHA = 0.45;
const float FROST_REACH = 130.0;
const float FROST_SIGMA = 13.0;
const float SHARP_SIGMA = 0.5;     // about what a pixel's own coverage softens

// A Gaussian-blurred step (Abramowitz and Stegun 7.1.27 for erf).
float blurredStep(float d, float sigma)
{
    float x = d / (sigma * 1.41421356);
    float a = abs(x);
    float t = 1.0 + a * (0.278393 + a * (0.230389 + a * (0.000972 + a * 0.078108)));
    t *= t;
    return 0.5 + 0.5 * sign(x) * (1.0 - 1.0 / (t * t));
}

// The face blurred by sigma, premultiplied.
vec4 faceAt(vec2 p, float sigma)
{
    float r = length(p);
    float disc = blurredStep(ubuf.faceRadius - r, sigma);
    float turns = (atan(p.x, -p.y) - ubuf.turn) / TICK;
    float nearest = (turns - floor(turns + 0.5)) * TICK;
    float ticks = 0.0;
    for (int i = -3; i <= 3; ++i) {
        float angle = nearest + float(i) * TICK;
        float across = r * sin(angle);
        float along = r * cos(angle);
        ticks += (blurredStep(across + HALF_WIDTH, sigma) - blurredStep(across - HALF_WIDTH, sigma))
            * (blurredStep(along - ubuf.faceRadius * 0.78, sigma) - blurredStep(along - ubuf.faceRadius * 0.95, sigma));
    }
    return vec4(ubuf.face.rgb * disc + (vec3(1.0) - ubuf.face.rgb) * ticks * TICK_ALPHA, disc);
}

void main()
{
    vec2 p = qt_TexCoord0 * ubuf.area;
    float frost = clamp(1.0 - distance(p, ubuf.frost) / FROST_REACH, 0.0, 1.0);
    vec4 sharp = faceAt(p - ubuf.centre, SHARP_SIGMA) * (1.0 - frost);
    vec4 blurred = faceAt(p - ubuf.centre, max(FROST_SIGMA * frost, SHARP_SIGMA));

    // Only the card's left corners are within reach.
    vec2 q = vec2(ubuf.corner - p.x, abs(p.y - ubuf.area.y * 0.5) - ubuf.area.y * 0.5 + ubuf.corner);
    float outside = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - ubuf.corner;

    fragColor = (blurred + sharp * (1.0 - blurred.a)) * clamp(0.5 - outside, 0.0, 1.0) * ubuf.qt_Opacity;
}

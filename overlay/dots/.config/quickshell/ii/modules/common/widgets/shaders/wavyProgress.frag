#version 440

// Material's wavy linear progress: two pieces cut out of one endless wave of quadratic arcs,
// and a track that keeps clear of them. AOSP LinearWavyProgressModifiers.kt.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // Where the two pieces begin and end, 0 to 1 along the bar. The first is ahead.
    float firstTail;
    float firstHead;
    float secondTail;
    float secondHead;
    // How far the wave has drifted, in wavelengths.
    float drift;
    float barWidth;
    float barHeight;
    float stroke;
    float amplitude;
    float wavelength;
    float gap;
    vec4 waveColor;
    vec4 trackColor;
};

// From p to the arc between two crossings, no further than from x = a to b.
float arcDistance(vec2 p, float n, float a, float b)
{
    float span = wavelength / 2.0;
    float begin = n * span - drift * wavelength;
    float low = clamp((a - begin) / span, 0.0, 1.0), high = clamp((b - begin) / span, 0.0, 1.0);
    if (begin + low * span > b || begin + high * span < a)
        return 1e6;
    float height = (mod(n, 2.0) < 0.5 ? 4.0 : -4.0) * amplitude;
    float f = clamp((p.x - begin) / span, low, high);
    for (int i = 0; i < 4; i++) {
        vec2 off = vec2(begin + f * span, height * f * (1.0 - f)) - p;
        float slope = height * (1.0 - 2.0 * f);
        float bend = span * span + slope * slope - 2.0 * height * off.y;
        f = clamp(f - (off.x * span + off.y * slope) / max(bend, 1.0), low, high);
    }
    return distance(p, vec2(begin + f * span, height * f * (1.0 - f)));
}

float waveDistance(vec2 p, float a, float b)
{
    float n = floor((p.x + drift * wavelength) / (wavelength / 2.0));
    return min(arcDistance(p, n, a, b), min(arcDistance(p, n - 1.0, a, b), arcDistance(p, n + 1.0, a, b)));
}

float lineDistance(vec2 p, float a, float b)
{
    return length(vec2(max(max(a - p.x, p.x - b), 0.0), p.y));
}

void main()
{
    vec2 p = vec2(qt_TexCoord0.x * barWidth, (qt_TexCoord0.y - 0.5) * barHeight);
    float cap = stroke / 2.0;
    vec2 first = vec2(firstTail, firstHead) * barWidth, second = vec2(secondTail, secondHead) * barWidth;
    // A piece just entering has no room for a full gap yet.
    float space = first.y < cap ? 0.0 : min(first.y - cap, gap) + stroke;

    float wave = 1e6, track = 1e6, next = barWidth - cap;
    vec2 pieces[2] = vec2[2](first, second);
    for (int i = 0; i < 2; i++) {
        vec2 ends = clamp(pieces[i], cap, barWidth - cap);
        bool drawn = pieces[i].y > pieces[i].x;
        // Still outside, both ends sit on one point, and rounding would make it blink.
        if (drawn && ends.y > ends.x)
            wave = min(wave, waveDistance(p, ends.x, ends.y));
        if (next > ends.y + space)
            track = min(track, lineDistance(p, max(cap, ends.y + space), next));
        if (drawn)
            next = max(cap, ends.x - space);
    }
    if (next > cap)
        track = min(track, lineDistance(p, cap, next));

    // Colours come premultiplied.
    float pixel = fwidth(p.x);
    vec4 above = waveColor * clamp((cap - wave) / pixel + 0.5, 0.0, 1.0);
    vec4 below = trackColor * clamp((cap - track) / pixel + 0.5, 0.0, 1.0);
    fragColor = (above + below * (1.0 - above.a)) * qt_Opacity;
}

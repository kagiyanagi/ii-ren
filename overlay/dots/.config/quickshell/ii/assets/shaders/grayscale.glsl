#version 300 es
precision mediump float;

// The screen in grey, as Android's grayscale (ColorDisplayService, Rec. 709 luma).
// Named as hyprshade's so it stands in for it; the Reading mode tile applies it.
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    vec4 pixColor = texture(tex, v_texcoord);
    float luma = dot(pixColor.rgb, vec3(0.2126, 0.7152, 0.0722));
    fragColor = vec4(vec3(luma), pixColor.a);
}

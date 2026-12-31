#version 440
// A video's subject: the picture where its grey matte is white. Both premultiplied.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
};
layout(binding = 1) uniform sampler2D picture;
layout(binding = 2) uniform sampler2D matte;
void main() {
    // Video black is not quite 0, nor white quite 1.
    float alpha = clamp((texture(matte, qt_TexCoord0).r - 0.04) / 0.92, 0.0, 1.0);
    fragColor = texture(picture, qt_TexCoord0) * alpha * qt_Opacity;
}

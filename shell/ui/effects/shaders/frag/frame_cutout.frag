#version 450

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 frameColor;
    vec2 itemSize;
    vec2 holeCenter;
    vec2 holeHalfSize;
    float holeRadius;
} ubuf;

float sdRoundedBox(vec2 p, vec2 b, float r) {
    float cr = clamp(r, 0.0, min(b.x, b.y));
    vec2 q = abs(p) - b + cr;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - cr;
}

void main() {
    vec2 p = qt_TexCoord0 * ubuf.itemSize;
    float d = sdRoundedBox(p - ubuf.holeCenter, max(ubuf.holeHalfSize, vec2(0.0)), ubuf.holeRadius);
    float outside = smoothstep(-0.5, 0.5, d);
    vec4 premul = vec4(ubuf.frameColor.rgb * ubuf.frameColor.a, ubuf.frameColor.a);
    fragColor = premul * (outside * ubuf.qt_Opacity);
}

#version 450

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(binding = 1) uniform sampler2D source;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    // (bottomRight, topRight, bottomLeft, topLeft)
    vec4 radii;
    float invert;
} ubuf;

float sdRoundedBox(vec2 p, vec2 b, vec4 r) {
    r.xy = (p.x > 0.0) ? r.xy : r.zw;
    r.x  = (p.y > 0.0) ? r.x  : r.y;
    r.x  = clamp(r.x, 0.0, min(b.x, b.y));
    vec2 q = abs(p) - b + r.x;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r.x;
}

void main() {
    vec2 halfSize = max(ubuf.itemSize * 0.5, vec2(0.5));
    vec2 p = (qt_TexCoord0 - vec2(0.5)) * ubuf.itemSize;
    float d = sdRoundedBox(p, halfSize, ubuf.radii);
    float inside = 1.0 - smoothstep(-0.5, 0.5, d);
    float mask = mix(inside, 1.0 - inside, step(0.5, ubuf.invert));
    fragColor = texture(source, qt_TexCoord0) * (mask * ubuf.qt_Opacity);
}

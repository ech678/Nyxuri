#version 450

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 shadowColor;
    vec2 quadSize;
    vec2 casterHalfSize;
    vec2 shadowOffset;
    float casterRadius;
    float shadowBlur;
    float shadowSpread;
} ubuf;

float sdRoundedBox(vec2 p, vec2 b, float r) {
    float cr = clamp(r, 0.0, min(b.x, b.y));
    vec2 q = abs(p) - b + cr;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - cr;
}

void main() {
    vec2 p = (qt_TexCoord0 - vec2(0.5)) * ubuf.quadSize;
    vec2 halfSize = max(ubuf.casterHalfSize, vec2(0.0));
    float dCaster = sdRoundedBox(p, halfSize, ubuf.casterRadius);
    float outsideCaster = smoothstep(-0.5, 0.5, dCaster);

    vec2 shadowHalf = max(halfSize + vec2(ubuf.shadowSpread), vec2(0.0));
    float shadowR = max(0.0, ubuf.casterRadius + ubuf.shadowSpread);
    float dShadow = sdRoundedBox(p - ubuf.shadowOffset, shadowHalf, shadowR);
    float b = max(ubuf.shadowBlur, 0.5);
    float u = clamp((b - dShadow) / (b * 1.35), 0.0, 1.0);
    float falloff = u * u * u;

    float a = ubuf.shadowColor.a * falloff * outsideCaster * ubuf.qt_Opacity;
    fragColor = vec4(ubuf.shadowColor.rgb * a, a);
}

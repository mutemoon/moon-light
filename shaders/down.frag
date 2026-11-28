#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
layout(set = 1, binding = 0) uniform sampler2D src;
layout(set = 1, binding = 1) uniform sampler2D src2;
layout(push_constant) uniform PC { float mode; } pc;
layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 o_color;

vec3 tap(vec2 o, vec2 px) {
    vec3 c = texture(src, v_uv + o * px).rgb;
    if (any(isnan(c)) || any(isinf(c))) c = vec3(0.0); // one bad pixel would grow a block per bloom level
    c = clamp(c, vec3(0.0), vec3(24.0));
    if (pc.mode > 0.5) {   // prefilter: soft threshold, luma-weighted against fireflies
        float l = max(c.r, max(c.g, c.b));
        c *= smoothstep(0.85, 1.9, l);
        c /= 1.0 + l * 0.12;
    }
    return c;
}
void main() {
    vec2 px = 1.0 / vec2(textureSize(src, 0));
    vec3 c = tap(vec2(0), px) * 0.25;
    c += (tap(vec2(-1, -1), px) + tap(vec2(1, -1), px) + tap(vec2(-1, 1), px) + tap(vec2(1, 1), px)) * 0.125;
    c += (tap(vec2(-2, 0), px) + tap(vec2(2, 0), px) + tap(vec2(0, -2), px) + tap(vec2(0, 2), px)) * 0.0625;
    o_color = vec4(c, 1.0);
}

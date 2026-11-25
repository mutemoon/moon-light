#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
layout(set = 1, binding = 0) uniform sampler2D src;
layout(set = 1, binding = 1) uniform sampler2D src2;
layout(push_constant) uniform PC { float mode; } pc;
layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 o_color;

void main() {
    vec3 c = texture(src, v_uv).rgb + texture(src2, v_uv).rgb * 0.28;
    vec2 q = v_uv - 0.5;
    float vig = smoothstep(0.45, 0.95, length(q * vec2(1.1, 1.0)) * 1.25);
    c *= 1.0 - 0.38 * vig;
    c = mix(c, vec3(0.55, 0.02, 0.01), vig * frame.screen.w);
    c = tonemap(c);
    float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
    o_color = vec4(mix(vec3(l), c, 1.08), 1.0);
}

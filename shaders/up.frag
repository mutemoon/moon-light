#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
layout(set = 1, binding = 0) uniform sampler2D src;
layout(set = 1, binding = 1) uniform sampler2D src2;
layout(push_constant) uniform PC { float mode; } pc;
layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 o_color;

void main() {
    vec2 px = 1.0 / vec2(textureSize(src, 0));
    vec3 c = vec3(0);
    for (int y = -1; y <= 1; y++)
        for (int x = -1; x <= 1; x++)
            c += texture(src, v_uv + vec2(x, y) * px).rgb * float((2 - abs(x)) * (2 - abs(y)));
    o_color = vec4(c / 16.0 * 0.85, 1.0);
}

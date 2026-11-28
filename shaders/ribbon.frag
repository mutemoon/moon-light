#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "noise.glsl"
layout(location = 0) in vec2 v_uv;   // x age, y across (0 outer edge, 1 inner)
layout(location = 1) in vec4 v_color;
layout(location = 0) out vec4 o_color;

void main() {
    float age = v_uv.x, y = v_uv.y;
    float streak = fbm(vec2(age * 2.5 - frame.sun.w * 1.5, y * 11.0));
    float body = smoothstep(1.0, 0.35, y) * smoothstep(0.0, 0.08, y);
    float tail = pow(clamp(1.0 - age, 0.0, 1.0), 1.1);
    float a = body * tail * (0.35 + 0.9 * streak);
    float hot = smoothstep(0.30, 0.04, abs(y - 0.12)) * pow(clamp(1.0 - age, 0.0, 1.0), 3.0);
    vec3 c = srgb(v_color.rgb) * a * 1.6 + mix(srgb(v_color.rgb), vec3(1.0), 0.45) * hot * 1.6;
    o_color = vec4(c * v_color.a, 0.0);
}

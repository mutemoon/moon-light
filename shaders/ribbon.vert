#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
// One quad of a 3D trail: corners a,b at the newer end, c,d at the older; w = age 0..1.
layout(location = 0) in vec4 in_a;
layout(location = 1) in vec4 in_b;
layout(location = 2) in vec4 in_c;
layout(location = 3) in vec4 in_d;
layout(location = 4) in vec4 in_color;
layout(location = 0) out vec2 v_uv;
layout(location = 1) out vec4 v_color;

void main() {
    vec4 q[4] = vec4[4](in_a, in_b, in_c, in_d);
    vec4 p = q[gl_VertexIndex];
    v_uv = vec2(p.w, float(gl_VertexIndex & 1));
    v_color = in_color;
    gl_Position = frame.view_proj * vec4(p.xyz, 1.0);
}

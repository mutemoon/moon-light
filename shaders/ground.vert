#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
layout(location = 0) out vec3 v_pos;

void main() {
    vec2 c = vec2(gl_VertexIndex & 1, (gl_VertexIndex >> 1) & 1);
    vec2 p = mix(vec2(-60, -60), vec2(200, 140), c);
    v_pos = vec3(p.x, 0.0, -p.y);
    gl_Position = frame.view_proj * vec4(v_pos, 1.0);
}

#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
// One quad of a 3D trail or shell: corners a,b at the newer end (u in w), c,d at the older; b,d sit at v1, a,c at v0.
layout(location = 0) in vec4 in_a;
layout(location = 1) in vec4 in_b;
layout(location = 2) in vec4 in_c;
layout(location = 3) in vec4 in_d;
layout(location = 4) in vec4 in_color;
layout(location = 5) in vec4 in_fx;
layout(location = 6) in vec4 in_sh;
layout(location = 7) in vec4 in_ctr;
layout(location = 8) in vec4 in_m;
layout(location = 0) out vec2 v_uv;
layout(location = 1) out vec4 v_color;
layout(location = 2) out vec4 v_fx;
layout(location = 3) out vec4 v_sh;
layout(location = 4) out float v_rim;
layout(location = 5) flat out vec4 v_m;
layout(location = 6) flat out float v_ink;

void main() {
    vec4 q[4] = vec4[4](in_a, in_b, in_c, in_d);
    vec4 p = q[gl_VertexIndex];
    float side = float(gl_VertexIndex & 1);
    v_uv = vec2(p.w, in_fx.x < 0.0 ? side : mix(in_sh.z, in_sh.w, side));
    v_color = in_color;
    v_fx = in_fx;
    v_sh = in_sh;
    v_m = in_m;
    v_ink = in_ctr.w < -5.0 ? 2.0 : (in_ctr.w < 0.0 ? 1.0 : 0.0);
    // Grazing angle against the shell's centre: the silhouette of a dome glows, its face stays clear.
    vec3 n = normalize(p.xyz - in_ctr.xyz + vec3(0.0, 1e-4, 0.0));
    vec3 e = normalize(frame.eye.xyz - p.xyz);
    float raw_rim = in_ctr.w < -5.0 ? (-in_ctr.w - 10.0) : abs(in_ctr.w);
    v_rim = raw_rim * pow(1.0 - abs(dot(n, e)), 2.5);
    gl_Position = frame.view_proj * vec4(p.xyz, 1.0);
}

#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
layout(location = 0) in vec4 in_pos;    // xyz, size
layout(location = 1) in vec4 in_color;  // hdr rgb, alpha
layout(location = 2) in vec4 in_axis;   // xyz stretch vector (0 = camera facing), w rotation
layout(location = 3) in vec4 in_param;  // kind, seed, age 0..1, additive
layout(location = 4) in vec4 in_tex;    // texture layer (-1 none), grid, flow, erosion: shaders/vfxtex.glsl
layout(location = 5) in vec4 in_tex2;   // mask layer (-1 none), uv scroll, tiling: vfxMask
layout(location = 0) out vec2 v_uv;
layout(location = 1) out vec4 v_color;
layout(location = 2) flat out vec4 v_param;
layout(location = 3) flat out vec4 v_tex;
layout(location = 4) flat out vec4 v_tex2;

void main() {
    vec2 c = vec2(gl_VertexIndex & 1, (gl_VertexIndex >> 1) & 1) * 2.0 - 1.0;
    vec3 f = normalize(in_pos.xyz - frame.eye.xyz);
    vec3 right = normalize(cross(f, vec3(0, 1, 0)));
    vec3 up = cross(right, f);
    float len = length(in_axis.xyz);
    vec3 p;
    if (len > 1e-4) {
        vec3 ax = in_axis.xyz / len;
        vec3 side = normalize(cross(ax, f));
        p = in_pos.xyz + ax * c.x * (len + in_pos.w) + side * c.y * in_pos.w;
    } else {
        float s = sin(in_axis.w), k = cos(in_axis.w);
        vec2 q = vec2(c.x * k - c.y * s, c.x * s + c.y * k) * in_pos.w;
        p = in_pos.xyz + right * q.x + up * q.y;
    }
    v_uv = c;
    v_color = in_color;
    v_param = in_param;
    v_tex = in_tex;
    v_tex2 = in_tex2;
    gl_Position = frame.view_proj * vec4(p, 1.0);
}

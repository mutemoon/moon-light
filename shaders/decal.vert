#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "terrain.glsl"
layout(location = 0) in vec4 in_rect;   // center xy (sim), half extents xy
layout(location = 1) in vec4 in_color;
layout(location = 2) in vec4 in_shape;  // kind, rotation, param, height
layout(location = 3) in vec4 in_extra;  // height, additive, progress, seed
layout(location = 4) in vec4 in_tex2;   // mask: vfxMask
layout(location = 4) flat out vec4 v_extra;
layout(location = 0) out vec2 v_uv;
layout(location = 1) out vec4 v_color;
layout(location = 2) flat out vec4 v_shape;
layout(location = 3) flat out vec2 v_half;
layout(location = 5) flat out vec4 v_tex2;

void main() {
    // A 12x12 sheet draped over the floor (or the water).
    uint quad = gl_VertexIndex / 6u, k6 = gl_VertexIndex % 6u;
    vec2 c = (vec2(quad % 12u, quad / 12u) + vec2[6](vec2(0, 0), vec2(1, 0), vec2(1, 1), vec2(0, 0), vec2(1, 1), vec2(0, 1))[k6]) / 6.0 - 1.0;
    float s = sin(in_shape.y), k = cos(in_shape.y);
    vec2 o = c * in_rect.zw;
    vec2 p = in_rect.xy + vec2(o.x * k - o.y * s, o.x * s + o.y * k);
    v_uv = c;
    v_color = in_color;
    v_shape = in_shape;
    v_extra = in_extra;
    v_tex2 = in_tex2;
    v_half = in_rect.zw;
    gl_Position = frame.view_proj * vec4(p.x, max(floor_h(p), WATER_Y) + in_extra.x, -p.y, 1.0);
}

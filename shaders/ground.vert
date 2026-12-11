#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "terrain.glsl"
#define LUNAR_VERT
#include "lunar_surface.glsl"
layout(location = 0) out vec3 v_pos;
layout(location = 1) out vec3 v_normal;
layout(location = 2) flat out uint v_water;
const uint ROW = 22u, CELLS = 28u;

void main() {
    uint tile = gl_VertexIndex / 4704u;
    uint vid = gl_VertexIndex % 4704u;
    v_water = tile >= ROW * ROW ? 1u : 0u;
    tile -= v_water * ROW * ROW;
    uint n = v_water == 1u ? 1u : CELLS;
    uint quad = vid / 6u, k = vid % 6u;
    vec2 c = vec2(quad % n, quad / n) + vec2[6](vec2(0, 0), vec2(1, 0), vec2(1, 1), vec2(0, 0), vec2(1, 1), vec2(0, 1))[k];
    vec2 p = (vec2(tile % ROW, tile / ROW) + c / float(n)) * 14.0 - 84.0;
    float h = v_water == 1u ? WATER_Y : lunarHeight(p);
    v_normal = vec3(0, 1, 0);
    if (v_water == 0u) {
        float e = 0.5;
        v_normal = normalize(vec3(
            lunarHeight(p - vec2(e, 0)) - lunarHeight(p + vec2(e, 0)),
            2.0 * e,
            lunarHeight(p + vec2(0, e)) - lunarHeight(p - vec2(0, e))
        ));
    }
    v_pos = vec3(p.x, h, -p.y);
    gl_Position = frame.view_proj * vec4(v_pos, 1.0);
}

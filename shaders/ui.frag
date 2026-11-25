#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "style.glsl"
#include "terrain.glsl"
#include "icons.glsl"
layout(location = 0) in vec2 v_local;
layout(location = 1) in vec2 v_uv;
layout(location = 2) flat in vec4 v_color;
layout(location = 3) flat in vec4 v_border;
layout(location = 4) flat in vec4 v_param;
layout(location = 5) flat in vec2 v_size;
// modes: 0 box, 1 glyph, 2 cooldown sweep, 3 icon (uv.x id, color rgb hue, a = lit), 4 lacquer panel
layout(location = 0) out vec4 o_color;

// Distance from p to segment a-b (px).
float seamDist(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a, ba = b - a;
    return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

void main() {
    int mode = int(v_param.x + 0.5);
    if (mode == 1) {                       // glyph
        o_color = vec4(srgb(v_color.rgb), v_color.a * texture(font_tex, v_uv).r);
        return;
    }
    vec2 q = abs(v_local - v_size * 0.5) - v_size * 0.5 + v_param.y;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - v_param.y;
    float cover = clamp(0.5 - d, 0.0, 1.0);
    if (mode == 2) {                       // radial cooldown sweep, value = fraction left
        vec2 k = v_local - v_size * 0.5;
        float ang = atan(k.x, -k.y) / 6.2831853;
        if (ang < 0.0) ang += 1.0;
        if (ang < 1.0 - v_param.w) discard;
    }
    vec4 col = v_color;
    if (v_param.z > 0.0) {
        float b = clamp(d + v_param.z + 0.5, 0.0, 1.0);
        col = mix(col, v_border, b);
    }
    if (mode == 3) {
        vec2 q = v_local / v_size;
        vec2 ic = icon(int(v_uv.x + 0.5), (q * 2.0 - 1.0) * vec2(1.22, -1.22));
        float lit = v_color.a;
        vec3 hue = srgb(v_color.rgb);
        float glow = exp(-dot(q - vec2(0.5, 0.42), q - vec2(0.5, 0.42)) * 7.0);
        vec3 c = mix(srgb(ST_night) * 0.8, srgb(ST_lacquer) * 0.5, q.y) + hue * glow * 0.42 * lit;
        c = mix(c, srgb(ST_porcelain) * mix(0.30, 1.0, lit), ic.x);
        c = mix(c, hue * mix(0.35, 1.25, lit), ic.y);
        float b = clamp(d + v_param.z + 0.5, 0.0, 1.0);
        o_color = vec4(mix(c, srgb(v_border.rgb), b * v_border.a), cover);
        return;
    }
    if (mode == 5) { // minimap: the same fields as the ground; border.x flips it for the far side
        vec2 q = v_local / v_size;
        q.y = 1.0 - q.y;
        if (v_border.x > 0.5) q = 1.0 - q;
        vec2 p = q * MAP;
        vec4 m = land(p);
        vec2 wb = wet_brush(p);
        vec3 c = mix(srgb(ST_moss_hi), srgb(ST_ash_hi), m.z) * 0.9;
        c = mix(c, srgb(ST_water_hi) * 1.5, smoothstep(0.3, -0.3, wb.x));
        c = mix(c, srgb(ST_leaf_hi) * 1.2, smoothstep(0.3, 0.6, wb.y));
        c = mix(c, srgb(ST_path_hi) * 1.5, smoothstep(0.4, 0.6, max(m.x, m.y)));
        c = mix(c, srgb(ST_ink), smoothstep(0.4, -0.4, m.w));
        c = mix(c, srgb(ST_slate) * 0.8, smoothstep(0.8, 0.0, abs(m.w + 0.3)) * 0.6);
        o_color = vec4(c, cover);
        return;
    }
    if (mode == 4) {
        // Lacquer tray: corners cut diagonally (not rounded cards), so the outline reads as a made object.
        float cut = min(v_size.x, v_size.y) * 0.14;
        vec2 hc = v_local - v_size * 0.5;
        float dc = (abs(hc.x) + abs(hc.y) - (v_size.x + v_size.y) * 0.5 + cut) * 0.70710678;
        float dt = max(d, dc);                 // distance to the cut outline
        float cov = clamp(0.5 - dt, 0.0, 1.0);
        float q = v_local.y / v_size.y;
        vec3 c = srgb(v_color.rgb) * mix(1.25, 0.7, q);
        // Inner bevel: a faint light line just inside the top edge.
        c += srgb(v_border.rgb) * smoothstep(1.0, 0.0, abs(dt + 2.0)) * (1.0 - q) * 0.10;
        float line = smoothstep(1.0, 0.0, abs(dt + 0.8)) * 0.9 + smoothstep(1.0, 0.0, abs(dt + v_param.z)) * 0.22;
        c = mix(c, srgb(v_border.rgb), line * mix(1.0, 0.55, q));
        float a = max(v_color.a, line * v_border.a);
        if (v_param.w > 0.0) {                 // kintsugi seam: one broken gold crack through the top-left corner
            float sd = min(seamDist(v_local, vec2(0.0, v_size.y * 0.34), vec2(v_size.x * 0.07, v_size.y * 0.16)),
                           seamDist(v_local, vec2(v_size.x * 0.07, v_size.y * 0.16), vec2(v_size.x * 0.17, 0.0)));
            float seam = (1.0 - smoothstep(0.4, 1.3, sd)) * v_param.w;
            c = mix(c, srgb(v_border.rgb) * 1.15, seam);
            a = max(a, seam);
        }
        o_color = vec4(c, a * cov);
        return;
    }
    o_color = vec4(srgb(col.rgb), col.a * cover);
}

#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "style.glsl"
#include "style_ui.glsl"
#include "noise.glsl"
#include "terrain.glsl"
#include "icons.glsl"
#include "vfxtex.glsl"
layout(location = 0) in vec2 v_local;
layout(location = 1) in vec2 v_uv;
layout(location = 2) flat in vec4 v_color;
layout(location = 3) flat in vec4 v_border;
layout(location = 4) flat in vec4 v_param;
layout(location = 5) flat in vec2 v_size;
layout(location = 0) out vec4 o_color;
#include "meter.glsl"
#include "ui_client.glsl"

float sdPolyN(vec2 a, vec2 P[7], int n) {
    float dd = dot(a - P[0], a - P[0]);
    float sg = 1.0;
    for (int i = 0, j = n - 1; i < n; j = i, i++) {
        vec2 ej = P[j] - P[i], w = a - P[i];
        vec2 bq = w - ej * clamp(dot(w, ej) / dot(ej, ej), 0.0, 1.0);
        dd = min(dd, dot(bq, bq));
        bvec3 cnd = bvec3(a.y >= P[i].y, a.y < P[j].y, ej.x * w.y > ej.y * w.x);
        if (all(cnd) || all(not(cnd))) sg = -sg;
    }
    return sg * sqrt(dd);
}

float halfPlane(vec2 q, vec2 X, vec2 Y, vec2 G) {
    vec2 e = Y - X;
    vec2 n = normalize(vec2(e.y, -e.x));
    if (dot(n, G - X) > 0.0) n = -n;
    return dot(q - X, n);
}

void main() {
    int mode = int(v_param.x + 0.5);
    if (mode == 1) {
        o_color = vec4(srgb(v_color.rgb), v_color.a * texture(font_tex, v_uv).r);
        return;
    }
    if (mode == 12) {
        int view = int(v_border.y + 0.5);
        vec4 tx = texture(vfx_tex, vec3(v_uv, v_border.x));
        vec3 c;
        float a = 1.0;
        if (view == 0) c = vfxTint(v_color.rgb, tx.g) * tx.r * (0.8 + 0.4 * tx.a);
        else if (view == 5) {
            vec4 s = vfxSample(vec4(v_border.x, 1.0, 0.6, -0.3), v_uv, 0.37, v_border.z, frame.sun.w);
            c = vfxTint(v_color.rgb, s.g) * s.r;
        } else c = vec3(tx[view - 1]);
        o_color = vec4(srgb(1.0 - exp(-c * 1.5)) * a, a);
        return;
    }
    if (mode == 13) { obsidianSlate(); return; }
    if (mode == 14) { gradientScrim(); return; }
    if (mode == 15) { tacticalCta(); return; }
    vec2 q = abs(v_local - v_size * 0.5) - v_size * 0.5 + v_param.y;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - v_param.y;
    float cover = clamp(0.5 - d, 0.0, 1.0);
    if (mode == 2) {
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
        vec3 c = mix(srgb(ST_ui_panel) * 1.1, srgb(ST_ui_slot), q.y) + hue * glow * 0.16 * lit;
        c = mix(c, srgb(ST_ui_text) * mix(0.30, 1.0, lit), ic.x);
        c = mix(c, hue * mix(0.35, 1.25, lit), ic.y);
        float b = clamp(d + v_param.z + 0.5, 0.0, 1.0);
        o_color = vec4(mix(c, srgb(v_border.rgb), b * v_border.a), cover);
        return;
    }
    if (mode == 5) {
        vec2 q = v_local / v_size;
        q.y = 1.0 - q.y;
        if (v_border.x > 0.5) q = 1.0 - q;
        vec2 p = q * MAP;
        vec4 m = land(p);
        vec2 wb = wet_brush(p);
        vec3 c = mix(srgb(ST_moss_hi) * 0.72, srgb(ST_ash_hi) * 0.85, m.z);
        c = mix(c, srgb(ST_water_hi) * 1.45, smoothstep(0.3, -0.3, wb.x));
        c = mix(c, srgb(ST_leaf_hi) * 0.92, smoothstep(0.3, 0.6, wb.y));
        c = mix(c, srgb(ST_path_hi) * 1.18, smoothstep(0.4, 0.6, max(m.x, m.y)));
        c = mix(c, srgb(ST_ui_panel) * 0.65, smoothstep(0.4, -0.4, m.w));
        c = mix(c, srgb(ST_ui_obs_rim_hi) * 0.85, smoothstep(0.8, 0.0, abs(m.w + 0.3)) * 0.45);
        vec2 fw = p + (vec2(vnoise(p * 0.8), vnoise(p * 0.8 + 13.0)) - 0.5) * 1.6;
        float fv = texture(fog_tex, clamp(fw / MAP, 0.0, 1.0)).r;
        c = mix(c, srgb(ST_veil) * (0.78 + 0.22 * vnoise(p * 3.0)), fogDark(fv));
        o_color = vec4(c, cover);
        return;
    }
    if (mode == 8 || mode == 10 || mode == 11) {
        meterFace(mode);
        return;
    }
    if (mode == 6) {
        float y = v_local.y / v_size.y;
        vec3 c = srgb(v_color.rgb) * mix(1.25, 0.62, y);
        c = mix(c, srgb(v_border.rgb), smoothstep(1.6, 0.4, v_local.y) * 0.8);
        o_color = vec4(c, v_color.a * cover);
        return;
    }
    if (mode == 4) {
        float k = v_param.z, lit = v_param.w;
        vec2 hc = v_local - v_size * 0.5, p = v_local / k;
        float cut = v_param.y > 0.5 ? 4.0 : (hc.y < 0.0 ? (hc.x < 0.0 ? 14.0 : 4.0) : (hc.x < 0.0 ? 4.0 : 10.0));
        cut *= k * clamp(min(v_size.x, v_size.y) / (k * 110.0), 0.35, 1.0);
        float dc = (abs(hc.x) + abs(hc.y) - (v_size.x + v_size.y) * 0.5 + cut) * 0.70710678;
        vec2 e = abs(hc) - v_size * 0.5;
        float dt = max(max(e.x, e.y), dc);
        float cov = clamp(0.5 - dt, 0.0, 1.0);
        float q = v_local.y / v_size.y, depth = -dt / k;
        float flute = sin(p.x * 1.15) * 0.022;
        vec3 c = mix(srgb(ST_ui_obs_top), srgb(ST_ui_panel), q * 0.82) * (1.0 + flute);
        float top_hl = smoothstep(2.4, 0.6, p.y) * smoothstep(1.2, 3.0, depth) * 0.22;
        c += srgb(ST_ui_obs_rim_hi) * top_hl;
        vec3 rim_c = mix(srgb(ST_ui_bark), srgb(ST_ui_bark_hi), (1.0 - q) * 0.65 + lit * 0.35);
        rim_c = mix(rim_c, srgb(ST_ui_sprout), lit * smoothstep(1.3, 0.4, abs(depth - 1.5)) * 0.85);
        float rim = smoothstep(2.2, 1.3, depth);
        c = mix(c, rim_c, rim);
        c = mix(c, srgb(ST_ui_slot) * 0.65, smoothstep(0.8, 0.2, depth) * 0.75);
        o_color = vec4(c, max(v_color.a, rim) * cov);
        return;
    }
    if (mode == 7) {
        float k = v_param.z;
        vec2 p = v_local / k;
        float w = v_size.x / k, t = p.x / max(w, 1.0), soft = 0.8 / k;
        float bar_x = smoothstep(0.04, 0.14, t) * smoothstep(0.96, 0.52, t);
        float bar = smoothstep(soft, -soft, abs(p.y - 30.5) - 0.75) * bar_x;
        float halo = exp(-abs(p.y - 30.5) * 0.42) * bar_x * 0.32;
        float tick1 = smoothstep(soft, -soft, max(abs(p.x - 18.0) - 0.8, abs(p.y - 27.5) - 3.0));
        float tick2 = smoothstep(soft, -soft, max(abs(p.x - 25.0) - 0.7, abs(p.y - 28.5) - 2.0));
        float tick3 = smoothstep(soft, -soft, max(abs(p.x - 31.0) - 0.6, abs(p.y - 29.2) - 1.3));
        float ticks = max(tick1, max(tick2, tick3));
        vec3 c = mix(srgb(ST_ui_obs_rim_hi), srgb(ST_ui_sprout), max(bar, ticks * 0.7));
        float a = clamp(max(max(bar, ticks * 0.85), halo), 0.0, 1.0);
        o_color = vec4(c, a);
        return;
    }
    if (mode == 9) {
        int kind = int(v_uv.x + 0.5);
        float unit = v_size.x / 32.0;
        vec2 p = v_local / unit;
        float value = v_param.w;
        if (kind == 6) {
            float r = mix(3.0, 15.0, pow(value, 0.6));
            float ring = abs(length(p - vec2(16.0)) - r) - mix(1.8, 0.4, value);
            o_color = vec4(srgb(ST_ui_sprout), clamp(0.5 - ring * unit, 0.0, 1.0) * (1.0 - value));
            return;
        }
        float d;
        vec3 fill;
        if (kind == 4) {
            float spin = frame.sun.w * 0.9;
            vec2 c = p - vec2(16.0);
            c = vec2(c.x * cos(spin) - c.y * sin(spin), c.x * sin(spin) + c.y * cos(spin));
            float ring = abs(length(c) - 7.5) - 0.9;
            vec2 bh = abs(vec2(abs(c.x) - 12.3, c.y)) - vec2(2.2, 0.9);
            vec2 bv = abs(vec2(c.x, abs(c.y) - 12.3)) - vec2(0.9, 2.2);
            d = min(min(ring, length(max(bh, 0.0)) + min(max(bh.x, bh.y), 0.0)), min(length(max(bv, 0.0)) + min(max(bv.x, bv.y), 0.0), length(c) - 1.4));
            fill = srgb(ST_ui_bad);
        } else if (kind == 5) {
            float s = sin(v_uv.y), co = cos(v_uv.y);
            float push = 0.6 + 0.6 * sin(frame.sun.w * 5.0);
            vec2 c = p - vec2(16.0) - vec2(s, -co) * push;
            vec2 q = vec2(c.x * co + c.y * s, -c.x * s + c.y * co);
            vec2 A = vec2(0.0, -6.5), B = vec2(5.5, 4.5), C = vec2(-5.5, 4.5), G = (A + B + C) / 3.0;
            d = max(max(halfPlane(q, A, B, G), halfPlane(q, B, C, G)), halfPlane(q, C, A, G));
            fill = srgb(ST_ui_text);
        } else {
            vec2 a = p / value;
            vec2 P[7] = vec2[7](vec2(0.0, 0.0), vec2(0.0, 16.5), vec2(4.0, 12.8), vec2(6.9, 19.2), vec2(9.6, 18.0), vec2(6.8, 11.8), vec2(12.0, 11.8));
            float sd = sdPolyN(a, P, 7);
            d = sd * value;
            float bevel = clamp(0.85 - a.y * 0.032 + (a.x - a.y * 0.4) * 0.04, 0.0, 1.0);
            vec3 alloy = mix(srgb(ST_ui_obs_top), srgb(ST_ui_text), bevel * 0.72);
            vec3 tint = kind == 1 ? srgb(ST_ui_sprout) : kind == 2 ? srgb(ST_ui_bad) : kind == 3 ? srgb(ST_ui_good) : alloy;
            fill = mix(alloy, tint, kind == 0 ? 0.0 : 0.65);
            float node = length(a - vec2(4.2, 8.8)) - 1.25;
            fill = mix(fill, srgb(ST_ui_sprout) * 1.15, clamp(0.5 - node * 2.5, 0.0, 1.0));
        }
        if (kind == 4) {
            float cover = clamp(0.5 - (d - 1.0) * unit, 0.0, 1.0);
            o_color = vec4(mix(srgb(ST_ui_slot), fill, clamp(0.5 - d * unit, 0.0, 1.0)), cover);
            return;
        }
        float cover = clamp(0.5 - d * unit, 0.0, 1.0);
        float body = clamp(0.5 - (d + 1.1 * value) * unit, 0.0, 1.0);
        vec3 bodyc = mix(srgb(ST_ui_slot), fill, body);
        float rate = kind == 2 ? 6.0 : 2.2;
        vec3 glow_col = kind == 2 ? srgb(ST_ui_bad) : kind == 3 ? srgb(ST_ui_good) : srgb(ST_ui_sprout);
        float breath = 0.55 + 0.45 * sin(frame.sun.w * rate);
        float halo = exp(-max(d, 0.0) * unit * 0.9) * breath * 0.5;
        float a_out = max(cover, halo);
        o_color = vec4(mix(glow_col, bodyc, cover / max(a_out, 1e-4)), a_out);
        return;
    }
    o_color = vec4(srgb(col.rgb), col.a * cover);
}

#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "noise.glsl"
#include "lit.glsl"
#include "style_ui.glsl"
#include "terrain.glsl"
#include "paint.glsl"
#include "arch_trim.glsl"
layout(location = 0) in vec3 v_pos;
layout(location = 1) in vec3 v_normal;
layout(location = 2) in vec4 v_color;
layout(location = 3) in vec4 v_mat;
layout(location = 4) in vec3 v_bind;
layout(location = 5) flat in uint v_fam;
layout(location = 6) flat in vec4 v_inst;
layout(location = 7) flat in vec4 v_hue;
layout(location = 8) flat in float v_freq;
layout(location = 9) flat in vec4 v_hit;
layout(location = 10) flat in float v_fade;
layout(location = 11) in vec2 v_uv;
layout(location = 12) in vec4 v_tan;
layout(location = 0) out vec4 o_color;

float n3(vec3 p, vec3 w) { return fbm(p.yz) * w.x + fbm(p.zx + 3.1) * w.y + fbm(p.xy + 7.7) * w.z; }
float n1(vec3 p, vec3 w) { return w.y > 0.55 ? fbm(p.xz) : fbm(vec2(w.x > w.z ? p.z : p.x, p.y) + 3.1); }

float height(vec3 p, vec3 w) {
    if (v_fam == FAM_stone) return n3(p * 7.0, w) * 0.95 + n3(p * 26.0, w) * 0.35;
    if (v_fam == FAM_gold) return n3(p * 24.0, w) * 0.14;
    if (v_fam == FAM_silk) return n3(p * 12.0, w) * 0.24;
    if (v_fam == FAM_clay) return n3(p * 8.0, w) * 0.55 + n3(p * 28.0, w) * 0.28;
    if (v_fam == FAM_linen) return n3(p * 14.0, w) * 0.32;
    return 0.0;
}

vec3 hash3(vec3 p) { return h33(p); }
float seams(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    float a = 9.0, b = 9.0;
    for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        vec3 g = vec3(x, y, z);
        float d = length(g + hash3(i + g) - f);
        if (d < a) { b = a; a = d; } else b = min(b, d);
    }
    return b - a;
}

float breath(float ph) {
    float b = 0.5 + 0.5 * sin(frame.sun.w * 1.35 + ph);
    return b * b * (3.0 - 2.0 * b);
}

void thin() {
    if (v_fade < 0.01) { gl_SampleMask[0] = -1; return; }
    ivec2 q = ivec2(gl_FragCoord.xy) & 1;
    int b = (q.x ^ q.y) * 2 + q.y;
    int n = (int(round((1.0 - v_fade) * 16.0)) + 3 - b) / 4;
    if (n <= 0) discard;
    int m = (1 << n) - 1;
    gl_SampleMask[0] = ((m << b) | (m >> (4 - b))) & 15;
}

void main() {
    thin();
    vec3 gn = normalize(v_normal);
    vec3 w = abs(gn) / dot(abs(gn), vec3(1));
    float texel = length(fwidth(v_bind));
    float fade = v_fam == FAM_rock ? smoothstep(0.14, 0.02, texel) : smoothstep(0.018, 0.003, texel);
    bool has_trim = abs(v_tan.w) > 0.5;
    if (v_fam == FAM_leaf || v_fam >= FAM_anime_skin || has_trim) fade = 0.0;
    vec3 n = gn;
    float var = -1.0;
    if (fade > 0.01) {
        float h = v_fam == FAM_rock ? n1(v_bind * 2.8, w) * 0.65 + n1(v_bind * 11.0, w) * 0.28 : height(v_bind, w);
        if (v_fam == FAM_rock) var = h / 0.93;
        vec3 dpx = dFdx(v_pos), dpy = dFdy(v_pos);
        vec3 r1 = cross(dpy, gn), r2 = cross(gn, dpx);
        float det = dot(dpx, r1);
        float world = length(dpx) / max(length(dFdx(v_bind)), 1e-6);
        vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2) * 0.013 * world;
        n = safe_normalize(abs(det) * gn - grad * fade, gn);
    }
    float metal = v_mat.x, rough = clamp(v_mat.y, 0.04, 1.0), ao = v_mat.z;
    float edge = (v_mat.w - 0.5) * 2.0;
    vec3 base = srgb(v_color.rgb);
    float tone_lit = 1.0;

    float cav = smoothstep(-0.03, -0.45, edge);
    float lift = smoothstep(0.08, 0.45, edge);
    if (v_fam < FAM_anime_skin && !has_trim) {
        if (var < 0.0) var = v_fam == FAM_rock ? n1(v_bind * 2.6, w) : v_fam == FAM_leaf ? 0.5 : n3(v_bind * 5.0, w);
        float tone = v_fam == FAM_porcelain || v_fam == FAM_lacquer || v_fam == FAM_leaf ? 0.08 : 0.18;
        base *= 1.0 - tone * 0.5 + tone * var;
        if (v_fam != FAM_rock && v_fam != FAM_leaf) {
            base = mix(base * (1.0 - 0.34 * cav), base * 1.18 + srgb(ST_mist) * 0.02, lift * 0.36);
        }
    }
    vec3 wall_emit = vec3(0.0);
    applyArchTrim(v_pos, v_uv, v_tan, gn, n, base, metal, rough, ao, wall_emit);
    if (v_fam == FAM_porcelain) {
        vec3 Vw = normalize(frame.eye.xyz - v_pos);
        float nv0 = clamp(dot(gn, Vw), 0.0, 1.0);
        if (v_mat.x > 0.20 && v_bind.y > 2.8) {
            vec3 rl = normalize(vec3((-Vw.x + Vw.z) * 0.70711, -Vw.y, (-Vw.x - Vw.z) * 0.70711));
            vec3 inv_r = 1.0 / (rl + vec3(abs(rl.x) < 1e-4 ? 1e-4 : 0.0, abs(rl.y) < 1e-4 ? 1e-4 : 0.0, abs(rl.z) < 1e-4 ? 1e-4 : 0.0));
            vec3 tb = max((vec3(-0.465, 3.33, -0.465) - v_bind) * inv_r, (vec3(0.465, 4.13, 0.465) - v_bind) * inv_r);
            vec3 ph = v_bind + rl * max(min(tb.x, min(tb.y, tb.z)), 0.015);
            float on_floor = smoothstep(3.385, 3.335, ph.y), far_sun = smoothstep(-0.3, 0.45, ph.x - ph.z);
            float in_post = smoothstep(0.034, 0.012, max(abs(abs(ph.x) - 0.455), abs(abs(ph.z) - 0.455)));
            float in_bar = smoothstep(0.026, 0.008, min(abs(ph.y - 3.74), min(abs(ph.y - 3.35), abs(ph.y - 4.11))));
            float mull = clamp(max(max(in_post, in_bar), smoothstep(0.022, 0.008, min(abs(ph.x), abs(ph.z))) * max(on_floor, step(4.02, ph.y))), 0.0, 1.0);
            vec3 interior = mix(mix(srgb(ST_water_lo) * 0.72, srgb(ST_slate) * 0.28, smoothstep(3.33, 4.13, ph.y) * (0.50 + 0.50 * far_sun)), srgb(ST_soot) * 0.78, on_floor);
            interior = mix(interior, mix(srgb(ST_ink) * 0.55, srgb(ST_mist) * 0.22, smoothstep(3.33, 4.10, ph.y)), mull * 0.92);
            float fr = 0.05 + 0.58 * pow(1.0 - nv0, 3.6);
            float pane_bevel = smoothstep(0.032, 0.004, min(min(0.465 - abs(v_bind.x), 0.465 - abs(v_bind.z)), min(abs(v_bind.y - 3.74), min(v_bind.y - 3.33, 4.13 - v_bind.y))));
            float d_cf = min(length(ph.xz - vec2(-0.465, 0.465)), length(ph.xz - vec2(0.465, -0.465)));
            float collar_b = on_floor * (exp(-d_cf * 4.5) * 0.42 + smoothstep(0.34, 0.46, max(abs(ph.x), abs(ph.z))) * 0.11);
            wall_emit += interior * (1.0 - fr * 0.55) + srgb(ST_mist) * (pane_bevel * 0.16 + smoothstep(0.55, 0.95, 1.0 - nv0) * 0.10) + towerCrownCol(v_hue.rgb) * collar_b * clamp(1.0 + v_inst.w, 0.45, 2.0);
            base = srgb(ST_ink) * 0.85; metal = 0.04; rough = 0.032; tone_lit = 0.12;
        } else {
            float facet_glint = smoothstep(0.52, 0.82, n3(v_bind * 2.8, w));
            vec3 glass_core = mix(srgb(ST_water_lo) * 0.92, base * 0.45, 0.26 + 0.18 * facet_glint);
            base = mix(glass_core, srgb(ST_mist) * 0.94, pow(1.0 - nv0, 2.7) * 0.84);
            metal = 0.20; rough = 0.04;
        }
    }
    if (v_fam == FAM_wood) {
        float side = 1.0 - smoothstep(0.25, 0.65, abs(gn.y));
        float fu = abs(v_bind.x) > abs(v_bind.z) ? v_bind.z : v_bind.x;
        if (v_mat.x < 0.41) {
            float fin = 0.75;
            if (!has_trim) {
                float u = fract(fu / 0.074), f_vis = side * smoothstep(0.75, 0.12, fwidth(fu) / 0.074);
                fin = smoothstep(0.08, 0.24, u) * smoothstep(0.92, 0.76, u);
                float sl = smoothstep(0.05, 0.16, u) * smoothstep(0.27, 0.16, u) - smoothstep(0.73, 0.84, u) * smoothstep(0.95, 0.84, u);
                vec3 tang = safe_normalize(cross(vec3(0, 1, 0), gn), vec3(1, 0, 0));
                n = safe_normalize(n - tang * (sl * ((abs(v_bind.x) > abs(v_bind.z)) ? -sign(v_bind.x) : sign(v_bind.z)) * 0.78 * f_vis), gn);
                base *= mix(1.0, (0.24 + 1.08 * fin) * (0.91 + 0.18 * vnoise(vec2(floor(fu / 0.074) * 3.7, v_bind.y * 0.55))), f_vis);
                rough = mix(rough, mix(0.64, 0.24, fin), f_vis); ao *= mix(1.0, 0.30 + 0.70 * fin, f_vis);
            }
            float d_c = min(length(v_bind.xz - vec2(-0.48, 0.48)), length(v_bind.xz - vec2(0.48, -0.48)));
            float y_v = smoothstep(0.43, 0.46, v_bind.y) * smoothstep(3.31, 3.275, v_bind.y);
            float core_l = max(smoothstep(0.036, 0.011, d_c) * y_v, smoothstep(0.029, 0.008, abs(v_bind.y - 3.280)) * smoothstep(0.30, 0.45, max(abs(v_bind.x), abs(v_bind.z))) * (0.68 + 0.32 * exp(-d_c * 1.6)));
            float spill = (exp(-d_c * 12.5) * y_v * (0.40 + 0.60 * fin) * 0.48) + (exp(-abs(v_bind.y - 3.280) * 18.0) * side * (0.38 + 0.62 * exp(-d_c * 1.8)) * 0.32);
            wall_emit += (towerCoreCol(v_hue.rgb) * core_l * 2.25 + towerSpillCol(v_hue.rgb) * spill) * clamp(1.0 + v_inst.w * 1.15, 0.48, 2.15);
            base *= 1.0 - core_l * 0.94;
        } else if (!has_trim) {
            float f_vis = side * smoothstep(0.11, 0.012, texel), fin = smoothstep(-0.35, 0.55, sin(fu * 78.0));
            base *= mix(1.0, 0.38 + 0.85 * fin, f_vis); ao *= mix(1.0, 0.52 + 0.48 * fin, f_vis);
        }
    }
    if (v_fam == FAM_lacquer && !has_trim) {
        base *= 0.78 + 0.44 * smoothstep(0.32, 0.76, n3(v_bind * 3.0, w));
        rough = min(rough, 0.09);
    }
    if (v_fam == FAM_clay) {
        float sk_s = 1.0 - smoothstep(0.25, 0.62, abs(gn.y));
        if (!has_trim) base *= 1.0 - 0.15 * smoothstep(0.018, 0.004, abs(fract(v_bind.y * 1.5) - 0.5)) * (1.0 - abs(gn.y));
        if (v_mat.x > 0.02 && v_mat.x < 0.12) {
            float aa_b = max(fwidth(v_bind.y) * 0.9, 0.010);
            base *= 1.0 - 0.42 * sk_s * smoothstep(0.11, 0.055, v_bind.y);
            wall_emit += mix(srgb(ST_court_gold), srgb(ST_moon), 0.45) * sk_s * smoothstep(0.020 + aa_b, 0.005, abs(v_bind.y - 0.056)) * (1.75 * min(1.0, 0.020 / aa_b + 0.50));
        }
    }
    if (v_fam == FAM_rock) {
        float mode = v_mat.x;
        float loose = smoothstep(0.84, 0.96, mode);
        float tech = smoothstep(0.42, 0.52, mode) * (1.0 - loose);
        float dark_core = smoothstep(0.14, 0.20, mode) * (1.0 - smoothstep(0.28, 0.38, mode));
        float ruin = (1.0 - tech) * (1.0 - loose);
        vec3 p = v_pos;
        float lo = fbm(p.xz * 0.22 + p.y * 0.16);
        float grain = vnoise(p.xz * 6.5 + p.y * 6.5);
        vec3 wall = base * (0.89 + 0.16 * lo + (grain - 0.5) * 0.09);
        vec2 tax = vec2(p.x + p.z, p.x - p.z) * 0.70711;
        float side_m = smoothstep(0.48, 0.12, abs(gn.y));
        float pure_side = smoothstep(0.22, 0.04, abs(gn.y));
        float top_m = smoothstep(0.72, 0.92, gn.y);
        float horiz = smoothstep(0.026, 0.006, abs(fract(p.y * 0.95) - 0.5));
        float vert = smoothstep(0.026, 0.006, abs(fract(tax.x * 0.40) - 0.5));
        vec2 tcell = fract(tax * 0.40);
        float top_j = smoothstep(0.020, 0.005, min(min(tcell.x, 1.0 - tcell.x), min(tcell.y, 1.0 - tcell.y)));
        float top_tid = h21(floor(tax * 0.40) + 17.0);
        float panel_seam = max(max(horiz, vert) * side_m, top_j * top_m) * (1.0 - loose);
        wall *= mix(1.0, 0.94 + 0.11 * top_tid, top_m * (1.0 - loose));

        float y_band = fract(p.y * 0.50), dy = p.y - floor_h(vec2(p.x, -p.z) + vec2(gn.x, -gn.z) * 0.22);
        float mullion = smoothstep(0.032, 0.010, abs(fract((tax.x + tax.y) * 1.15) - 0.5));
        float glass_band = tech * pure_side * smoothstep(0.16, 0.11, abs(y_band - 0.54)) * (1.0 - mullion * 0.85);
        float flute_bay = tech * pure_side * step(0.58, h21(floor(tax * 0.20) + 3.0)) * (1.0 - glass_band);
        float tech_led = tech * pure_side * smoothstep(0.018, 0.004, abs(y_band - 0.78));
        float aa_y = max(fwidth(dy) * 0.9, 0.014);
        float sk_rec = (1.0 - loose) * side_m * smoothstep(0.24, 0.14, dy) * smoothstep(-0.04, 0.02, dy);
        float sk_line = side_m * smoothstep(0.024 + aa_y, 0.006, abs(dy - 0.095)) * min(1.0, 0.026 / aa_y + 0.48);
        float sk_emit = tech * sk_line * 1.72 + ruin * (1.0 - dark_core) * sk_line * step(0.62, h21(floor(tax * 0.18) + 9.0)) * 0.78;
        float roof_panel = tech * top_m * smoothstep(0.32, 0.28, max(abs(tcell.x - 0.5), abs(tcell.y - 0.5))) * step(0.45, top_tid);
        float roof_led = tech * top_m * smoothstep(0.024, 0.006, abs(max(abs(tcell.x - 0.5), abs(tcell.y - 0.5)) - 0.30)) * step(0.45, top_tid);
        wall = mix(mix(wall, srgb(ST_court_hi) * 0.96, tech * 0.28), srgb(ST_soot) * (0.82 + 0.58 * (sin((tax.x + tax.y) * 34.0) * 0.5 + 0.5)), flute_bay * 0.72);
        wall = mix(mix(wall, srgb(ST_water_lo) * 1.45, glass_band * 0.94), srgb(ST_soot) * 1.25, roof_panel * 0.82);
        wall *= 1.0 - mix(0.26, 0.48, tech) * sk_rec;
        wall_emit += mix(srgb(ST_court_gold), srgb(ST_moon), 0.44) * (tech_led * 0.95 + sk_emit) + srgb(ST_lumen) * roof_led * 0.45;

        float core_rib = sin((tax.x + tax.y) * 36.0) * 0.5 + 0.5;
        vec3 core_col = srgb(ST_soot) * mix(0.75 + 0.45 * core_rib, 0.92, top_m);
        float scar = ruin * (1.0 - dark_core) * smoothstep(0.56, 0.82, fbm(p.xz * 1.2 + p.y * 1.6));
        wall *= 1.0 - 0.28 * panel_seam - 0.22 * scar;
        wall = mix(wall, core_col, dark_core * 0.92);
        wall = mix(wall, srgb(ST_soot) * 0.92, ruin * (1.0 - dark_core) * smoothstep(0.28, 0.58, edge) * 0.30);

        wall = mix(wall, srgb(ST_court_hi) * 1.14, smoothstep(0.22, 0.48, edge) * mix(0.18, 0.36, tech));
        wall = mix(wall, wall * 0.72, cav * 0.44);
        wall = mix(wall, srgb(ST_turf), top_m * ruin * (1.0 - dark_core) * (0.28 + 0.24 * lo) * 0.26);
        base = wall;
        float is_met = max(max(flute_bay, roof_panel), dark_core);
        metal = mix(mix(0.08 + 0.26 * panel_seam, 0.52, is_met), 0.02, loose);
        metal = mix(metal, 0.24, glass_band);
        rough = mix(mix(0.80 - 0.20 * panel_seam, 0.38, is_met), 0.94, loose);
        rough = mix(rough, 0.05, glass_band);
        ao = mix(0.72, 1.0, ao);
    }
    if (v_fam == FAM_leaf) {
        float nv0 = clamp(dot(gn, normalize(frame.eye.xyz - v_pos)), 0.0, 1.0);
        base = mix(srgb(ST_water_lo) * 1.55, srgb(ST_celadon) * 0.72, pow(1.0 - nv0, 1.6) * 0.72) * (0.88 + 0.12 * vnoise(v_pos.xz * 4.5 + v_pos.y * 3.0));
        metal = 0.18; rough = 0.16; ao = mix(0.78, 1.0, ao);
    }
    if (v_inst.z > 3.5) {
    } else if (v_inst.z > 2.5) {
        base = mix(base, srgb(ST_mist) * (0.45 + 0.42 * dot(base, vec3(0.333))), 0.94); metal = 0.0; rough = 0.90;
    } else if (v_inst.z > 1.5) {
        base = srgb(ST_gold) * (0.68 + 0.48 * dot(base, vec3(0.333))); metal = 0.92; rough = 0.22;
    } else if (v_inst.z > 0.5) base = mix(base, srgb(ST_mist), 0.6);

    float dmg_slit = 0.0, seam_glow = 0.0;
    if (v_hue.a > 0.01 && ((v_fam == FAM_porcelain && v_mat.x <= 0.20) || v_fam == FAM_clay)) {
        float s = seams(v_bind * v_freq + n3(v_bind * v_freq * 1.6, w) * 0.25);
        float reach = v_hue.a * 1.15 - 0.75 * fbm(v_bind.xy * v_freq * 0.35 + v_bind.z * v_freq * 0.3);
        float wd = (0.022 + 0.024 * v_hue.a) * smoothstep(0.0, 0.35, reach);
        dmg_slit = smoothstep(wd, wd * 0.4, s) * step(0.0, reach);
        seam_glow = smoothstep(wd * 3.5, 0.0, s) * step(0.0, reach) * smoothstep(0.0, 0.35, reach);
        base = mix(base, srgb(ST_ink) * 0.6, dmg_slit); rough = mix(rough, 0.55, dmg_slit);
    }
    float vein = 0.0;
    if (v_hue.a > 0.01 && v_fam == FAM_rock) {
        float bar = smoothstep(0.038, 0.010, abs(fract(v_bind.y * 0.85) - 0.5)) * smoothstep(0.35, 0.05, abs(gn.y));
        vein = bar * v_hue.a * smoothstep(0.45, 0.65, vnoise(v_bind.xz * 0.7 + 3.0));
    }
    vec3 sore = vec3(0.0);
    if (v_hit.z > 0.01) {
        float side = smoothstep(0.30, 0.95, dot(gn, normalize(vec3(v_hit.x, 0.35, v_hit.y)))) * v_hit.z;
        vec3 tint = v_hit.w < 0.5 ? srgb(ST_ui_physical) : v_hit.w < 1.5 ? srgb(ST_ui_magic) : srgb(ST_moon);
        float cut = 0.0, halo = 0.0;
        if (side > 0.01 && (v_fam == FAM_porcelain || v_fam == FAM_clay || v_fam == FAM_stone)) {
            float d = seams(v_bind * (max(v_freq, 1.0) * 0.8) + 3.7), wd = 0.09 * side;
            cut = smoothstep(wd, wd * 0.5, d) * smoothstep(0.1, 0.4, side);
            halo = smoothstep(wd * 2.8, 0.0, d) * side;
        }
        base = mix(base, srgb(ST_ink) * 0.6, cut);
        float rim = pow(1.0 - clamp(dot(gn, normalize(frame.eye.xyz - v_pos)), 0.0, 1.0), 2.5);
        sore = tint * (cut * smoothstep(0.25, 0.8, side) * 1.15 + halo * 0.10 + rim * side * 0.12);
    }
    Surface s = Surface(v_pos, n, gn, base, metal, rough, ao, v_fam, tone_lit);
    vec3 col = lit(s);
    if (v_inst.z > 1.5 && v_inst.z < 2.5) col += srgb(ST_gold) * (0.14 + 0.36 * pow(1.0 - clamp(dot(gn, normalize(frame.eye.xyz - v_pos)), 0.0, 1.0), 2.2));
    if (v_color.a > 0.02) {
        float nv = max(dot(n, normalize(frame.eye.xyz - v_pos)), 0.0);
        col += srgb(v_color.rgb) * v_color.a * (1.15 + 1.05 * v_inst.w) * (0.65 + 0.35 * nv) * mix(0.88, 1.08, breath(vnoise(v_pos.xz * 0.05) * 6.2832));
    }
    vec3 hue = srgb(v_hue.rgb);
    float fog_v = 1.0 - fogDark(texture(fog_tex, clamp(vec2(v_pos.x, -v_pos.z) / MAP, 0.0, 1.0)).r);
    col += wall_emit * fog_v + hue * (dmg_slit * 1.05 + seam_glow * 0.16) * (0.86 + 0.14 * sin(frame.sun.w * 3.5)) * v_hue.a + sore;
    col += hue * vein * mix(0.32, 0.65, breath(vnoise(v_pos.xz * 0.05) * 6.2832 + 1.7));
    if (v_inst.y < -0.001) {
        col += srgb(v_hue.rgb) * (-v_inst.y) * (0.14 + 0.86 * pow(1.0 - clamp(dot(gn, normalize(frame.eye.xyz - v_pos)), 0.0, 1.0), 2.1));
    } else col += ST_moon * v_inst.y;
    if (v_fam == FAM_rock || v_fam == FAM_leaf) {
        vec2 q = max(max(vec2(-v_pos.x, v_pos.z), vec2(v_pos.x, -v_pos.z) - MAP), vec2(0.0));
        col = mix(srgb(ST_ink), col, smoothstep(95.0, 58.0, length(q)));
    }
    o_color = vec4(col, 1.0);
}

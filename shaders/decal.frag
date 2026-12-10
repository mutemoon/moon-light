#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "noise.glsl"
#include "vfxtex.glsl"
layout(location = 0) in vec2 v_uv;
layout(location = 1) in vec4 v_color;
layout(location = 2) flat in vec4 v_shape;
layout(location = 3) flat in vec2 v_half;
layout(location = 4) flat in vec4 v_extra;
layout(location = 5) flat in vec4 v_tex2;
layout(location = 0) out vec4 o_color;
const float TAU = 6.2831853;

float band(float x, float c, float w) { return smoothstep(w, 0.0, abs(x - c)); }

void main() {
    float r = length(v_uv);
    float px = fwidth(r);
    float ang = atan(v_uv.y, v_uv.x);
    float t = v_extra.z, seed = v_extra.w, time = frame.sun.w;
    float a = 0.0, hot = 0.0;
    int kind = int(v_shape.x + 0.5);
    float edge = 1.0 - smoothstep(0.98, 1.0, r);
    if (v_shape.w > 0.5) {    // procedural texture layer w - 1; param = turns over life; draws in, then dissolves
        float sp = v_shape.z * t * 6.2831853, cs = cos(sp), sn = sin(sp);
        vec2 q = vec2(v_uv.x * cs - v_uv.y * sn, v_uv.x * sn + v_uv.y * cs);
        vec2 duv = vfxWarp(q * 0.5 + 0.5, v_tex2, seed * 0.1, time);
        vec4 s = vfxMask(vfxSample(vec4(v_shape.w - 1.0, 1.0, 0.0, -0.22), duv, seed * 0.1, t, time), v_tex2, v_uv * 0.5 + 0.5, seed * 0.1, time);
        a = s.r * edge;
        hot = s.g * s.r * 0.6 * edge;
    } else if (kind == 0) {          // ring
        float w = v_shape.z / v_half.x;
        a = smoothstep(1.0, 1.0 - px * 1.5, r) * smoothstep(1.0 - w - px * 1.5, 1.0 - w, r);
    } else if (kind == 1) {   // disc with bright rim
        a = smoothstep(1.0, 1.0 - px * 1.5, r) * mix(0.35, 1.0, smoothstep(0.75, 1.0, r));
    } else if (kind == 2) {   // soft glow
        a = pow(max(1.0 - r, 0.0), 1.6);
    } else if (kind == 3) {   // cone
        a = smoothstep(1.0, 0.97, r) * smoothstep(v_shape.z, v_shape.z - 0.04, abs(ang)) * mix(0.35, 1.0, r);
    } else if (kind == 4) {   // strip
        a = smoothstep(1.0, 0.7, abs(v_uv.y)) * smoothstep(1.0, 0.95, abs(v_uv.x));
        a *= 0.6 + 0.4 * sin(v_uv.x * v_half.x * 3.0 - time * 14.0);
    } else if (kind == 5) {   // shockwave: noisy expanding front, t = progress
        float e = 1.0 - pow(clamp(1.0 - t, 0.0, 1.0), 3.0);
        float n = fbm(vec2(ang * 3.0 + seed, r * 4.0 - t * 2.0));
        float d = r - e * 0.94 + (n - 0.5) * 0.10;
        a = smoothstep(0.02, -0.015, d) * exp(min(d, 0.0) * 9.0) * (1.0 - t) * edge;
        hot = smoothstep(0.03, 0.0, abs(d)) * (1.0 - t);
    } else if (kind == 6) {   // moon-phase dial: param = fullness of the centre moon
        float rot = ang + time * 0.25;
        a = band(r, 0.96, 0.020) + 0.7 * band(r, 0.72, 0.014);
        float sec = TAU / 8.0;
        float cell = floor((rot + TAU) / sec);
        float la = mod(rot + TAU, sec) - sec * 0.5;
        vec2 q = vec2(sin(la), cos(la)) * r - vec2(0.0, 0.84);   // eight small moons on the rim
        float ph = mod(cell, 8.0) / 8.0;
        float off = (ph - 0.5) * 0.24;
        float disc = smoothstep(0.076, 0.062, length(q)), cutd = smoothstep(0.062, 0.076, length(q - vec2(off, 0.0)));
        a += max(band(length(q), 0.07, 0.014) * 0.6, disc * (abs(off) < 0.02 ? 0.2 : cutd));
        // Centre moon: waxes with param
        float mr = 0.30, full = v_shape.z;
        float md = smoothstep(mr, mr - 0.03, r);
        float sh2 = smoothstep(mr - 0.03, mr, length(v_uv - vec2(full * 2.1 * mr, 0.0)));
        a += 0.8 * band(r, mr, 0.02) + 0.55 * md * sh2;
        hot = 0.25 * md * sh2;
        a = min(a, 1.2) * smoothstep(1.0, 0.98, r) * 0.75 + 0.05 * edge;
    } else if (kind == 7) {   // glowing cracks
        float sum = 0.0;
        for (int k = 0; k < 9; k++) {
            float ca = float(k) * TAU / 9.0 + (h21(vec2(k, seed)) - 0.5) * 0.5;
            float wob = (vnoise(vec2(r * 6.0 + float(k) * 9.0, seed)) - 0.5) * 0.9;
            float da = mod(ang - ca + wob * r + TAU * 0.5, TAU) - TAU * 0.5;
            float len = 0.6 + 0.4 * h21(vec2(k + 20, seed));
            sum += smoothstep(0.05 * (1.0 - r / len), 0.0, abs(da) * r) * step(r, len);
        }
        float grow = smoothstep(min(t * 10.0, 1.0), min(t * 10.0, 1.0) - 0.1, r);
        a = min(sum, 1.0) * grow * smoothstep(1.0, 0.6, t);
        hot = a * smoothstep(0.35, 0.0, t) * 0.5;
    } else if (kind == 8) {   // slash crescent: sweeps across +-param, t = progress
        float sweep = v_shape.z * 2.0;
        float head = -v_shape.z + sweep * min(t * 2.6, 1.0);
        float u = (head - ang) / sweep;                 // 0 at blade, grows along the tail
        float inside = step(0.0, u) * step(abs(ang), v_shape.z + 0.05);
        float thick = 0.42 * (1.0 - u) * smoothstep(1.0, 0.75, abs(ang) / (v_shape.z + 0.05));
        float d = (0.95 - r) / max(thick, 0.02);
        float n = fbm(vec2(ang * 5.0, r * 16.0 - t * 8.0) + seed);
        a = inside * smoothstep(0.0, 0.08, d) * smoothstep(1.0, 0.1, d) * exp(-max(u, 0.0) * 1.5) * (0.5 + 0.8 * n) * smoothstep(1.0, 0.45, t) * edge;
        hot = a * smoothstep(0.5, 0.0, d);
    } else if (kind == 9) {   // swirl / vortex
        float sp = sin(ang * 4.0 + 9.0 * sqrt(r) - time * 7.0 + seed) * 0.5 + 0.5;
        float n = fbm(vec2(ang * 2.0 / TAU * 6.0 + r * 4.0 - time * 1.5, r * 5.0 + time));
        a = pow(sp, 2.0) * (0.4 + n) * smoothstep(1.0, 0.75, r) * smoothstep(0.0, 0.25, r);
        hot = a * 0.4 * smoothstep(0.8, 0.1, r);
        a += 0.5 * smoothstep(0.25, 0.0, r);
    } else if (kind == 10) {  // scorch
        float n = fbm(v_uv * 4.0 + seed);
        a = smoothstep(0.95, 0.2, r + (n - 0.5) * 0.6) * smoothstep(1.0, 0.5, t);
    } else if (kind == 11) {  // tide lines: param > 0 outward, < 0 inward
        float dirn = sign(v_shape.z);
        float n = fbm(vec2(ang * 2.5, r * 3.0) + seed) - 0.5;
        float w = fract((r + n * 0.10) * 3.2 - dirn * t * 2.4);
        float ln = smoothstep(0.13, 0.0, abs(w - 0.5)) + 0.18 * smoothstep(0.5, 0.0, abs(w - 0.5));
        float front = dirn > 0.0 ? smoothstep(0.0, 0.25, min(t * 2.2, 1.0) - r + 0.2) : smoothstep(0.0, 0.3, r - t * 0.9 + 0.1);
        a = ln * 0.75 * front * edge * smoothstep(1.0, 0.3, t) * smoothstep(0.0, 0.25, r);
        hot = a * smoothstep(0.05, 0.0, abs(w - 0.5)) * 0.25;
    } else if (kind == 13) {  // fissure: jagged split running out along +x, t = progress
        float x = v_uv.x * 0.5 + 0.5;
        float zig = (vnoise(vec2(x * 7.0, seed)) - 0.5) * 0.75 + (vnoise(vec2(x * 19.0, seed + 3.0)) - 0.5) * 0.30;
        float w = 0.20 * (1.0 - x) * (0.5 + vnoise(vec2(x * 11.0, seed + 9.0)));
        float d0 = abs(v_uv.y - zig * smoothstep(0.0, 0.12, x));
        float br = abs(v_uv.y - zig - (x - 0.35) * 1.4) + step(x, 0.35) * 9.0 + step(0.62, x) * 9.0;
        float run = smoothstep(min(t * 14.0, 1.0), min(t * 14.0, 1.0) - 0.06, x);
        float core = smoothstep(w, w * 0.35, d0) + smoothstep(0.06, 0.0, br) * 0.6;
        // param 0: the dark split itself; 1: molten light deep inside it, cooling from the tip back
        if (v_shape.z < 0.5) a = min(core, 1.0) * run * smoothstep(1.0, 0.6, t);
        else {
            float in_ = smoothstep(w * 0.55, 0.0, d0) + smoothstep(0.025, 0.0, br) * 0.5;
            a = (in_ + 0.20 * smoothstep(w * 2.6 + 0.04, 0.0, d0)) * run * smoothstep(1.0, 0.0, t + x * 0.25);
            hot = in_ * run * smoothstep(0.22, 0.0, t) * 0.6;
        }
    } else if (kind == 14) {  // smooth curved crescent/arc band: param = half_ang, seed = r_in/r_out, t = fill sweep
        float r_in = clamp(seed, 0.10, 0.96);
        float aa_r = max(px * 1.6, 0.008);
        float in_r = smoothstep(1.0, 1.0 - aa_r, r) * smoothstep(r_in - aa_r, r_in, r);
        float aa_a = max(px / max(r, 0.15), 0.015);
        float full_ring = step(3.12, v_shape.z);
        float in_a = mix(smoothstep(v_shape.z + aa_a, v_shape.z - aa_a, abs(ang)), 1.0, full_ring);
        float mask = in_r * in_a;
        float bw = clamp(0.06 / max(v_half.x, 0.5), 0.012, 0.06);
        float b_rad = max(smoothstep(bw + aa_r, bw * 0.25, abs(r - 1.0 + bw * 0.5)), smoothstep(bw + aa_r, bw * 0.25, abs(r - r_in - bw * 0.5)));
        float b_cap = smoothstep(bw / max(r, 0.2) + aa_a, bw * 0.25 / max(r, 0.2), abs(abs(ang) - v_shape.z)) * (1.0 - full_ring);
        float border = max(b_rad, b_cap) * mask;
        float fill_r = mix(r_in, 1.0, clamp(t, 0.0, 1.0));
        float fill_b = smoothstep(fill_r + aa_r * 1.5, fill_r - aa_r * 1.5, r) * mask;
        a = max(mask * 0.28, max(fill_b * 0.44, border * 0.96));
        hot = border * 0.45;
    } else if (kind == 15) {  // clockwise radial pie sweep: param = frac 0..1, seed > 0.5 draws rotating hand
        float frac = clamp(v_shape.z, 0.0, 1.0);
        float cw = mod(1.5707963 - ang, TAU) / TAU;
        float in_pie = step(cw, frac) * smoothstep(1.0, 0.96, r) * smoothstep(0.0, 0.08, r);
        float rim = smoothstep(0.06, 0.0, abs(r - 0.96)) * smoothstep(1.0, 0.96, r);
        float edge_ang = abs(cw - frac) * TAU * max(r, 0.15);
        float hand = (seed > 0.5 ? smoothstep(0.055, 0.012, edge_ang) * step(r, 0.96) : 0.0);
        float lead = smoothstep(0.10, 0.0, abs(cw - frac) * TAU * max(r, 0.2)) * smoothstep(1.0, 0.95, r);
        a = max(in_pie * (0.38 + 0.34 * r), max(rim * 0.85, max(hand * 1.15, lead * 0.72))) * step(0.001, frac);
        hot = max(hand * 0.9, max(rim * 0.35, lead * 0.45)) * step(0.001, frac);
    } else if (kind == 16) {  // Darkin trapezoid/rectangle: param = near_half_w / far_half_w, seed = +-sweet_x in v_uv.x (0 = closed W cage)
        float u = v_uv.x * 0.5 + 0.5;
        float wn = clamp(v_shape.z, 0.12, 1.0);
        float aa = max(length(fwidth(v_uv * v_half)) * 0.75, 0.02);
        float n = fbm(vec2(v_uv.x * 3.5 - time * 2.2, v_uv.y * 3.5 + abs(seed) * 7.0));
        if (abs(seed) < 0.01) {
            float hw = mix(wn, 1.0, u) * 0.84;
            float dx0 = (-0.88 - v_uv.x) * v_half.x;
            float dx1 = (v_uv.x - 0.88) * v_half.x;
            float dy = (abs(v_uv.y) - hw) * v_half.y;
            float d_in = max(dy, max(dx0, dx1));
            float mask = smoothstep(aa, -aa, d_in);
            float bw = 0.095;
            float rim = smoothstep(-bw - aa, -bw * 0.25, d_in) * mask;
            float far_horn = max(0.0, 1.0 - abs(u - 0.90) / 0.10) * 0.16;
            float near_barb = max(0.0, 1.0 - abs(u - 0.10) / 0.08) * 0.11;
            float side_spike = max(0.0, 1.0 - abs(u - 0.50) / 0.07) * 0.06;
            float flare = max(far_horn, max(near_barb, side_spike));
            float d_horn = max(dy - flare * v_half.y, max((-0.96 - v_uv.x) * v_half.x, (v_uv.x - 0.96) * v_half.x));
            float horn = smoothstep(aa, -aa, d_horn) * step(0.0, dy);
            float prog = clamp(t, 0.0, 1.0);
            float scale = mix(1.0, 0.22, prog);
            float su = clamp((v_uv.x / scale) * 0.5 + 0.5, 0.0, 1.0);
            float shw = mix(wn, 1.0, su) * 0.84 * scale;
            float d_wave = max((abs(v_uv.y) - shw) * v_half.y, max((-0.88 * scale - v_uv.x) * v_half.x, (v_uv.x - 0.88 * scale) * v_half.x));
            float wave = smoothstep(0.08, 0.01, abs(d_wave)) * mask * (0.45 + 0.45 * prog);
            float border = max(rim, horn * 0.92);
            a = max(mask * (0.14 + 0.14 * n) * (0.75 + 0.25 * prog), max(border * 0.94, wave));
            hot = border * (0.24 + 0.28 * prog) + wave * (0.35 + 0.35 * prog);
        } else {
            float hw = mix(wn, 1.0, u) * 0.88;
            float sw_x = abs(seed);
            float dy = (abs(v_uv.y) - hw) * v_half.y;
            float dx0 = ((seed < 0.0 ? sw_x : -1.0) - v_uv.x) * v_half.x;
            float dx1 = (v_uv.x - 0.95) * v_half.x;
            float d_in = max(dy, max(dx0, dx1));
            float mask = smoothstep(aa, -aa, d_in);
            float flare = max(max(0.0, 1.0 - abs(u - 0.93) / 0.09) * 0.18, max(0.0, 1.0 - abs(v_uv.x - sw_x) / 0.10) * 0.12);
            float d_horn = max(dy - flare * v_half.y, max(dx0, (v_uv.x - 1.0) * v_half.x));
            float horn = smoothstep(aa, -aa, d_horn) * step(0.0, dy);
            float bw = seed < 0.0 ? 0.095 : 0.085;
            float rim = smoothstep(-bw - aa, -bw * 0.25, d_in) * mask;
            if (seed < 0.0) {
                float prog = smoothstep(-1.0, mix(sw_x, 0.95, clamp(t, 0.0, 1.0)) + 0.04, v_uv.x);
                float fill_v = (0.28 + 0.34 * clamp(t, 0.0, 1.0)) * (0.72 + 0.42 * n) * (0.55 + 0.45 * (1.0 - prog));
                a = max(mask * fill_v, rim * 0.92);
                hot = rim * (0.30 + 0.32 * clamp(t, 0.0, 1.0)) + mask * clamp(t, 0.0, 1.0) * 0.16;
            } else {
                float near_open = smoothstep(-0.98, -0.55, v_uv.x);
                float div_l = sw_x > 0.01 ? smoothstep(0.055, 0.012, abs(v_uv.x - sw_x) * v_half.x) * mask : 0.0;
                float border = max(rim * mix(0.25, 1.0, near_open), max(horn * 0.90, div_l * 0.85));
                a = max(mask * (0.16 + 0.14 * n) * near_open * (0.75 + 0.25 * clamp(t, 0.0, 1.0)), border);
                hot = border * (0.22 + 0.24 * clamp(t, 0.0, 1.0));
            }
        }
    } else if (kind == 17) {  // Darkin barbed ring/cage: param = r_in / r_out (0..0.92), seed = +-barbs
        float r_in = clamp(v_shape.z, 0.0, 0.92);
        float nb = max(floor(abs(seed) + 0.5), 4.0);
        float aa = max(px * 1.6, 0.008);
        float r_base = 0.88;
        float sec = TAU / nb;
        float la = abs(mod(ang + sec * 0.5, sec) - sec * 0.5);
        float spike = max(0.0, 1.0 - la / (sec * 0.15)) * 0.11;
        float n = fbm(vec2(ang * 2.5, r * 5.0 - time * 1.8) + abs(seed));
        if (seed < 0.0) {
            float r_sw = r_base * max(r_in, 0.18);
            float in_sw = smoothstep(r_sw + aa, r_sw - aa, r);
            float rim = smoothstep(0.040, 0.008, abs(r - r_sw));
            float fill_r = 0.45 + 0.55 * smoothstep(r_sw * clamp(t, 0.05, 1.0) + aa, r_sw * clamp(t, 0.05, 1.0) - aa, r);
            a = max(in_sw * (0.24 + 0.34 * clamp(t, 0.0, 1.0)) * (0.72 + 0.42 * n) * fill_r, rim * 0.92);
            hot = rim * (0.32 + 0.30 * clamp(t, 0.0, 1.0)) + in_sw * clamp(t, 0.0, 1.0) * 0.16;
        } else {
            float r_edge = r_base + spike;
            float in_out = smoothstep(r_edge + aa, r_edge - aa, r);
            float rim_out = smoothstep(0.036, 0.006, abs(r - r_edge)) * smoothstep(1.0, 0.97, r);
            float rim_in = r_in > 0.05 ? smoothstep(0.030, 0.006, abs(r - r_base * r_in)) : 0.0;
            float ring_fill = in_out * (0.12 + 0.12 * n) * (0.7 + 0.3 * clamp(t, 0.0, 1.0));
            float wave = smoothstep(0.045, 0.0, abs(r - r_base * (1.0 - clamp(t, 0.0, 1.0)))) * in_out * 0.42;
            a = max(max(ring_fill, wave), max(rim_out * 0.96, rim_in * 0.80));
            hot = max(rim_out, rim_in) * 0.28 + wave * 0.25;
        }
    } else if (kind == 18) {  // vital / mark crest: seed >= 0 Fiora crescent chevron, seed < 0 Irelia 4-pointed diamond crest
        float aa = max(px * 1.6, 0.008);
        if (seed >= 0.0) {
            float ha = clamp(v_shape.z, 0.25, 1.25);
            float aa_a = max(px / max(r, 0.15), 0.015);
            float u_a = abs(ang) / ha;
            float r_out = 0.78 + 0.20 * pow(max(0.0, 1.0 - u_a), 1.4);
            float r_in = 0.63 + 0.15 * pow(min(u_a, 1.0), 1.8);
            float in_ang = smoothstep(ha + aa_a, ha - aa_a, abs(ang));
            float body = smoothstep(r_out + aa, r_out - aa, r) * smoothstep(r_in - aa, r_in + aa, r) * in_ang;
            float bevel = smoothstep(0.032 + aa, 0.006, abs(r - r_out)) * smoothstep(r_in - aa, r_in + aa, r) * in_ang;
            float base_ring = seed > 0.5 ? smoothstep(0.022 + aa, 0.005, abs(r - 0.68)) * 0.55 : 0.0;
            float pulse = 0.88 + 0.12 * sin(time * 5.5 + seed * 3.0);
            a = max(base_ring, max(body * (0.78 + 0.16 * pulse), bevel * 0.98));
            hot = max(body * (0.45 + 0.35 * max(0.0, 1.0 - u_a)) * pulse, bevel * 0.35);
        } else {
            float sec = TAU / 4.0;
            float la = abs(mod(ang + sec * 0.5, sec) - sec * 0.5);
            float tip_u = max(0.0, 1.0 - la / (sec * 0.36));
            float r_out = 0.70 + 0.28 * pow(tip_u, 1.5);
            float r_in = 0.54;
            float crest = smoothstep(r_out + aa, r_out - aa, r) * smoothstep(r_in - aa, r_in + aa, r);
            float bevel = smoothstep(0.030 + aa, 0.006, abs(r - r_out)) * smoothstep(r_in - aa, r_in + aa, r);
            float core_ring = smoothstep(0.036 + aa, 0.006, abs(r - r_in));
            a = max(core_ring * 0.92, max(crest * 0.72, bevel * 0.98));
            hot = max(core_ring * 0.45, bevel * 0.55) + crest * (0.30 + 0.40 * tip_u);
        }
    } else {                  // energy trail along +x, head at x=1; timed trails (t>0) shrink from tail to tip
        float n = fbm(vec2(v_uv.x * 4.0 - time * 7.0, v_uv.y * 2.0 + seed));
        float fade = (1.0 - t) * (1.0 - t);
        float shrink = mix(1.0, smoothstep(-0.85 + t * 1.65, 0.95, v_uv.x), step(0.001, t));
        a = pow(max(v_uv.x * 0.5 + 0.5, 0.0), 2.0) * smoothstep(1.0, 0.0, abs(v_uv.y) + (n - 0.5) * 0.5) * smoothstep(1.0, 0.9, v_uv.x) * fade * shrink;
        hot = a * smoothstep(0.4, 0.0, abs(v_uv.y));
    }
    vec3 base = srgb(v_color.rgb);
    float add = v_extra.y;
    a *= v_color.a;
    vec3 col = base * a * mix(1.0, 1.7, add) + mix(base, vec3(1), 0.18) * hot * v_color.a * 2.0 * add;
    o_color = vec4(col, clamp(a, 0.0, 1.0) * (1.0 - add));
}

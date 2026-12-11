#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "noise.glsl"
#include "terrain.glsl"
#include "paint.glsl"
#include "lit.glsl"
#include "lunar_surface.glsl"
layout(location = 0) in vec3 v_pos;
layout(location = 1) in vec3 v_normal;
layout(location = 2) flat in uint v_water;
layout(location = 0) out vec4 o_color;
#include "court.glsl"

void main() {
    vec2 p = vec2(v_pos.x, -v_pos.z);
    vec2 q_out = max(max(-p, p - MAP), vec2(0.0));
    float out_d = length(q_out);

    vec4 m = land(p);
    float raw_w = m.w - out_d;
    float in_fort = smoothstep(-2.4, -0.5, raw_w);
    float out_m = smoothstep(-1.4, -3.8, raw_w);
    float outside_perim = smoothstep(-1.6, -3.4, raw_w);
    float outer_foot_d = max(-2.15 - raw_w, 0.0) + out_d;
    float eff_w = mix(raw_w, outer_foot_d, outside_perim);

    m.x *= in_fort;
    m.y *= smoothstep(-2.4, -1.2, raw_w);
    m.z *= smoothstep(-2.4, -1.2, raw_w);
    vec2 wb = wet_brush(p);
    wb.x = mix(12.0, wb.x, smoothstep(-3.4, -1.2, raw_w));
    wb.y *= in_fort;

    float px = length(fwidth(p)), fine = smoothstep(0.32, 0.05, px);
    float aa = max(px * 1.25, 0.018);

    if (v_water == 1u) {
        o_color = evalRiverWater(p, v_pos, m, wb, fine);
        return;
    }

    float n0 = fbm(p * 0.07), n1 = fbm(p * 0.26), n2 = fbm(p * 0.95), n3 = fbm(p * 2.8);
    float grit_hi = vnoise(p * 5.5) * 0.60 + vnoise(p * 13.0) * 0.40;
    Road rd = road(p);

    LunarSample ls = evalLunarRegolith(p, m, wb, n0, n1, n2, n3, grit_hi, fine, out_m);
    vec3 regolith = ls.albedo;
    vec3 base = regolith;
    float rough = ls.rough;
    float metal = 0.0;
    float relief = ls.relief;
    float reg_ao = ls.ao;
    vec3 emit = vec3(0.0);

    float w_fac = 0.0;
    if (m.z > 0.02) {
        vec3 fac = mix(srgb(ST_ash_lo) * 1.12, srgb(ST_ash_hi) * 1.08, clamp(0.45 + (n1 - 0.5) * 0.24 + (n2 - 0.5) * 0.16, 0.0, 1.0));
        w_fac = smoothstep(0.24, 0.68, m.z + (n1 - 0.5) * 0.22) * 0.80;
        base = mix(base, fac, w_fac);
        rough = mix(rough, 0.86, w_fac);
        metal = mix(metal, 0.04, w_fac);
        relief = mix(relief, (n3 - 0.5) * 0.08 + (grit_hi - 0.5) * 0.06, w_fac);
    }

    float w_eb = 0.0;
    float slope = (1.0 - m.y) * smoothstep(8.2, 6.0, wb.x) * step(-0.6, wb.x) * in_fort;
    if (slope > 0.01) {
        float run = max(wb.x, 0.0);
        vec3 eb = mix(srgb(ST_bank), srgb(ST_court_mid), clamp(0.30 + 0.24 * smoothstep(0.5, 5.2, run) + (n1 - 0.5) * 0.16 + (n3 - 0.5) * 0.07, 0.0, 1.0));
        w_eb = slope * smoothstep(7.0, 4.8, run + (n1 - 0.5) * 0.8) * 0.82;
        base = mix(base, eb, w_eb);
        rough = mix(rough, 0.78, w_eb);
        metal = mix(metal, 0.04, w_eb);
        relief = mix(relief, (n3 - 0.5) * 0.06 + (grit_hi - 0.5) * 0.04, w_eb);
        float lip_light = smoothstep(0.030 + aa, 0.006, abs(wb.x - 0.26)) * (1.0 - m.y) * (1.0 - ls.wet_silt * 0.65);
        emit += srgb(ST_court_gold) * lip_light * 0.16;
        base = mix(base, srgb(ST_court_gold), lip_light * 0.14);
    }

    float lane = 0.0;
    if (in_fort > 0.01) {
        RoadOut ro = evalRoad(p, m, wb, rd, raw_w, n0, n1, n2, n3, grit_hi, fine, px, ls.trk_rut);
        lane = ro.mask * in_fort;
        if (lane > 0.001) {
            base = mix(base, ro.col, lane);
            rough = mix(rough, ro.rough, lane);
            metal = mix(metal, ro.metal, lane);
            relief = mix(relief, ro.relief, lane);
            reg_ao = mix(reg_ao, mix(0.75, 1.0, ls.ao), lane * 0.65);
        }
    }

    float wet_w = ls.wet_silt * (1.0 - lane * 0.55);
    if (wet_w > 0.01) {
        base = mix(base, mix(base * 0.48, srgb(ST_silt_wet), 0.52), wet_w * 0.82);
        rough = mix(rough, 0.24, wet_w * 0.74);
    }

    float pave = 0.0, court_ao = 1.0;
    if (m.y > 0.01) {
        CourtOut ct = eval_court(p, m, n0, n1, n2, n3, fine, px, regolith);
        pave = ct.pave;
        base = mix(base, ct.col, pave);
        rough = mix(rough, ct.rough, pave);
        metal = mix(metal, ct.metal, pave);
        relief = mix(relief, ct.relief, pave);
        court_ao = mix(1.0, ct.ao, pave);
        reg_ao = mix(reg_ao, 1.0, pave);
        emit += ct.emit * pave;
    }

    float br_in = smoothstep(0.06, 0.52, wb.y);
    float br_edge = smoothstep(0.11, 0.02, abs(wb.y - 0.24));
    base = mix(base, srgb(ST_court_lo) * 0.94, br_in * 0.26);
    rough = mix(rough, 0.72, br_in * 0.36);
    metal = mix(metal, 0.05, br_in * 0.30);
    relief = mix(relief, -0.03 * br_in, br_in * 0.40);
    emit += srgb(ST_lumen) * br_edge * 0.028;

    applyWallDustDrift(eff_w, pave, wb.x, outside_perim, n1, n2, grit_hi, base, rough, metal, relief);

    float wall_ao = mix(0.56, 1.0, smoothstep(-0.12, 1.25, eff_w + (n2 - 0.5) * 0.18));
    base *= wall_ao;
    float skirt_wash = smoothstep(0.62, -0.02, raw_w) * smoothstep(0.35, 0.72, m.y);
    emit += mix(srgb(ST_court_gold), srgb(ST_moon), 0.44) * skirt_wash * 0.055;

    vec3 gn = normalize(v_normal);
    float atlas_n_w = (1.0 - max(pave, max(lane * 0.92, w_eb * 0.85))) * (1.0 - w_fac * 0.70);
    vec3 base_n = blendGroundNormal(gn, ls.normal, out_m, atlas_n_w);
    vec3 dpx = dFdx(v_pos), dpy = dFdy(v_pos);
    vec3 r1 = cross(dpy, base_n), r2 = cross(base_n, dpx);
    float det = dot(dpx, r1);
    float bump_k = mix(0.17, 0.10, max(pave, lane));
    vec3 n = safe_normalize(abs(det) * base_n - sign(det) * (dFdx(relief) * r1 + dFdy(relief) * r2) * bump_k * fine, base_n);

    vec3 col = lit(Surface(v_pos, n, gn, base, metal, rough, court_ao * reg_ao, FAM_clay, 1.0));
    float fog_v = 1.0 - fogDark(texture(fog_tex, clamp(p / MAP, 0.0, 1.0)).r);
    col += emit * fog_v;

    col = mix(srgb(ST_ink), col, smoothstep(118.0, 80.0, out_d));
    o_color = vec4(col, 1.0);
}

struct CourtOut {
    vec3 col;
    float pave;
    float rough;
    float metal;
    float relief;
    float ao;
    vec3 emit;
};

vec3 reflectSanctuary(
    vec3 pos, vec2 core_xz, vec2 tw1, vec2 tw2, vec3 n_w, float fine,
    vec3 base_water, vec3 strip_col, vec3 team_emit
) {
    vec3 V = normalize(frame.eye.xyz - pos);
    vec3 R = reflect(-V, n_w);
    if (R.y <= 0.01) return base_water;
    vec2 rd = vec2(R.x, -R.z);
    float rd2 = max(dot(rd, rd), 1e-5);
    vec2 p2 = vec2(pos.x, -pos.z);
    vec3 ref = base_water;

    for (int i = 0; i < 2; i++) {
        vec2 tw = (i == 0) ? tw1 : tw2;
        vec2 ro_t = p2 - tw;
        float tt = -dot(ro_t, rd) / rd2;
        float ht = tt * R.y;
        if (tt > 0.1 && ht > 0.0 && ht < 4.30) {
            float lat_t = length(ro_t + rd * tt);
            float flute_rip = 0.62 + 0.38 * sin(ht * 16.0 + vnoise(pos.xz * 6.5) * 5.2);
            float tb = smoothstep(0.64, 0.34, lat_t) * flute_rip;
            ref = mix(ref, srgb(ST_ink) * 0.44, tb * 0.62);
            float slit_t = smoothstep(0.095, 0.018, lat_t) * smoothstep(0.35, 0.72, ht) * smoothstep(3.55, 3.00, ht);
            ref += team_emit * slit_t * (0.28 + 0.18 * flute_rip) * fine;
        }
    }

    vec2 ro = p2 - core_xz;
    float t_hit = -dot(ro, rd) / rd2;
    float h = t_hit * R.y;
    if (t_hit > 0.02 && h > 0.0 && h < 4.75) {
        float lat = length(ro + rd * t_hit);
        float w_ob = mix(0.86, 0.04, smoothstep(0.28, 4.55, h)) * smoothstep(0.0, 0.24, h);
        float rip_x = sin(h * 16.0 + vnoise(pos.xz * 6.8) * 5.6) * 0.5 + 0.5;
        float body = smoothstep(w_ob + 0.11, w_ob - 0.08, lat);
        float facet = smoothstep(w_ob * 0.76, w_ob * 0.20, lat) * rip_x;
        float slit = smoothstep(0.15, 0.024, lat) * smoothstep(0.55, 1.12, h) * smoothstep(3.50, 2.75, h);
        ref = mix(ref, srgb(ST_ink) * 0.24, body * 0.88);
        ref = mix(ref, srgb(ST_mist) * 0.42, facet * 0.34 * fine);
        ref += mix(srgb(ST_moon), team_emit, 0.22) * slit * (0.34 + 0.44 * rip_x) * fine;
        ref += strip_col * smoothstep(0.28, 0.04, lat) * smoothstep(0.7, 1.3, h) * smoothstep(3.1, 2.1, h) * 0.09;
    }
    return ref;
}

CourtOut eval_court(vec2 p, vec4 m, float n0, float n1, float n2, float n3, float fine, float px, vec3 dust_col) {
    bool red_side = (p.x + p.y >= MAP);
    vec2 lp = red_side ? (vec2(MAP) - p) : p;
    float aa = max(px * 1.25, 0.015);
    float t = frame.sun.w;

    vec3 c_lo = srgb(ST_court_lo);
    vec3 c_mid = srgb(ST_court_mid);
    vec3 c_hi = srgb(ST_court_hi);
    vec3 c_strip = srgb(ST_court_gold);
    vec3 c_metal = srgb(ST_soot) * 1.45;
    vec3 c_cyan = srgb(ST_sanctuary_cyan);
    vec3 c_red = srgb(ST_sanctuary_red);
    vec3 team_emit = red_side ? mix(c_red, srgb(ST_moon), 0.24) : mix(srgb(ST_moon), c_cyan, 0.22);

    float cloud = (fbm(lp * 0.16) - 0.5) * 0.20 + (fbm(lp * 0.55) - 0.5) * 0.14;
    float fine_g = (fbm(lp * 2.6) - 0.5) * 0.085 + (vnoise(lp * 16.0) - 0.5) * 0.04;
    float tone = clamp(0.48 + cloud + fine_g, 0.0, 1.0);
    vec3 col = mix(c_mid * 0.90, c_hi * 1.02, tone);
    float rough = clamp(0.66 - cloud * 0.34 + fine_g * 0.38, 0.46, 0.82);
    float metal = 0.05;
    float relief = 0.05 * fine_g + 0.028 * (n3 - 0.5);
    float ao = 1.0;
    float contact_ao = 1.0;
    vec3 emit = vec3(0.0);

    vec2 dc = lp - vec2(15.49, 16.58);
    float rc = length(dc);
    vec2 df = lp - vec2(6.22, 6.22);
    float rf = length(df);

    float fwd_ang = atan(16.58 - 6.22, 15.49 - 6.22);
    float rel_a = atan(dc.y, dc.x) - fwd_ang;
    rel_a = atan(sin(rel_a), cos(rel_a));
    float d_rad_r = abs(fract((rc - 7.4) / 4.05 + 0.5) - 0.5) * 4.05;
    float d_rad_a = abs(fract(rel_a / 0.25 + 0.5) - 0.5) * 0.25 * rc;
    float in_fan = smoothstep(5.4, 6.3, rc) * smoothstep(26.5, 23.6, rc) * smoothstep(5.9, 6.7, rf);
    float bevel_r = smoothstep(0.022 + aa * 0.75, 0.004, d_rad_r) * smoothstep(1.48, 1.25, abs(rel_a));
    float bevel_a = smoothstep(0.020 + aa * 0.75, 0.004, d_rad_a);
    float slab_bevel = max(bevel_r, bevel_a) * in_fan * fine;
    col *= 1.0 - 0.095 * slab_bevel;
    relief -= 0.028 * slab_bevel;

    if (rc < 6.0) {
        float collar = smoothstep(5.16 + aa, 5.08 - aa, rc) * smoothstep(4.70 - aa, 4.74 + aa, rc);
        vec3 col_ring = mix(c_lo * 0.96, c_metal * 1.22, smoothstep(4.74, 5.14, rc));
        col = mix(col, col_ring, collar * 0.94);
        rough = mix(rough, 0.30, collar);
        metal = mix(metal, 0.64, collar);
        relief = mix(relief, 0.10, collar);

        float basin_m = smoothstep(4.74 + aa, 4.74 - aa, rc);
        if (basin_m > 0.001) {
            float ring_rip = sin(rc * 25.0 - t * 1.45) * exp(-max(rc - 0.62, 0.0) * 1.15) * 0.62;
            float micro_w = (fbm(lp * 3.4 + vec2(t * 0.12, -t * 0.09)) - 0.5) * 0.52 + (vnoise(lp * 11.5 - t * 0.35) - 0.5) * 0.26;
            float rip = ring_rip + micro_w;
            vec2 rdir = dc / max(rc, 0.05);
            float n_z_pert = (vnoise(lp * 9.5 + vec2(7.1, 3.3) + t * 0.25) - 0.5) * 0.024;
            vec3 n_w = safe_normalize(vec3(rdir.x * ring_rip * 0.052 + micro_w * 0.024, 1.0, -rdir.y * ring_rip * 0.052 + n_z_pert), vec3(0, 1, 0));

            vec3 Vw = normalize(frame.eye.xyz - v_pos);
            float fres = 0.10 + 0.90 * pow(1.0 - clamp(dot(n_w, Vw), 0.0, 1.0), 2.8);
            float grad = smoothstep(-4.6, 4.6, dc.x * 0.68 + dc.y * 0.72);
            vec3 mw = mix(srgb(ST_water_lo), srgb(ST_water_hi), 0.24 + 0.58 * grad);
            mw = mix(mw, srgb(ST_water_sheen), clamp(fres * 0.42 * (0.45 + 0.55 * grad), 0.0, 0.52));
            vec2 core_world = red_side ? (vec2(MAP) - vec2(15.49, 16.58)) : vec2(15.49, 16.58);
            vec2 tw1 = red_side ? (vec2(MAP) - vec2(17.92, 23.02)) : vec2(17.92, 23.02);
            vec2 tw2 = red_side ? (vec2(MAP) - vec2(21.75, 19.19)) : vec2(21.75, 19.19);
            mw = reflectSanctuary(v_pos, core_world, tw1, tw2, n_w, fine, mw, c_strip, team_emit);
            mw += c_strip * exp(-max(4.72 - rc, 0.0) * 3.8) * 0.16;
            mw += (red_side ? c_red * 0.035 : c_cyan * 0.020) * smoothstep(2.4, 4.7, rc) * (0.45 + 0.55 * fres);

            col = mix(col, mw, basin_m);
            rough = mix(rough, 0.028, basin_m);
            metal = mix(metal, 0.14, basin_m);
            relief = mix(relief, 0.013 * rip, basin_m);
            ao = mix(ao, mix(0.64, 1.0, smoothstep(4.74, 4.05, rc)), basin_m);
        }
        float core_rim = smoothstep(0.036 + aa, 0.008, abs(rc - 4.74));
        emit += c_strip * core_rim * 0.96;
        col = mix(col, c_strip, core_rim * 0.68);
    }

    if (rf < 8.6) {
        float back_arc = smoothstep(-0.20, 0.82, -(df.x + df.y) / max(rf * 1.414, 0.25));
        float f_collar = smoothstep(6.02 + aa, 5.94 - aa, rf) * smoothstep(5.56 - aa, 5.62 + aa, rf);
        col = mix(col, mix(c_lo * 0.96, c_metal * 1.20, smoothstep(5.60, 5.98, rf)), f_collar * 0.92);
        rough = mix(rough, 0.32, f_collar);
        metal = mix(metal, 0.58, f_collar);

        float pool_m = smoothstep(5.60 + aa, 5.60 - aa, rf);
        if (pool_m > 0.001) {
            float f_ring = sin(rf * 8.5 - t * 1.2 + (n2 - 0.5) * 2.8) * exp(-rf * 0.30) * 0.18;
            float rip = f_ring + (fbm(lp * 2.8 + vec2(t * 0.09, t * 0.07)) - 0.5) * 0.54;
            vec3 Vw = normalize(frame.eye.xyz - v_pos);
            float fres_f = 0.08 + 0.92 * pow(1.0 - clamp(Vw.y, 0.0, 1.0), 2.8);
            float grad = smoothstep(-5.2, 5.2, df.x * 0.68 + df.y * 0.72);
            vec3 mw = mix(srgb(ST_water_lo), srgb(ST_water_hi), 0.20 + 0.54 * grad);
            mw = mix(mw, srgb(ST_water_sheen), clamp(fres_f * 0.34 * (0.40 + 0.60 * grad), 0.0, 0.40));
            if (red_side) {
                float pulse = 0.90 + 0.10 * sin(t * 1.6 - rf * 0.5);
                float apse = back_arc * smoothstep(1.9, 5.55, rf);
                float streak_n = smoothstep(0.34, 0.82, fbm(lp * 1.6 + vec2(t * 0.06, -t * 0.05)) + 0.22 * f_ring);
                float streaks = apse * (0.42 + 0.58 * streak_n) + exp(-rf * 0.58) * 0.12 * back_arc;
                mw = mix(srgb(ST_ink) * 0.42, mw * 0.65, 0.52);
                mw += c_red * (0.014 + 0.085 * streaks) * pulse;
                emit += c_red * (streaks * 0.115 + max(f_ring, 0.0) * apse * 0.018) * pulse * pool_m;
            } else {
                float cloister_arc = back_arc * smoothstep(2.5, 5.55, rf);
                float calm_sheen = 0.84 + 0.16 * sin(rf * 8.5 - t * 1.1 + (n2 - 0.5) * 4.2);
                float arc_shimmer = cloister_arc * calm_sheen * (0.78 + 0.22 * n2);
                mw += c_cyan * (0.012 + 0.044 * arc_shimmer);
                emit += mix(c_cyan, srgb(ST_moon), 0.46) * (arc_shimmer * 0.062 + max(f_ring, 0.0) * smoothstep(4.2, 1.0, rf) * 0.008) * pool_m;
            }
            mw += c_strip * exp(-max(5.58 - rf, 0.0) * 3.6) * (red_side ? 0.05 : 0.12);
            col = mix(col, mw, pool_m);
            rough = mix(rough, 0.026, pool_m);
            metal = mix(metal, 0.14, pool_m);
            relief = mix(relief, 0.0045 * rip, pool_m);
            ao = mix(ao, mix(0.64, 1.0, smoothstep(5.60, 4.85, rf)), pool_m);
        }
        float f_strip = smoothstep(0.034 + aa, 0.008, abs(rf - 5.62));
        vec3 rim_col = red_side ? mix(c_red, c_strip, 0.26) : mix(c_strip, c_cyan, 0.16);
        emit += rim_col * f_strip * (red_side ? 0.78 : 0.72);
        col = mix(col, rim_col, f_strip * 0.60);

        if (red_side) {
            float cit_bounce = smoothstep(8.2, 5.6, rf) * smoothstep(5.55, 5.75, rf) * back_arc;
            emit += c_red * cit_bounce * 0.08;
        }
    }

    vec2 dt1 = lp - vec2(17.92, 23.02), dt2 = lp - vec2(21.75, 19.19);
    float sq_tw = min(max(abs(dt1.x), abs(dt1.y)), max(abs(dt2.x), abs(dt2.y)));
    if (sq_tw < 1.30) contact_ao *= mix(0.76, 1.0, smoothstep(0.72, 1.24, sq_tw));

    float base_edge = smoothstep(0.28, 0.82, m.y);
    float dust = smoothstep(0.46, 0.12, m.y) * smoothstep(-0.06, 0.24, n1 - 0.32) * smoothstep(7.2, 12.5, rc);
    col = mix(col, dust_col, dust * 0.58);
    rough = mix(rough, 0.94, dust * 0.58);
    col *= contact_ao;

    return CourtOut(col, base_edge, rough, metal, relief, ao, emit);
}

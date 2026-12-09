// Highland sanctuary court: moonlit bluestone ashlar, core radial plaza, fountain steps,
// three ceremonial causeways, plinth collars, ramp stairs and moss-filled joints.
struct CourtOut {
    vec3 col;
    float pave;
    float rough;
    float relief;
    float ao;
};

// Non-uniform staggered ashlar slabs: returns (seam 0..1, bevel 0..1, slab_id 0..1).
vec3 ashlar(vec2 q, vec2 cell, float seed, float aa) {
    vec2 w = q + vec2(vnoise(q * 0.9 + seed) - 0.5, vnoise(q * 0.9 + seed + 19.0) - 0.5) * 0.14;
    float ry = w.y / cell.y;
    float r0 = floor(ry), fy = ry - r0;
    float yb = (h21(vec2(r0, seed + 3.0)) - 0.5) * 0.22;
    float yt = 1.0 + (h21(vec2(r0 + 1.0, seed + 3.0)) - 0.5) * 0.22;
    float row = fy < yb ? r0 - 1.0 : (fy > yt ? r0 + 1.0 : r0);
    float y0 = row + (h21(vec2(row, seed + 3.0)) - 0.5) * 0.22;
    float y1 = row + 1.0 + (h21(vec2(row + 1.0, seed + 3.0)) - 0.5) * 0.22;
    float dy = min(ry - y0, y1 - ry) * cell.y;

    float span = cell.x * (0.82 + 0.50 * h21(vec2(row, seed + 7.0)));
    float shift = h21(vec2(row, seed + 13.0)) * 7.3;
    float rx = (w.x + shift) / span;
    float c0 = floor(rx), fx = rx - c0;
    float xl = (h21(vec2(c0, row * 17.0 + seed)) - 0.5) * 0.36;
    float xr = 1.0 + (h21(vec2(c0 + 1.0, row * 17.0 + seed)) - 0.5) * 0.36;
    float col = fx < xl ? c0 - 1.0 : (fx > xr ? c0 + 1.0 : c0);
    float x0 = col + (h21(vec2(col, row * 17.0 + seed)) - 0.5) * 0.36;
    float x1 = col + 1.0 + (h21(vec2(col + 1.0, row * 17.0 + seed)) - 0.5) * 0.36;
    float dx = min(rx - x0, x1 - rx) * span;

    float d_edge = min(dx, dy);
    float gap = 0.022 + 0.014 * vnoise(w * 2.4 + seed);
    float seam = smoothstep(gap, gap + aa + 0.028, d_edge);
    float bevel = smoothstep(gap + 0.03, gap + 0.22, d_edge);
    float id = h21(vec2(col + 31.0, row * 23.0 + seed));
    return vec3(seam, bevel, id);
}

void pick_seg(vec2 q, vec2 a, vec2 b, float s0, inout vec2 best) {
    vec2 d = b - a;
    float l2 = dot(d, d);
    float l = sqrt(l2);
    float t = clamp(dot(q - a, d) / l2, 0.0, 1.0);
    float e = length(q - a - d * t);
    if (e < best.y) best = vec2(s0 + t * l, e);
}

// Plinth collar tracking closest structure in actual metres.
void check_plinth(vec2 q, vec2 c, float rad, float is_bar, inout float best_d, inout float best_r, inout float best_bar, inout float best_ang) {
    vec2 d = q - c;
    float dist = length(d);
    if (dist / rad < best_d / best_r) {
        best_d = dist;
        best_r = rad;
        best_bar = is_bar;
        best_ang = atan(d.y, d.x);
    }
}

CourtOut eval_court(vec2 p, vec4 m, float n0, float n1, float n2, float n3, float fine, float px, vec3 moss) {
    bool red_side = (p.x + p.y >= MAP);
    vec2 lp = red_side ? (vec2(MAP) - p) : p;
    float aa = max(px * 1.45, 0.026);

    vec3 c_lo = srgb(ST_court_lo) * 0.88;
    vec3 c_mid = srgb(ST_court_mid) * 0.86;
    vec3 c_hi = srgb(ST_court_hi) * 0.84;
    vec3 c_trim = srgb(ST_court_trim) * 0.78;
    vec3 c_gold = srgb(ST_court_gold) * 0.88;
    vec3 c_dust = srgb(ST_kiln) * 0.82;
    vec3 c_joint = c_lo * 0.60;

    // A. Quiet bluestone courtyard field rotated along the 45-degree base axis.
    vec2 ax = vec2(lp.x + lp.y, lp.y - lp.x) * 0.70711;
    vec3 st_f = ashlar(ax, vec2(2.35, 1.55), 51.0, aa);
    vec2 dab_at;
    vec3 db = dabs(ax, vec2(4.6, 1.4), 53.0, dab_at);
    float tone_f = clamp(0.24 + 0.64 * st_f.z + (n1 - 0.5) * 0.24 + db.x * (db.y - 0.5) * 0.16, 0.0, 1.0);
    vec3 col = mix(c_lo, c_mid, tone_f);
    col = mix(col, c_dust, smoothstep(0.45, 0.85, n0 * 0.6 + n1 * 0.4) * 0.15);
    col *= 1.0 + 0.05 * (1.0 - st_f.y) * st_f.x;
    float crack = step(0.85, st_f.z) * smoothstep(0.032, 0.0, abs(vnoise(ax * 2.1 + st_f.z * 17.0) - 0.5)) * fine;
    col *= 1.0 - 0.22 * crack;
    col = mix(c_joint, col, st_f.x);

    float seam = st_f.x;
    float fs2 = st_f.x * st_f.x;
    float rough = mix(0.95, 0.88 - 0.10 * st_f.z, st_f.x);
    float relief = 0.34 * st_f.x + (0.14 * st_f.z + 0.08 * (1.0 - st_f.y) - 0.12 * crack) * fs2;
    float ao = mix(0.76, 1.0, st_f.x);
    float contact_ao = 1.0;

    // Precompute Core and Fountain radii for clean crisp transitions between layers.
    vec2 dc = lp - vec2(15.49, 16.58);
    float rc = length(dc);
    float rc_w = rc + (vnoise(lp * 1.35) - 0.5) * 0.12;
    float rf = length(lp - vec2(6.22, 6.22));
    float rf_w = rf + (vnoise(lp * 1.6) - 0.5) * 0.08;

    // B. Core Sanctuary Plaza around C_CORE = (15.49, 16.58).
    vec2 dcr = vec2(dc.x + dc.y, dc.y - dc.x) * 0.70711;
    float ac = atan(dcr.y, dcr.x);
    float join_c = smoothstep(3.12, 2.85, abs(ac));
    if (rc < 14.8) {
        float plaza_m = smoothstep(10.65 + aa, 10.65 - aa, rc_w);
        if (plaza_m > 0.001) {
            float ring_i = rc_w < 4.3 ? 0.0 : rc_w < 6.5 ? 1.0 : rc_w < 8.8 ? 2.0 : 3.0;
            float r_in = ring_i < 0.5 ? 2.4 : ring_i < 1.5 ? 4.3 : ring_i < 2.5 ? 6.5 : 8.8;
            float r_out = ring_i < 0.5 ? 4.3 : ring_i < 1.5 ? 6.5 : ring_i < 2.5 ? 8.8 : 10.65;
            float r_seam = smoothstep(0.025, 0.025 + aa + 0.022, min(rc_w - r_in, r_out - rc_w));

            float segs = 12.0 + ring_i * 6.0;
            float au = (ac + 3.14159) / 6.28318 * segs + h21(vec2(ring_i, 19.0)) * 3.1;
            float a_id = floor(au);
            float a_off = (h21(vec2(a_id, ring_i * 7.0 + 3.0)) - 0.5) * 0.24;
            float a_dist = (0.5 - abs(fract(au + a_off) - 0.5)) * (6.28318 / segs) * rc;
            float a_seam = mix(1.0, smoothstep(0.024, 0.024 + aa + 0.022, a_dist), join_c);

            float p_seam = min(r_seam, a_seam);
            float ps2 = p_seam * p_seam;
            float sid = h21(vec2(a_id, ring_i * 11.0 + 5.0));
            float p_tone = clamp(0.28 + 0.30 * sid + 0.16 * n2 + db.x * (db.y - 0.5) * 0.16, 0.0, 1.0);
            vec3 p_col = mix(c_mid, c_hi, p_tone);
            p_col = mix(p_col, c_dust, smoothstep(0.5, 0.85, n1) * 0.12);
            p_col = mix(c_joint, p_col, p_seam);

            col = mix(col, p_col, plaza_m);
            seam = mix(seam, p_seam, plaza_m);
            rough = mix(rough, mix(0.94, 0.78 - 0.10 * sid, p_seam), plaza_m);
            relief = mix(relief, 0.38 * p_seam + 0.12 * sid * ps2, plaza_m);
            ao = mix(ao, mix(0.76, 1.0, p_seam), plaza_m);
        }
        // Core pedestal contact shadow & inner/outer rings (contact_ao only).
        contact_ao *= mix(0.68, 1.0, smoothstep(2.0, 2.85, rc));
        float wear_g = smoothstep(0.28, 0.52, vnoise(lp * 0.8 + 7.0));
        float gold_r = smoothstep(0.055 + aa, 0.015, abs(rc_w - 3.65)) * wear_g;
        col = mix(col, c_gold, gold_r * 0.80);
        rough = mix(rough, 0.68, gold_r * 0.8);
        relief += gold_r * 0.12;

        float trim_in = smoothstep(0.14 + aa, 0.08, abs(rc_w - 4.30)) * smoothstep(0.22, 0.46, vnoise(lp * 0.7 + 17.0));
        col = mix(col, c_trim * 0.84, trim_in * 0.78);
        relief += trim_in * 0.10;

        float out_fnt_clr = smoothstep(9.65 - aa, 9.65 + aa, rf_w);
        float outer_w = abs(rc_w - 10.45);
        float cut_o = smoothstep(0.02, 0.07, 0.5 - abs(fract(ac * 4.2 + 0.5) - 0.5));
        float outer_r = smoothstep(0.24 + aa, 0.16, outer_w) * mix(0.55, 1.0, cut_o) * smoothstep(0.25, 0.52, n1) * out_fnt_clr;
        col = mix(col, c_trim * 0.82, outer_r * 0.78);
        relief += outer_r * 0.14;
        contact_ao *= 1.0 - 0.20 * smoothstep(0.16, 0.0, abs(outer_w - 0.28)) * out_fnt_clr;

        // Broken crescent arcs facing mid and side lanes.
        float br = vnoise(vec2(ac * 4.5, rc * 6.0));
        float arc_wav = rc + (vnoise(lp * 0.55) - 0.5) * 0.55 + (br - 0.5) * 0.14;
        float arc_sect = smoothstep(1.40, 1.10, abs(ac)) * step(0.40, vnoise(vec2(ac * 2.6, 4.0)));
        float arc_m = smoothstep(0.28 + aa, 0.16, abs(arc_wav - 12.6)) * arc_sect;
        float shard_id = h21(vec2(floor(ac * 11.0), 7.0));
        float shard_cut = smoothstep(0.03, 0.09, 0.5 - abs(fract(ac * 11.0) - 0.5)) * step(0.26, shard_id);
        float arc_k = arc_m * shard_cut;
        col = mix(col, c_trim * (0.76 + 0.18 * shard_id), arc_k * 0.76);
        contact_ao *= 1.0 - 0.18 * smoothstep(0.38, 0.22, abs(arc_wav - 12.6)) * (1.0 - arc_k) * arc_sect;
        relief += arc_k * 0.16;
    }

    // C. Fountain terrace and 4 concentric curved stone steps around C_FNT = (6.22, 6.22).
    if (rf < 9.85) {
        float top_m = smoothstep(6.45 + aa, 6.45 - aa, rf_w);
        if (top_m > 0.001) {
            vec3 f_col = mix(c_lo, c_mid, 0.44 + 0.18 * n2 + 0.08 * n3);
            float f_rim = smoothstep(0.14 + aa, 0.06, abs(rf_w - 6.20));
            float f_gold = smoothstep(0.05 + aa, 0.015, abs(rf_w - 5.65)) * smoothstep(0.25, 0.5, n1);
            f_col = mix(f_col, c_trim * 0.86, f_rim * 0.75);
            f_col = mix(f_col, c_gold, f_gold * 0.78);
            col = mix(col, f_col, top_m);
            rough = mix(rough, 0.68, top_m);
            relief = mix(relief, 0.44 + f_rim * 0.14, top_m);
            seam = mix(seam, 1.0, top_m);
            ao = mix(ao, 1.0, top_m);
        }
        float step_m = smoothstep(6.45 - aa, 6.45 + aa, rf_w) * smoothstep(9.65 + aa, 9.65 - aa, rf_w);
        if (step_m > 0.001) {
            float su = (rf_w - 6.45) / 0.80;
            float sf = fract(su);
            float riser = smoothstep(0.16, 0.02, sf) + smoothstep(0.92, 0.99, sf);
            float wear = smoothstep(0.70, 0.90, sf) * smoothstep(0.98, 0.91, sf);
            float rad_j = smoothstep(0.03, 0.07, 0.5 - abs(fract(atan(lp.y - 6.22, lp.x - 6.22) * 3.8 + floor(su) * 0.37) - 0.5));
            float step_prof = smoothstep(0.0, 0.14, sf) * (1.0 - smoothstep(0.86, 1.0, sf));
            vec3 s_col = mix(c_mid, c_hi, 0.25 + 0.40 * wear + 0.15 * n2);
            s_col = mix(c_joint, s_col, rad_j);
            s_col *= 1.0 - 0.32 * clamp(riser, 0.0, 1.0);
            col = mix(col, s_col, step_m);
            contact_ao *= mix(1.0, 1.0 - 0.28 * clamp(riser, 0.0, 1.0), step_m);
            relief = mix(relief, step_prof * 0.42 * rad_j, step_m);
            rough = mix(rough, mix(0.86, 0.70, wear), step_m);
            seam = mix(seam, rad_j, step_m);
            ao = mix(ao, mix(0.76, 1.0, rad_j), step_m);
        }
    }

    // D. Three Ceremonial Causeways aligned with sim/map.zig.
    vec2 best_cw = vec2(0.0, 99.0);
    float cw_hw = 2.35;
    vec2 b_mid = vec2(0.0, 99.0);
    pick_seg(lp, vec2(15.49, 16.58), vec2(45.2, 45.2), 0.0, b_mid);
    if (b_mid.y / 2.65 < best_cw.y / cw_hw) { best_cw = b_mid; cw_hw = 2.65; }

    vec2 b_top = vec2(0.0, 99.0);
    pick_seg(lp, vec2(15.49, 16.58), vec2(12.6, 28.0), 0.0, b_top);
    pick_seg(lp, vec2(12.6, 28.0), vec2(11.71, 35.80), 11.8, b_top);
    pick_seg(lp, vec2(11.71, 35.80), vec2(11.63, 42.89), 19.6, b_top);
    pick_seg(lp, vec2(11.63, 42.89), vec2(12.0, 53.0), 26.7, b_top);
    if (b_top.y / 2.35 < best_cw.y / cw_hw) { best_cw = b_top; cw_hw = 2.35; }

    vec2 b_bot = vec2(0.0, 99.0);
    pick_seg(lp, vec2(15.49, 16.58), vec2(27.5, 13.0), 0.0, b_bot);
    pick_seg(lp, vec2(27.5, 13.0), vec2(34.60, 12.42), 12.5, b_bot);
    pick_seg(lp, vec2(34.60, 12.42), vec2(42.74, 12.58), 20.6, b_bot);
    pick_seg(lp, vec2(42.74, 12.58), vec2(53.0, 12.0), 28.8, b_bot);
    if (b_bot.y / 2.35 < best_cw.y / cw_hw) { best_cw = b_bot; cw_hw = 2.35; }

    float cw_mask = smoothstep(cw_hw + aa, cw_hw - aa, best_cw.y) * smoothstep(10.65 - aa, 10.65 + aa, rc_w) * smoothstep(9.65 - aa, 9.65 + aa, rf_w);
    if (cw_mask > 0.001) {
        vec3 cw_st = ashlar(vec2(best_cw.x, best_cw.y), vec2(1.15, 1.85), 67.0, aa);
        float cs2 = cw_st.x * cw_st.x;
        float t_u = clamp(best_cw.y / cw_hw, 0.0, 1.0);
        vec3 cw_col = mix(c_hi * 0.96, c_mid, smoothstep(0.15, 0.85, t_u)) * (0.90 + 0.16 * cw_st.z + db.x * (db.y - 0.5) * 0.12);
        cw_col = mix(cw_col, c_dust, smoothstep(0.45, 0.85, n0 * 0.6 + n1 * 0.4) * 0.14);
        cw_col = mix(c_joint, cw_col, cw_st.x);

        // Weathered segmented curbstones along causeway edges.
        float curb_band = smoothstep(0.24 + aa, 0.16, abs(best_cw.y - (cw_hw - 0.30)));
        float curb_blk = h21(vec2(floor(best_cw.x / 1.4), cw_hw * 3.0));
        float curb_gap = smoothstep(0.02, 0.07, 0.5 - abs(fract(best_cw.x / 1.4) - 0.5));
        float curb_m = curb_band * curb_gap * step(0.26, curb_blk) * smoothstep(0.32, 0.58, n2);
        vec3 curb_col = mix(c_hi, c_trim, 0.42) * (0.86 + 0.14 * curb_blk);
        cw_col = mix(cw_col, curb_col, curb_m * 0.80);

        float cw_seam = min(cw_st.x, mix(1.0, curb_gap, curb_band));
        col = mix(col, cw_col, cw_mask);
        seam = mix(seam, cw_seam, cw_mask);
        rough = mix(rough, mix(0.68, 0.80, t_u), cw_mask);
        relief = mix(relief, 0.38 * cw_st.x + 0.10 * cw_st.z * cs2 + 0.16 * curb_m, cw_mask);
        ao = mix(ao, mix(0.76, 1.0, cw_seam), cw_mask);
    }
    float cw_outer = smoothstep(0.24, 0.0, abs(best_cw.y - (cw_hw + 0.04))) * smoothstep(10.65 - aa, 10.65 + aa, rc_w) * smoothstep(9.65 - aa, 9.65 + aa, rf_w);
    contact_ao *= 1.0 - 0.20 * cw_outer;

    // E. 8 Structure Plinth Collars cut cleanly in metres with 100% opaque replacement.
    float pl_d = 99.0, pl_r = 1.0, pl_bar = 0.0, pl_ang = 0.0;
    check_plinth(lp, vec2(21.74, 18.08), 2.55, 0.0, pl_d, pl_r, pl_bar, pl_ang);
    check_plinth(lp, vec2(17.42, 22.68), 2.55, 0.0, pl_d, pl_r, pl_bar, pl_ang);
    check_plinth(lp, vec2(11.63, 42.89), 2.65, 0.0, pl_d, pl_r, pl_bar, pl_ang);
    check_plinth(lp, vec2(36.56, 36.97), 2.65, 0.0, pl_d, pl_r, pl_bar, pl_ang);
    check_plinth(lp, vec2(42.74, 12.58), 2.65, 0.0, pl_d, pl_r, pl_bar, pl_ang);
    check_plinth(lp, vec2(11.71, 35.80), 3.15, 1.0, pl_d, pl_r, pl_bar, pl_ang);
    check_plinth(lp, vec2(31.99, 32.08), 3.15, 1.0, pl_d, pl_r, pl_bar, pl_ang);
    check_plinth(lp, vec2(34.60, 12.42), 3.15, 1.0, pl_d, pl_r, pl_bar, pl_ang);
    if (pl_d < pl_r + 0.35) {
        float outer_mask = smoothstep(pl_r + aa, pl_r - aa, pl_d);
        float in_seam = smoothstep(0.025, 0.025 + aa + 0.02, abs(pl_d - (pl_r - 0.55)));
        float out_seam = smoothstep(0.025, 0.025 + aa + 0.02, abs(pl_d - pl_r));
        float rad_j = smoothstep(0.025, 0.025 + aa * 0.6 + 0.02, (0.5 - abs(fract(pl_ang * 1.91) - 0.5)) * max(pl_d, 0.5) * 0.45);
        float p_seam = min(min(in_seam, out_seam), mix(1.0, rad_j, step(pl_r - 0.55, pl_d)));
        float rad_c = h21(vec2(floor(pl_ang * 1.91), pl_r));
        float edge_lip = smoothstep(0.12, 0.02, abs(pl_d - (pl_r - 0.08))) * smoothstep(0.28, 0.55, n1);

        vec3 p_col = mix(c_lo, c_mid, 0.55 + 0.22 * rad_c);
        p_col = mix(p_col, c_hi * 0.92, edge_lip * 0.45);
        p_col = mix(c_lo * 0.58, p_col, p_seam);
        float g_groove = pl_bar * smoothstep(0.04 + aa * 0.3, 0.01, abs(pl_d - (pl_r - 0.55))) * smoothstep(0.32, 0.58, n2);
        p_col = mix(p_col, c_gold * 0.85, g_groove * 0.55);

        col = mix(col, p_col, outer_mask);
        seam = mix(seam, p_seam, outer_mask);
        ao = mix(ao, mix(0.76, 1.0, p_seam), outer_mask);
        contact_ao *= 1.0 - 0.24 * smoothstep(0.16, 0.0, abs(pl_d - pl_r)) * smoothstep(pl_r + 0.25, pl_r - 0.15, pl_d);
        contact_ao *= mix(0.62, 1.0, smoothstep(pl_r * 0.42, pl_r * 0.68, pl_d));
        relief = mix(relief, 0.36 * p_seam + 0.10 * edge_lip * p_seam, outer_mask);
        rough = mix(rough, mix(0.92, 0.74, p_seam), outer_mask);
    }

    // F. Three Ramp Stair Thresholds with crisp edges and sharp weathering cutouts.
    float ramp_m = 0.0, ramp_s = 0.0, ramp_len = 4.8;
    float rm_top = smoothstep(48.0 - aa, 48.0 + aa, lp.y) * smoothstep(52.8 + aa, 52.8 - aa, lp.y) * smoothstep(3.6 + aa, 3.6 - aa, abs(lp.x - 12.0));
    if (rm_top > ramp_m) { ramp_m = rm_top; ramp_s = lp.y - 48.0; }
    float rm_bot = smoothstep(48.0 - aa, 48.0 + aa, lp.x) * smoothstep(52.8 + aa, 52.8 - aa, lp.x) * smoothstep(3.6 + aa, 3.6 - aa, abs(lp.y - 12.0));
    if (rm_bot > ramp_m) { ramp_m = rm_bot; ramp_s = lp.x - 48.0; }
    float ms = (lp.x + lp.y) * 0.70711, ma = abs(lp.x - lp.y) * 0.70711;
    float rm_mid = smoothstep(56.8 - aa, 56.8 + aa, ms) * smoothstep(63.0 + aa, 63.0 - aa, ms) * smoothstep(3.6 + aa, 3.6 - aa, ma);
    if (rm_mid > ramp_m) { ramp_m = rm_mid; ramp_s = ms - 56.8; ramp_len = 6.2; }

    float step_relief = 0.0;
    if (ramp_m > 0.001) {
        float rt = clamp(ramp_s / ramp_len, 0.0, 1.0);
        float su = ramp_s / 0.78 + (n2 - 0.5) * 0.16;
        float sf = fract(su);
        float riser = smoothstep(0.16, 0.02, sf) + smoothstep(0.92, 0.99, sf);
        float wear = smoothstep(0.68, 0.90, sf) * smoothstep(0.98, 0.90, sf);
        float broken_step = smoothstep(0.0, aa * 2.5, n1 - rt * 0.58);
        float rm = ramp_m * broken_step;
        float step_prof = smoothstep(0.0, 0.14, sf) * (1.0 - smoothstep(0.86, 1.0, sf));
        vec3 rs_col = mix(c_mid, c_hi, 0.30 + 0.40 * wear) * (1.0 - 0.34 * clamp(riser, 0.0, 1.0));
        col = mix(col, rs_col, rm);
        seam = mix(seam, step_prof, rm);
        ao = mix(ao, mix(0.84, 1.0, step_prof), rm);
        contact_ao *= mix(1.0, 1.0 - 0.28 * clamp(riser, 0.0, 1.0), rm);
        step_relief = step_prof * rm;
        relief = mix(relief, 0.40 * step_relief, rm);
        rough = mix(rough, mix(0.86, 0.70, wear), rm);
    }

    // G. Moss creeping through joints, spreading over quiet wing corners & walls.
    float wall_near = smoothstep(5.8, 0.7, m.w + (n1 - 0.5) * 2.2);
    float away_cw = 1.0 - cw_mask * 0.85;
    float corner_moss = smoothstep(0.46, 0.72, n0 * 0.55 + n1 * 0.45 + (1.0 - seam) * 0.22) * smoothstep(11.5, 16.0, rc);
    float moss_k = clamp((wall_near * 0.68 + (1.0 - seam) * 0.56 + corner_moss * 0.52) * away_cw * smoothstep(0.28, 0.58, n1 * 0.55 + n2 * 0.45), 0.0, 0.88);
    col = mix(col, moss, moss_k);
    rough = mix(rough, 0.95, moss_k);
    relief = mix(relief, 0.14, moss_k * 0.6);

    if (red_side) {
        float edge_ash = clamp((1.0 - seam) * 0.4 + wall_near * 0.5, 0.0, 1.0) * 0.12;
        col = mix(col, srgb(ST_ash_lo), edge_ash);
    }

    float pave = smoothstep(0.36, 0.52, m.y + (n2 - 0.5) * 0.30 + step_relief * 0.25);
    return CourtOut(col, pave, rough, relief, ao * contact_ao);
}

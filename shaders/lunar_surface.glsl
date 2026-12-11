layout(set = 0, binding = 8) uniform sampler2DArray lunar_atlas;
const float ATLAS_MIN = -84.0;
const float ATLAS_SPAN = 316.0;

vec2 atlasUV(vec2 p) {
    return clamp((p - vec2(ATLAS_MIN)) / ATLAS_SPAN, vec2(0.001), vec2(0.999));
}

float lunarDisp(vec2 p) {
    vec2 o = max(max(-p, p - MAP), vec2(0.0));
    float out_m = smoothstep(0.0, 1.5, length(o));
    if (out_m <= 0.0) return 0.0;
    float raw = textureLod(lunar_atlas, vec3(atlasUV(p), 1.0), 0.0).b * 8.0 - 4.0;
    return raw * out_m;
}

float lunarHeight(vec2 p) {
    return floor_h(p) + lunarDisp(p);
}

#ifndef LUNAR_VERT

struct LunarSample {
    vec3 albedo;
    vec3 normal;
    float rough;
    float ao;
    float relief;
    float wet_silt;
    float trk_rut;
};

LunarSample evalLunarRegolith(
    vec2 p, vec4 m, vec2 wb, float n0, float n1, float n2, float n3, float grit_hi, float fine, float out_m
) {
    vec2 auv = atlasUV(p);
    vec4 t0 = texture(lunar_atlas, vec3(auv, 0.0));
    vec4 t1 = texture(lunar_atlas, vec3(auv, 1.0));

    float nx = t1.r * 2.0 - 1.0;
    float ny = t1.g * 2.0 - 1.0;
    float nz = sqrt(max(1.0 - nx * nx - ny * ny, 0.08));
    vec3 atlas_n = safe_normalize(vec3(nx, nz, -ny), vec3(0, 1, 0));

    float macro_tone = clamp(0.50 + (n0 - 0.5) * 0.22 + (n1 - 0.5) * 0.22 + (n2 - 0.5) * 0.14, 0.0, 1.0);
    vec3 reg = mix(srgb(frame.moss_lo.rgb), srgb(frame.moss_hi.rgb), macro_tone);
    reg *= mix(0.60, 1.40, t0.r);

    float rim_grit = clamp(t1.a * mix(0.50, 0.64, out_m) + smoothstep(0.60, 0.90, grit_hi) * 0.24 * (0.45 + 0.55 * t1.a), 0.0, 0.78);
    reg = mix(reg, srgb(frame.litter.rgb) * mix(1.0, 1.12, out_m), rim_grit);
    float rough = mix(0.90, 0.98, clamp(t1.a * 0.65 + grit_hi * 0.35, 0.0, 1.0));

    float trk_rut = smoothstep(0.49, 0.14, t0.g);
    float trk_berm = smoothstep(0.51, 0.86, t0.g);
    reg *= mix(1.0, 0.60, trk_rut);
    reg = mix(reg, srgb(frame.litter.rgb) * 1.14, trk_berm * 0.40);
    rough = mix(rough, 0.82, trk_rut * 0.55);

    float ao = mix(0.28, 1.0, t0.b);
    reg *= mix(0.64, 1.0, t0.b);
    reg *= mix(1.0, 1.08, out_m * smoothstep(0.42, 0.78, t0.b));

    float relief = (n2 - 0.5) * 0.18 + (n3 - 0.5) * 0.14 + (grit_hi - 0.5) * 0.20 * (0.65 + 0.55 * t1.a);
    relief += trk_berm * 0.24 - trk_rut * (0.24 + (grit_hi - 0.5) * 0.06);

    float shore_prox = smoothstep(2.4, 0.0, wb.x) * step(-0.6, wb.x) * 0.42;
    float wet_silt = clamp(t0.a + shore_prox, 0.0, 1.0) * (1.0 - m.y);

    return LunarSample(reg, atlas_n, rough, ao, relief, wet_silt, trk_rut);
}

vec3 blendGroundNormal(vec3 gn, vec3 an, float out_m, float weight) {
    vec3 a = safe_normalize(mix(vec3(0, 1, 0), an, weight), vec3(0, 1, 0));
    vec3 rnm = safe_normalize(vec3(gn.x * a.y + a.x * gn.y, gn.y * a.y, gn.z * a.y + a.z * gn.y), gn);
    vec3 ext = safe_normalize(mix(gn, a, 0.88), gn);
    return safe_normalize(mix(rnm, ext, out_m), gn);
}

void applyWallDustDrift(
    float eff_w, float pave, float wb_x, float outside_perim,
    float n1, float n2, float grit_hi,
    inout vec3 base, inout float rough, inout float metal, inout float relief
) {
    float drift_reach = mix(2.1, 3.0, outside_perim);
    float wind_var = (n1 - 0.5) * 1.15 + (n2 - 0.5) * 0.55;
    float near_foot = smoothstep(drift_reach, 0.08, eff_w + wind_var) * smoothstep(-0.55, -0.05, eff_w);
    float dry_ok = smoothstep(0.4, 2.0, wb_x) * (1.0 - pave * 0.92);
    float drift = clamp(near_foot * dry_ok * (0.48 + 0.52 * smoothstep(0.25, 0.78, n1 + (n2 - 0.5) * 0.4)), 0.0, 0.78);
    if (drift <= 0.005) return;
    vec3 dust_col = mix(srgb(frame.moss_hi.rgb), srgb(frame.litter.rgb), clamp(0.46 + (grit_hi - 0.5) * 0.28 + outside_perim * 0.14, 0.0, 1.0));
    base = mix(base, dust_col, drift * 0.42);
    rough = mix(rough, 0.96, drift * 0.85);
    metal *= 1.0 - drift * 0.80;
    relief = mix(relief, (n2 - 0.5) * 0.12 + (grit_hi - 0.5) * 0.08 + near_foot * 0.10, drift * 0.45);
}

struct RoadOut {
    vec3 col;
    float mask;
    float rough;
    float metal;
    float relief;
};

RoadOut evalRoad(
    vec2 p, vec4 m, vec2 wb, Road rd, float raw_w,
    float n0, float n1, float n2, float n3, float grit_hi, float fine, float px, float trk_rut
) {
    float away = abs(rd.a);
    float fort_road = smoothstep(-2.4, -0.3, raw_w);
    if (away >= 9.4 || m.y >= 0.99 || fort_road <= 0.001) return RoadOut(vec3(0.0), 0.0, 0.80, 0.0, 0.0);

    float wide = 6.6;
    float v_lane = away / wide;
    float aa = max(px * 1.1, 0.018);
    float lane_vis = smoothstep(0.50, 0.06, px);

    float slab_id = floor(rd.s / 8.0);
    float slab_var = (h21(vec2(slab_id, rd.seed)) - 0.5) * 0.082;
    vec3 path = mix(srgb(frame.road_hi.rgb), srgb(frame.road_mid.rgb), smoothstep(0.20, 0.78, v_lane));
    path = mix(path, srgb(frame.road_lo.rgb), smoothstep(0.78, 0.98, v_lane));
    path *= 0.99 + slab_var + (n0 - 0.5) * 0.11 + (n1 - 0.5) * 0.08 + (n3 - 0.5) * 0.045;

    float wear_t = exp(-pow((away - 1.55) / 0.85, 2.0)) * (0.72 + 0.28 * n1) * smoothstep(0.65, 0.15, m.y);
    path *= 1.0 - 0.052 * wear_t;

    float d_joint = abs(fract(rd.s / 8.0) - 0.5) * 8.0;
    float joint = smoothstep(0.045 + aa * 1.15, 0.006, d_joint) * lane_vis * smoothstep(0.84, 0.68, v_lane);
    float joint_lip = smoothstep(0.095 + aa * 1.2, 0.032, abs(d_joint - 0.055)) * lane_vis * smoothstep(0.82, 0.68, v_lane);
    path *= 1.0 - 0.14 * joint;
    path += srgb(ST_mist) * 0.012 * joint_lip;

    float curb_ok = smoothstep(0.55, 0.12, m.y) * smoothstep(0.8, 2.8, wb.x) * smoothstep(-1.2, 0.3, raw_w);
    float d_curb = abs(away - 5.25);
    float curb_seam = smoothstep(0.052 + aa * 1.0, 0.008, d_curb) * curb_ok * lane_vis;
    float curb_coping = smoothstep(5.28, 5.42, away) * smoothstep(5.96, 5.74, away) * curb_ok;
    path = mix(path, srgb(ST_court_hi) * 1.04, curb_coping * 0.36);
    path *= 1.0 - 0.17 * curb_seam;

    float dust_drift = smoothstep(0.76, 1.03, v_lane + (n1 - 0.5) * 0.24 + (n2 - 0.5) * 0.12);
    float lane = smoothstep(1.03, 0.90, v_lane + (n1 - 0.5) * 0.10)
        * smoothstep(0.0, 0.08, m.x + 0.18 * smoothstep(1.6, 2.4, raw_w) * smoothstep(8.2, 6.6, away))
        * smoothstep(0.94, 0.36, m.y) * fort_road;
    lane *= 1.0 - dust_drift * 0.50 - trk_rut * 0.10 * smoothstep(0.45, 0.85, v_lane);

    float rough = clamp(mix(0.75, 0.86, dust_drift) - 0.13 * wear_t - 0.05 * curb_coping, 0.54, 0.92);
    float metal = 0.04 + 0.02 * curb_coping;
    float relief = (n3 - 0.5) * 0.045 + (grit_hi - 0.5) * 0.030 - 0.075 * joint + 0.055 * curb_coping - 0.065 * curb_seam;
    return RoadOut(path, clamp(lane, 0.0, 1.0), rough, metal, relief);
}

vec4 evalRiverWater(vec2 p, vec3 v_pos, vec4 m, vec2 wb, float fine) {
    float t = frame.sun.w;
    float depth = smoothstep(0.25, -3.2, wb.x);
    float shore = smoothstep(-1.15, 0.12, wb.x);

    vec2 flow = vec2(t * 0.10, -t * 0.08);
    float w1 = fbm(p * 0.85 + flow);
    float w2 = fbm(p * 2.35 - flow * 1.35 + vec2(3.7, 1.9));
    float w3 = vnoise(p * 7.5 + flow * 2.6);
    float w4 = vnoise(p * 7.5 + vec2(5.1, 2.3) - flow * 2.3);

    float d_drg = length(p - vec2(98.0, 46.0));
    float d_bar = length(p - vec2(49.0, 102.0));
    float d_pit = min(d_drg, d_bar);
    vec2 pit_c = (d_drg < d_bar) ? vec2(98.0, 46.0) : vec2(49.0, 102.0);
    vec2 pit_dir = (p - pit_c) / max(d_pit, 0.05);
    float pit_basin = smoothstep(8.2, 1.6, d_pit);
    float pit_env = exp(-max(d_pit - 0.7, 0.0) * 0.25) * smoothstep(11.5, 4.5, d_pit);
    float pit_rip = sin(d_pit * 3.8 - t * 1.7 + (w1 - 0.5) * 3.0) * pit_env;

    vec2 g_n = vec2(w1 - 0.5, w2 - 0.5) * 0.044 + vec2(w3 - 0.5, w4 - 0.5) * 0.016 * fine;
    g_n += pit_dir * pit_rip * 0.026;
    vec3 n = safe_normalize(vec3(g_n.x, 1.0, -g_n.y), vec3(0, 1, 0));

    vec3 V = normalize(frame.eye.xyz - v_pos);
    float nv = clamp(dot(n, V), 0.0, 1.0);
    float fres = 0.08 + 0.92 * pow(1.0 - nv, 3.0);
    float open_center = max(smoothstep(0.05, -2.5, wb.x) * smoothstep(0.8, 5.0, m.w), pit_basin * 0.85);
    float sheen_mod = 0.55 + 0.45 * (w1 - 0.5) * 1.4 + 0.20 * (w2 - 0.5);

    vec3 base = mix(srgb(ST_water_lo), srgb(ST_water_hi), clamp(0.22 + 0.52 * open_center + 0.22 * fres, 0.0, 1.0));
    base = mix(base, srgb(ST_water_sheen), clamp(open_center * (0.18 + 0.30 * fres) * sheen_mod, 0.0, 0.48));
    vec3 pit_base = mix(srgb(ST_water_hi) * 1.28, srgb(ST_water_sheen) * 1.20, 0.45 + 0.35 * pit_basin);
    base = mix(base, pit_base, pit_basin * 0.74);
    base = mix(base, srgb(ST_silt_wet) * 0.72, shore * 0.48 * (1.0 - pit_basin * 0.55));

    vec3 col = lit(Surface(v_pos, n, vec3(0, 1, 0), base, 0.14, 0.042, 1.0, FAM_porcelain, 1.0));

    float mist_drift = 0.78 + 0.22 * fbm(p * 0.55 - vec2(t * 0.07, -t * 0.06));
    float pit_pool = smoothstep(7.0, 0.6, d_pit) * (0.50 + 0.50 * mist_drift);
    float pit_core = exp(-d_pit * 0.34) * 0.74 * mist_drift + exp(-d_pit * 0.85) * 0.48;
    float pit_soft_rip = smoothstep(0.20, 0.95, pit_rip) * pit_env * 0.11;
    float fog_v = 1.0 - fogDark(texture(fog_tex, clamp(p / MAP, 0.0, 1.0)).r);
    vec3 pit_tint = mix(srgb(ST_sanctuary_cyan), srgb(ST_moon), 0.38 + 0.28 * exp(-d_pit * 0.55));
    col += mix(srgb(ST_water_sheen), pit_tint, 0.46) * pit_pool * 0.15 * fog_v;
    col += pit_tint * (pit_core * 0.40 + pit_soft_rip) * fog_v;

    return vec4(col, mix(0.84, 0.97, depth));
}

#endif

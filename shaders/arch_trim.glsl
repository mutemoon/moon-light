layout(set = 0, binding = 7) uniform sampler2DArray arch_tex;

void applyArchTrim(
    vec3 pos, vec2 uv, vec4 tan_in, vec3 gn,
    inout vec3 n, inout vec3 base, inout float metal, inout float rough, inout float ao, inout vec3 wall_emit
) {
    if (abs(tan_in.w) < 0.5) return;
    vec3 fallback = cross(abs(gn.y) < 0.9 ? vec3(0, 1, 0) : vec3(float(1), 0.0, 0.0), gn);
    vec3 T = safe_normalize(tan_in.xyz - gn * dot(gn, tan_in.xyz), fallback);
    vec3 B = cross(gn, T) * (tan_in.w >= 0.0 ? 1.0 : -1.0);

    vec4 t_alb = texture(arch_tex, vec3(uv, 0.0));
    vec4 t_nrm = texture(arch_tex, vec3(uv, 1.0));
    vec4 t_orm = texture(arch_tex, vec3(uv, 2.0));

    vec2 tn_xy = (t_nrm.xy * 2.0 - 1.0) * 1.18;
    float tn_z = sqrt(max(1.0 - min(dot(tn_xy, tn_xy), 0.96), 0.04));
    n = safe_normalize(T * tn_xy.x + B * tn_xy.y + gn * tn_z, gn);

    base *= t_alb.rgb * 1.25;
    base *= 1.0 - t_nrm.a * 0.26;
    base = mix(base, base * 1.30 + srgb(ST_mist) * 0.038, t_orm.a * 0.60);
    ao *= mix(0.38, 1.0, t_orm.r);
    rough = clamp(mix(rough, t_orm.g, 0.80) * (1.0 - t_orm.a * 0.16), 0.04, 0.98);
    metal = clamp(mix(metal, t_orm.b, 0.68), 0.0, 0.98);

    float px_m = max(length(fwidth(pos)), 1e-4);
    float f_med = smoothstep(0.18, 0.022, px_m);
    float f_hi = smoothstep(0.085, 0.010, px_m);
    if (f_med > 0.005) {
        vec3 aw = abs(gn);
        aw = aw * aw * aw * aw;
        aw /= max(aw.x + aw.y + aw.z, 1e-5);
        vec3 p1 = pos * 11.0;
        vec3 p2 = pos * 29.0;
        float g1 = vnoise(p1.yz) * aw.x + vnoise(p1.xz + 11.3) * aw.y + vnoise(p1.xy + 23.7) * aw.z;
        float g2 = f_hi > 0.005 ? (vnoise(p2.yz + 5.1) * aw.x + vnoise(p2.xz + 19.4) * aw.y + vnoise(p2.xy + 31.2) * aw.z) : 0.5;
        float conc_mask = smoothstep(0.42, 0.12, metal) * smoothstep(0.35, 0.65, rough);
        float cav_boost = mix(1.0, 1.85, t_nrm.a);
        float mh = (g1 - 0.5) * 0.56 * f_med + (g2 - 0.5) * 0.48 * f_hi;

        vec3 dpx = dFdx(pos), dpy = dFdy(pos);
        vec3 r1 = cross(dpy, gn), r2 = cross(gn, dpx);
        float det = dot(dpx, r1);
        if (abs(det) > 1e-8) {
            float bump_k = mix(0.005, 0.014, conc_mask) * cav_boost;
            vec3 mgrad = (dFdx(mh) * r1 + dFdy(mh) * r2) * (bump_k / det);
            float glen = length(mgrad);
            if (glen > 0.24) mgrad *= 0.24 / glen;
            n = safe_normalize(n - mgrad, n);
        }
        base *= 1.0 + mh * mix(0.025, 0.068, conc_mask) * mix(1.0, 1.35, t_nrm.a);
        rough = clamp(rough - mh * mix(0.030, 0.075, conc_mask), 0.04, 0.98);
    }

    if (t_alb.a > 0.02) {
        wall_emit += mix(srgb(ST_court_gold), srgb(ST_moon), 0.45) * t_alb.a * 1.65;
    }
}

float towerRedFactor(vec3 hue_srgb) {
    return smoothstep(0.08, 0.35, hue_srgb.r - hue_srgb.b);
}

vec3 towerCoreCol(vec3 hue_srgb) {
    float r = towerRedFactor(hue_srgb);
    vec3 team_lin = mix(srgb(hue_srgb), srgb(ST_sanctuary_red), 0.58 * r);
    return mix(srgb(ST_moon), team_lin, mix(0.16, 0.78, r));
}

vec3 towerSpillCol(vec3 hue_srgb) {
    float r = towerRedFactor(hue_srgb);
    vec3 blue_s = mix(srgb(hue_srgb), srgb(ST_moon), 0.18);
    vec3 red_s = mix(srgb(hue_srgb), srgb(ST_sanctuary_red), 0.65) * 1.55;
    return mix(blue_s, red_s, r);
}

vec3 towerCrownCol(vec3 hue_srgb) {
    float r = towerRedFactor(hue_srgb);
    vec3 team_lin = mix(srgb(hue_srgb), srgb(ST_sanctuary_red), 0.55 * r);
    return mix(srgb(ST_moon), team_lin, mix(0.20, 0.74, r));
}

#include "style.glsl"
struct Surface { vec3 pos, n, gn, base; float metal, rough, ao; uint fam; float tone; };

vec3 env(vec3 d, float rough) {
    float k = mix(0.04, 0.55, rough);
    vec3 sky_hi = mix(srgb(ST_mist) * 0.44, srgb(ST_water_sheen) * 0.62, 0.24);
    vec3 sky_lo = srgb(ST_ink) * 0.42;
    vec3 c = mix(sky_hi, sky_lo, smoothstep(0.02, 0.48 + k, d.y));
    c = mix(frame.bounce_col.rgb * 0.9, c, smoothstep(-k * 0.4, k * 0.4, d.y));
    float m = max(dot(d, normalize(frame.sun.xyz)), 0.0);
    float gl = smoothstep(0.955 - rough * 0.40, 0.998, m) * (1.0 - rough) * 1.40;
    return c + frame.sun_col.rgb * gl * 0.58;
}

float dapple(vec3 p) {
    if (p.z > 8.0 || p.z < -148.0) return 1.0;
    float broad = vnoise(p.xz * 0.025);
    return mix(0.96, 1.04, smoothstep(0.2, 0.8, broad));
}

vec3 sightVeil(vec3 c, vec3 pos) {
    vec2 p = vec2(pos.x, -pos.z);
    vec2 w = p + (vec2(vnoise(p * 0.6), vnoise(p * 0.6 + 13.0)) - 0.5) * 1.2;
    float v = texture(fog_tex, clamp(w / 148.0, 0.0, 1.0)).r;
    return mix(c, srgb(ST_veil) * (0.86 + 0.14 * vnoise(p * 2.2)), fogDark(v));
}

float lunarDiffuse(vec3 n, vec3 l, vec3 v, float nl, float nv, float rough) {
    float s2 = rough * rough;
    float A = 1.0 - 0.18 * (s2 / (s2 + 0.33));
    float B = 0.42 * (s2 / (s2 + 0.09));
    vec3 lp = l - n * nl;
    vec3 vp = v - n * nv;
    float cos_phi = dot(lp, vp) * inversesqrt(max(dot(lp, lp) * dot(vp, vp), 1e-6));
    float sin_a = sqrt(max(1.0 - min(nl, nv) * min(nl, nv), 0.0));
    float tan_b = sqrt(max(1.0 - max(nl, nv) * max(nl, nv), 0.0)) / max(max(nl, nv), 0.12);
    float back = max(cos_phi, 0.0) * sin_a * tan_b;
    float limb = clamp(1.22 / max(nl + nv + 0.15, 0.45), 0.88, 1.24);
    return clamp((A + B * back) * mix(1.0, limb, s2 * 0.46) * 1.12, 0.78, 1.32);
}

vec3 animeLit(Surface s, vec3 l, vec3 v, float ndl, float nv, float sh) {
    vec3 h = normalize(l + v);
    float nh = clamp(dot(s.n, h), 0.0, 1.0);
    float key = max(ndl, 0.0) * sh;
    float shade = smoothstep(0.04, 0.28, key * 0.85 + max(ndl, 0.0) * 0.15) * mix(0.65, 1.0, s.ao);
    float rim = pow(1.0 - nv, 3.2) * smoothstep(-0.2, 0.8, s.n.y + 0.2);
    vec3 amb = mix(frame.bounce_col.rgb, frame.sky_col.rgb, s.n.y * 0.5 + 0.5) * 1.65 * s.ao;
    vec3 sun = frame.sun_col.rgb * 0.44 * dapple(s.pos);
    vec3 pt = min(point_lights(s.pos, s.n), vec3(0.45)) * s.ao;
    if (s.fam == FAM_anime_eye) {
        return sightVeil(s.base * (0.78 + 0.22 * shade) + s.base * pt * 0.25, s.pos);
    }
    vec3 col = s.base * (amb + sun * (0.14 + 0.86 * shade));
    if (s.fam == FAM_anime_skin) {
        float hud_fill = (1.0 - shade * 0.45) * (0.55 + 0.45 * nv);
        col += s.base * (srgb(ST_lumen) * 0.22 + srgb(ST_gold) * 0.10) * hud_fill + frame.rim_col.rgb * rim * 0.18 * s.ao;
    } else if (s.fam == FAM_anime_hair) {
        float ring = smoothstep(0.86, 0.96, nh) * max(ndl, 0.0) * sh;
        col += srgb(ST_anime_rim) * (ring * 0.28 + rim * 0.18) * s.ao;
    } else if (s.fam == FAM_anime_metal) {
        float sp = pow(nh, mix(24.0, 76.0, 1.0 - s.rough)) * max(ndl, 0.0) * sh;
        col += mix(s.base, srgb(ST_mist), 0.62) * sp * 0.95 + env(reflect(-v, s.n), s.rough) * mix(0.22, 0.68, s.metal) * s.ao + frame.rim_col.rgb * rim * 0.28 * s.ao;
    } else {
        float sp = pow(nh, 16.0) * max(ndl, 0.0) * sh * 0.22;
        col += s.base * sp + env(reflect(-v, s.n), 0.65) * 0.12 * s.ao + frame.rim_col.rgb * rim * 0.18 * s.ao;
    }
    col += s.base * pt * 0.65;
    return sightVeil(col, s.pos);
}

vec3 lit(Surface s) {
    vec3 l = normalize(frame.sun.xyz), v = normalize(frame.eye.xyz - s.pos), h = normalize(l + v);
    float nv = clamp(dot(s.n, v), 1e-3, 1.0), nh = clamp(dot(s.n, h), 0.0, 1.0), lh = clamp(dot(l, h), 0.0, 1.0);
    float ndl = dot(s.n, l);
    float sh = ndl > -0.05 ? shadow(s.pos + s.gn * 0.035) : 0.0;
    if (s.fam >= FAM_anime_skin) return animeLit(s, l, v, ndl, nv, sh);

    float wrap = s.fam == FAM_porcelain ? 0.06 : s.fam == FAM_leaf ? 0.12 : 0.0;
    float d = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
    float key = d * sh;

    vec3 f0 = mix(vec3(0.04), s.base, s.metal);
    vec3 diff = s.base * (1.0 - s.metal);
    float a = s.rough * s.rough, a2 = a * a;
    float dn = nh * nh * (a2 - 1.0) + 1.0;
    float D = a2 / (3.14159 * dn * dn);
    float nl = max(ndl, 0.0);
    float k = (s.rough + 1.0) * (s.rough + 1.0) / 8.0;
    float G = 1.0 / ((nv * (1.0 - k) + k) * (nl * (1.0 - k) + k) * 4.0);
    vec3 F = f0 + (1.0 - f0) * pow(1.0 - lh, 5.0);

    vec3 sun = frame.sun_col.rgb * dapple(s.pos);
    bool is_matte = (s.fam == FAM_clay || s.fam == FAM_rock);
    float dust_w = is_matte ? smoothstep(0.40, 0.86, s.rough) * (1.0 - s.metal) : 0.0;
    float on_k = mix(1.0, lunarDiffuse(s.n, l, v, nl, nv, s.rough), dust_w);
    float spec_damp = is_matte ? mix(1.0, 0.08, smoothstep(0.64, 0.94, s.rough) * (1.0 - s.metal)) : 1.0;
    vec3 c = diff * key * on_k * sun * s.tone + min(D * G, 6.5) * F * nl * sun * sh * spec_damp;
    float occ = s.ao * mix(1.0, s.ao, 0.55);
    vec3 amb = mix(frame.bounce_col.rgb * 1.06, frame.sky_col.rgb, s.n.y * 0.5 + 0.5);
    c += diff * amb * mix(0.92, 1.04, 1.0 - sh) * occ;
    vec3 Fr = f0 + (max(vec3(1.0 - s.rough), f0) - f0) * pow(1.0 - nv, 5.0);
    float so = clamp(pow(nv + s.ao, 2.0) - 1.0 + s.ao, 0.0, 1.0);
    float rock_env = mix(0.08, 0.48, s.metal) * mix(spec_damp, 1.0, s.metal);
    float env_k = s.fam == FAM_rock ? rock_env : s.fam == FAM_porcelain ? 1.22 : s.fam == FAM_lacquer ? 0.98 : 0.42 * spec_damp;
    c += env(reflect(-v, s.n), s.rough) * Fr * so * env_k;
    c += (diff + f0 * 0.65) * point_lights(s.pos, s.n) * occ;
    float rim = pow(1.0 - nv, 3.6) * smoothstep(-0.1, 0.85, s.n.y + 0.15);
    c += frame.rim_col.rgb * rim * (s.fam == FAM_porcelain || s.fam == FAM_lacquer ? 0.48 : 0.10 * spec_damp) * s.ao;
    return sightVeil(c, s.pos);
}

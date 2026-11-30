#version 450

layout(location = 0) in vec3 v_pos;
layout(location = 1) in vec3 v_geo_n;
layout(location = 2) in vec3 v_shade_n;
layout(location = 3) in vec2 v_uv;
layout(location = 4) in vec2 v_quad_uv;
layout(location = 5) in vec4 v_color;
layout(location = 6) in vec4 v_meta;

layout(std140, binding = 0) uniform UBO {
    mat4 view_proj;
    vec4 eye_pos;     // xyz = camera, w = view_mode
    vec4 light_dir;   // xyz = toward sun (norm), w = yaw
    vec4 head_fwd;    // xyz = head forward, w = outline_scale
    vec4 head_right;  // xyz = head right (+x), w = screen_h
    vec4 head_up;     // xyz = head up (+y), w = reserved
    vec4 params;      // x = rim_str, y = sss_str, z = over_hair_alpha, w = xray_skin_alpha (>0 glass skin, <-0.5 split ecorche)
} ubo;

layout(binding = 1) uniform sampler2D u_face_sdf;
layout(binding = 2) uniform sampler2D u_eye_tex;

layout(location = 0) out vec4 o_color;

const int REG_BODY_SKIN = 0;
const int REG_FACE_SKIN = 1;
const int REG_LIP       = 2;
const int REG_SCLERA    = 3;
const int REG_IRIS      = 4;
const int REG_LASH      = 5;
const int REG_BROW      = 6;
const int REG_HAIR      = 7;
const int REG_CLOTH_PRI = 8;
const int REG_CLOTH_SEC = 9;
const int REG_CLOTH_DRK = 10;
const int REG_GOLD      = 11;
const int REG_STAGE     = 12;
const int REG_BONE      = 13;
const int REG_MUSCLE    = 14;
const int REG_TENDON    = 15;
const int REG_FAT       = 16;
const int REG_VESSEL    = 17;

vec3 toSrgb(vec3 c) {
    return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
}

vec3 celShade(vec3 base, vec3 shadow_tint, vec3 sss_tint, float ndl, float ao, float soft, float sss_str) {
    float lit = smoothstep(-soft, soft, ndl);
    float shade_mix = lit * mix(0.72, 1.0, ao);
    float cel = smoothstep(0.32, 0.56, shade_mix);
    float sss_band = exp(-pow((shade_mix - 0.44) * 7.5, 2.0)) * sss_str;
    vec3 col = mix(base * shadow_tint, base * 1.04, cel);
    col += base * sss_tint * sss_band * 0.36;
    return col;
}

vec3 clayMatcap(vec3 n, vec3 v, float ao) {
    vec3 k1 = normalize(vec3(0.45, 0.72, 0.52));
    vec3 k2 = normalize(vec3(-0.70, 0.25, 0.40));
    vec3 k3 = normalize(vec3(0.0, -0.4, -0.9));
    float d1 = clamp(dot(n, k1) * 0.5 + 0.5, 0.0, 1.0);
    float d2 = clamp(dot(n, k2), 0.0, 1.0);
    float d3 = clamp(dot(n, k3), 0.0, 1.0);
    vec3 h = normalize(k1 + v);
    float sp = pow(clamp(dot(n, h), 0.0, 1.0), 28.0) * 0.14;
    float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0) * 0.16;
    vec3 clay = vec3(0.68, 0.66, 0.64) * (0.28 + 0.76 * pow(d1, 1.25));
    clay += vec3(0.20, 0.23, 0.28) * d2 * 0.35;
    clay += vec3(0.18, 0.16, 0.15) * d3 * 0.30;
    clay += vec3(sp + fres);
    clay *= mix(0.62, 1.0, ao);
    return clay;
}

float quadWire(vec2 quv) {
    vec2 d = min(quv, 1.0 - quv);
    vec2 fw = max(fwidth(quv), vec2(1e-5));
    vec2 a = smoothstep(vec2(0.0), fw * 1.35, d);
    return 1.0 - min(a.x, a.y);
}

void main() {
    int mode = int(round(ubo.eye_pos.w));
    int reg = int(round(v_meta.x));
    vec3 gn = normalize(v_geo_n);
    vec3 sn = normalize(v_shade_n);
    vec3 V = normalize(ubo.eye_pos.xyz - v_pos);
    vec3 L = normalize(ubo.light_dir.xyz);
    float ao = clamp(v_color.a, 0.0, 1.0);
    bool is_anat = (reg >= REG_BONE && reg <= REG_VESSEL);

    // Over-hair translucent eyebrow pass
    if (ubo.params.z > 0.01) {
        if (reg != REG_BROW) discard;
        if (ubo.params.w < -0.5 && v_pos.x < 0.0) discard;
        o_color = vec4(toSrgb(v_color.rgb * 0.92), ubo.params.z);
        return;
    }

    // Split Ecorche sagittal clip (exposes L1-L4 bones/muscles/tendons/fat/veins on right half x < 0!)
    if (ubo.params.w < -0.5 && !is_anat && reg != REG_STAGE && v_pos.x < 0.0) {
        discard;
    }

    // Translucent X-Ray Glass Skin Pass (renders outer skin as Fresnel glass over solid L1-L4 anatomy!)
    if (ubo.params.w > 0.01) {
        if (is_anat || reg == REG_STAGE) discard;
        float f = pow(1.0 - clamp(dot(gn, V), 0.0, 1.0), 1.65);
        vec3 glass_col = mix(vec3(0.72, 0.88, 1.0), vec3(1.0, 0.94, 0.90), 0.45);
        float alpha = clamp(ubo.params.w * (0.12 + 0.72 * f), 0.0, 0.86);
        o_color = vec4(toSrgb(glass_col), alpha);
        return;
    }

    // Mode 5: Pure Silhouette
    if (mode == 5) {
        if (reg == REG_STAGE) {
            o_color = vec4(1.0, 1.0, 1.0, 1.0);
        } else {
            o_color = vec4(0.06, 0.06, 0.08, 1.0);
        }
        return;
    }

    // Stage floor
    if (reg == REG_STAGE) {
        float r = length(v_pos.xz);
        float contact = smoothstep(0.06, 0.58, r);
        bool dark_bg = (mode != 0) || (ubo.head_up.w > 0.5);
        vec3 bg = dark_bg ? vec3(0.040, 0.048, 0.068) : vec3(0.84, 0.86, 0.90);
        vec3 sh = dark_bg ? vec3(0.016, 0.020, 0.030) : vec3(0.62, 0.64, 0.72);
        vec3 col = mix(sh, bg, mix(0.28, 1.0, contact));
        if (dark_bg) {
            vec2 g = abs(fract(v_pos.xz * 4.0 + 0.5) - 0.5) / max(fwidth(v_pos.xz * 4.0), vec2(1e-4));
            float line = 1.0 - min(min(g.x, g.y), 1.0);
            float ring = 1.0 - smoothstep(0.0, max(fwidth(r * 4.0), 1e-3) * 1.4, abs(fract(r * 2.0 + 0.5) - 0.5));
            float fade = 1.0 - smoothstep(0.7, 2.6, r);
            col = mix(col, vec3(0.14, 0.22, 0.28), max(line * 0.34, ring * 0.22) * fade);
        }
        o_color = vec4(toSrgb(col), 1.0);
        return;
    }

    // Mode 1: Sculptural Clay MatCap (TRUE geometric normal!)
    if (mode == 1) {
        o_color = vec4(toSrgb(clayMatcap(gn, V, ao)), 1.0);
        return;
    }

    // Mode 2: Zebra Stripes / Isophote curvature diagnostics
    if (mode == 2) {
        vec3 R = reflect(-V, gn);
        float s = 0.5 + 0.5 * sin(R.y * 34.0 + R.x * 8.0);
        float band = smoothstep(0.42, 0.58, s);
        vec3 c = mix(vec3(0.10, 0.13, 0.18), vec3(0.92, 0.94, 0.96), band) * mix(0.75, 1.0, ao);
        o_color = vec4(toSrgb(c), 1.0);
        return;
    }

    // Mode 3: Geometric Normal Map
    if (mode == 3) {
        o_color = vec4(clamp(gn * 0.5 + 0.5, 0.0, 1.0), 1.0);
        return;
    }

    // Mode 6: Compiled Shade Normal Map
    if (mode == 6) {
        o_color = vec4(clamp(sn * 0.5 + 0.5, 0.0, 1.0), 1.0);
        return;
    }

    // Mode 4: True Quad-Loop Wireframe over Clay
    if (mode == 4) {
        vec3 c = clayMatcap(gn, V, ao) * 1.08;
        float w = quadWire(v_quad_uv);
        vec3 wire_col = (reg == REG_FACE_SKIN || reg == REG_LIP) ? vec3(0.10, 0.38, 0.45) : vec3(0.14, 0.20, 0.28);
        o_color = vec4(toSrgb(mix(c, wire_col, w * 0.72)), 1.0);
        return;
    }

    // =========================================================================
    // Mode 0: Full 5-Layer Anatomical Materials + Genshin 3-Render-2 Shading
    // =========================================================================
    vec3 base = v_color.rgb;
    float fresnel = pow(1.0 - clamp(dot(gn, V), 0.0, 1.0), 3.6);
    float rim_light = smoothstep(0.55, 0.88, fresnel) * smoothstep(-0.2, 0.45, dot(gn, L) * 0.5 + 0.5) * ubo.params.x;
    vec3 col = base;

    if (reg == REG_BONE) {
        // Museum-grade cortical ivory bone shading: crisp anatomical relief, warm sepia crevice AO, subtle cool bounce
        float ndl = dot(gn, L);
        float wrap = clamp(ndl * 0.55 + 0.45, 0.0, 1.0);
        vec3 fill_dir = normalize(vec3(-L.x * 0.8, 0.25, -L.z * 0.6));
        float fill = clamp(dot(gn, fill_dir) * 0.5 + 0.5, 0.0, 1.0);
        vec3 H = normalize(L + V);
        float sp = pow(clamp(dot(gn, H), 0.0, 1.0), 26.0) * 0.22 * smoothstep(-0.1, 0.4, ndl);
        vec3 bone_dark = base * vec3(0.38, 0.30, 0.21);
        vec3 bone_lit = base * vec3(1.12, 1.09, 1.04);
        col = mix(bone_dark, bone_lit, smoothstep(0.10, 0.88, wrap));
        col += vec3(0.14, 0.16, 0.20) * fill * 0.24 * ao;
        col *= mix(0.34, 1.0, ao);
        col += vec3(1.0, 0.96, 0.88) * (sp + rim_light * 0.24 * ao);
    } else if (reg == REG_MUSCLE || reg == REG_TENDON) {
        // Museum-Grade Écorché Myology Shading (calibrated against ref_01..ref_07):
        //   - Mikkelsen screen-space bump mapping from multi-scale fascicle height field (true 3D fiber relief!)
        //   - Pennation-aware fiber flow (parallel, unipennate, bipennate chevron, multipennate fan) via v_color.g
        //   - Multi-group organic écorché hue diversity (deep burgundy / classic crimson / warm salmon) via v_color.r
        //   - Translucent silvery-pearl epimysium sheen (v_color.b) & fibrous brush-bristle MTJ transition (v_meta.w)
        //   - Warm anatomical SSS terminator wrap + crisp fascicle micro-specular + deep intermuscular sulcus AO!
        vec3 base_n = normalize(mix(gn, sn, 0.28));
        float tone = clamp(v_color.r, 0.0, 1.0);
        float pen_mode = clamp(v_color.g, 0.0, 1.0);
        float epi_veil = clamp(v_color.b, 0.0, 1.0);

        float groove_ao = clamp(v_meta.z, 0.36, 1.0);
        float combined_ao = clamp(ao * 0.56 + groove_ao * 0.44, 0.24, 1.0);

        // Seamless periodic fiber coordinate across u (works cleanly on both open sheets and closed rings!)
        float u = v_uv.x;
        float v = v_uv.y;
        float tau = 6.2831853;
        float u_meander = u + 0.011 * sin(v * 11.0 + u * tau * 2.0) + 0.005 * cos(v * 23.0 - u * tau * 3.0);

        // Pennation-aware fiber flow coordinate `fc`:
        //   pen_mode ~ 0.00: parallel / fusiform fibers
        //   pen_mode ~ 0.33: unipennate oblique slant
        //   pen_mode ~ 0.66: bipennate V-chevron converging onto central raphe (rectus femoris / infraspinatus)
        //   pen_mode ~ 1.00: multipennate / rich convergent fan bundles (deltoid / trapezius / latissimus / gluteus)
        float fc = u_meander;
        float chevron_raphe = 0.0;
        if (pen_mode > 0.20 && pen_mode < 0.50) {
            fc = u_meander + 0.22 * v;
        } else if (pen_mode >= 0.50 && pen_mode < 0.82) {
            float sym_u = abs(fract(u) * 2.0 - 1.0); // 0 at u=0.5 center, 1 at flanks
            fc = sym_u * 0.65 - 0.26 * v + 0.008 * sin(v * 14.0);
            chevron_raphe = exp(-pow((fract(u) - 0.5) * 14.0, 2.0)) * smoothstep(0.08, 0.25, v) * smoothstep(0.95, 0.72, v);
        } else if (pen_mode >= 0.82) {
            fc = u_meander + 0.025 * sin(u * tau * 3.0) * sin(v * 3.14159);
        }

        // Fibrous brush-bristle MTJ transition (longitudinal collagen filaments interleaving with red muscle fibers!)
        float mtj_raw = (reg == REG_TENDON) ? max(v_meta.w, 0.96) : clamp(v_meta.w, 0.0, 1.0);
        float bristle_n = 0.085 * sin(fc * tau * 9.0 + 0.6)
                        + 0.052 * sin(fc * tau * 21.0 + 2.1)
                        + 0.032 * cos(fc * tau * 43.0 - 1.3)
                        + 0.018 * sin(fc * tau * 79.0 + 0.9);
        float mtj_band = 1.0 - abs(mtj_raw * 2.0 - 1.0);
        float mtj = smoothstep(0.14, 0.86, mtj_raw + bristle_n * mtj_band * 1.15);
        // Delicate translucent aponeurotic feather extending slightly further over muscle belly than opaque tendon!
        float epi_mtj = smoothstep(0.04, 0.72, mtj_raw + bristle_n * 0.85 * mtj_band);
        float total_veil = clamp(max(epi_veil * (1.0 - mtj * 0.6), epi_mtj * 0.45 * (1.0 - mtj)) + chevron_raphe * 0.36, 0.0, 0.78);

        // Multi-scale organic fascicle relief height field H (primary bundles + fine myofibril striations!)
        float b_pri = sin(fc * tau * 7.0 + sin(v * 6.0) * 0.35);
        float b_sec = sin(fc * tau * 18.0 + 1.1 + sin(v * 12.0) * 0.25);
        float b_fin = sin(fc * tau * 44.0 + 2.4 + cos(v * 19.0) * 0.18);
        float t_str = sin(u_meander * tau * 24.0 + 0.7) * 0.55 + sin(u_meander * tau * 56.0) * 0.30;
        // Rounded convex bundle crests (abs-inverted valley) -> crisp dark perimysium micro-grooves!
        float crest_pri = 1.0 - abs(b_pri);
        float crest_sec = 0.5 + 0.5 * b_sec;
        float crest_fin = 0.5 + 0.5 * b_fin;
        float h_belly = crest_pri * 0.48 + crest_sec * 0.32 + crest_fin * 0.20;
        float h_tend = 0.5 + 0.22 * t_str;
        float H = mix(h_belly, h_tend, mtj);

        // Mikkelsen unparametrized surface normal perturbation (true 3D directional lighting on every fiber!)
        vec3 dp1 = dFdx(v_pos);
        vec3 dp2 = dFdy(v_pos);
        vec3 r1 = cross(dp2, base_n);
        vec3 r2 = cross(base_n, dp1);
        float det = dot(dp1, r1);
        vec3 mn = base_n;
        if (abs(det) > 1e-11) {
            vec3 surf_grad = sign(det) * (dFdx(H) * r1 + dFdy(H) * r2);
            float bump_str = mix(0.00185, 0.00072, mtj);
            mn = normalize(abs(det) * base_n - surf_grad * bump_str);
        }

        float ndl = dot(mn, L);
        float ndl_g = dot(base_n, L);
        float wrap = clamp(ndl * 0.54 + 0.46, 0.0, 1.0);
        vec3 fill_dir = normalize(vec3(-L.x * 0.78, 0.32, -L.z * 0.62));
        float fill = clamp(dot(mn, fill_dir) * 0.5 + 0.5, 0.0, 1.0);
        vec3 Hvec = normalize(L + V);

        // 1) True Linear-Space Museum Écorché Muscle Belly Palette (calibrated to ref_01/02/03/05/07!)
        //    Linear RGB values output through toSrgb() -> rich velvety anatomical crimson, ZERO chalky pink!
        vec3 col_deep  = vec3(0.155, 0.018, 0.017); // deep wine-burgundy (deep stabilizers & under-layers)
        vec3 col_mid   = vec3(0.285, 0.036, 0.030); // classic museum anatomical crimson
        vec3 col_super = vec3(0.395, 0.068, 0.052); // warm terracotta-crimson superficial bellies
        vec3 meat_rgb = (tone < 0.5) ? mix(col_deep, col_mid, tone * 2.0) : mix(col_mid, col_super, (tone - 0.5) * 2.0);

        // Subtle longitudinal perimysium collagen micro-filaments inside the muscle belly (ref_04/ref_05 realism!)
        float peri_groove = smoothstep(0.84, 0.99, abs(b_pri)) * (0.45 + 0.55 * smoothstep(0.2, 0.9, crest_sec));
        float micro_ao = mix(0.70, 1.12, h_belly);
        vec3 belly_base = meat_rgb * micro_ao;
        belly_base = mix(belly_base, vec3(0.44, 0.16, 0.13), peri_groove * 0.18);
        // Subtle translucent silvery-pearl epimysium sheen veil over belly (like ref_02 / ref_04 / ref_05!)
        vec3 epi_tint = vec3(0.48, 0.41, 0.38);
        belly_base = mix(belly_base, epi_tint, total_veil * 0.32);

        vec3 belly_dark = belly_base * vec3(0.24, 0.12, 0.16);
        vec3 belly_lit  = belly_base * vec3(1.26, 1.14, 1.06);
        vec3 belly_col  = mix(belly_dark, belly_lit, smoothstep(0.08, 0.88, wrap));
        // Warm fleshy subsurface wrap right along the shadow terminator!
        float sss_m = exp(-pow((ndl_g - 0.06) * 3.4, 2.0)) * 0.22 * (1.0 - mtj);
        belly_col += vec3(0.46, 0.075, 0.040) * sss_m * combined_ao;
        belly_col += vec3(0.08, 0.075, 0.11) * fill * 0.24 * combined_ao;

        // Crisp fiber-ridge moist specular + broad silky epimysium sheen
        float spec_lobe = pow(clamp(dot(mn, Hvec), 0.0, 1.0), 38.0) * (0.14 + 0.12 * crest_pri) * smoothstep(-0.10, 0.40, ndl);
        float sheen_lobe = pow(clamp(dot(mn, Hvec), 0.0, 1.0), 12.0) * (0.045 + 0.10 * total_veil);
        belly_col += vec3(0.88, 0.62, 0.56) * spec_lobe + vec3(0.76, 0.66, 0.64) * sheen_lobe;
        belly_col += vec3(0.76, 0.42, 0.36) * rim_light * (0.16 + 0.14 * total_veil) * combined_ao;

        // 2) Warm Museum Pearlescent Silver-Parchment Collagen Tendon & Aponeurosis (linear -> ~0.76 sRGB!)
        float t_fib = 0.88 + 0.12 * t_str;
        vec3 tend_base = vec3(0.55, 0.50, 0.44) * t_fib;
        vec3 tend_dark = tend_base * vec3(0.38, 0.36, 0.42);
        vec3 tend_lit  = tend_base * vec3(1.14, 1.11, 1.06);
        vec3 tend_col  = mix(tend_dark, tend_lit, smoothstep(0.10, 0.88, wrap));
        tend_col += vec3(0.10, 0.12, 0.15) * fill * 0.24 * combined_ao;
        float sp_tend = pow(clamp(dot(mn, Hvec), 0.0, 1.0), 42.0) * 0.24 * smoothstep(-0.08, 0.40, ndl);
        float silk = pow(clamp(dot(mn, Hvec), 0.0, 1.0), 12.0) * 0.09 * t_fib;
        tend_col += vec3(0.92, 0.89, 0.84) * (sp_tend + silk + rim_light * 0.18 * combined_ao);

        col = mix(belly_col, tend_col, mtj) * mix(0.30, 1.0, combined_ao);
    } else if (reg == REG_FAT) {
        // Warm golden-amber lobular subcutaneous adipose pads!
        float ndl = clamp(dot(gn, L) * 0.5 + 0.5, 0.0, 1.0);
        float lobule = 0.88 + 0.15 * sin(v_pos.x * 165.0) * sin(v_pos.y * 165.0) * cos(v_pos.z * 165.0);
        col = mix(base * vec3(0.60, 0.40, 0.18), base * 1.15, smoothstep(0.18, 0.84, ndl)) * lobule;
        col += vec3(1.0, 0.88, 0.50) * rim_light * 0.32;
    } else if (reg == REG_VESSEL) {
        // Crisp cobalt-blue superficial venous pathways!
        float ndl = clamp(dot(gn, L) * 0.5 + 0.5, 0.0, 1.0);
        vec3 H = normalize(L + V);
        float sp = pow(clamp(dot(gn, H), 0.0, 1.0), 42.0) * 0.48;
        col = mix(base * vec3(0.30, 0.38, 0.58), base * 1.40, smoothstep(0.18, 0.85, ndl));
        col += vec3(0.65, 0.85, 1.0) * (sp + rim_light * 0.35);
    } else if (reg == REG_FACE_SKIN) {
        vec3 F = normalize(ubo.head_fwd.xyz);
        vec3 R = normalize(ubo.head_right.xyz);
        vec3 U = normalize(ubo.head_up.xyz);
        vec3 Lh = L - dot(L, U) * U;
        float lh_len = length(Lh);
        Lh = (lh_len > 1e-4) ? (Lh / lh_len) : F;
        float front_dot = dot(F, Lh);
        float right_dot = dot(R, Lh);

        vec2 sdf_uv = clamp(v_uv, 0.002, 0.998);
        if (right_dot < 0.0) sdf_uv.x = 1.0 - sdf_uv.x;
        float sdf = texture(u_face_sdf, sdf_uv).r;

        float thresh = 1.0 - (front_dot * 0.5 + 0.5);
        float up_shadow = smoothstep(0.75, 0.98, dot(L, U)) * 0.14;
        float face_lit = smoothstep(thresh - 0.032, thresh + 0.032, sdf - up_shadow);

        vec3 face_shadow_tint = vec3(0.87, 0.72, 0.70);
        float sss_edge = exp(-pow((sdf - up_shadow - thresh) * 14.0, 2.0)) * ubo.params.y;
        col = mix(base * face_shadow_tint, base * 1.03, face_lit);
        col += vec3(0.98, 0.45, 0.36) * sss_edge * 0.14;

        float blush = clamp(v_meta.w, 0.0, 1.0);
        col = mix(col, vec3(0.98, 0.64, 0.60), blush * 0.28);

        float nose_mask = clamp(v_meta.z, 0.0, 1.0);
        if (nose_mask > 0.01) {
            float nose_sh = smoothstep(0.25, 0.65, abs(right_dot)) * (1.0 - face_lit * 0.6);
            col = mix(col, base * vec3(0.84, 0.67, 0.64), nose_mask * nose_sh * 0.42);
            col += vec3(1.0, 0.96, 0.94) * nose_mask * face_lit * 0.06;
        }
        col += vec3(1.0, 0.92, 0.86) * rim_light * 0.24;
    } else if (reg == REG_BODY_SKIN) {
        float ndl = dot(sn, L);
        col = celShade(base, vec3(0.84, 0.67, 0.66), vec3(1.0, 0.42, 0.30), ndl, ao, 0.08, ubo.params.y);
        float blush = clamp(v_meta.w, 0.0, 1.0);
        col = mix(col, base * vec3(1.02, 0.72, 0.66), blush * 0.28);
        vec3 H = normalize(L + V);
        float spec = smoothstep(0.90, 0.96, dot(gn, H)) * v_meta.z * 0.08;
        col += vec3(1.0, 0.94, 0.90) * spec + vec3(1.0, 0.90, 0.84) * rim_light * 0.28;
    } else if (reg == REG_LIP) {
        if (v_meta.z < 0.1) {
            col = vec3(0.76, 0.50, 0.44);
        } else {
            col = vec3(0.58, 0.25, 0.23);
        }
    } else if (reg == REG_SCLERA) {
        float upper_sh = smoothstep(0.52, 0.96, v_uv.y);
        col = mix(vec3(0.98, 0.97, 0.99), vec3(0.70, 0.68, 0.80), upper_sh * 0.68);
        col *= mix(0.88, 1.0, smoothstep(-0.35, 0.45, dot(sn, L)));
    } else if (reg == REG_IRIS) {
        vec3 U = normalize(ubo.head_up.xyz);
        vec3 R = normalize(ubo.head_right.xyz);
        vec2 par = vec2(dot(V, R), dot(V, U)) * 0.045;
        vec2 euv = clamp(v_uv + par, 0.01, 0.99);
        col = texture(u_eye_tex, euv).rgb * mix(0.86, 1.04, smoothstep(-0.4, 0.5, dot(sn, L)));
    } else if (reg == REG_LASH || reg == REG_BROW) {
        col = base * mix(0.84, 1.04, smoothstep(-0.3, 0.5, dot(sn, L)));
    } else if (reg == REG_HAIR) {
        float ndl = dot(sn, L);
        col = celShade(base, vec3(0.76, 0.55, 0.44), vec3(1.0, 0.68, 0.34), ndl, ao, 0.11, ubo.params.y * 0.75);
        float strand = 0.95 + 0.06 * sin(v_uv.x * 18.0);
        vec3 tip_tint = mix(vec3(0.92, 0.88, 0.86), vec3(1.08, 0.98, 0.92), smoothstep(0.10, 0.92, v_uv.y));
        col *= strand * tip_tint;
        vec3 H = normalize(L + V);
        vec3 T = normalize(ubo.head_up.xyz - gn * dot(ubo.head_up.xyz, gn));
        float th = dot(T, H);
        float aniso = sqrt(max(0.0, 1.0 - th * th));
        float ring_band = smoothstep(0.18, 0.44, v_uv.y) * (1.0 - smoothstep(0.55, 0.80, v_uv.y));
        float jitter = 0.06 * sin(v_uv.x * 14.0);
        float angel = smoothstep(0.84 + jitter, 0.91 + jitter, aniso) * ring_band * smoothstep(-0.20, 0.25, ndl) * v_meta.z;
        col = mix(col, vec3(1.0, 0.95, 0.78), angel * 0.62);
        col += vec3(1.0, 0.90, 0.70) * rim_light * 0.36;
    } else if (reg == REG_GOLD) {
        float ndl = dot(sn, L);
        vec3 H = normalize(L + V);
        float sp = smoothstep(0.82, 0.90, dot(gn, H));
        col = celShade(base, vec3(0.58, 0.42, 0.34), vec3(1.0, 0.78, 0.30), ndl, ao, 0.06, 0.5);
        col += vec3(1.0, 0.96, 0.82) * sp * 0.65 + vec3(1.0, 0.90, 0.64) * rim_light * 0.45;
    } else {
        float ndl = dot(sn, L);
        vec3 sh = (reg == REG_CLOTH_PRI) ? vec3(0.62, 0.36, 0.42) :
                  (reg == REG_CLOTH_SEC) ? vec3(0.78, 0.74, 0.80) :
                                           vec3(0.58, 0.56, 0.68);
        col = celShade(base, sh, vec3(0.96, 0.52, 0.45), ndl, ao, 0.07, ubo.params.y * 0.5);
        col += vec3(1.0, 0.95, 0.92) * rim_light * 0.26;
    }

    o_color = vec4(toSrgb(col), 1.0);
}

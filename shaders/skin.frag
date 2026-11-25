#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "noise.glsl"
#include "lit.glsl"
layout(location = 0) in vec3 v_pos;
layout(location = 1) in vec3 v_normal;
layout(location = 2) in vec4 v_color;
layout(location = 3) in vec4 v_mat;     // metal, rough, ao, edge
layout(location = 4) in vec3 v_bind;
layout(location = 5) flat in uint v_fam;
layout(location = 6) flat in vec4 v_inst; // -, flash, frozen, glow boost
layout(location = 7) flat in vec4 v_hue;  // rgb, crack amount
layout(location = 8) flat in float v_freq;
layout(location = 0) out vec4 o_color;

// Triplanar-ish noise in bind space so detail sticks to the surface.
float n3(vec3 p, vec3 w) { return fbm(p.yz) * w.x + fbm(p.zx + 3.1) * w.y + fbm(p.xy + 7.7) * w.z; }

float height(vec3 p, vec3 w) {
    if (v_fam == FAM_stone) return n3(p * 9.0, w) * 1.6 + n3(p * 40.0, w) * 0.35;
    if (v_fam == FAM_gold) return n3(p * 24.0, w) * 0.30;
    if (v_fam == FAM_silk) return n3(p * 12.0, w) * 0.45;
    if (v_fam == FAM_leaf) return n3(p * 14.0, w) * 2.2;
    if (v_fam == FAM_clay) return n3(p * 7.0, w) * 1.2 + n3(p * 34.0, w) * 0.5;
    if (v_fam == FAM_linen) return n3(p * 9.0, w) * 0.9 + n3(p * 60.0, w) * 0.25;
    if (v_fam == FAM_wood) return fbm(vec2(p.y * 6.0, (p.x + p.z) * 70.0)) * 0.7;
    return 0.0;
}

vec3 hash3(vec3 p) {
    p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
    return fract(sin(p) * 43758.5453);
}
// Distance to the nearest voronoi wall: the kintsugi seam network.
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

void main() {
    vec3 gn = normalize(v_normal);
    vec3 w = abs(gn) / dot(abs(gn), vec3(1));
    float texel = length(fwidth(v_bind));
    float fade = smoothstep(0.012, 0.003, texel);
    vec3 n = gn;
    if (fade > 0.01) {
        float h = height(v_bind, w);
        vec3 dpx = dFdx(v_pos), dpy = dFdy(v_pos);
        vec3 r1 = cross(dpy, gn), r2 = cross(gn, dpx);
        float det = dot(dpx, r1);
        float world = length(dpx) / max(length(dFdx(v_bind)), 1e-6);
        vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2) * 0.012 * world;
        n = normalize(abs(det) * gn - grad * fade);
    }
    float metal = v_mat.x, rough = clamp(v_mat.y, 0.08, 1.0), ao = v_mat.z;
    float edge = (v_mat.w - 0.5) * 2.0;
    vec3 base = srgb(v_color.rgb);

    // Shared hand-painted treatment: broad value variation, darker recesses, lighter edges.
    float var = n3(v_bind * 6.0, w);
    float lift = smoothstep(0.05, 0.45, edge), cav = smoothstep(-0.05, -0.5, edge);
    float tone = v_fam == FAM_porcelain ? 0.10 : 0.30;
    base *= 1.0 - tone * 0.5 + tone * var;
    base *= 1.0 - 0.45 * cav;
    base = mix(base, base * 1.35 + 0.02, lift * 0.45);
    if (v_fam == FAM_porcelain) base = mix(base * vec3(0.74, 0.78, 0.92), base, smoothstep(0.25, 0.9, ao)); // lint:ok cool recess tint
    if (v_fam == FAM_clay) { // iron specks and ash blush from the firing
        float sp = smoothstep(0.80, 0.86, n3(v_bind * 48.0, w));
        base *= 1.0 - 0.35 * sp;
        base = mix(base, base * 1.28, smoothstep(0.45, 0.8, n3(v_bind * 2.6 + 4.0, w)) * smoothstep(0.0, 0.8, gn.y + 0.3));
    }
    if (v_fam == FAM_leaf) base = mix(base * 0.55, base, smoothstep(0.2, 0.9, ao));
    base = mix(base, srgb(ST_mist), v_inst.z * 0.6);

    // Damage shows as glowing gold seams opening across the glaze.
    float crack = 0.0, seam_glow = 0.0;
    if (v_hue.a > 0.01 && (v_fam == FAM_porcelain || v_fam == FAM_clay)) { // only ware cracks
        float s = seams(v_bind * v_freq + n3(v_bind * v_freq * 2.0, w) * 0.5);
        float reach = v_hue.a * 1.25 - 0.75 * fbm(v_bind.xy * v_freq * 0.35 + v_bind.z * v_freq * 0.3);
        float wd = (0.028 + 0.030 * v_hue.a) * smoothstep(0.0, 0.35, reach);
        crack = smoothstep(wd, wd * 0.4, s) * step(0.0, reach);
        seam_glow = smoothstep(wd * 4.0, 0.0, s) * step(0.0, reach) * smoothstep(0.0, 0.35, reach);
        // Fine ware mends in gold; coarse ware just splits and lets the fire show.
        base = mix(base, v_fam == FAM_clay ? srgb(ST_soot) * 0.5 : srgb(ST_gold), crack);
        metal = mix(metal, v_fam == FAM_clay ? 0.0 : 1.0, crack);
        rough = mix(rough, v_fam == FAM_clay ? 0.8 : 0.3, crack);
    }

    Surface s = Surface(v_pos, n, gn, base, metal, rough, ao, v_fam);
    vec3 col = lit(s);
    if (v_color.a > 0.02) {
        vec3 c = srgb(v_color.rgb);
        float nv = max(dot(n, normalize(frame.eye.xyz - v_pos)), 0.0);
        float inner = n3(v_bind * 10.0 + vec3(0, -frame.sun.w * 0.25, 0), w);
        float pulse = 0.9 + 0.1 * sin(frame.sun.w * 2.2 + v_bind.y * 4.0);
        col += c * v_color.a * (0.8 + 1.5 * v_inst.w) * (0.45 + 0.45 * nv + inner * 0.8 + max(edge, 0.0) * 0.8) * pulse;
    }
    vec3 hue = srgb(v_hue.rgb);
    float beat = 0.75 + 0.25 * sin(frame.sun.w * 4.0);
    col += hue * (crack * 1.3 + seam_glow * 0.22) * beat * v_hue.a;
    // Hit flash is a rim, never a white-out: the silhouette must survive.
    float fr = pow(1.0 - max(dot(n, normalize(frame.eye.xyz - v_pos)), 0.0), 1.5);
    col += ST_moon * v_inst.y * (0.04 + 0.32 * fr);
    o_color = vec4(col, 1.0);
}

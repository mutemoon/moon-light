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
layout(location = 9) flat in vec4 v_hit;  // toward the blow (x, z), strength, damage type
layout(location = 0) out vec4 o_color;

// Triplanar-ish noise in bind space so detail sticks to the surface.
float n3(vec3 p, vec3 w) { return fbm(p.yz) * w.x + fbm(p.zx + 3.1) * w.y + fbm(p.xy + 7.7) * w.z; }

// Walls cover half the screen: one oblique projection instead of three, good enough on broken rock.
float n1(vec3 p) { return fbm(p.xz + p.y * vec2(0.83, -0.71)); }
// Faces get their own plane, or the oblique one smears into vertical streaks.
float n1(vec3 p, vec3 w) { return w.y > 0.55 ? fbm(p.xz) : fbm(vec2(w.x > w.z ? p.z : p.x, p.y) + 3.1); }

float height(vec3 p, vec3 w) {
    if (v_fam == FAM_stone) return n3(p * 9.0, w) * 1.6 + n3(p * 40.0, w) * 0.35;
    if (v_fam == FAM_gold) return n3(p * 24.0, w) * 0.30;
    if (v_fam == FAM_silk) return n3(p * 12.0, w) * 0.45;
    if (v_fam == FAM_leaf) return 0.0;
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
    float fade = v_fam == FAM_rock ? smoothstep(0.10, 0.02, texel) : smoothstep(0.012, 0.003, texel);
    if (v_fam == FAM_leaf) fade = 0.0; // blades carry their own facets
    vec3 n = gn;
    float var = -1.0; // rock reuses its relief as tone
    if (fade > 0.01) {
        float h;
        if (v_fam == FAM_rock) { var = n1(v_bind * 2.2, w); h = var * 0.9; } else h = height(v_bind, w);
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
    if (var < 0.0) var = v_fam == FAM_rock ? n1(v_bind * 2.2, w) : v_fam == FAM_leaf ? 0.5 : n3(v_bind * 6.0, w);
    float lift = smoothstep(0.05, 0.45, edge), cav = smoothstep(-0.05, -0.5, edge);
    float tone = v_fam == FAM_porcelain || v_fam == FAM_leaf ? 0.10 : 0.30;
    base *= 1.0 - tone * 0.5 + tone * var;
    base *= 1.0 - 0.45 * cav;
    base = mix(base, base * 1.35 + 0.02, lift * 0.45);
    if (v_fam == FAM_porcelain) base = mix(base * vec3(0.74, 0.78, 0.92), base, smoothstep(0.25, 0.9, ao)); // lint:ok cool recess tint
    if (v_fam == FAM_clay) { // iron specks and ash blush from the firing
        float sp = smoothstep(0.80, 0.86, n3(v_bind * 48.0, w));
        base *= 1.0 - 0.35 * sp;
        base = mix(base, base * 1.28, smoothstep(0.45, 0.8, n3(v_bind * 2.6 + 4.0, w)) * smoothstep(0.0, 0.8, gn.y + 0.3));
    }
    if (v_fam == FAM_rock) { // walls: bind space is the world; metal carries "built"
        float built = metal; metal = 0.0;
        vec3 p = v_pos;
        float a = n1(p * 0.5), c = var;
        // Wild: painted planes. Three values by facing, a cool foot, clean pale edges; one slow hue drift, no grain.
        float lo = vnoise(p.xz * 0.35 + p.y * 0.2);
        vec3 wild = mix(base, srgb(ST_kiln), smoothstep(0.55, 0.75, vnoise(p.xz * 0.11 + 20.0)) * 0.45);
        wild *= 0.82 + 0.36 * smoothstep(0.35, 0.65, lo);
        wild *= mix(0.66, 1.12, smoothstep(-0.1, 0.7, gn.y));
        wild = mix(wild, srgb(ST_celadon) * 0.62, lift * 0.28);
        wild = mix(wild, srgb(ST_night), cav * 0.45);
        // Built: brick courses on the faces, slabs on top; fired black toward the foot in patches.
        vec2 uv = w.y > 0.6 ? p.xz * 1.5 : vec2(abs(gn.x) > abs(gn.z) ? p.z : p.x, p.y);
        vec2 b = w.y > 0.6 ? uv : uv * vec2(1.35, 3.2);
        b.x += 0.5 * mod(floor(b.y), 2.0) + 0.13 * sin(floor(b.y) * 7.1);
        vec2 bf = fract(b);
        float px = length(fwidth(b));
        float mortar = smoothstep(0.10 + px, 0.04, min(min(bf.x, 1.0 - bf.x) * 0.7, min(bf.y, 1.0 - bf.y))) * smoothstep(0.9, 0.3, px);
        float id = fract(sin(dot(floor(b), vec2(12.99, 78.23))) * 43758.5);
        vec3 cut = base * (0.66 + 0.42 * id * smoothstep(0.9, 0.3, px) + 0.25 * c);
        cut = mix(cut, srgb(ST_soot) * 0.8, smoothstep(0.55, 0.72, a) * 0.75);
        cut = mix(cut, srgb(ST_ink), mortar * 0.6);
        // Roofs are trodden earth and ash; only patches of the old slabs still show. Faces wear too.
        vec3 earth = mix(srgb(ST_ash_lo), srgb(ST_dirt_hi), c * 0.8) * 1.15;
        float bald = w.y > 0.6 ? smoothstep(0.56, 0.52, a) : smoothstep(0.46, 0.42, a) * 0.30;
        cut = mix(cut, earth, bald);
        base = mix(wild, cut, built);
        // Turf lies on whatever faces the sky, with a crisp scalloped hem and a dark line under it.
        float hem = gn.y + (vnoise(p.xz * 2.3 + p.y) - 0.5) * 0.30 + (lo - 0.5) * 0.25;
        float take = mix(1.0, smoothstep(0.50, 0.62, a), built);
        float sky = smoothstep(0.66, 0.72, hem) * take;
        base *= 1.0 - 0.35 * smoothstep(0.54, 0.64, hem) * (1.0 - sky) * take;
        vec3 turf_ = mix(srgb(ST_moss_hi), srgb(ST_turf) * 1.25, smoothstep(0.40, 0.60, lo));
        turf_ = mix(turf_, srgb(ST_fern_lo) * 1.35, smoothstep(0.52, 0.64, vnoise(p.xz * 0.17 + 30.0)) * 0.7);
        turf_ *= 0.90 + 0.22 * smoothstep(0.48, 0.60, vnoise(p.xz * 1.1 + 8.0));
        base = mix(base, turf_, sky);
        base *= mix(0.50, 1.0, smoothstep(0.15, 0.85, ao));
        vec2 q = max(max(vec2(-p.x, p.z), vec2(p.x, -p.z) - 140.0), vec2(0)); // lint:ok
        rough = 0.92;
        base *= exp(-length(q) * 0.10);
    }
    if (v_fam == FAM_leaf) {
        // Leaf masses in three flat values: shaded belly, body, moonlit crown. Stands differ in hue, single crowns in value.
        float up = gn.y * 0.6 + smoothstep(0.1, 2.6, v_bind.y) * 0.55 + (ao - 0.6) * 0.5;
        float stand = vnoise(v_pos.xz * 0.12 + 4.0) * 0.7 + vnoise(v_pos.xz * 0.45) * 0.3;
        vec3 body = mix(base, srgb(ST_blade) / 0.14 * dot(base, vec3(0.33)), smoothstep(0.50, 0.75, stand) * 0.55);
        base = body * mix(0.50, 1.0, smoothstep(0.10, 0.22, up));
        base = mix(base, body * 1.22, smoothstep(0.66, 0.78, up));
        base *= mix(0.85, 1.18, stand) * mix(0.6, 1.0, smoothstep(0.15, 0.8, ao));
        base *= 1.0 + 0.18 * lift;
    }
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

    // A blow splits the struck side only: coarse dark cracks lit from inside by the colour of the damage. Never a white-out.
    vec3 sore = vec3(0.0);
    if (v_hit.z > 0.01) {
        float side = smoothstep(0.30, 0.95, dot(gn, normalize(vec3(v_hit.x, 0.35, v_hit.y)))) * v_hit.z;
        vec3 tint = v_hit.w < 0.5 ? srgb(ST_ui_physical) : v_hit.w < 1.5 ? srgb(ST_ui_magic) : srgb(ST_moon);
        float cut = 0.0, halo = 0.0;
        if (side > 0.01 && (v_fam == FAM_porcelain || v_fam == FAM_clay || v_fam == FAM_stone)) {
            float f = max(v_freq, 1.0) * 0.8;
            float d = seams(v_bind * f + 3.7 + n3(v_bind * f * 2.0, w) * 0.4);
            float wd = 0.11 * side;
            cut = smoothstep(wd, wd * 0.5, d) * smoothstep(0.1, 0.4, side);
            halo = smoothstep(wd * 3.0, 0.0, d) * side;
        }
        base = mix(base, srgb(ST_soot) * 0.5, cut);
        float rim = pow(1.0 - max(dot(gn, normalize(frame.eye.xyz - v_pos)), 0.0), 2.5);
        sore = tint * (cut * smoothstep(0.25, 0.8, side) * 1.15 + halo * 0.10 + rim * side * 0.10);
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
    col += sore;
    col += ST_moon * v_inst.y; // outline checks only (look.zig)
    if (v_fam == FAM_rock || v_fam == FAM_leaf) { // the land dissolves into night past the edge
        vec2 q = max(max(vec2(-v_pos.x, v_pos.z), vec2(v_pos.x, -v_pos.z) - 140.0), vec2(0)); // lint:ok
        col = mix(srgb(ST_ink), col, exp(-length(q) * 0.16));
    }
    o_color = vec4(col, 1.0);
}

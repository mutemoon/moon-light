#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "noise.glsl"
#include "lit.glsl"
#include "style_ui.glsl"
#include "terrain.glsl"
#include "paint.glsl"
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
layout(location = 10) flat in float v_fade; // brush around an ally: share of MSAA samples dropped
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

vec3 hash3(vec3 p) { return h33(p); }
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

// Everything that glows breathes: a slow swell and ebb, each object a little out of step with its neighbours.
float breath(float ph) {
    float b = 0.5 + 0.5 * sin(frame.sun.w * 1.35 + ph);
    return b * b * (3.0 - 2.0 * b);
}

// Brush thins out around an ally: whole MSAA samples drop out, spread over a 2x2 pixel block,
// so the resolve reads as glass (16 steps) without a blended pass. Written on every path: an unwritten mask is undefined.
void thin() {
    if (v_fade < 0.01) { gl_SampleMask[0] = -1; return; }
    ivec2 q = ivec2(gl_FragCoord.xy) & 1;
    int b = (q.x ^ q.y) * 2 + q.y; // 0 2 / 3 1
    int n = (int(round((1.0 - v_fade) * 16.0)) + 3 - b) / 4;
    if (n <= 0) discard;
    int m = (1 << n) - 1;
    gl_SampleMask[0] = ((m << b) | (m >> (4 - b))) & 15;
}

void main() {
    thin();
    vec3 gn = normalize(v_normal);
    vec3 w = abs(gn) / dot(abs(gn), vec3(1));
    float texel = length(fwidth(v_bind));
    float fade = v_fam == FAM_rock ? smoothstep(0.10, 0.02, texel) : smoothstep(0.012, 0.003, texel);
    if (v_fam == FAM_leaf || v_fam >= FAM_anime_skin) fade = 0.0; // blades & baked anime heroes carry clean normals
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
        n = safe_normalize(abs(det) * gn - grad * fade, gn);
    }
    float metal = v_mat.x, rough = clamp(v_mat.y, 0.08, 1.0), ao = v_mat.z;
    float edge = (v_mat.w - 0.5) * 2.0;
    vec3 base = srgb(v_color.rgb);
    float tone_lit = 1.0;

    // Shared hand-painted treatment: broad value variation, darker recesses, lighter edges (skip noise on baked anime).
    float cav = smoothstep(-0.05, -0.5, edge);
    if (v_fam < FAM_anime_skin) {
        if (var < 0.0) var = v_fam == FAM_rock ? n1(v_bind * 2.2, w) : v_fam == FAM_leaf ? 0.5 : n3(v_bind * 6.0, w);
        float lift = smoothstep(0.05, 0.45, edge);
        float tone = v_fam == FAM_porcelain ? 0.10 : v_fam == FAM_leaf || v_fam == FAM_rock ? 0.0 : 0.30;
        base *= 1.0 - tone * 0.5 + tone * var;
        if (v_fam != FAM_rock && v_fam != FAM_leaf) {
            base *= 1.0 - 0.45 * cav;
            base = mix(base, base * 1.35 + 0.02, lift * 0.45);
        }
    }
    if (v_fam == FAM_porcelain) base = mix(base * vec3(0.74, 0.78, 0.92), base, smoothstep(0.25, 0.9, ao)); // lint:ok cool recess tint
    if (v_fam == FAM_clay) { // iron specks and ash blush from the firing
        float sp = smoothstep(0.80, 0.86, n3(v_bind * 48.0, w));
        base *= 1.0 - 0.35 * sp;
        base = mix(base, base * 1.28, smoothstep(0.45, 0.8, n3(v_bind * 2.6 + 4.0, w)) * smoothstep(0.0, 0.8, gn.y + 0.3));
    }
    if (v_fam == FAM_rock) { // walls and loose stone: painted planes, mossed on top
        float loose = v_mat.x; // standing stones and loose rock bare their faces; turf mounds stay green
        metal = 0.0;
        vec3 p = v_pos;
        float lo = vnoise(p.xz * 0.22 + p.y * 0.15);
        // One stone colour, two values by facing; the shade side stays flat.
        vec3 wild = base * (0.92 + 0.14 * smoothstep(0.40, 0.60, lo));
        wild *= mix(0.70, 1.06, smoothstep(0.05, 0.55, gn.y + 0.25));
        // Pale highlights on some edges only: a slow mask says which runs of edge are cut sharp, the rest stay blunt.
        float keen = smoothstep(0.52, 0.60, vnoise(p.xz * 0.55 + p.y * 0.4 + 11.0));
        float ridge = smoothstep(0.30, 0.42, edge) * keen + smoothstep(0.45, 0.85, edge) * 0.25 * (1.0 - keen);
        wild = mix(wild, srgb(ST_mist) * 0.75, ridge * 0.55 * smoothstep(-0.3, 0.4, gn.y));
        wild = mix(wild, wild * 0.72, cav * 0.6);
        base = wild;
        // Turf on whatever faces the sky. On stone only about half wear it, some just a scrap on the very top.
        if (v_inst.z <= 3.5) {
            float mossy = mix(1.0, smoothstep(0.38, 0.62, vnoise(p.xz * 0.30 + 71.0)), loose);
            float hem = gn.y + (vnoise(p.xz * 1.4 + p.y) - 0.5) * 0.26 + (lo - 0.5) * 0.18;
            float th = mix(1.30, 0.62, mossy);
            float sky = smoothstep(th, th + 0.04, hem);
            base *= 1.0 - 0.32 * smoothstep(th - 0.10, th, hem) * (1.0 - sky);
            vec3 turf_ = mix(srgb(ST_moss_hi), srgb(ST_turf) * 1.2, 0.55);
            turf_ = mix(turf_, srgb(ST_fern_lo) * 1.3, smoothstep(0.55, 0.62, vnoise(p.xz * 0.09 + 30.0)) * 0.5);
            // Crests yellow-green, falling to plain green down the slope.
            float rel = p.y - floor_h(vec2(p.x, -p.z));
            float crest = smoothstep(0.25, 1.9, rel) * smoothstep(0.55, 0.95, gn.y);
            turf_ = mix(turf_, srgb(ST_leaf_top), crest * 0.55);
            // Brush dabs laid in drifting directions: a few tones of one green, never a new colour.
            float ang = vnoise(p.xz * 0.07 + 3.0) * 6.2832;
            vec2 dq = mat2(cos(ang), -sin(ang), sin(ang), cos(ang)) * p.xz;
            vec2 at_;
            vec3 dab = dabs(dq, vec2(0.95, 0.20), 11.0, at_);
            vec3 dab2 = dabs(dq * 1.6 + 7.0, vec2(0.95, 0.20), 23.0, at_);
            turf_ *= mix(0.95, 1.07, dab.x * dab.z) * mix(1.0, 0.95, dab2.x * (1.0 - dab2.z));
            turf_ = mix(turf_, srgb(ST_leaf_top), dab.x * step(0.72, dab.y) * (0.12 + 0.20 * crest));
            turf_ = mix(turf_, turf_ * 1.22, smoothstep(th + 0.08, th + 0.02, hem) * sky);
            base = mix(base, turf_, sky);
        }
        ao = mix(0.75, 1.0, ao);
        vec2 q = max(max(vec2(-p.x, p.z), vec2(p.x, -p.z) - 140.0), vec2(0)); // lint:ok
        rough = 0.92;
        base *= exp(-length(q) * 0.10);
    }
    if (v_fam == FAM_leaf) {
        // Whole masses, not leaves: one colour per plant from the stand it grows in; light and shade are lit()'s two bands.
        float across = v_mat.x, along = v_mat.w; // clump coordinates (sculpt/foliage.zig)
        metal = 0.0;
        float stand = vnoise(v_pos.xz * 0.07 + 4.0);
        base = mix(base, srgb(ST_blade) / 0.14 * dot(base, vec3(0.33)), smoothstep(0.45, 0.75, stand) * 0.30);
        base *= mix(0.94, 1.06, stand) * mix(0.90, 1.0, smoothstep(0.3, 0.9, ao));
        // Strokes run from the root of each clump to its head; the head drags dry and a little yellower.
        float clump = step(0.01, across); // sculpted grass and ivy have no clump coordinates
        float seed = dot(floor(v_bind * 2.5), vec3(1.7, 9.2, 4.1));
        float bristle = mix(0.5, vnoise(vec2(across * 7.0 + seed, along * 1.5)), clump);
        float dry = clump * smoothstep(0.62, 0.95, along) * smoothstep(0.50, 0.70, vnoise(vec2(across * 12.0 + seed, along * 3.0)));
        // Lit side only, so the shade stays one flat value: each clump darkens toward its root and under the tier above.
        tone_lit = mix(0.92, 1.08, bristle) * mix(0.60, 1.08, smoothstep(0.30, 0.95, along) * clump + (1.0 - clump));
        base = mix(base, srgb(ST_leaf_top), dry * 0.30);
        // The line between light and shade breaks along the same strokes instead of running smooth.
        n = normalize(n + normalize(frame.sun.xyz) * (bristle - 0.5) * 0.55);
        ao = mix(0.88, 1.0, ao);
    }
    if (v_inst.z > 3.5) {
        // Explicit VFX tint override keeps warm tinted base.
    } else if (v_inst.z > 2.5) {
        float lu = dot(base, vec3(0.333));
        base = mix(base, srgb(ST_mist) * (0.45 + 0.42 * lu), 0.94);
        metal = 0.0;
        rough = 0.92;
    } else if (v_inst.z > 1.5) {
        float lu = dot(base, vec3(0.333));
        base = srgb(ST_gold) * (0.68 + 0.48 * lu);
        metal = 0.92;
        rough = 0.22;
    } else if (v_inst.z > 0.5) {
        base = mix(base, srgb(ST_mist), 0.6);
    }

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

    // Camp stones: a few faint fissures in the zone's colour, breathing slowly. Never brighter than the moon caps.
    float vein = 0.0;
    if (v_hue.a > 0.01 && v_fam == FAM_rock) {
        // One or two wandering lines, not a net: the mid isoline of a slow noise, kept only where a second noise allows.
        float s = abs(n3(v_bind * 0.9 + 2.0, w) - 0.5);
        float reach = smoothstep(0.48, 0.62, vnoise(v_bind.xz * 0.9 + v_bind.y * 0.7 + 3.0)) * v_hue.a;
        float wd = 0.022 * reach;
        vein = smoothstep(wd, wd * 0.25, s) * step(0.01, reach) * smoothstep(-0.2, 0.3, 1.0 - abs(gn.y));
        base = mix(base, srgb(ST_soot) * 0.6, vein);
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
        float rim = pow(1.0 - clamp(dot(gn, normalize(frame.eye.xyz - v_pos)), 0.0, 1.0), 2.5);
        sore = tint * (cut * smoothstep(0.25, 0.8, side) * 1.15 + halo * 0.10 + rim * side * 0.10);
    }

    Surface s = Surface(v_pos, n, gn, base, metal, rough, ao, v_fam, tone_lit);
    vec3 col = lit(s);
    if (v_inst.z > 1.5 && v_inst.z < 2.5) {
        float srim = pow(1.0 - clamp(dot(gn, normalize(frame.eye.xyz - v_pos)), 0.0, 1.0), 2.2);
        col += srgb(ST_gold) * (0.14 + 0.36 * srim);
    }
    if (v_color.a > 0.02) {
        vec3 c = srgb(v_color.rgb);
        float nv = max(dot(n, normalize(frame.eye.xyz - v_pos)), 0.0);
        float inner = n3(v_bind * 10.0 + vec3(0, -frame.sun.w * 0.25, 0), w);
        float pulse = mix(0.68, 1.15, breath(vnoise(v_pos.xz * 0.05) * 6.2832));
        col += c * v_color.a * (0.8 + 1.5 * v_inst.w) * (0.45 + 0.45 * nv + inner * 0.8 + max(edge, 0.0) * 0.8) * pulse;
    }
    vec3 hue = srgb(v_hue.rgb);
    float beat = 0.75 + 0.25 * sin(frame.sun.w * 4.0);
    col += hue * (crack * 1.3 + seam_glow * 0.22) * beat * v_hue.a;
    col += hue * vein * mix(0.16, 0.42, breath(vnoise(v_pos.xz * 0.05) * 6.2832 + 1.7));
    col += sore;
    if (v_inst.y < -0.001) {
        float frim = pow(1.0 - clamp(dot(gn, normalize(frame.eye.xyz - v_pos)), 0.0, 1.0), 2.1);
        col += srgb(v_hue.rgb) * (-v_inst.y) * (0.14 + 0.86 * frim);
    } else {
        col += ST_moon * v_inst.y; // outline checks only (look.zig)
    }
    if (v_fam == FAM_rock || v_fam == FAM_leaf) { // the land dissolves into night past the edge
        vec2 q = max(max(vec2(-v_pos.x, v_pos.z), vec2(v_pos.x, -v_pos.z) - 140.0), vec2(0)); // lint:ok
        col = mix(srgb(ST_ink), col, exp(-length(q) * 0.16));
    }
    o_color = vec4(col, 1.0);
}

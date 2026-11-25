#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "noise.glsl"
#include "lit.glsl"
#include "terrain.glsl"
layout(location = 0) in vec3 v_pos;
layout(location = 1) in vec3 v_normal;
layout(location = 2) flat in uint v_water;
layout(location = 0) out vec4 o_color;

// Irregular flagstones: x = distance to the joint, y = per-stone random.
vec2 flags(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    float a = 9.0, b = 9.0, id = 0.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        vec2 g = vec2(x, y);
        vec2 o = vec2(h21(i + g), h21(i + g + 37.0)) * 0.75;
        float d = length(g + o - f);
        if (d < a) { b = a; a = d; id = h21(i + g + 91.0); } else b = min(b, d);
    }
    return vec2(b - a, id);
}
// Scattered leaves: one per cell, each with its own turn, size and chance. x = cover, y = tone.
vec2 leaves(vec2 p, float chance) {
    vec2 i = floor(p), f = fract(p) - 0.5;
    float a = h21(i + 11.0), b = h21(i + 53.0), k = h21(i + 97.0);
    f -= (vec2(a, b) - 0.5) * 0.5;
    float an = a * 37.0;
    f = vec2(f.x * cos(an) - f.y * sin(an), f.x * sin(an) + f.y * cos(an));
    float l = 0.13 + 0.13 * k, x = f.x / l;
    float w = l * 0.42 * (1.0 - x * x) * (0.8 + 0.3 * x);
    float on = step(k, chance) * step(abs(x), 1.0);
    float e = fwidth(f.y) + 0.004;
    return vec2(on * smoothstep(e, -e, abs(f.y) - w) * (1.0 - 0.35 * smoothstep(e + 0.012, 0.0, abs(f.y))), b);
}
// Pebbles: x = cover, y = height, z = tone.
vec3 stones(vec2 p, float chance) {
    vec2 i = floor(p), f = fract(p) - 0.5;
    float a = h21(i + 5.0), b = h21(i + 71.0), k = h21(i + 23.0);
    f -= (vec2(a, b) - 0.5) * 0.5;
    f.x *= 0.75 + 0.5 * b;
    float r = 0.06 + 0.19 * k * k, d = length(f) / r;
    float on = step(b, chance);
    return vec3(on * smoothstep(1.0, 0.8, d), on * sqrt(max(1.0 - d * d, 0.0)) * r * 3.0, k);
}
// Layers meet where the taller one pokes through: w = weight, h = that layer's relief 0..1.
float meet(float w, float h, float soft) { return smoothstep(0.5 - soft, 0.5 + soft, w + (h - 0.5) * 0.7 * smoothstep(0.0, 0.25, w) * smoothstep(1.0, 0.75, w)); }

void main() {
    vec2 p = vec2(v_pos.x, -v_pos.z);
    vec4 m = land(p);
    vec2 wb = wet_brush(p);
    float px = length(fwidth(p));
    float fine = smoothstep(0.10, 0.02, px);
    float n0 = vnoise(p * 0.06 + 2.0), n1 = fbm(p * 0.16), n2 = fbm(p * 0.7 + 5.0), n3 = mix(0.5, vnoise(p * 3.0) * 0.6 + vnoise(p * 7.3) * 0.4, fine);

    // Moss over trodden clay: feet keep the middle of every path bare, moss and litter bank up against the walls.
    float open_ = smoothstep(0.3, 2.4, m.w + (n2 - 0.5) * 1.6);
    vec3 moss = mix(srgb(ST_moss_lo), srgb(ST_moss_hi), smoothstep(0.25, 0.75, n1 * 0.6 + n2 * 0.4));
    float crk = fbm(p * 0.55 + 31.0);
    moss = mix(moss, srgb(ST_fern_lo) * (0.8 + 0.6 * n3), smoothstep(0.50, 0.68, n0 + (n2 - 0.5) * 0.5) * 0.75);
    // Short nap: streaks that lie with the slope of a slow field.
    float nap = vnoise(vec2(p.x * 3.0 + p.y * 2.0, p.y * 11.0 - p.x * 7.0) + n1 * 6.0);
    moss *= mix(1.0, 0.70 + 0.60 * nap, fine);
    vec3 dirt = mix(srgb(ST_dirt_lo), srgb(ST_dirt_hi), n2 * 0.6 + n3 * 0.4);
    dirt *= 1.0 - 0.28 * smoothstep(0.035, 0.0, abs(crk - 0.5)) * fine; // dry cracks
    float bare = smoothstep(0.42, 0.66, open_ * 0.55 + n2 * 0.35 + n3 * 0.15 + (n0 - 0.5) * 0.5);
    vec3 base = mix(moss, dirt, bare * 0.85);
    base *= 0.84 + 0.30 * n3;
    float rough = 0.95, relief = n3 * 0.5 + n2 * 0.3;
    // Gravel works loose where feet pass; leaves collect in the lee of walls and along drifts.
    vec3 gr = stones(p * 2.7, 0.12 + 0.5 * smoothstep(0.50, 0.72, n1)) * fine;
    base = mix(base, mix(srgb(ST_dirt_hi), srgb(ST_path_hi), gr.z) * (0.65 + 0.6 * gr.y), gr.x * bare * 0.8);
    relief += gr.y * bare * 0.7;
    // Sherd litter, in drifts only.
    float drift = smoothstep(0.60, 0.74, n1 + (n0 - 0.5) * 0.4) * fine;
    if (drift > 0.01) {
        vec2 sf = flags(p * 2.6);
        base = mix(base, srgb(ST_clay) * 0.6, step(0.88, sf.y) * smoothstep(0.16, 0.22, sf.x) * drift * 0.7);
    }

    // Kiln ash: warm, dead, raked by the wind.
    if (m.z > 0.01) {
        float rake = fbm(vec2(p.x * 0.9 + p.y * 0.4, p.y * 3.4) + n2);
        vec3 ash = mix(srgb(ST_ash_lo), srgb(ST_ash_hi), rake * 0.6 + n3 * 0.4);
        ash = mix(ash, srgb(ST_soot) * 0.7, smoothstep(0.62, 0.72, n2) * 0.7);
        float w_ash = meet(m.z, rake, 0.22);
        base = mix(base, ash, w_ash);
    }

    // Lane: worn slabs, sunk at the crown, broken away at the verge.
    float lane = 0.0;
    if (m.x > 0.01) {
        vec2 fl = flags(p * 0.74 + (n2 - 0.5) * 0.4);
        float joint = smoothstep(0.10 + px, 0.03, fl.x);
        vec3 path = mix(srgb(ST_path_lo), srgb(ST_path_hi), fl.y * 0.75 + n2 * 0.25) * (0.80 + 0.30 * n3);
        // Hairline splits across some slabs, moss creeping out of joints, the crown polished by traffic.
        float split = smoothstep(0.016 + px * 0.3, 0.0, abs(crk - 0.5)) * step(0.45, fl.y) * fine;
        path *= 1.0 - 0.25 * split;
        float crown_ = smoothstep(0.75, 1.0, m.x);
        path = mix(path, path * 1.12, crown_ * smoothstep(0.1, 0.3, fl.x));
        float creep = smoothstep(0.34, 0.06, fl.x - (n2 - 0.45) * 0.5) * smoothstep(0.40, 0.62, n1 + (1.0 - crown_) * 0.22);
        path = mix(path, moss * 1.15, creep * 0.75);
        float gone = step(0.86, fl.y) * smoothstep(0.2, 0.5, n1); // missing stones near the edges
        path = mix(path, dirt * 0.9, max(joint * 0.85, gone * 0.9));
        lane = smoothstep(0.40, 0.46, m.x + (fl.y - 0.5) * 0.50 * smoothstep(0.9, 0.6, m.x) - joint * 0.12 + (n3 - 0.5) * 0.10);
        base *= 1.0 - 0.45 * smoothstep(0.02, 0.45, m.x) * (1.0 - lane);
        base = mix(base, path, lane);
        relief = mix(relief, 0.9 - joint, lane);
    }

    // Base court: coursed paving, two thin gold lines.
    float pave = 0.0;
    if (m.y > 0.01) {
        vec2 c = (p.x + p.y < MAP) ? vec2(21.0) : vec2(MAP - 21.0);
        vec2 q = p - c;
        float r = length(q), ring = floor(r / 1.6);
        float seg = max(6.0, floor(ring * 5.0));
        float an = atan(q.y, q.x) / 6.2831853 * seg + h21(vec2(ring, 3.0));
        float jr = abs(fract(r / 1.6) - 0.5), ja = abs(fract(an) - 0.5) * r * 6.2831853 / seg / 1.6;
        float tj = max(smoothstep(0.44, 0.49, jr), smoothstep(0.06, 0.02, (r * 3.14159 / seg / 1.6) - ja));
        float tid = h21(vec2(ring, floor(an)));
        vec3 tile = mix(srgb(ST_tile_lo), srgb(ST_tile_hi), tid * 0.7 + n2 * 0.3) * (0.82 + 0.25 * n3);
        tile = mix(tile, srgb(ST_moss_lo), max(tj * 0.8, step(0.86, tid) * smoothstep(0.4, 0.7, n2)));
        float inlay = (ring == 4.0 ? 1.0 : 0.0) * smoothstep(0.43, 0.47, jr) * smoothstep(0.3, 0.5, n1);
        pave = meet(m.y, 1.0 - tj * 0.6, 0.10);
        base = mix(base, tile, pave);
        base = mix(base, srgb(ST_gold) * 0.45, inlay * pave);
        // Dust and moss blow in from the rim; the walked ring round the heart stays clean.
        base = mix(base, mix(moss, dirt, n2), pave * smoothstep(0.46, 0.66, n1 * 0.6 + n2 * 0.4 + (r - 11.0) * 0.022) * 0.55);
        relief = mix(relief, 0.9 - tj * 0.35, pave);
    }
    rough = mix(rough, 0.8, max(lane, pave));

    // Leaf fall: over everything but the polished middle, thick under walls.
    float fall = (0.10 + 0.55 * smoothstep(2.2, 0.2, m.w) + 0.5 * smoothstep(0.52, 0.72, n1)) * (1.0 - 0.8 * smoothstep(0.7, 1.0, m.x)) * (1.0 - 0.75 * pave) * (1.0 - 0.8 * smoothstep(0.2, 0.6, m.z));
    if (fine > 0.01 && wb.x > 0.4 && fall > 0.02) {
        vec2 la = leaves(p * 1.35, fall * 0.6), lb = leaves(p * 2.3 + 19.0, fall * 0.65);
        vec3 lc = mix(srgb(ST_litter), srgb(ST_fern_lo) * 1.5, step(0.62, la.y)) * (0.55 + 0.7 * la.y);
        base = mix(base, lc, la.x * fine * 0.85);
        base = mix(base, srgb(ST_litter) * (0.45 + 0.6 * lb.y), lb.x * fine * 0.75);
        relief += (la.x + lb.x) * 0.25;
    }
    // Rain still standing in the low places.
    float pool = smoothstep(0.70, 0.735, n1 * 0.6 + n0 * 0.4 + (n2 - 0.5) * 0.12) * (1.0 - pave) * (1.0 - lane) * (1.0 - smoothstep(0.1, 0.4, m.z)) * smoothstep(0.5, 1.2, m.w) * smoothstep(0.5, 1.5, wb.x);
    base *= 1.0 - 0.40 * pool;
    rough = mix(rough, 0.12, pool);
    base = mix(base, srgb(ST_water_hi) * 0.8, pool * 0.45);
    relief = mix(relief, 0.0, pool);
    // Brush floor: dark, matted.
    base = mix(base, srgb(ST_moss_lo) * 0.62, smoothstep(0.1, 0.6, wb.y));
    // Wet margin, then the bed.
    float damp = smoothstep(1.5, 0.0, wb.x + (n2 - 0.5) * 1.6) * (1.0 - 0.7 * lane);
    vec3 bank = mix(srgb(ST_bank), srgb(ST_dirt_hi), n3 * 0.5) * (0.8 + 0.5 * smoothstep(0.5, 0.75, n3));
    base = mix(base, bank * 0.72, damp * 0.9);
    rough = mix(rough, 0.45, damp * 0.7);
    vec3 bs = stones(p * 1.9 + 7.0, 0.35 + 0.5 * smoothstep(0.4, 0.6, n1)) * fine;
    base = mix(base, mix(srgb(ST_bank), srgb(ST_path_hi), bs.z) * (0.55 + 0.6 * bs.y), bs.x * damp * 0.9);
    relief += bs.y * damp;
    // Wrack line: what the last high water left.
    base = mix(base, srgb(ST_litter) * 0.5, smoothstep(0.22, 0.0, abs(wb.x - 0.75 + (n2 - 0.5) * 1.4)) * smoothstep(0.42, 0.6, n3) * 0.6 * (1.0 - lane));
    // Contact shade at the foot of walls.
    base *= mix(0.42, 1.0, smoothstep(-0.3, 1.3, m.w + (n2 - 0.5) * 0.4));

    vec3 gn = normalize(v_normal), n = gn;
    vec3 dpx = dFdx(v_pos), dpy = dFdy(v_pos);
    vec3 r1 = cross(dpy, gn), r2 = cross(gn, dpx);
    float det = dot(dpx, r1);
    n = normalize(abs(det) * gn - sign(det) * (dFdx(relief) * r1 + dFdy(relief) * r2) * 0.10 * fine);
    float ao = 1.0;

    if (v_water == 1u) {
        float t = frame.sun.w, depth = WATER_Y - floor_h(p);
        // Ink-dark water: two drifting normals catch the moon, the bed shows at the rim.
        vec2 fa = p * 0.55 + vec2(0.05, -0.16) * t, fb = p * 1.7 + vec2(-0.12, -0.09) * t;
        vec2 e = vec2(0.12, 0.0);
        float ha = vnoise(fa) + 0.4 * vnoise(fb);
        vec2 g = vec2(vnoise(fa + e) + 0.4 * vnoise(fb + e * 2.0) - ha, vnoise(fa + e.yx) + 0.4 * vnoise(fb + e.yx * 2.0) - ha) / 0.12;
        n = normalize(vec3(-g.x * 0.12, 1.0, g.y * 0.12));
        gn = vec3(0, 1, 0);
        vec3 deep = mix(srgb(ST_water_lo), srgb(ST_water_hi), 0.35 + 0.4 * n1 + 0.15 * smoothstep(0.35, 1.1, ha));
        float clear = exp(-max(depth, 0.0) * 4.5);
        vec3 wc = mix(deep, base * 1.6 + srgb(ST_water_hi) * 0.35, clear * 0.85);
        // Moving light on the shallows, weed beds further out.
        float ca = smoothstep(0.10, 0.0, abs(ha - 0.70)) * smoothstep(0.30, 0.05, depth) * smoothstep(0.45, 0.65, n1);
        wc += srgb(ST_mist) * ca * 0.04;
        wc = mix(wc, srgb(ST_moss_lo) * 0.8, smoothstep(0.52, 0.66, crk + 0.04 * ha) * 0.55 * (1.0 - clear));
        float line = abs(wb.x + 0.35 + (n2 - 0.5) * 1.2 + 0.10 * sin(t * 0.7 + n1 * 18.0));
        float shore = smoothstep(0.14, 0.0, line) * smoothstep(0.48, 0.70, fbm(p * 0.8 - t * 0.05));
        // Wavelets run in toward the bank and die there.
        float run = sin(wb.x * 9.0 + t * 1.1 + n2 * 7.0 + n1 * 12.0);
        float lap = smoothstep(0.86, 1.0, run) * smoothstep(-1.3, -0.3, wb.x) * smoothstep(0.45, 0.6, n1);
        base = mix(wc, srgb(ST_mist), shore * 0.30 + lap * 0.07);
        rough = 0.16;
        relief = 0.0;
    }
    vec2 o = max(max(-p, p - MAP), vec2(0));
    float fog = exp(-length(o) * 0.16);
    Surface s = Surface(v_pos, n, gn, base * mix(0.25, 1.0, fog), 0.0, rough, ao, FAM_stone);
    o_color = vec4(mix(srgb(ST_ink), lit(s), fog), 1.0);
}

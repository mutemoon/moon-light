#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "noise.glsl"
#include "lit.glsl"
layout(location = 0) in vec3 v_pos;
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

void main() {
    vec2 p = vec2(v_pos.x, -v_pos.z);
    vec3 m = texture(ground_tex, p / 140.0).rgb; // r lane, g water, b base paving
    float n1 = fbm(p * 0.16), n2 = fbm(p * 0.7 + 5.0), n3 = fbm(p * 3.0);
    float px = length(fwidth(p));

    // Moss: broad painted patches, no high-frequency speckle.
    vec3 moss = mix(srgb(ST_moss_lo), srgb(ST_moss_hi), smoothstep(0.25, 0.75, n1 * 0.6 + n2 * 0.4));
    moss *= 0.88 + 0.24 * smoothstep(0.35, 0.7, n3);
    float rough = 0.95;

    // Lane: worn slabs of kiln stone, mortar replaced by moss at the verge.
    vec2 fl = flags(p * 0.62 + (n2 - 0.5) * 0.4);
    float joint = smoothstep(0.10 + px, 0.03, fl.x);
    vec3 path = mix(srgb(ST_path_lo), srgb(ST_path_hi), fl.y * 0.7 + n2 * 0.3) * (0.86 + 0.2 * n3);
    path = mix(path, srgb(ST_moss_lo) * 0.8, joint * 0.85);

    // Base: ring-laid paving with thin gold inlay.
    vec2 c = (p.x + p.y < 140.0) ? vec2(18.5, 18.5) : vec2(121.5, 121.5);
    vec2 q = p - c;
    float r = length(q), ring = floor(r / 1.6);
    float seg = max(6.0, floor(ring * 5.0));
    float an = atan(q.y, q.x) / 6.2831853 * seg + ring * 0.37;
    float jr = abs(fract(r / 1.6) - 0.5), ja = abs(fract(an) - 0.5) * r * 6.2831853 / seg / 1.6;
    float tj = max(smoothstep(0.44, 0.49, jr), smoothstep(0.06, 0.02, (r * 3.14159 / seg / 1.6) - ja));
    vec3 tile = mix(srgb(ST_tile_lo), srgb(ST_tile_hi), h21(vec2(ring, floor(an))) * 0.6 + n2 * 0.4);
    tile = mix(tile, srgb(ST_night), tj * 0.8);
    float inlay = step(0.5, abs(ring - 4.0) < 0.5 || abs(ring - 2.0) < 0.5 ? 1.0 : 0.0) * smoothstep(0.43, 0.47, jr);

    float lane = smoothstep(0.42, 0.58, m.r + (n2 - 0.5) * 0.5);
    float pave = smoothstep(0.45, 0.55, m.b);
    float wet = smoothstep(0.42, 0.56, m.g * (1.0 - 0.8 * m.r) + (n2 - 0.5) * 0.2);
    vec3 base = mix(moss, path, lane);
    // Contact darkening where surfaces meet.
    base *= 1.0 - 0.35 * lane * (1.0 - lane) * 4.0 * 0.6;
    base = mix(base, tile, pave);
    base = mix(base, srgb(ST_gold) * 0.7, inlay * pave);
    float bank = smoothstep(0.20, 0.45, m.g * (1.0 - 0.8 * m.r) + (n2 - 0.5) * 0.2);
    base *= 1.0 - 0.45 * bank;
    rough = mix(rough, 0.75, max(lane, pave));

    vec3 n = vec3(0, 1, 0);
    if (wet > 0.0) {
        float t = frame.sun.w;
        // Still ink-dark water: two drifting normals catch the moon, the colour barely changes.
        vec2 fa = p * 0.55 + vec2(0.05, -0.16) * t, fb = p * 1.3 + vec2(-0.12, -0.09) * t;
        vec2 e = vec2(0.12, 0.0);
        float ha = vnoise(fa) + 0.4 * vnoise(fb);
        vec2 g = vec2(vnoise(fa + e) + 0.4 * vnoise(fb + e * 2.0) - ha, vnoise(fa + e.yx) + 0.4 * vnoise(fb + e.yx * 2.0) - ha) / 0.12;
        vec3 wn = normalize(vec3(-g.x * 0.10, 1.0, g.y * 0.10));
        vec3 water = mix(srgb(ST_water_lo), srgb(ST_water_hi), smoothstep(0.35, 1.1, ha));
        float shore = smoothstep(0.75, 0.35, wet) * smoothstep(0.45, 0.6, fbm(p * 1.6 - t * 0.15));
        water = mix(water, srgb(ST_mist), shore * 0.35);
        base = mix(base, water, wet);
        n = normalize(mix(n, wn, wet));
        rough = mix(rough, 0.24, wet);
    }
    vec2 out_d = max(max(-p, p - vec2(140.0)), vec2(0));
    float fog = exp(-length(out_d) * 0.16);
    Surface s = Surface(v_pos, n, vec3(0, 1, 0), base * mix(0.25, 1.0, fog), 0.0, rough, 1.0, FAM_stone);
    o_color = vec4(mix(srgb(ST_ink), lit(s), fog), 1.0);
}

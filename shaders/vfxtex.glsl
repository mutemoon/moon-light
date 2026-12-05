// Procedural effect textures (src/vfxtex): one layer per texture. R shape, G core heat, B erosion order, A flow detail.
layout(set = 0, binding = 6) uniform sampler2DArray vfx_tex;

// tex: x layer, y grid (+16 random variants, +32 cel-toon burn edge), z flow speed (uv/s along u), w erosion:
// > 0 dissolves over the last w of life; < 0 draws in over the first |w| and dissolves over the last third.
vec4 vfxCell(float layer, float g, float cell, vec2 uv) {
    vec2 c = vec2(mod(cell, g), floor(cell / g));
    return texture(vfx_tex, vec3((c + clamp(uv, 0.002, 0.998)) / g, layer));
}
vec2 vfxWarp(vec2 uv, vec4 m, float seed, float time) {
    if (m.x < 0.0 || m.w >= 0.0) return uv;
    vec2 q = uv * abs(m.w) + m.yz * time + vec2(seed * 5.3, seed * 2.9);
    vec2 n = vec2(texture(vfx_tex, vec3(q, m.x)).r, texture(vfx_tex, vec3(q + vec2(0.37, 0.71), m.x)).r);
    return uv + (n - 0.5) * 0.14;
}
vec4 vfxSample(vec4 tex, vec2 uv, float seed, float t, float time) {
    bool toon = tex.y >= 32.0;
    float ym = mod(tex.y, 32.0);
    float g = mod(ym, 16.0), n = g * g;
    vec4 s;
    if (g < 1.5) s = texture(vfx_tex, vec3(uv, tex.x));
    else if (ym >= 16.0) s = vfxCell(tex.x, g, floor(seed * n * 0.999), uv);
    else {
        float f = clamp(t, 0.0, 1.0) * (n - 1.0), f0 = floor(f);
        s = mix(vfxCell(tex.x, g, f0, uv), vfxCell(tex.x, g, min(f0 + 1.0, n - 1.0), uv), f - f0);
    }
    // Flow: the detail channel slides along u and breaks the shape up as it goes.
    float d = texture(vfx_tex, vec3(uv * vec2(1.0, 1.0) + vec2(seed * 3.7 - time * tex.z, seed * 1.3), tex.x)).a;
    s.r *= mix(1.0, 0.35 + 1.3 * d, tex.z != 0.0 ? 0.75 : 0.35);
    float e = tex.w;
    if (toon) {
        if (e > 0.0) {
            float thr = smoothstep(1.0 - e, 1.0, t) * 1.05;
            float burn = smoothstep(0.09, 0.0, abs(s.b - thr)) * step(0.05, s.r);
            s.r *= smoothstep(thr - 0.02, thr + 0.02, s.b);
            s.g = clamp(s.g + burn * 0.9, 0.0, 1.0);
        } else if (e < 0.0) {
            float rv = clamp(t / -e, 0.0, 1.0) * 1.15;
            float thr = smoothstep(0.66, 1.0, t) * 1.05;
            float burn = smoothstep(0.09, 0.0, abs(s.b - rv)) * step(0.05, s.r);
            s.r *= smoothstep(rv + 0.02, rv - 0.02, s.b) * smoothstep(thr - 0.02, thr + 0.02, 1.0 - s.b * 0.3 - 0.35 + s.r * 0.35);
            s.g = clamp(s.g + burn * 0.9, 0.0, 1.0);
        }
        return s;
    }
    if (e > 0.0) {
        float thr = smoothstep(1.0 - e, 1.0, t) * 1.1;
        s.r *= smoothstep(thr - 0.12, thr, s.b);
    } else if (e < 0.0) {
        float rv = clamp(t / -e, 0.0, 1.0) * 1.15;
        float thr = smoothstep(0.66, 1.0, t) * 1.1;
        s.r *= smoothstep(rv, rv - 0.08, s.b) * smoothstep(thr - 0.12, thr, 1.0 - s.b * 0.3 - 0.35 + s.r * 0.35);
    }
    return s;
}
// Second texture (m: x layer or -1, yz uv scroll per second, |w| tiling; w < 0 also enables UV flow warp).
vec4 vfxMask(vec4 s, vec4 m, vec2 uv, float seed, float time) {
    if (m.x < 0.0) return s;
    vec2 q = uv * abs(m.w) + m.yz * time + vec2(seed * 5.3, seed * 2.9);
    float k = texture(vfx_tex, vec3(q, m.x)).r;
    s.r *= clamp(k * 1.7, 0.0, 1.25);
    s.g = clamp(s.g * (0.6 + 0.7 * k), 0.0, 1.0);
    return s;
}
// Tint split shared with src/vfxtex_main.zig: edges saturate and dim, the core brightens along the same hue (never white).
vec3 vfxTint(vec3 col, float core) {
    float peak = max(max(col.r, max(col.g, col.b)), 1e-3);
    vec3 edge = col * col / peak * 0.7;
    return mix(edge, col * 1.7, core);
}

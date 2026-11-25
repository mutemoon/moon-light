// Terrain fields baked from sim/terrain.zig. ground_tex: lower half lane, pave, ash, wall distance; upper half height hi/lo, water distance, brush.
const float MAP = 140.0, RES = 560.0, WATER_Y = -0.32; // lint:ok mirrored from sim/terrain.zig
vec4 land(vec2 p) { // lane, pave, ash, wall distance (m)
    vec2 uv = clamp(p / MAP, 0.5 / RES, 1.0 - 0.5 / RES);
    vec4 t = textureLod(ground_tex, uv * vec2(1.0, 0.5), 0.0);
    t.w = (t.w - 0.5) * 12.0;
    return t;
}
vec2 wet_brush(vec2 p) { // water distance (m, negative inside), brush coverage
    vec2 uv = clamp(p / MAP, 0.5 / RES, 1.0 - 0.5 / RES);
    vec2 t = textureLod(ground_tex, uv * vec2(1.0, 0.5) + vec2(0.0, 0.5), 0.0).ba;
    return vec2((t.x - 0.5) * 24.0, t.y);
}
float height_texel(ivec2 i) {
    vec2 t = texelFetch(ground_tex, clamp(i, ivec2(0), ivec2(RES - 1.0)) + ivec2(0, int(RES)), 0).rg;
    return (t.x * 65280.0 + t.y * 255.0) / 65535.0 * 8.0 - 2.0;
}
float floor_h(vec2 p) {
    vec2 o = max(max(-p, p - MAP), vec2(0));
    vec2 q = p / MAP * RES - 0.5;
    ivec2 i = ivec2(floor(q));
    vec2 f = q - floor(q);
    float a = mix(height_texel(i), height_texel(i + ivec2(1, 0)), f.x);
    float b = mix(height_texel(i + ivec2(0, 1)), height_texel(i + ivec2(1, 1)), f.x);
    return mix(a, b, f.y) * max(0.0, 1.0 - max(o.x, o.y) / 3.0);
}

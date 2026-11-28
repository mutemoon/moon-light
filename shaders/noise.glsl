// Integer hashes: float ones (fract(p * 123.34)...) are reassociated by desktop compilers, so the same lattice corner
// hashes differently from two neighbouring cells and the noise breaks into blocks. Inputs are snapped to 1/64.
uvec3 pcg3(uvec3 v) {
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
    v ^= v >> 16u;
    v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
    return v;
}
uvec3 hkey(vec3 p) { return uvec3(ivec3(round(p * 64.0))); }
float h21(vec2 p) { return float(pcg3(hkey(vec3(p, 0.0))).x >> 8u) * (1.0 / 16777216.0); }
vec3 h33(vec3 p) { return vec3(pcg3(hkey(p)) >> 8u) * (1.0 / 16777216.0); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vnoise(p) * 0.5 + vnoise(p * 2.03 + 7.1) * 0.3 + vnoise(p * 4.1 + 3.7) * 0.2; }

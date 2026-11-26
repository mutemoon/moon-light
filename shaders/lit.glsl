// The single lighting model. Every opaque surface (characters, props, ground) goes through lit().
#include "style.glsl"
struct Surface { vec3 pos, n, gn, base; float metal, rough, ao; uint fam; float tone; }; // tone scales the lit side only

// Night sky with one big moon, for reflections.
vec3 env(vec3 d, float rough) {
    float k = mix(0.08, 0.7, rough);
    vec3 c = mix(ST_sky_col * 1.25, ST_sky_col * 0.55, smoothstep(0.0, 0.6 + k, d.y));
    c = mix(ST_bounce_col * 0.45, c, smoothstep(-k * 0.6, k * 0.6, d.y));
    float m = max(dot(d, normalize(frame.sun.xyz)), 0.0);
    return c + ST_moon * smoothstep(0.90 - rough * 0.5, 0.995, m) * (1.0 - rough) * 1.5;
}

// Moonlight through drifting cloud and unseen canopy: broad slow pools, one finer break-up. Only over the map.
float dapple(vec3 p) {
    if (p.z > 8.0 || p.z < -148.0) return 1.0;
    vec3 l = normalize(frame.sun.xyz);
    vec2 q = p.xz - l.xz / l.y * p.y;
    float t = frame.sun.w;
    float broad = vnoise(q * 0.055 + vec2(0.012, 0.007) * t);
    float leaf = vnoise(q * 0.42 + vec2(0.05, -0.03) * t + broad * 2.0);
    return mix(0.72, 1.18, smoothstep(0.28, 0.68, broad * 0.68 + leaf * 0.32));
}

// Fog of war, from the viewer's sight grid (1 in sight, about 0.43 seen before, 0 never). The edge is warped by
// noise so it reads as brushed on, and unseen ground sinks into the cold veil colour instead of going black.
vec3 sightVeil(vec3 c, vec3 pos) {
    vec2 p = vec2(pos.x, -pos.z); // metres, the frame of the grid
    vec2 w = p + (vec2(vnoise(p * 0.8), vnoise(p * 0.8 + 13.0)) - 0.5) * 1.6;
    float v = texture(fog_tex, clamp(w / 140.0, 0.0, 1.0)).r;
    float dark = mix(0.92, 0.50, smoothstep(0.05, 0.30, v));
    dark = mix(dark, 0.0, smoothstep(0.55, 0.85, v));
    return mix(c, srgb(ST_veil) * (0.75 + 0.25 * vnoise(p * 3.0)), dark);
}

vec3 lit(Surface s) {
    vec3 l = normalize(frame.sun.xyz), v = normalize(frame.eye.xyz - s.pos), h = normalize(l + v);
    float nv = max(dot(s.n, v), 1e-3), nh = max(dot(s.n, h), 0.0), lh = max(dot(l, h), 0.0);
    float ndl = dot(s.n, l);
    float sh = ndl > -0.25 ? shadow(s.pos + s.gn * 0.05) : 0.0;
    // Wrapped diffuse with a fairly crisp terminator: forms read as painted planes, not plastic.
    float wrap = s.fam == FAM_porcelain ? 0.28 : s.fam == FAM_leaf ? 0.40 : 0.12;
    float d = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
    d = mix(d, smoothstep(0.08, 0.62, d), 0.55);
    if (s.fam == FAM_leaf || s.fam == FAM_rock || s.fam == FAM_stone) d = mix(d, smoothstep(0.16, 0.34, d) * 0.62 + smoothstep(0.60, 0.74, d) * 0.38, 0.75);
    float key = d * mix(1.0, sh, smoothstep(-0.25, 0.05, ndl));
    // Foliage takes exactly two values: lit or not. Cast shadow only moves the line, it never adds a third tone.
    if (s.fam == FAM_leaf) key = smoothstep(0.30, 0.36, d) * smoothstep(0.35, 0.65, sh);

    vec3 f0 = mix(vec3(0.04), s.base, s.metal);
    vec3 diff = s.base * (1.0 - s.metal);
    float a = s.rough * s.rough, a2 = a * a;
    float dn = nh * nh * (a2 - 1.0) + 1.0;
    float D = a2 / (3.14159 * dn * dn);
    float nl = max(ndl, 0.0);
    float k = (s.rough + 1.0) * (s.rough + 1.0) / 8.0;
    float G = 1.0 / ((nv * (1.0 - k) + k) * (nl * (1.0 - k) + k) * 4.0);
    vec3 F = f0 + (1.0 - f0) * pow(1.0 - lh, 5.0);

    vec3 sun = ST_sun_col * dapple(s.pos);
    vec3 c = diff * key * sun * s.tone + min(D * G, 8.0) * F * nl * sun * sh;
    float occ = s.ao * mix(1.0, s.ao, 0.5);
    c += diff * mix(ST_bounce_col, ST_sky_col, s.n.y * 0.5 + 0.5) * occ;
    vec3 Fr = f0 + (max(vec3(1.0 - s.rough), f0) - f0) * pow(1.0 - nv, 5.0);
    float so = clamp(pow(nv + s.ao, 2.0) - 1.0 + s.ao, 0.0, 1.0);
    if (s.fam != FAM_leaf && s.fam != FAM_rock) c += env(reflect(-v, s.n), s.rough) * Fr * so * 0.9;
    c += (diff + f0 * 0.6) * point_lights(s.pos, s.n) * occ;
    if (s.fam == FAM_silk || s.fam == FAM_linen) c += s.base * pow(1.0 - nv, 2.0) * (s.fam == FAM_linen ? 0.3 : 0.5) * occ;
    float rim = pow(1.0 - nv, 3.0) * smoothstep(-0.2, 0.8, s.n.y + 0.2);
    c += ST_rim_col * rim * (s.fam == FAM_leaf ? 0.06 : 0.30) * s.ao;
    return sightVeil(c, s.pos);
}

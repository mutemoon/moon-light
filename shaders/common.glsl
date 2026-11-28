layout(set = 0, binding = 0) uniform Frame {
    mat4 view_proj;
    mat4 light_proj;
    vec4 eye;
    vec4 sun;      // xyz direction to light, w time
    vec4 screen;   // framebuffer size, light count, hurt vignette
    vec4 light_pos[16]; // xyz, radius
    vec4 light_col[16];
    vec4 sun_col;
    vec4 sky_col;
    vec4 bounce_col;
    vec4 rim_col;
    vec4 moss_lo;
    vec4 moss_hi;
    vec4 fern_lo;
    vec4 litter;
    vec4 road_hi;
    vec4 road_mid;
    vec4 road_lo;
    vec4 mark;
} frame;
layout(set = 0, binding = 1) uniform sampler2D ground_tex;
layout(set = 0, binding = 2) uniform sampler2DShadow shadow_tex;
layout(set = 0, binding = 3) uniform sampler2D font_tex;
layout(set = 0, binding = 5) uniform sampler2D fog_tex; // fog of war: 1 in sight, ~0.43 seen before, 0 never

// normalize(0) is NaN on desktop GPUs; tiny or degenerate pixels fall back.
vec3 safe_normalize(vec3 v, vec3 fallback) {
    float l = dot(v, v);
    return l > 1e-24 ? v * inversesqrt(l) : fallback;
}

float shadow(vec3 p) {
    vec4 s = frame.light_proj * vec4(p, 1.0);
    vec2 uv = s.xy * 0.5 + 0.5;
    if (any(lessThan(uv, vec2(0))) || any(greaterThan(uv, vec2(1)))) return 1.0;
    vec2 px = 1.0 / vec2(textureSize(shadow_tex, 0));
    float sum = 0.0;
    for (int y = -1; y <= 1; y++)
        for (int x = -1; x <= 1; x++)
            sum += texture(shadow_tex, vec3(uv + vec2(x, y) * px, s.z - 0.0012));
    return sum / 9.0;
}

// Short-range point lights attached to effects.
vec3 point_lights(vec3 p, vec3 n) {
    vec3 sum = vec3(0);
    for (int i = 0; i < int(frame.screen.z); i++) {
        vec3 d = frame.light_pos[i].xyz - p;
        float r = frame.light_pos[i].w;
        float k = max(1.0 - dot(d, d) / (r * r), 0.0);
        sum += frame.light_col[i].rgb * k * k * (0.35 + 0.65 * max(dot(n, safe_normalize(d, n)), 0.0));
    }
    return sum;
}

vec3 tonemap(vec3 c) {
    return (c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14);
}

vec3 srgb(vec3 c) { return pow(max(c, vec3(0)), vec3(2.2)); }

// How much the fog veil covers a point, from its sight value (1 in sight, ~0.43 seen before, 0 never).
float fogDark(float v) {
    float dark = mix(0.92, 0.50, smoothstep(0.05, 0.30, v));
    return mix(dark, 0.0, smoothstep(0.55, 0.85, v));
}

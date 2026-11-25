// Hand-painted ground: brush dabs, lane coordinates, broken stone signs. Needs noise.glsl and terrain.glsl.
// A layer of brush dabs, long axis along q.x. x = cover with dry tips, y = random, z = bristle tone; `at` = the dab's own middle.
vec3 dabs(vec2 q, vec2 size, float seed, out vec2 at) {
    q.y += sin(q.x * 0.9 + 1.7 * sin(q.x * 0.31 + q.y * 0.23 + seed)) * size.y * 0.42; // the hand wavers
    vec2 c = q / size;
    float row = floor(c.y);
    c.x += h21(vec2(row, seed)) * 9.0;
    float col = floor(c.x);
    vec2 f = vec2(c.x - col, c.y - row);
    float id = h21(vec2(col * 1.7 + seed, row + 3.0)), b = 0.5 + 0.28 * sin(q.y * 19.0 + id * 40.0 + 1.3 * sin(q.x * 1.1 + id * 17.0)) + 0.22 * sin(q.y * 43.0 - id * 90.0 + q.x * 0.6);
    at = vec2(q.x + (0.5 - f.x) * size.x, (row + 0.5) * size.y);
    float rim = smoothstep(0.0, 0.07, min(f.y, 1.0 - f.y)); // a dab never reaches its neighbour's cell
    f.y += (fract(id * 57.0) - 0.5) * 0.30;
    float fat = 0.30 + 0.22 * id;
    float side = smoothstep(fat, fat - 0.10, abs(f.y - 0.5) + (b - 0.5) * 0.22);
    float tip = smoothstep(0.0, 0.10, f.x - b * 0.14) * smoothstep(0.0, 0.16, 1.0 - f.x - b * 0.42);
    return vec3(side * tip * rim, fract(id * 91.7), b);
}
struct Road { float s, a, fs, seed; }; // metres along the whole lane, across it, along from the near base, lane and side
void leg(vec2 p, vec2 a, vec2 b, float s0, inout vec3 best) {
    vec2 d = b - a;
    float l = length(d), t = clamp(dot(p - a, d) / (l * l), 0.0, 1.0);
    vec2 r = p - a - d * t;
    float e = length(r);
    if (e < abs(best.x)) best = vec3(e * sign(d.x * r.y - d.y * r.x), s0 + t * l, 0.0);
}
// The lane lines of sim/moon.map, folded onto one half of one side.
Road road(vec2 p) {
    float flip = step(MAP, p.x + p.y);
    vec2 q = flip > 0.5 ? MAP - p : p;
    float m = (p.x - p.y) * 0.70711, ms = dot(q, vec2(0.70711)), under = step(q.y, q.x);
    q = under > 0.5 ? q.yx : q;
    vec3 best = vec3(99.0, 0.0, 0.0);
    leg(q, vec2(17.2, 26.4), vec2(15.0, 34.0), 0.0, best); // lint:ok mirrored from sim/moon.map
    leg(q, vec2(15.0, 34.0), vec2(15.0, 113.0), 7.9, best);
    leg(q, vec2(15.0, 113.0), vec2(18.8, 121.2), 86.9, best);
    float end = 95.9;
    if (abs(m) < abs(best.x)) return Road(flip > 0.5 ? 197.99 - ms : ms, m, ms, 1.0 + flip * 7.0);
    return Road(flip > 0.5 ? 2.0 * end - best.y : best.y, best.x, best.y, 3.0 + under + flip * 5.0 );
}
// A hand-painted sign in metres, +x the way it points: signed distance, negative inside.
float sign_shape(vec2 q, float kind) {
    float y = abs(q.y), r = length(q);
    if (kind < 1.0) { // chevron, one arm short, a fragment trailing
        float arm = q.y > 0.0 ? 2.5 : 1.5;
        float a = max(abs(q.x + y * 0.75 - 0.9) * 0.8 - 0.46 * (1.0 - 0.75 * y / arm), y - arm);
        float b = max(abs(q.x + y * 0.75 + 0.7) * 0.8 - 0.22, abs(q.y - 0.7) - 0.8);
        return min(a, b);
    }
    if (kind < 2.0) { // crescent leading with its back, a chip behind
        float c = max(r - 2.1, 1.95 - length(q + vec2(0.85, 0.25)));
        return min(c, length((q + vec2(0.9, -0.2)) * vec2(0.6, 1.4)) - 0.5);
    }
    if (kind < 3.0) { // three drags of the brush, unequal
        float a = max(abs(q.y - 0.15 * q.x) - 0.34 * smoothstep(2.6, -1.0, q.x), abs(q.x) - 2.6);
        float b = max(abs(q.y - 1.05) - 0.20 * smoothstep(1.4, -1.6, q.x), abs(q.x + 0.5) - 1.5);
        float c = max(abs(q.y + 1.0 - 0.1 * q.x) - 0.15, abs(q.x - 0.3) - 1.1);
        return min(a, min(b, c));
    }
    float g = abs(r - 1.75) - 0.30 * (0.6 + 0.4 * q.x / max(r, 0.1)); // ring open at the back, a spoke through the front
    g = max(g, -q.x - 0.9);
    return min(g, max(abs(q.y + 0.1) - 0.24 * smoothstep(2.9, 0.6, q.x), abs(q.x - 1.6) - 1.3));
}
// Broken stone: the sign is cut into shards, each nudged and some gone. x = cover, y = shard tone, z = cracks beside it.
vec3 broken(vec2 q, float kind, float seed, float worn) {
    vec2 w = q * 1.05 + seed, i = floor(w), f = fract(w);
    float a = 9.0, b = 9.0;
    vec2 id = vec2(0.0);
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        vec2 g = vec2(x, y), o = vec2(h21(i + g), h21(i + g + 37.0)) * 0.8;
        float d = length(g + o - f);
        if (d < a) { b = a; a = d; id = i + g; } else b = min(b, d);
    }
    float k = h21(id + 91.0), t = (k - 0.5) * 0.30;
    vec2 j = (vec2(k, h21(id + 17.0)) - 0.5) * 0.34;
    q += j + vec2(-q.y, q.x) * t * 0.35;
    float bristle = vnoise(vec2(q.x * 1.6, q.y * 8.0) + seed), d = sign_shape(q, kind) + (bristle - 0.5) * 0.20 + (vnoise(q * 1.7 + seed) - 0.5) * 0.25;
    float here = step(worn, k), cut = smoothstep(0.03, 0.10, b - a);
    float c = here * smoothstep(0.05, -0.05, d) * cut;
    return vec3(c * mix(0.62, 1.0, smoothstep(0.25, 0.45, bristle)), k, smoothstep(0.32, 0.0, d) * (1.0 - c) * mix(0.35, 1.0, here));
}

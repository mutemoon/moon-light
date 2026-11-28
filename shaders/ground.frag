#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "noise.glsl"
#include "lit.glsl"
#include "terrain.glsl"
#include "paint.glsl"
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
    float n0 = vnoise(p * 0.06 + 2.0), n1 = fbm(p * 0.16), n2 = fbm(p * 0.7 + 5.0), n3 = mix(0.5, vnoise(p * 4.1), fine);

    // Painted floor: turf and trodden earth as clean shapes with a soft lip, each in two values and no grain.
    float open_ = smoothstep(0.3, 2.4, m.w + (n2 - 0.5) * 1.2);
    // Every dab takes one value from its own middle, so shapes step the way paint does.
    Road rd = road(p);
    float away = abs(rd.a) + (n1 - 0.5) * 2.2 + (n0 - 0.5) * 1.2, wild = smoothstep(2.6, 4.2, away) * (1.0 - m.y);
    vec2 k1, k2;
    float hue = 0.0;
    if (wild > 0.01) {
    vec3 t1 = dabs(p, vec2(2.6, 0.95), 5.0, k1), t2 = dabs(vec2(p.x * 0.8 + p.y * 0.6, p.y * 0.8 - p.x * 0.6), vec2(1.5, 0.5), 9.0, k2);
    hue = (t1.x * (t1.y - 0.5) * 0.45 + t2.x * (t2.y - 0.5) * 0.40) * wild;
    }
    float blot = smoothstep(0.40, 0.62, n1 * 0.65 + n2 * 0.35 + hue * 0.35);
    vec3 moss = mix(srgb(frame.moss_lo.rgb), srgb(frame.moss_hi.rgb), 0.40 + 0.55 * blot);
    moss = mix(moss, srgb(frame.fern_lo.rgb) * 1.15, smoothstep(0.50, 0.60, n0 + (n1 - 0.5) * 0.5 + hue * 0.2) * 0.75);
    moss *= 1.0 + hue * 0.35;
    vec3 dirt = mix(srgb(ST_dirt_lo), srgb(ST_dirt_hi), 0.35 + 0.5 * smoothstep(0.40, 0.58, n2 * 0.7 + n1 * 0.3 + hue * 0.2)) * (1.0 + hue * 0.3);
    float q_ = open_ * 0.55 + n1 * 0.30 + n2 * 0.30 + (n0 - 0.5) * 0.6 + hue * 0.16;
    float bare = smoothstep(0.60, 0.66, q_);
    moss *= 1.0 - 0.28 * smoothstep(0.53, 0.60, q_);
    vec3 base = mix(moss, dirt, bare * 0.9);
    base *= 0.95 + 0.10 * n3;
    float rough = 0.95, relief = bare * -0.25;
    vec3 gr = stones(p * 1.7, 0.05 + 0.30 * smoothstep(0.52, 0.70, n1)) * fine;
    base = mix(base, mix(srgb(ST_dirt_hi), srgb(ST_path_hi), gr.z) * (0.60 + 0.7 * gr.y), gr.x * bare * 0.9);
    relief += gr.y * bare * 0.9 * wild;
    // Sherd litter, in drifts only.
    float drift = smoothstep(0.60, 0.74, n1 + (n0 - 0.5) * 0.4) * fine;
    if (drift > 0.01 && wild > 0.01) {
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

    // Embankment: the slope down to the river is laid in courses that follow the water line.
    float slope = (1.0 - m.y) * smoothstep(11.5, 9.0, wb.x) * step(-1.0, wb.x);
    if (slope > 0.01 && wild > 0.01) {
        vec2 bk;
        float run = wb.x + (n1 - 0.5) * 2.4 + (n2 - 0.5) * 0.6;
        vec3 bd = dabs(vec2(p.x * 0.70711 - p.y * 0.70711, run * 1.0), vec2(3.4, 0.75), 23.0, bk);
        float lev = mix(run, bk.y + (bd.y - 0.5) * 2.6, bd.x);
        vec3 clay = mix(srgb(ST_bank) * 0.85, srgb(ST_dirt_hi) * 1.12, smoothstep(0.8, 5.5, lev));
        clay = mix(clay, srgb(frame.fern_lo.rgb) * 1.1, smoothstep(5.0, 6.6, lev));
        clay = mix(clay, srgb(ST_path_hi) * 0.92, bd.x * smoothstep(0.55, 0.75, bd.y) * smoothstep(5.0, 3.6, lev) * smoothstep(1.2, 2.2, lev) * 0.30);
        base = mix(base, clay, slope * smoothstep(9.0, 7.5, lev) * 0.9);
        // Fallen kerb along two water lines: short runs of stones, long gaps.
        float along = (p.x - p.y) * 0.70711 * 0.8 + (n2 - 0.5) * 1.4, piece = h21(vec2(floor(along), 7.0));
        float course = min(abs(run - 6.9 + (piece - 0.5) * 0.5), abs(run - 3.1 + (piece - 0.5) * 0.7) + 0.10);
        float kerb = smoothstep(0.06, -0.02, course - 0.20 - 0.16 * piece) * smoothstep(0.03, 0.10, 0.5 - abs(fract(along) - 0.5)) * step(0.3, piece) * smoothstep(0.46, 0.50, vnoise(p * 0.16 + 31.0));
        base = mix(base, srgb(frame.mark.rgb) * (0.45 + 0.3 * piece), kerb * slope * 0.8);
        base *= 1.0 - 0.30 * slope * smoothstep(8.0, 6.2, lev) * smoothstep(3.6, 5.2, lev); // the face under the lip
        base *= 1.0 + 0.35 * slope * smoothstep(7.6, 8.4, lev) * smoothstep(10.4, 9.0, lev) * smoothstep(0.35, 0.6, n1);
        base *= mix(0.80, 1.0, smoothstep(0.5, 6.0, lev));
    }

    // Lane: trodden earth, pale along the crown, darkening stroke by stroke into the verge.
    float lane = 0.0;
    if (away < 10.5 && m.y < 0.99) {
        vec2 q = vec2(rd.s, rd.a), da, db, dc;
        q += vec2(n0 * 6.0, (n1 - 0.5) * 1.6);
        vec3 sa = dabs(q, vec2(5.2, 1.5), 31.0, da), sb = dabs(q + vec2(1.3, 0.6), vec2(3.2, 0.72), 37.0, db), sc = fine > 0.01 ? dabs(q + vec2(0.4, 0.2), vec2(1.7, 0.30), 43.0, dc) : vec3(0.0);
        float wide = 7.2;
        float v = away / wide;
        v = mix(v, abs(da.y) / wide + (sa.y - 0.5) * 0.34, sa.x * 0.9);
        v = mix(v, abs(db.y - 0.6) / wide + (sb.y - 0.5) * 0.36, sb.x * 0.75);
        v = mix(v, v + (sc.y - 0.5) * 0.30, sc.x * 0.8 * fine);
        v += max(0.0, 0.5 - m.x) * 0.35;
        vec3 path = mix(srgb(frame.road_hi.rgb), srgb(frame.road_mid.rgb), smoothstep(0.08, 0.52, v));
        path = mix(path, srgb(frame.road_lo.rgb), smoothstep(0.45, 0.92, v));
        path *= 0.97 + 0.06 * sb.z;
        // Down at the crossing the earth stays wet; the ramp dries out over ten paces.
        path *= mix(0.62, 1.0, smoothstep(1.0, 12.0, wb.x + (sb.y - 0.5) * 3.5 * sb.x + (sa.y - 0.5) * 2.5 * sa.x));
        lane = smoothstep(1.12, 0.96, v) * smoothstep(0.0, 0.06, m.x + 0.25 * smoothstep(1.6, 2.4, m.w) * smoothstep(9.0, 7.0, away)) * smoothstep(0.9, 0.3, m.y);
        // Painted signs, one to a stretch, leading away from the near base.
        float len = 12.5, n = floor(rd.fs / len), h = h21(vec2(n, rd.seed)), h2 = h21(vec2(n + 31.0, rd.seed)), h3 = h21(vec2(n + 7.0, rd.seed + 13.0));
        vec2 l = vec2(rd.fs - (n + 0.5) * len - (h - 0.5) * 3.0, rd.a - (h2 - 0.5) * 3.4);
        float big = 1.05 + 0.80 * h3 * h3, an = (h3 - 0.5) * 0.9;
        l = vec2(l.x * cos(an) + l.y * sin(an), l.y * cos(an) - l.x * sin(an)) / big;
        if (h2 > 0.18 && dot(l, l) < 14.0 && wb.x > 2.5) {
            vec3 g = broken(l * vec2(1.0, h > 0.5 ? 1.0 : -1.0), floor(fract(h * 7.3 + n * 0.37) * 4.0), n * 3.7 + rd.seed, 0.06 + 0.26 * h2) * lane * smoothstep(1.0, 0.55, v);
            path *= 1.0 - 0.22 * g.z;
            path = mix(path, srgb(frame.mark.rgb) * (0.72 + 0.36 * g.y), g.x * 0.85);
            relief += g.x * 0.5;
        }
        base = mix(base, path, lane);
        relief = mix(relief, relief * 0.5, lane);
    }

    // Base court: the same trodden earth turning round the heart, with broken stone arcs.
    float pave = 0.0;
    if (m.y > 0.01) {
        vec2 c = (p.x + p.y < MAP) ? vec2(21.0) : vec2(MAP - 21.0);
        vec2 q = p - c, ra, rb;
        q = (p.x + p.y < MAP ? 1.0 : -1.0) * vec2(q.x + q.y, q.y - q.x) * 0.70711; // the turn's join lies in the corner behind the heart, painted out
        float r = length(q), an = atan(q.y, q.x), join = smoothstep(3.1, 2.75, abs(an));
        vec2 turn = vec2(an * 9.0, r + (n1 - 0.5) * 1.6);
        vec3 sa = dabs(turn, vec2(9.42478, 1.5), 51.0, ra), sb = dabs(turn + vec2(2.0, 0.4), vec2(4.71239, 0.6), 57.0, rb);
        sa.x *= join;
        sb.x *= join;
        float v = r / 17.0 + (n1 - 0.5) * 0.25;
        v = mix(v, ra.y / 17.0 + (sa.y - 0.5) * 0.30, sa.x * 0.85);
        v = mix(v, v + (sb.y - 0.5) * 0.28, sb.x * 0.8);
        vec3 court = mix(mix(srgb(frame.road_hi.rgb), srgb(frame.road_mid.rgb), smoothstep(0.15, 0.6, v)), srgb(frame.road_lo.rgb), smoothstep(0.65, 1.05, v) * 0.75);
        pave = smoothstep(0.30, 0.60, m.y + (n2 - 0.5) * 0.5 + (sb.y - 0.5) * 0.4 * sb.x);
        // Three arcs of unequal reach, worn through in places.
        float turnd = fract(an / 6.28318 + 0.125);
        float gap = vnoise(vec2(an * 2.2, 4.0)) , br = vnoise(vec2(an * 5.0, r * 8.0));
        float wav = r + (vnoise(vec2(q * 0.5)) - 0.5) * 0.7 + (br - 0.5) * 0.16;
        float arc = smoothstep(0.34, 0.24, abs(wav - 7.4)) * step(0.42, gap);
        arc = max(arc, smoothstep(0.62, 0.50, abs(wav - 10.6)) * step(0.10, turnd) * step(turnd, 0.38) * step(0.32, gap));
        arc = max(arc, smoothstep(0.24, 0.14, abs(wav - 13.9)) * step(0.52, turnd) * step(turnd, 0.93) * step(0.46, gap));
        float sk = r > 12.2 ? 0.8 : r > 9.0 ? 1.7 : 1.1, along = an * 7.0 * sk * 0.5 + (vnoise(vec2(an * 1.7, sk * 9.0)) - 0.5) * 3.4 + (wav - r) * 2.0; // shards of unequal length, joints askew
        float piece = h21(vec2(floor(along), sk * 5.0)), chip = smoothstep(0.04, 0.10, 0.5 - abs(fract(along) - 0.5)) * step(0.24, piece) * (0.7 + 0.3 * piece);
        arc *= step(0.5, join);
        court = mix(court, srgb(frame.mark.rgb) * (0.75 + 0.3 * br), arc * chip * 0.7);
        base = mix(base, court * 0.84, pave);
        base = mix(base, moss, pave * smoothstep(0.50, 0.62, n1 * 0.6 + n2 * 0.4 + (r - 13.0) * 0.022 + hue * 0.1) * 0.6);
        relief = mix(relief, arc * 0.3, pave);
    }
    rough = mix(rough, 0.9, max(lane, pave));

    // Leaf fall: over everything but the polished middle, thick under walls.
    float fall = (0.10 + 0.55 * smoothstep(2.2, 0.2, m.w) + 0.5 * smoothstep(0.52, 0.72, n1)) * (1.0 - 0.8 * lane * smoothstep(5.5, 3.0, abs(rd.a))) * (1.0 - 0.75 * pave) * (1.0 - 0.8 * smoothstep(0.2, 0.6, m.z));
    if (wild > 0.01 && fine > 0.01 && wb.x > 0.4 && fall > 0.02) {
        vec2 la = leaves(p * 1.1, fall * 0.35), lb = leaves(p * 1.6 + 19.0, fall * 0.30);
        vec3 lc = mix(srgb(frame.litter.rgb), srgb(frame.fern_lo.rgb) * 1.5, step(0.62, la.y)) * (0.55 + 0.7 * la.y);
        base = mix(base, lc, la.x * fine * 0.85);
        base = mix(base, srgb(frame.litter.rgb) * (0.45 + 0.6 * lb.y), lb.x * fine * 0.75);
        relief += (la.x + lb.x) * 0.25;
    }
    // Rain still standing in the low places.
    float pool = smoothstep(0.70, 0.735, n1 * 0.6 + n0 * 0.4 + (n2 - 0.5) * 0.12) * (1.0 - pave) * (1.0 - lane) * (1.0 - smoothstep(0.1, 0.4, m.z)) * smoothstep(0.5, 1.2, m.w) * smoothstep(0.5, 1.5, wb.x);
    base *= 1.0 - 0.40 * pool;
    rough = mix(rough, 0.12, pool);
    base = mix(base, srgb(ST_water_hi) * 0.8, pool * 0.45);
    relief = mix(relief, 0.0, pool);
    // Brush floor: dark, matted.
    base = mix(base, srgb(frame.moss_lo.rgb) * 0.62, smoothstep(0.1, 0.6, wb.y));
    // Wet margin, then the bed.
    float damp = smoothstep(1.8, 0.0, wb.x + (n2 - 0.5) * 1.6);
    vec3 bank = mix(srgb(ST_bank), srgb(ST_dirt_hi), n3 * 0.5) * (0.8 + 0.5 * smoothstep(0.5, 0.75, n3));
    base = mix(base, bank * 0.72, damp * 0.9);
    rough = mix(rough, 0.45, damp * 0.7);
    vec3 bs = stones(p * 1.9 + 7.0, 0.18 + 0.35 * smoothstep(0.4, 0.6, n1)) * fine;
    base = mix(base, mix(srgb(ST_bank), srgb(ST_path_hi), bs.z) * (0.55 + 0.6 * bs.y), bs.x * damp * 0.9);
    relief += bs.y * damp;
    // Wrack line: what the last high water left.
    base = mix(base, srgb(frame.litter.rgb) * 0.5, smoothstep(0.22, 0.0, abs(wb.x - 0.75 + (n2 - 0.5) * 1.4)) * smoothstep(0.42, 0.6, n3) * 0.6 * (1.0 - lane));
    // Contact shade at the foot of walls.
    base *= mix(0.42, 1.0, smoothstep(-0.3, 1.3, m.w + (n2 - 0.5) * 0.4));

    vec3 gn = normalize(v_normal), n = gn;
    vec3 dpx = dFdx(v_pos), dpy = dFdy(v_pos);
    vec3 r1 = cross(dpy, gn), r2 = cross(gn, dpx);
    float det = dot(dpx, r1);
    n = safe_normalize(abs(det) * gn - sign(det) * (dFdx(relief) * r1 + dFdy(relief) * r2) * 0.10 * fine, gn);
    // Slopes are gentle; push their light and dark the way a painter would.
    base *= clamp(1.0 + 3.2 * dot(gn.xz, normalize(frame.sun.xz)), 0.62, 1.30);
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
        wc = mix(wc, srgb(frame.moss_lo.rgb) * 0.8, smoothstep(0.50, 0.56, n2 + 0.04 * ha) * 0.55 * (1.0 - clear));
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
    Surface s = Surface(v_pos, n, gn, base * mix(0.25, 1.0, fog), 0.0, rough, ao, FAM_stone, 1.0);
    o_color = vec4(mix(srgb(ST_ink), lit(s), fog), 1.0);
}

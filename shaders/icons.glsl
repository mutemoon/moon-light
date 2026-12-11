float i_fill(float d) { float w = fwidth(d); return smoothstep(w, -w, d); }
float i_circ(vec2 p, vec2 c, float r) { return length(p - c) - r; }
float i_seg(vec2 p, vec2 a, vec2 b, float ra, float rb) {
    vec2 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - mix(ra, rb, h);
}
float i_box(vec2 p, vec2 c, vec2 h, float r) { vec2 q = abs(p - c) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
float i_moon(vec2 p, vec2 c, float r, vec2 o) { return max(i_circ(p, c, r), -i_circ(p, c + o, r * 0.86)); }
float i_ring(vec2 p, vec2 c, float r, float w) { return abs(length(p - c) - r) - w; }
vec2 i_rot(vec2 p, float a) { float s = sin(a), c = cos(a); return vec2(p.x * c + p.y * s, -p.x * s + p.y * c); }
float i_dia(vec2 p, vec2 c, vec2 h) { vec2 q = abs(p - c) / h; return (q.x + q.y - 1.0) * min(h.x, h.y) * 0.7; }
float i_blade(vec2 p, vec2 a, vec2 b, float w) {
    vec2 d = normalize(b - a), q = p - a;
    float x = dot(q, d), y = abs(dot(q, vec2(-d.y, d.x))), l = length(b - a);
    return max(max(-x, y - w * clamp((l - x) / (l * 0.35), 0.0, 1.0)), x - l);
}

vec2 icon(int id, vec2 p) {
    float a = 9.0, g = 9.0;
    vec2 m = vec2(abs(p.x), p.y);
    if (id == 0) {
        a = i_moon(i_rot(p, 0.45), vec2(0.0, 0.14), 0.76, vec2(-0.30, 0.16));
        g = i_dia(p, vec2(-0.18, -0.34), vec2(0.18, 0.24));
        g = min(g, min(i_seg(p, vec2(-0.18, -0.34), vec2(-0.70, -0.78), 0.05, 0.015),
                       min(i_seg(p, vec2(-0.18, -0.34), vec2(0.08, -0.84), 0.05, 0.015),
                           i_seg(p, vec2(-0.18, -0.34), vec2(0.46, -0.66), 0.045, 0.015))));
    } else if (id == 1) {
        float sh = max(i_dia(p, vec2(0.0), vec2(0.48, 0.76)), -i_dia(p, vec2(0.0), vec2(0.24, 0.38)));
        float arcs = max(i_ring(p, vec2(0.0), 0.78, 0.06), 0.36 - abs(p.x));
        a = min(sh, arcs);
        g = min(i_dia(p, vec2(0.0), vec2(0.18, 0.28)), i_seg(m, vec2(0.32, 0.0), vec2(0.68, 0.0), 0.035, 0.02));
    } else if (id == 2) {
        for (int k = 0; k < 3; k++) {
            float x = float(k) * 0.42 - 0.54;
            float d = min(i_seg(p, vec2(x, 0.55), vec2(x + 0.34, 0.0), 0.085, 0.085), i_seg(p, vec2(x, -0.55), vec2(x + 0.34, 0.0), 0.085, 0.085));
            if (k == 2) g = d; else a = min(a, d);
        }
        g = min(g, i_dia(p, vec2(0.72, 0.0), vec2(0.14, 0.14)));
    } else if (id == 3) {
        for (int k = 0; k < 6; k++) {
            vec2 q = i_rot(p, float(k) * 1.0472);
            a = min(a, i_dia(q, vec2(0.64, 0.0), vec2(0.25, 0.13)));
        }
        g = min(i_dia(p, vec2(0.0), vec2(0.20, 0.28)), max(i_ring(p, vec2(0.0), 0.62, 0.035), -(a - 0.04)));
    } else if (id == 4) {
        vec2 q = i_rot(p, -0.75);
        a = max(i_box(q, vec2(0.0, 0.08), vec2(0.13, 0.80), 0.02), -(q.x - 0.10 + 0.12 * (q.y - 0.88)));
        a = min(a, i_box(q, vec2(0.0, -0.84), vec2(0.07, 0.16), 0.03));
        g = i_seg(q, vec2(0.08, -0.55), vec2(0.08, 0.62), 0.035, 0.012);
    } else if (id == 5) {
        float an = atan(p.y, p.x);
        a = max(i_ring(p, vec2(0.0), 0.62, 0.11 - 0.05 * (an + 3.1416) / 6.2832), -(abs(an + 1.95) - 0.55));
        g = i_circ(p, vec2(0.0), 0.16);
    } else if (id == 6) {
        a = i_box(p, vec2(-0.80, 0.0), vec2(0.10, 0.85), 0.02);
        a = min(a, i_seg(p, vec2(-0.45, -0.10), vec2(0.62, 0.36), 0.10, 0.04));
        a = min(a, max(i_seg(p, vec2(0.30, 0.66), vec2(0.78, 0.40), 0.08, 0.08), -1.0));
        g = min(i_seg(p, vec2(0.40, 0.70), vec2(0.82, 0.42), 0.07, 0.07), i_seg(p, vec2(0.82, 0.42), vec2(0.56, 0.02), 0.07, 0.07));
    } else if (id == 7) {
        a = min(min(i_box(p, vec2(-0.62, -0.30), vec2(0.10, 0.48), 0.04), i_box(p, vec2(0.02, -0.10), vec2(0.12, 0.70), 0.04)), i_box(p, vec2(0.60, -0.42), vec2(0.09, 0.38), 0.04));
        g = min(i_seg(p, vec2(-0.88, 0.32), vec2(-0.10, -0.40), 0.05, 0.03), min(i_seg(p, vec2(-0.10, -0.40), vec2(0.40, 0.58), 0.03, 0.05), i_seg(p, vec2(0.40, 0.58), vec2(0.88, -0.10), 0.05, 0.08)));
        a = max(a, -(g - 0.05));
    } else if (id == 8) {
        a = i_blade(i_rot(p, -0.45), vec2(-0.1, -0.82), vec2(0.1, 0.85), 0.16);
        g = i_moon(i_rot(p, 0.4), vec2(0.12, 0.12), 0.68, vec2(-0.24, -0.14));
    } else if (id == 9) {
        a = i_ring(p, vec2(0.0), 0.64, 0.10);
        g = min(i_seg(p, vec2(-0.72, -0.35), vec2(0.0, 0.0), 0.07, 0.07), i_circ(p, vec2(0.0), 0.22));
    } else if (id == 10) {
        for (int k = 0; k < 2; k++) a = min(a, i_seg(p, vec2(-0.78, 0.28 - float(k) * 0.52), vec2(0.50, 0.28 - float(k) * 0.52), 0.09, 0.02));
        g = i_blade(i_rot(p, -1.57), vec2(0.0, 0.18), vec2(0.0, 0.86), 0.18);
    } else if (id == 11) {
        a = min(i_blade(p, vec2(-0.46, -0.55), vec2(-0.58, 0.68), 0.16), i_blade(p, vec2(0.46, -0.55), vec2(0.58, 0.68), 0.16));
        a = min(a, i_box(p, vec2(0.0, -0.52), vec2(0.55, 0.12), 0.04));
        g = i_blade(p, vec2(0.0, -0.36), vec2(0.0, 0.82), 0.20);
    } else if (id == 12) {
        a = i_dia(p, vec2(-0.34, -0.22), vec2(0.30, 0.46));
        g = i_dia(p, vec2(0.36, 0.22), vec2(0.36, 0.54));
    } else if (id == 13) {
        vec2 q = p - vec2(0.0, 0.08);
        float helm = max(i_circ(q, vec2(0.0, 0.08), 0.48), -(q.y + 0.44));
        float visor_cut = i_box(q, vec2(0.0, 0.02), vec2(0.32, 0.14), 0.06);
        float brow = i_box(q, vec2(0.0, 0.24), vec2(0.38, 0.05), 0.02);
        float collar = i_box(p, vec2(0.0, -0.66), vec2(0.56, 0.24), 0.08);
        float sh_l = i_box(i_rot(p - vec2(0.56, -0.52), -0.35), vec2(0.0), vec2(0.24, 0.34), 0.04);
        float hud_bar = min(i_box(q, vec2(0.0, 0.03), vec2(0.26, 0.036), 0.015), i_circ(vec2(abs(q.x), q.y), vec2(0.30, 0.03), 0.035));
        float chest_node = i_dia(p, vec2(0.0, -0.60), vec2(0.11, 0.14));
        a = min(min(max(helm, -(visor_cut - 0.02)), brow), min(max(collar, -(chest_node - 0.03)), sh_l));
        g = min(hud_bar, chest_node);
    } else if (id == 14) {
        vec2 q = i_rot(p - vec2(0.06, 0.22), 0.14);
        float helm = i_circ(q, vec2(0.0), 0.36);
        float visor = i_box(q, vec2(0.08, -0.02), vec2(0.24, 0.10), 0.04);
        float cowl = i_box(p, vec2(-0.08, -0.54), vec2(0.46, 0.30), 0.08);
        float blade = i_seg(p, vec2(0.42, -0.22), vec2(-0.82, -0.72), 0.045, 0.018);
        float hud_slit = min(i_seg(q, vec2(-0.08, -0.02), vec2(0.28, 0.04), 0.028, 0.022), i_circ(q, vec2(-0.18, 0.02), 0.035));
        a = min(min(max(helm, -(visor - 0.02)), cowl), blade);
        g = hud_slit;
    } else if (id == 15) {
        a = max(i_circ(p, vec2(0.0, -0.05), 0.48), p.y - 0.30);
        a = min(a, min(i_blade(m, vec2(0.28, 0.18), vec2(0.76, 0.88), 0.14), i_blade(p, vec2(-0.18, -0.78), vec2(0.78, 0.56), 0.14)));
        g = min(i_box(m, vec2(0.18, 0.04), vec2(0.10, 0.045), 0.01), i_dia(p, vec2(0.0, 0.42), vec2(0.14, 0.22)));
    } else if (id == 16) {
        a = min(max(i_circ(p, vec2(0.0, -0.25), 0.50), -i_circ(p, vec2(0.0, -0.25), 0.38)), min(i_box(p, vec2(0.0, 0.40), vec2(0.15, 0.22), 0.03), i_box(p, vec2(0.0, 0.66), vec2(0.24, 0.07), 0.04)));
        g = max(i_circ(p, vec2(0.0, -0.25), 0.34), p.y + 0.18 + 0.05 * sin(p.x * 12.0));
    } else if (id == 17) {
        vec2 q = i_rot(p, 0.6);
        a = i_blade(q, vec2(0.0, -0.22), vec2(0.0, 0.90), 0.14);
        g = min(i_box(q, vec2(0.0, -0.30), vec2(0.30, 0.06), 0.04), i_seg(q, vec2(0.0, -0.36), vec2(0.0, -0.72), 0.06, 0.07));
    } else if (id == 18 || id == 30) {
        vec2 q = i_rot(p, -0.5);
        a = i_seg(q, vec2(0.0, -0.85), vec2(0.0, 0.40), 0.06, 0.05);
        g = i_circ(q, vec2(0.0, 0.60), 0.20);
        a = min(a, id == 18 ? i_ring(q, vec2(0.0, 0.60), 0.30, 0.04) : i_moon(q, vec2(0.0, 0.60), 0.46, vec2(0.0, 0.16)));
    } else if (id == 19 || id == 31) {
        a = max(i_box(p, vec2(0.0, -0.10), vec2(0.50, 0.62), 0.16), -i_circ(p, vec2(0.0, 0.66), 0.28));
        a = min(a, i_box(m, vec2(0.58, 0.34), vec2(0.18, 0.16), 0.10));
        g = min(i_seg(p, vec2(0.0, 0.28), vec2(0.0, -0.60), 0.03, 0.03), i_dia(p, vec2(0.0, -0.05), vec2(0.18, 0.24)));
        if (id == 31) for (int k = 0; k < 3; k++) a = min(a, i_blade(m, vec2(0.48, 0.06 - float(k) * 0.28), vec2(0.92, 0.16 - float(k) * 0.28), 0.10));
        a = max(a, -(g - 0.05));
    } else if (id == 20) {
        a = max(abs(p.x) - 0.28 - (0.55 - p.y) * 0.32, max(p.y - 0.55, -0.72 - p.y + 0.10 * cos(p.x * 12.0)));
        g = i_dia(p, vec2(0.0, 0.52), vec2(0.16, 0.22));
        a = max(a, -(g - 0.06));
    } else if (id == 21) {
        a = max(i_dia(p, vec2(0.0), vec2(0.52, 0.86)), -(abs(p.x * 0.9 + abs(p.y) * 0.25 - 0.10) - 0.03));
        g = i_dia(p, vec2(-0.10, 0.10), vec2(0.14, 0.30));
        a = max(a, -(g - 0.04));
    } else if (id == 22 || id == 26) {
        vec2 q = i_rot(p, id == 22 ? 0.6 : 0.5);
        vec2 r = id == 22 ? q : vec2(i_rot(vec2(-p.x, p.y), 0.5));
        a = min(i_blade(q, vec2(0.0, -0.20), vec2(0.0, 0.85), 0.12), i_blade(r, vec2(0.0, -0.20), vec2(0.0, 0.85), 0.12));
        g = min(min(i_box(q, vec2(0.0, -0.26), vec2(0.20, 0.05), 0.03), i_seg(q, vec2(0.0, -0.3), vec2(0.0, -0.62), 0.05, 0.05)), min(i_box(r, vec2(0.0, -0.26), vec2(0.20, 0.05), 0.03), i_seg(r, vec2(0.0, -0.3), vec2(0.0, -0.62), 0.05, 0.05)));
    } else if (id == 23) {
        a = min(i_box(p, vec2(0.0, -0.05), vec2(0.36, 0.34), 0.14), i_seg(p, vec2(0.36, -0.05), vec2(0.60, 0.22), 0.11, 0.09));
        for (int k = 0; k < 3; k++) a = min(a, i_seg(p, vec2(-0.25 + float(k) * 0.24, 0.2), vec2(-0.27 + float(k) * 0.26, 0.68), 0.10, 0.09));
        g = i_box(p, vec2(0.0, -0.58), vec2(0.40, 0.14), 0.05);
    } else if (id == 24 || id == 32) {
        a = min(i_box(p, vec2(-0.14, 0.18), vec2(0.24, 0.52), 0.08), i_box(p, vec2(0.10, -0.46), vec2(0.50, 0.18), 0.14));
        g = i_box(p, vec2(-0.14, 0.60), vec2(0.30, 0.08), 0.04);
        if (id == 32) for (int k = 0; k < 3; k++) g = min(g, i_seg(p, vec2(-0.48, 0.30 - float(k) * 0.24), vec2(-0.88 + float(k) * 0.12, 0.42 - float(k) * 0.24), 0.05, 0.015));
    } else if (id == 25) {
        a = max(i_blade(p, vec2(0.0, -0.28), vec2(0.0, 0.92), 0.24), -(abs(p.x) - 0.03 + step(p.y, -0.2) * 9.0 + step(0.4, p.y) * 9.0));
        g = min(i_box(p, vec2(0.0, -0.36), vec2(0.46, 0.07), 0.04), min(i_seg(p, vec2(0.0, -0.42), vec2(0.0, -0.74), 0.07, 0.07), i_circ(p, vec2(0.0, -0.82), 0.10)));
    } else if (id == 27) {
        vec2 q = i_rot(p, 0.6);
        a = min(i_box(q, vec2(0.0, 0.42), vec2(0.52, 0.28), 0.10), i_seg(q, vec2(0.0, 0.2), vec2(0.0, -0.88), 0.065, 0.065));
        g = i_box(q, vec2(0.0, 0.42), vec2(0.10, 0.32), 0.03);
        a = max(a, -(g - 0.05));
    } else if (id == 28) {
        a = max(i_box(p, vec2(0.0, -0.40), vec2(0.62, 0.16), 0.04), -9.0);
        a = min(a, min(i_blade(p, vec2(0.0, -0.40), vec2(0.0, 0.62), 0.20), i_blade(m, vec2(0.46, -0.40), vec2(0.66, 0.42), 0.16)));
        g = min(i_circ(p, vec2(0.0, 0.70), 0.10), min(i_circ(m, vec2(0.68, 0.50), 0.09), i_dia(p, vec2(0.0, -0.38), vec2(0.12, 0.13))));
        a = max(a, -(i_dia(p, vec2(0.0, -0.38), vec2(0.18, 0.19))));
    } else if (id == 29) {
        a = max(i_box(p, vec2(0.0), vec2(0.56, 0.72), 0.06), -(abs(p.x + 0.36) - 0.03));
        g = i_moon(p, vec2(0.10, 0.06), 0.30, vec2(0.14, 0.06));
        a = max(a, -(g - 0.05));
    } else if (id == 33) {
        a = i_ring(p, vec2(0.0, -0.18), 0.48, 0.10);
        g = min(i_dia(p, vec2(0.0, -0.18), vec2(0.24, 0.34)), i_seg(m, vec2(0.0, 0.86), vec2(0.26, 0.36), 0.04, 0.04));
    } else if (id == 34) {
        a = max(abs(p.y + 0.12 * p.x * p.x) - 0.24, abs(p.x) - 0.88);
        g = min(i_ring(p, vec2(0.0), 0.34, 0.09), i_circ(p, vec2(0.0), 0.12));
        a = max(a, -i_circ(p, vec2(0.0), 0.46));
    } else if (id == 35) {
        for (int k = 0; k < 3; k++) {
            float x = float(k) * 0.42 - 0.42;
            float d = i_seg(p, vec2(x - 0.24, 0.80), vec2(x + 0.24, -0.80), 0.09, 0.02);
            if (k == 1) g = d; else a = min(a, d);
        }
    } else if (id == 36) {
        a = min(i_dia(p, vec2(0.0), vec2(0.92, 0.20)), i_dia(p, vec2(0.0), vec2(0.20, 0.92)));
        g = i_circ(p, vec2(0.0), 0.16);
    } else if (id == 37) {
        float t = clamp((p.y + 0.85) / 0.80, 0.0, 1.0);
        a = max(abs(p.x) - 0.58 * t, max(p.y - 0.74, -0.86 - p.y));
        g = i_seg(p, vec2(0.0, 0.44), vec2(0.0, -0.46), 0.05, 0.05);
    } else if (id == 38) {
        for (int k = 0; k < 6; k++) {
            float t = float(k) * 1.0472;
            a = min(a, i_circ(p, vec2(cos(t), sin(t)) * 0.66, 0.17));
        }
        g = i_circ(p, vec2(0.0), 0.20);
    } else if (id == 39) {
        a = min(i_seg(p, vec2(0.32, 0.90), vec2(-0.20, 0.02), 0.10, 0.10), i_seg(p, vec2(0.20, 0.02), vec2(-0.32, -0.90), 0.10, 0.10));
        g = i_seg(p, vec2(-0.20, 0.02), vec2(0.20, 0.02), 0.09, 0.09);
    } else if (id == 40) {
        float ring = i_ring(p, vec2(0.0), 0.62, 0.09);
        float t1 = i_box(p, vec2(0.0, 0.88), vec2(0.07, 0.22), 0.02);
        float t2 = i_box(p, vec2(0.0, -0.88), vec2(0.07, 0.22), 0.02);
        float t3 = i_box(p, vec2(0.88, 0.0), vec2(0.22, 0.07), 0.02);
        float t4 = i_box(p, vec2(-0.88, 0.0), vec2(0.22, 0.07), 0.02);
        a = min(ring, min(min(t1, t2), min(t3, t4)));
        g = i_circ(p, vec2(0.0), 0.20);
    } else if (id == 41) {
        for (int k = 0; k < 3; k++) {
            float y = 0.42 - float(k) * 0.42;
            float d = i_seg(p, vec2(-0.82 + float(k) * 0.26, y), vec2(0.84, y), 0.08, 0.01);
            if (k == 0) g = d; else a = min(a, d);
        }
    } else if (id == 42) {
        float tu = max(abs(p.x) - 0.5 * p.y / 0.70, max(-p.y, p.y - 0.70));
        float tl = max(abs(p.x) + 0.5 * p.y / 0.70, max(p.y, -0.70 - p.y));
        float bars = min(i_box(p, vec2(0.0, 0.84), vec2(0.60, 0.10), 0.03), i_box(p, vec2(0.0, -0.84), vec2(0.60, 0.10), 0.03));
        a = min(bars, min(max(tu, -(tu + 0.14)), max(tl, -(tl + 0.14))));
        g = tl + 0.24;
    } else if (id == 43) {
        a = max(i_circ(p, vec2(0.0), 0.78), -i_box(p, vec2(0.0), vec2(0.22), 0.02));
        g = i_ring(p, vec2(0.0), 0.56, 0.05);
    } else if (id == 44) {
        a = i_blade(p, vec2(-0.56, -0.56), vec2(0.68, 0.68), 0.22);
        g = i_seg(p, vec2(-0.62, -0.26), vec2(-0.26, -0.62), 0.07, 0.02);
    } else if (id == 45) {
        a = max(i_box(p, vec2(0.0, -0.20), vec2(0.56, 0.48), 0.22), -i_box(p, vec2(0.0, 0.24), vec2(0.60, 0.07), 0.01));
        g = min(i_box(p, vec2(0.0, 0.48), vec2(0.32, 0.16), 0.08), i_circ(p, vec2(0.0, -0.22), 0.14));
    } else if (id == 46) {
        a = min(i_box(p, vec2(0.0, -0.24), vec2(0.32, 0.54), 0.04), i_box(p, vec2(0.0, -0.74), vec2(0.54, 0.12), 0.03));
        g = i_circ(p, vec2(0.0, 0.54), 0.22);
    } else if (id == 47) {
        vec2 q = i_rot(p, 0.55);
        a = min(i_box(q, vec2(0.0, -0.34), vec2(0.16, 0.26), 0.02), i_blade(q, vec2(0.0, 0.20), vec2(0.0, 0.88), 0.16));
        g = i_dia(q, vec2(0.0, 0.04), vec2(0.16, 0.20));
    } else if (id == 48) {
        vec2 q = i_rot(p, -0.65);
        a = min(i_blade(q, vec2(0.0, -0.36), vec2(0.0, 0.86), 0.08), i_ring(q, vec2(0.0, -0.44), 0.20, 0.05));
        g = min(i_dia(p, vec2(0.0), vec2(0.68, 0.12)), i_dia(p, vec2(0.0), vec2(0.12, 0.68)));
    } else if (id == 49) {
        for (int k = -1; k <= 1; k++) a = min(a, i_blade(i_rot(p, float(k) * 0.48), vec2(0.0, -0.30), vec2(0.0, 0.78), 0.13));
        g = i_dia(p, vec2(0.0, -0.38), vec2(0.16, 0.22));
    } else if (id == 50) {
        a = min(i_blade(i_rot(p, 0.55), vec2(0.0, -0.65), vec2(0.0, 0.75), 0.11), i_blade(i_rot(p, -0.55), vec2(0.0, -0.65), vec2(0.0, 0.75), 0.11));
        g = max(i_ring(p, vec2(0.0, -0.10), 0.70, 0.045), p.y - 0.15);
    } else if (id == 51) {
        vec2 q = i_rot(p, 0.45);
        a = min(i_seg(q, vec2(-0.18, -0.82), vec2(-0.18, 0.76), 0.06, 0.06), max(i_box(q, vec2(0.18, 0.28), vec2(0.38, 0.44), 0.06), -i_circ(q, vec2(0.46, 0.50), 0.16)));
        g = i_box(q, vec2(0.50, 0.22), vec2(0.07, 0.36), 0.02);
    } else if (id == 52) {
        a = max(i_box(p, vec2(0.0, -0.12), vec2(0.48, 0.46), 0.12), -i_box(m, vec2(0.20, -0.08), vec2(0.13, 0.07), 0.02));
        a = min(a, i_blade(m, vec2(0.28, 0.24), vec2(0.72, 0.86), 0.14));
        g = min(i_box(m, vec2(0.20, -0.08), vec2(0.10, 0.045), 0.01), i_dia(p, vec2(0.0, 0.18), vec2(0.10, 0.16)));
    } else if (id == 53) {
        a = min(i_blade(m, vec2(0.24, 0.18), vec2(0.76, 0.82), 0.16), i_dia(p, vec2(0.0, -0.10), vec2(0.52, 0.46)));
        for (int k = -1; k <= 1; k++) g = min(g, i_seg(p, vec2(float(k) * 0.26 - 0.10, 0.25), vec2(float(k) * 0.26 + 0.10, -0.45), 0.06, 0.02));
    } else if (id == 54) {
        a = min(i_box(m, vec2(0.44, -0.04), vec2(0.32, 0.42), 0.12), i_box(m, vec2(0.44, -0.56), vec2(0.22, 0.16), 0.04));
        g = min(i_box(m, vec2(0.24, 0.02), vec2(0.08, 0.30), 0.02), i_dia(p, vec2(0.0, -0.04), vec2(0.16, 0.22)));
    }
    return vec2(i_fill(a), i_fill(g));
}

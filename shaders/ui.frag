#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "style.glsl"
#include "noise.glsl"
#include "terrain.glsl"
#include "icons.glsl"
layout(location = 0) in vec2 v_local;
layout(location = 1) in vec2 v_uv;
layout(location = 2) flat in vec4 v_color;
layout(location = 3) flat in vec4 v_border;
layout(location = 4) flat in vec4 v_param;
layout(location = 5) flat in vec2 v_size;
// modes: 0 box, 1 glyph, 2 cooldown sweep, 3 icon (uv.x id, color rgb hue, a = lit), 4 wood panel, 5 minimap, 6 meter fill, 7 moss sprig
layout(location = 0) out vec4 o_color;

// Pointed leaf from a to b with half-width w; negative inside (px).
float leafDist(vec2 p, vec2 a, vec2 b, float w) {
    vec2 ba = b - a, pa = p - a;
    float l = length(ba), t = dot(pa, ba) / (l * l);
    float side = abs(pa.x * ba.y - pa.y * ba.x) / l;
    if (t < 0.0 || t > 1.0) return min(length(pa), length(p - b));
    return side - w * sin(3.14159 * pow(t, 0.72));
}

// Signed distance to the outline of an n-gon (n <= 7) with its first vertex at P[0]; negative inside.
float sdPolyN(vec2 a, vec2 P[7], int n) {
    float dd = dot(a - P[0], a - P[0]);
    float sg = 1.0;
    for (int i = 0, j = n - 1; i < n; j = i, i++) {
        vec2 ej = P[j] - P[i], w = a - P[i];
        vec2 bq = w - ej * clamp(dot(w, ej) / dot(ej, ej), 0.0, 1.0);
        dd = min(dd, dot(bq, bq));
        bvec3 cnd = bvec3(a.y >= P[i].y, a.y < P[j].y, ej.x * w.y > ej.y * w.x);
        if (all(cnd) || all(not(cnd))) sg = -sg;
    }
    return sg * sqrt(dd);
}

// Signed distance to the line through X and Y, positive on the side away from G (the triangle's centre).
float halfPlane(vec2 q, vec2 X, vec2 Y, vec2 G) {
    vec2 e = Y - X;
    vec2 n = normalize(vec2(e.y, -e.x));
    if (dot(n, G - X) > 0.0) n = -n;
    return dot(q - X, n);
}

void main() {
    int mode = int(v_param.x + 0.5);
    if (mode == 1) {                       // glyph
        o_color = vec4(srgb(v_color.rgb), v_color.a * texture(font_tex, v_uv).r);
        return;
    }
    vec2 q = abs(v_local - v_size * 0.5) - v_size * 0.5 + v_param.y;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - v_param.y;
    float cover = clamp(0.5 - d, 0.0, 1.0);
    if (mode == 2) {                       // radial cooldown sweep, value = fraction left
        vec2 k = v_local - v_size * 0.5;
        float ang = atan(k.x, -k.y) / 6.2831853;
        if (ang < 0.0) ang += 1.0;
        if (ang < 1.0 - v_param.w) discard;
    }
    vec4 col = v_color;
    if (v_param.z > 0.0) {
        float b = clamp(d + v_param.z + 0.5, 0.0, 1.0);
        col = mix(col, v_border, b);
    }
    if (mode == 3) {
        vec2 q = v_local / v_size;
        vec2 ic = icon(int(v_uv.x + 0.5), (q * 2.0 - 1.0) * vec2(1.22, -1.22));
        float lit = v_color.a;
        vec3 hue = srgb(v_color.rgb);
        float glow = exp(-dot(q - vec2(0.5, 0.42), q - vec2(0.5, 0.42)) * 7.0);
        vec3 c = mix(srgb(ST_ui_panel) * 1.1, srgb(ST_ui_slot), q.y) + hue * glow * 0.16 * lit;
        c = mix(c, srgb(ST_ui_text) * mix(0.30, 1.0, lit), ic.x);
        c = mix(c, hue * mix(0.35, 1.25, lit), ic.y);
        float b = clamp(d + v_param.z + 0.5, 0.0, 1.0);
        o_color = vec4(mix(c, srgb(v_border.rgb), b * v_border.a), cover);
        return;
    }
    if (mode == 5) { // minimap: the same fields as the ground; border.x flips it for the far side
        vec2 q = v_local / v_size;
        q.y = 1.0 - q.y;
        if (v_border.x > 0.5) q = 1.0 - q;
        vec2 p = q * MAP;
        vec4 m = land(p);
        vec2 wb = wet_brush(p);
        vec3 c = mix(srgb(ST_moss_hi), srgb(ST_ash_hi), m.z) * 0.9;
        c = mix(c, srgb(ST_water_hi) * 1.5, smoothstep(0.3, -0.3, wb.x));
        c = mix(c, srgb(ST_leaf_hi) * 1.2, smoothstep(0.3, 0.6, wb.y));
        c = mix(c, srgb(ST_path_hi) * 1.5, smoothstep(0.4, 0.6, max(m.x, m.y)));
        c = mix(c, srgb(ST_ui_panel) * 0.8, smoothstep(0.4, -0.4, m.w));
        c = mix(c, srgb(ST_ui_moss) * 0.7, smoothstep(0.8, 0.0, abs(m.w + 0.3)) * 0.6);
        // Fog: the ground's veil, from the same sight grid (metres over MAP), edge warped the same way.
        vec2 fw = p + (vec2(vnoise(p * 0.8), vnoise(p * 0.8 + 13.0)) - 0.5) * 1.6;
        float fv = texture(fog_tex, clamp(fw / MAP, 0.0, 1.0)).r;
        c = mix(c, srgb(ST_veil) * (0.75 + 0.25 * vnoise(p * 3.0)), fogDark(fv));
        o_color = vec4(c, cover);
        return;
    }
    if (mode == 8) {
        // Animated meter, one quad per bar. uv: x pulse (low hp), y kind (0 bar, 1 energy, 2 shield hatch), both
        // repeated in zw so they stay flat across the quad; param.w fill. border: x trail end, y jolt, z heal sweep
        // (1 to 0), w phase. Time is frame.sun.w; every bar sits on its own phase. (ui.quad scales param.y and z.)
        float pulse = v_uv.x, kind = v_uv.y, f = v_param.w;
        float trail = v_border.x, jolt = v_border.y, sweep = v_border.z, seed = v_border.w;
        float tm = frame.sun.w;
        float alpha = v_color.a;
        vec2 inner = max(v_size - 2.0, vec2(1.0));
        vec2 ip = v_local - 1.0;
        float u = clamp(ip.x / inner.x, 0.0, 1.0);
        float yv = clamp(ip.y / inner.y, 0.0, 1.0);
        vec3 base = srgb(v_color.rgb);
        if (kind > 1.5) { // shield: hatched band that slides up and to the right
            float st = 0.5 + 0.5 * sin(6.2831853 * (v_local.x * 0.2 + v_local.y * 0.2 - tm * 0.6 + seed));
            vec3 c = mix(base, srgb(ST_ink), 0.35 * smoothstep(0.3, 0.9, st));
            c *= mix(1.15, 0.8, yv);
            o_color = vec4(c, alpha);
            return;
        }
        float breath = 0.5 + 0.5 * sin(tm * 2.6 + seed * 6.2831853);
        // Slot behind the fill: a faint red glow when hp is low.
        vec3 slot = srgb(ST_ui_slot);
        slot = mix(slot, srgb(ST_ui_wound) * 0.7, pulse * (0.10 + 0.08 * breath));
        // Front edge wobbles a little, like a hand-cut line.
        float front = f * inner.x + (vnoise(vec2(ip.y * 0.35, seed * 11.0 + tm * 0.25)) - 0.5) * 0.7;
        float inFill = smoothstep(front + 0.5, front - 0.5, ip.x) * step(0.0, ip.x);
        // Damage trail: old bark, its stripes slowly drawn back toward the front.
        float s = clamp((u - f) / max(trail - f, 0.001), 0.0, 1.0);
        float strip = 0.5 + 0.5 * sin(6.2831853 * (s * 2.0 + tm * 0.35 + seed));
        vec3 trailC = mix(srgb(ST_ui_bark), srgb(ST_ui_bark_hi), 0.12 * strip) * mix(1.0, 0.85, yv);
        float inTrail = step(f, u) * step(u, trail) * step(0.0, ip.x) * (1.0 - inFill);
        // Fill: gradient, a soft light band flowing along the bar, slow ripple, a breathing head.
        float speed = kind > 0.5 ? 0.12 : 0.2;
        float run = fract(u * (kind > 0.5 ? 2.2 : 1.6) - tm * speed + seed);
        float band = pow(sin(3.14159265 * run), kind > 0.5 ? 3.0 : 2.0);
        float ripple = vnoise(vec2(u * 5.0 - tm * 0.45, yv * 2.0 + seed * 4.0)) - 0.5;
        vec3 fc = base * mix(1.25, 0.62, yv);
        fc *= 1.0 + 0.12 * ripple + (kind > 0.5 ? 0.30 : 0.32) * band;
        float headDist = max(front - ip.x, 0.0);
        float head = exp(-headDist / 1.6) * (0.55 + 0.45 * breath);
        fc = mix(fc, base * 1.9, head * 0.7);
        // Low hp: the whole fill breathes toward red.
        fc = mix(fc * (0.9 + 0.1 * sin(tm * 3.2 + seed)), srgb(ST_ui_wound) * 1.1, pulse * (0.10 + 0.10 * breath));
        // Big hit: the fill blushes.
        fc = mix(fc, srgb(ST_ui_wound), 0.55 * jolt);
        // Heal: a green band runs forward across the new fill.
        float sx = front * (1.0 - sweep);
        float heal = exp(-abs(ip.x - sx) / 2.5) * sweep * step(ip.x, front);
        fc = mix(fc, srgb(ST_ui_sprout), heal * 0.6);
        // Compose: slot, then trail, then fill over both.
        vec3 c = mix(slot, trailC, inTrail * 0.95);
        c = mix(c, fc, inFill);
        float a = mix(0.95 * alpha, alpha, max(inFill, inTrail));
        o_color = vec4(c, a);
        return;
    }
    if (mode == 6) {
        float y = v_local.y / v_size.y;
        vec3 c = srgb(v_color.rgb) * mix(1.25, 0.62, y);
        c = mix(c, srgb(v_border.rgb), smoothstep(1.6, 0.4, v_local.y) * 0.8);
        o_color = vec4(c, v_color.a * cover);
        return;
    }
    if (mode == 4) {
        // Slab of wood: four unequal cut corners in fixed pixels, whittled edge, bark rim, pine-green face.
        float k = v_param.z, lit = v_param.w;
        vec2 hc = v_local - v_size * 0.5, p = v_local / k;
        float cut = hc.y < 0.0 ? (hc.x < 0.0 ? 20.0 : 4.0) : (hc.x < 0.0 ? 5.0 : 12.0);
        cut *= k * clamp(min(v_size.x, v_size.y) / (k * 110.0), 0.35, 1.0);
        float dc = (abs(hc.x) + abs(hc.y) - (v_size.x + v_size.y) * 0.5 + cut) * 0.70710678;
        vec2 e = abs(hc) - v_size * 0.5;
        float dt = max(max(e.x, e.y), dc) + vnoise(p * 0.06 + v_size * 0.01) * 1.6 * k;
        float cov = clamp(0.5 - dt, 0.0, 1.0);
        float q = v_local.y / v_size.y, depth = -dt / k;
        float grain = fbm(vec2(p.x * 0.012, p.y * 0.35 + fbm(p * 0.01) * 3.0));
        float dapple = smoothstep(0.55, 0.8, fbm(p * 0.014 + 3.0)) * (1.0 - q);
        vec3 c = srgb(ST_ui_panel) * (mix(1.15, 0.72, q) + (grain - 0.5) * 0.16 + dapple * 0.12);
        // Rim: rough bark, lit from above, with a shadow where the face drops below it.
        float rough = vnoise(p * vec2(0.5, 0.5)) * 0.6 + vnoise(p * vec2(0.11, 0.9)) * 0.4;
        float up = clamp(0.75 - q * 0.7 + (rough - 0.5) * 0.5, 0.0, 1.0);
        vec3 bark = mix(srgb(ST_ui_bark) * 0.55, srgb(ST_ui_bark_hi) * 0.75, up);
        bark = mix(bark, srgb(ST_ui_sprout) * 0.8, lit * smoothstep(1.4, 0.6, abs(depth - 2.2)));
        c *= mix(0.55, 1.0, smoothstep(3.5, 8.5, depth));
        float rim = smoothstep(4.4, 3.4, depth);
        c = mix(c, bark, rim);
        c = mix(c, srgb(ST_ui_slot) * 0.6, smoothstep(1.2, 0.3, depth) * 0.8);
        o_color = vec4(c, max(v_color.a, rim) * cov);
        return;
    }
    if (mode == 7) {
        // Moss creeping along the panel's top edge (y = 30 of 46 px) and one sprig leaning over it.
        float k = v_param.z;
        vec2 p = v_local / k;
        float w = v_size.x / k, t = p.x / w, soft = 0.8 / k;
        float tuft = fbm(p * 0.16) * 0.7 + vnoise(p * 0.55) * 0.3;
        float fade = pow(clamp(1.0 - t, 0.0, 1.0), 0.8) * smoothstep(0.07, 0.17, t);
        float md = abs(p.y - 31.0 - (tuft - 0.5) * 2.0) - (1.0 + 11.0 * tuft) * fade + 2.2;
        float moss = smoothstep(soft, -soft, md);
        vec3 c = mix(srgb(ST_ui_moss) * 0.45, srgb(ST_ui_moss_hi) * 0.7, clamp((34.0 - p.y) / 9.0, 0.0, 1.0) * vnoise(p * 0.9));
        // Stem bends right; leaves shrink and crowd unevenly toward the tip.
        vec2 root = vec2(20.0, 31.0);
        float a = moss;
        float sx = clamp((p.x - root.x) / 62.0, 0.0, 1.0);
        float sy = root.y - 25.0 * pow(sx, 0.55) + 4.0 * sx * sx;
        float stem = smoothstep(soft, -soft, abs(p.y - sy) * 0.8 - 0.8) * step(root.x, p.x) * step(p.x, root.x + 62.0);
        c = mix(c, srgb(ST_ui_bark_hi) * 0.6, stem);
        a = max(a, stem);
        const vec4 lf[6] = vec4[6](vec4(26.0, 19.5, 8.0, 13.0), vec4(31.0, 16.0, 47.0, 26.0), vec4(42.0, 11.5, 44.0, 1.0), vec4(54.0, 9.5, 70.0, 18.0), vec4(62.0, 9.0, 71.0, 1.5), vec4(80.0, 10.0, 91.0, 13.5)); // lint:ok leaf base and tip, px
        for (int i = 0; i < 6; i++) {
            float d = leafDist(p, lf[i].xy, lf[i].zw, i == 1 ? 4.6 : i == 3 ? 3.8 : 2.8);
            float m = smoothstep(soft, -soft, d);
            vec2 ba = lf[i].zw - lf[i].xy, pa = p - lf[i].xy;
            float s = (pa.x * ba.y - pa.y * ba.x) / length(ba);
            vec3 g = mix(srgb(ST_ui_moss) * 0.8, srgb(ST_ui_moss_hi), smoothstep(-0.4, 0.4, s) * 0.75);
            c = mix(c, g, m);
            a = max(a, m);
        }
        o_color = vec4(c, a);
        return;
    }
    if (mode == 8) {
        // The game's own pointer (pointer.zig). uv.x kind, uv.y tilt (edge chevron), value.w press scale or ripple progress.
        // Kinds: 0 arrow, 1 click, 2 enemy, 3 ally, 4 attack-move crosshair, 5 edge chevron, 6 ripple.
        int kind = int(v_uv.x + 0.5);
        float unit = v_size.x / 32.0; // framebuffer px per virtual px
        vec2 p = v_local / unit;      // virtual px inside the 32 cell
        float value = v_param.w;
        if (kind == 6) {              // landing ring: grows and fades
            float r = mix(3.0, 15.0, pow(value, 0.6));
            float ring = abs(length(p - vec2(16.0)) - r) - mix(1.8, 0.4, value);
            o_color = vec4(srgb(ST_ui_sprout), clamp(0.5 - ring * unit, 0.0, 1.0) * (1.0 - value));
            return;
        }
        float d;
        vec3 fill;
        if (kind == 4) {              // crosshair: ring, four ticks, a dot
            vec2 c = p - vec2(16.0);
            float ring = abs(length(c) - 7.5) - 0.9;
            vec2 bh = abs(vec2(abs(c.x) - 12.3, c.y)) - vec2(2.2, 0.9);
            vec2 bv = abs(vec2(c.x, abs(c.y) - 12.3)) - vec2(0.9, 2.2);
            d = min(min(ring, length(max(bh, 0.0)) + min(max(bh.x, bh.y), 0.0)), min(length(max(bv, 0.0)) + min(max(bv.x, bv.y), 0.0), length(c) - 1.4));
            fill = srgb(ST_ui_bad);
        } else if (kind == 5) {       // edge chevron: a triangle turned toward the scroll, centred on the hotspot
            vec2 c = p - vec2(16.0);
            float s = sin(v_uv.y), co = cos(v_uv.y);
            vec2 q = vec2(c.x * co + c.y * s, -c.x * s + c.y * co);
            // Convex: the distance is the largest signed distance to its three half-planes, so it has no far tail.
            vec2 A = vec2(0.0, -6.5), B = vec2(5.5, 4.5), C = vec2(-5.5, 4.5), G = (A + B + C) / 3.0;
            d = max(max(halfPlane(q, A, B, G), halfPlane(q, B, C, G)), halfPlane(q, C, A, G));
            fill = srgb(ST_ui_text);
        } else {                      // arrow, tip at the origin, scaled about the tip by the press
            vec2 a = p / value;
            // Arrow outline, tip first, clockwise: shaft down, barb out, notch back in.
            vec2 P[7] = vec2[7](vec2(0.0, 0.0), vec2(0.0, 16.5), vec2(4.0, 12.8), vec2(6.9, 19.2), vec2(9.6, 18.0), vec2(6.8, 11.8), vec2(12.0, 11.8));
            float sd = sdPolyN(a, P, 7);
            // A hand-cut edge: a little wobble along the outline.
            d = (sd + (vnoise(a * 0.9) - 0.5) * 0.45) * value;
            if (kind == 1) fill = srgb(ST_ui_sprout);
            else if (kind == 2) fill = srgb(ST_ui_bad);
            else if (kind == 3) fill = srgb(ST_ui_good);
            else fill = mix(srgb(ST_ui_bark) * 0.9, srgb(ST_ui_bark_hi), fbm(a * 0.8));
        }
        if (kind == 4) {              // thin lines: the dark halo sits outside them, the red line on top
            float cover = clamp(0.5 - (d - 1.0) * unit, 0.0, 1.0);
            o_color = vec4(mix(srgb(ST_ui_slot), fill, clamp(0.5 - d * unit, 0.0, 1.0)), cover);
            return;
        }
        // Body inside a dark rim one virtual px wide.
        float cover = clamp(0.5 - d * unit, 0.0, 1.0);
        float body = clamp(0.5 - (d + 1.1 * value) * unit, 0.0, 1.0);
        o_color = vec4(mix(srgb(ST_ui_slot), fill, body), cover);
        return;
    }
    o_color = vec4(srgb(col.rgb), col.a * cover);
}

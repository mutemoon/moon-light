// HUD bar faces (bar.zig): mode 8 overhead bar and hatch, 10 panel bar, 11 panel shield.
// Included by ui.frag after its inputs and o_color; reads the same varyings and sets o_color.
void meterFace(int mode) {
    if (mode == 8) {
        // Overhead bar (bar.zig kind head): still and cheap. Slot, damage trail, fill, one-shot heal crest and blush.
        // uv: x low-hp tint, y kind (2 = shield hatch). border: x trail end, y jolt, z heal sweep (1 to 0), w phase.
        float pulse = v_uv.x, kind = v_uv.y, f = v_param.w;
        float trail = v_border.x, jolt = v_border.y, sweep = v_border.z, seed = v_border.w;
        float alpha = v_color.a;
        vec2 inner = max(v_size - 2.0, vec2(1.0));
        vec2 ip = v_local - 1.0;
        float u = clamp(ip.x / inner.x, 0.0, 1.0);
        float yv = clamp(ip.y / inner.y, 0.0, 1.0);
        vec3 base = srgb(v_color.rgb);
        if (kind > 1.5) { // shield: static hatch band
            float st = 0.5 + 0.5 * sin(6.2831853 * (v_local.x + v_local.y) * 0.2 + seed * 6.2831853);
            vec3 c = mix(base, srgb(ST_ink), 0.35 * smoothstep(0.3, 0.9, st));
            o_color = vec4(c * mix(1.15, 0.8, yv), alpha);
            return;
        }
        vec3 slot = mix(srgb(ST_ui_slot), srgb(ST_ui_wound) * 0.7, pulse * 0.12);
        float front = f * inner.x;
        float inFill = smoothstep(front + 0.5, front - 0.5, ip.x) * step(0.0, ip.x);
        float inTrail = step(f, u) * step(u, trail) * step(0.0, ip.x) * (1.0 - inFill);
        vec3 trailC = srgb(ST_ui_bark) * mix(1.0, 0.85, yv);
        vec3 fc = base * mix(1.2, 0.72, yv);
        fc = mix(fc, srgb(ST_ui_wound) * 1.1, pulse * 0.15);
        fc = mix(fc, srgb(ST_ui_wound), 0.55 * jolt);
        float sx = front * (1.0 - sweep);
        float heal = exp(-abs(ip.x - sx) / 2.5) * sweep * step(ip.x, front);
        fc = mix(fc, srgb(ST_ui_sprout), heal * 0.6);
        vec3 c = mix(slot, trailC, inTrail * 0.95);
        c = mix(c, fc, inFill);
        o_color = vec4(c, mix(0.95 * alpha, alpha, max(inFill, inTrail)));
        return;
    }
    if (mode == 10) {
        // Panel bar (kind hp, mp, xp): silk sheen, two layers of liquid noise, a bright meniscus, rising bubbles,
        // glass depth. uv: x low-hp flag, y kind (1 hp, 2 mp, 3 xp). border: x trail end, y jolt, z heal crest
        // (1 to 0), w phase. param.w fill. Time is frame.sun.w; every bar sits on its own phase.
        float low = v_uv.x, kind = v_uv.y, f = v_param.w;
        float trail = v_border.x, jolt = v_border.y, sweep = v_border.z, seed = v_border.w;
        float tm = frame.sun.w;
        float alpha = v_color.a;
        float ph = seed * 6.2831853;
        vec2 inner = max(v_size - 2.0, vec2(1.0));
        vec2 ip = v_local - 1.0;
        float u = clamp(ip.x / inner.x, 0.0, 1.0);
        float yv = clamp(ip.y / inner.y, 0.0, 1.0);
        vec3 base = srgb(v_color.rgb);
        vec3 lit = srgb(ST_ui_text);
        // Liquid: a broad slow swell and a quick fine one, out of phase. Low hp makes the swell surge.
        float n1 = vnoise(vec2(u * 3.0 - tm * 0.35, yv * 2.0 + seed * 5.0));
        float n2 = vnoise(vec2(u * 8.0 + tm * 0.9, yv * 5.0 - tm * 0.6 + seed * 3.0));
        float surge = low * (0.6 + 0.4 * sin(tm * 3.0 + ph));
        float swell = (n1 - 0.5) * 0.6 + (n2 - 0.5) * 0.4;
        // Front: a wobbling meniscus, wilder when the liquid is turbid.
        float wob = (vnoise(vec2(ip.y * 0.6, tm * 1.1 + seed * 9.0)) - 0.5) * 1.1
                  + sin(ip.y * 0.9 + tm * 2.2 + ph) * 0.35 * (1.0 + surge);
        float front = f * inner.x + wob;
        float inFill = smoothstep(front + 0.5, front - 0.5, ip.x) * step(0.0, ip.x);
        float lip = exp(-abs(ip.x - front) / 0.8) * (0.4 + 0.6 * (1.0 - yv));
        // Body: deeper toward the bottom, the swell shifts its colour a little toward the drift tint.
        vec3 drift = kind > 1.5 && kind < 2.5 ? srgb(ST_ui_sprout) : srgb(ST_ui_xp);
        vec3 fc = base * mix(1.25, 0.6, yv) * (1.0 + 0.7 * swell);
        float tint = clamp(0.5 + swell * 1.5, 0.0, 1.0) * 0.35;
        fc = mix(fc, drift * dot(fc, vec3(0.333)) * 1.3, tint);
        // Silk: long curved threads drifting along the bar, and one soft band gliding over it.
        float bend = sin(u * 5.0 + tm * 0.5 + ph) * 0.12 + (n1 - 0.5) * 0.25;
        float thread = pow(0.5 + 0.5 * sin(u * 26.0 - tm * 1.5 + yv * 6.0 + bend * 12.0 + ph), 5.0);
        float sheen = thread * exp(-pow((yv - (0.3 + bend)) * 3.5, 2.0));
        float glide = pow(0.5 + 0.5 * sin(u * 2.2 - tm * 0.22 + ph), 8.0) * (1.0 - yv * 0.5);
        float rim = exp(-yv * inner.y / 1.2);
        // Turbid when low: darker, mottled, moving.
        float grit = fbm(vec2(u * 6.0 - tm * 0.4, yv * 4.0 + seed * 7.0));
        float murk = low * (0.3 + 0.25 * surge);
        fc = mix(fc, fc * (0.5 + grit) + srgb(ST_ui_wound) * 0.2, murk);
        // Heal: a bright crest runs forward through the new fill.
        float sx = front * (1.0 - sweep);
        float crest = exp(-abs(ip.x - sx) / 3.0) * sweep * step(ip.x, front) * (0.6 + 0.4 * n2);
        fc = mix(fc, srgb(ST_ui_sprout) * 1.15, crest * 0.7);
        fc = mix(fc, srgb(ST_ui_wound), 0.55 * jolt);
        // Bubbles: one per 6 px column, rising slowly, some columns empty.
        float cx = floor(ip.x / 6.0);
        float hx = fract(sin(cx * 12.9898 + seed * 78.233) * 43758.5453);
        float rise = fract(hx * 7.3 + tm * (0.05 + 0.05 * hx));
        vec2 bc = vec2(cx * 6.0 + 3.0 + sin(tm * 1.7 + hx * 9.0) * 0.9, inner.y * (1.0 - rise));
        float bub = smoothstep(1.1, 0.2, length(ip - bc)) * step(0.45, hx) * (1.0 - rise * 0.5);
        vec3 fill = fc + lit * (sheen * 0.3 + glide * 0.12 + rim * 0.25 + bub * 0.45);
        // Compose: slot, damage trail, fill, then the meniscus line on the front.
        vec3 slot = mix(srgb(ST_ui_slot), srgb(ST_ui_wound) * 0.7, low * 0.12);
        float inTrail = step(f, u) * step(u, trail) * step(0.0, ip.x) * (1.0 - inFill);
        vec3 trailC = srgb(ST_ui_bark) * mix(1.0, 0.85, yv) * (0.92 + 0.08 * sin(u * 40.0 + tm * 0.35 + ph));
        vec3 c = mix(slot, trailC, inTrail * 0.95);
        c = mix(c, fill, inFill);
        c += lit * lip * 0.5 * step(0.0, ip.x);
        o_color = vec4(c, mix(0.95 * alpha, alpha, max(inFill, inTrail)));
        return;
    }
    if (mode == 11) {
        // Panel shield: translucent frost silk over the hp fill. Threads slide sideways. border.w phase. Time frame.sun.w.
        float seed = v_border.w, tm = frame.sun.w;
        vec2 inner = max(v_size - 2.0, vec2(1.0));
        vec2 ip = v_local - 1.0;
        float u = clamp(ip.x / inner.x, 0.0, 1.0);
        float yv = clamp(ip.y / inner.y, 0.0, 1.0);
        vec3 base = srgb(v_color.rgb);
        float thread = pow(0.5 + 0.5 * sin(u * 34.0 - tm * 1.2 + yv * 5.0 + seed * 6.2831853), 3.0);
        float frost = vnoise(v_local * 0.7 + vec2(tm * 0.3, 0.0));
        vec3 c = base * mix(1.1, 0.8, yv) + srgb(ST_ui_text) * (thread * 0.16 + frost * 0.05);
        o_color = vec4(c, v_color.a * (0.5 + 0.2 * thread + 0.1 * frost));
        return;
    }
}

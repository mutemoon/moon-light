// Obsidian Tactical Client UI primitives (ui.frag modes 13, 14, 15).

float chamferDist(vec2 local, vec2 size, float cut) {
    vec2 hc = local - size * 0.5;
    float c = min(cut, min(size.x, size.y) * 0.45);
    float dc = (abs(hc.x) + abs(hc.y) - (size.x + size.y) * 0.5 + c) * 0.70710678;
    vec2 e = abs(hc) - size * 0.5;
    return max(max(e.x, e.y), dc);
}

// Mode 13: chamfered obsidian slate. param.y = chamfer px, param.w = hover/active lit (0..1).
// uv.x = accent rail side (0 none, 1 left, 2 right, 3 bottom). border = rim/accent color.
void obsidianSlate() {
    float d = chamferDist(v_local, v_size, v_param.y);
    float cover = clamp(0.5 - d, 0.0, 1.0);
    float qy = clamp(v_local.y / max(v_size.y, 1.0), 0.0, 1.0);
    float lit = clamp(v_param.w, 0.0, 1.0);
    vec3 top_c = mix(srgb(ST_ui_obs_top), srgb(ST_ui_obs_hi), 0.35);
    vec3 base_c = mix(srgb(v_color.rgb), top_c, (1.0 - qy) * 0.45 + lit * 0.25);
    // Subtle 1px top inner specular highlight.
    float top_hl = smoothstep(2.2, 0.5, v_local.y) * smoothstep(-2.0, -0.5, d) * (0.14 + 0.16 * lit);
    base_c += srgb(ST_ui_obs_rim_hi) * top_hl;
    // Optional 3px team/selection accent rail.
    int rail = int(v_uv.x + 0.5);
    float on_rail = 0.0;
    if (rail == 1) on_rail = smoothstep(3.5, 2.5, v_local.x);
    else if (rail == 2) on_rail = smoothstep(3.5, 2.5, v_size.x - v_local.x);
    else if (rail == 3) on_rail = smoothstep(2.6, 1.6, v_size.y - v_local.y);
    vec3 rim_c = mix(srgb(v_border.rgb), srgb(ST_ui_obs_rim_hi), lit * 0.45);
    base_c = mix(base_c, srgb(v_border.rgb) * (0.85 + 0.25 * lit), on_rail * 0.92);
    float border = smoothstep(-1.4, -0.3, d) * v_border.a;
    vec3 col = mix(base_c, rim_c, border);
    o_color = vec4(col, v_color.a * cover);
}

// Mode 14: directional gradient scrim. uv.x: 0 L->R, 1 R->L, 2 B->T, 3 T->B, 4 edge vignette.
void gradientScrim() {
    vec2 uv = clamp(v_local / max(v_size, vec2(1.0)), 0.0, 1.0);
    int dir = int(v_uv.x + 0.5);
    float f = 1.0;
    if (dir == 0) f = smoothstep(1.0, 0.0, uv.x);
    else if (dir == 1) f = smoothstep(0.0, 1.0, uv.x);
    else if (dir == 2) f = smoothstep(0.0, 1.0, uv.y);
    else if (dir == 3) f = smoothstep(1.0, 0.0, uv.y);
    else if (dir == 4) {
        vec2 c = (uv - 0.5) * 2.0;
        f = smoothstep(0.35, 1.35, length(c));
    }
    o_color = vec4(srgb(v_color.rgb), v_color.a * f);
}

// Mode 15: chamfered tactical CTA with accent sheen. param.y = chamfer px, param.w = hover lit (0..1).
void tacticalCta() {
    float d = chamferDist(v_local, v_size, v_param.y);
    float cover = clamp(0.5 - d, 0.0, 1.0);
    vec2 uv = clamp(v_local / max(v_size, vec2(1.0)), 0.0, 1.0);
    float lit = clamp(v_param.w, 0.0, 1.0);
    float enabled = clamp(v_color.a, 0.0, 1.0);
    vec3 lo = srgb(v_color.rgb);
    vec3 hi = mix(lo, srgb(ST_ui_obs_accent), 0.34 + 0.24 * lit);
    vec3 fill = mix(hi, lo, uv.y * 0.85);
    // Subtle diagonal sheen sweep.
    float sweep_pos = fract(frame.sun.w * 0.22) * 2.4 - 0.7;
    float sheen = exp(-pow((uv.x * 0.75 + uv.y * 0.25 - sweep_pos) * 5.0, 2.0)) * (0.14 + 0.14 * lit) * enabled;
    fill += srgb(ST_ui_obs_accent_hi) * sheen;
    float top_hl = smoothstep(2.2, 0.5, v_local.y) * 0.28 * enabled;
    fill += srgb(ST_ui_obs_accent_hi) * top_hl;
    float border = smoothstep(-1.7, -0.35, d) * v_border.a;
    vec3 rim = mix(srgb(v_border.rgb), srgb(ST_ui_obs_accent_hi), lit * 0.65);
    o_color = vec4(mix(fill, rim, border), mix(0.65, 0.98, enabled) * cover);
}

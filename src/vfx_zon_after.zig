const k = @import("vfx_zon_kit.zig");

fn drawBeamPass(b: k.Builder, bm: *const k.BeamFX, life_t: f32, half_w: f32, col: [3]f32, alpha: f32, rim_w: f32) void {
    k.drawSegmentRibbon(b, bm.origin, bm.origin.add(k.dir3(bm.dir).mul(bm.len)), half_w, col, alpha, bm.tex, bm.t * 4.5, life_t, rim_w, bm.seed);
}
fn stepBeam(cx: anytype, bm: *k.BeamFX) bool {
    bm.t += cx.dt;
    if (bm.t >= bm.dur) return false;
    const u = k.std.math.clamp(bm.t / bm.dur, 0.0, 1.0);
    const cool_col = k.vfx.m3(bm.col_mid, bm.col_cool, @min(u * 1.25, 1.0));
    const outer_col = if (bm.ink or bm.dark_core) k.vfx.m3(cool_col, k.style.vfx_pal.shadow, k.std.math.clamp((u - 0.55) / 0.45, 0.0, 1.0)) else cool_col;
    drawBeamPass(cx.b, bm, u, bm.r * (1.0 - 0.80 * k.std.math.pow(f32, u, 0.75)), outer_col, (1.0 - u * u) * 0.88, if (bm.ink) -0.35 else 0.35);
    if (bm.dark_core) drawBeamPass(cx.b, bm, u, bm.r * 0.45 * (1.0 - 0.65 * u), k.style.ink, (1.0 - u * u) * 0.94, -0.25) else if (u < 0.65) {
        const uc = u / 0.65;
        drawBeamPass(cx.b, bm, u, bm.r * 0.48 * (1.0 - uc) * (1.0 - uc), k.k3(k.vfx.m3(if (bm.no_white_core) bm.col_mid else k.style.moon, bm.col_mid, uc), if (bm.no_white_core) 1.55 - 0.45 * uc else 2.4 - 0.9 * uc), (1.0 - uc * uc) * 0.96, 0.20);
    }
    drawBeamPass(cx.b, bm, u, bm.r * 0.22 * (1.0 - 0.70 * u), k.vfx.m3(k.k3(bm.col_mid, 1.3), k.k3(bm.col_cool, 0.85), u), (1.0 - u) * 0.92, if (bm.ink) -0.25 else 0.25);
    if (bm.ground_strip) cx.b.decalX((k.Vec2{ .x = bm.origin.x, .y = -bm.origin.z }).add(k.Vec2.fromAngle(bm.dir).mul(bm.len * 0.5)), bm.len * 0.5, bm.r * (0.65 - 0.45 * u), outer_col, (1.0 - u) * 0.55, .strip, bm.dir, 0, 0.08, 1, u, 0);
    for (0..3) |li| cx.b.light(bm.origin.add(k.dir3(bm.dir).mul(bm.len * ((@as(f32, @floatFromInt(li)) + 0.5) / 3.0))), k.k3(k.vfx.m3(if (bm.no_white_core) bm.col_mid else k.style.moon, bm.col_mid, u), (1.0 - u) * 2.2), 5.0);
    return true;
}
fn stepAfterimage(cx: anytype, a: anytype) bool {
    a.t += cx.dt;
    if (a.t >= a.dur) return false;
    const frac = a.t / a.dur;
    const flash = if (a.tint_override) 0 else 0.25 * (1 - frac);
    if (a.inward_dash) {
        const cur_p = a.origin_p.lerp(a.dest_p, k.std.math.clamp(frac * 1.15, 0, 1));
        k.drawGhostHero(cx.b, k.std.math.clamp(0.18 + 0.70 * frac, 0, 0.92), a.kind, a.col, cur_p, a.face, k.anim.hero_scale, a.pose, a.time, flash, a.tint_override);
        if (a.wake_tex) |wtx| k.drawSegmentRibbon(cx.b, k.at(a.origin_p, 0.6), k.at(cur_p, 0.6), 0.24, a.col, 0.85 * (1 - frac * 0.4), wtx, cx.v.time * 4.0, frac, if (a.wake_ink) -0.25 else 0.25, 0);
        return true;
    }
    if (a.hold_dur == 0 and a.return_dur == 0) {
        k.drawGhostHero(cx.b, k.std.math.clamp(0.45 + 0.55 * frac, 0, 0.98), a.kind, a.col, a.p, a.face, k.anim.hero_scale, a.pose, a.time, flash, a.tint_override);
        return true;
    }
    const owner_pos: ?k.Vec2 = if (cx.g.aliveUnit(a.owner) != null) (if (cx.g.w.get(a.owner, .pos)) |ps| ps.p.mul(k.toM) else null) else null;
    var cur_p = a.origin_p;
    var cur_face = a.face;
    if (a.t > a.hold_dur) if (owner_pos) |op| {
        const rf = k.std.math.clamp((a.t - a.hold_dur) / @max(a.return_dur, 0.05), 0, 1);
        cur_p = a.origin_p.lerp(op, rf * rf);
        if (op.sub(cur_p).len() > 0.1) cur_face = op.sub(cur_p).angle();
    };
    k.drawGhostHero(cx.b, k.std.math.clamp(0.34 + 0.32 * frac, 0, 0.85), a.kind, a.col, cur_p, cur_face, k.anim.hero_scale, a.pose, a.time, if (a.tint_override) 0 else 0.25, a.tint_override);
    cx.b.ring(cur_p, 0.72, 0.09, a.col, 0.75 * (1 - frac * 0.4));
    cx.b.light(k.at(cur_p, 0.9), k.k3(a.col, 1.5), 3.5);
    if (owner_pos) |op| if (op.sub(cur_p).len() > 0.25) {
        const seg = op.sub(cur_p);
        const ret = a.t > a.hold_dur;
        if (ret or a.hold_strip_a > 0.01) cx.b.decalX(cur_p.lerp(op, 0.5), seg.len() * 0.5, if (ret) 0.35 else 0.24, a.col, (if (ret) 0.75 else a.hold_strip_a) * (1 - frac * 0.3), .strip, seg.angle(), 0, if (ret) 0.09 else 0.08, if (ret or a.hold_strip_a >= 0.35) 1 else 0, frac, 0);
        if (ret or !a.return_only_wake) if (a.wake_tex) |wtx| k.drawSegmentRibbon(cx.b, k.at(cur_p, 0.55), k.at(op, 0.65), 0.24, a.col, 0.82, wtx, cx.v.time * 4.0, frac, if (a.wake_ink) -0.3 else 0.3, 0);
    };
    return true;
}
fn stepPropAnim(cx: anytype, pa: anytype) bool {
    pa.t += cx.dt;
    if (pa.t >= pa.dur + pa.linger_dur) return false;
    const frac = k.std.math.clamp(pa.t / @max(pa.dur, 0.01), 0, 1);
    const cur_p = pa.start_p.lerp(pa.end_p, frac);
    var cur_fade = pa.fade;
    if (pa.linger_dur > 0.01 and pa.t > pa.dur)
        cur_fade = k.std.math.clamp(cur_fade + (1.0 - cur_fade) * k.std.math.clamp((pa.t - pa.dur) / pa.linger_dur, 0, 1), 0, 0.98)
    else if (pa.fade > 0.01) {
        if (frac < 0.12) cur_fade = 1.0 - (1.0 - cur_fade) * (frac / 0.12);
        if (frac > 0.80) cur_fade = k.std.math.clamp(cur_fade + (1.0 - cur_fade) * ((frac - 0.80) / 0.20), 0, 0.98);
    }
    const pitch: f32 = if (pa.pitch0 == 0 and pa.pitch1 == 0) 0 else if (pa.t > pa.dur) pa.pitch1 * (1.0 - 0.35 * k.std.math.clamp((pa.t - pa.dur) / @max(pa.linger_dur, 0.01), 0, 1)) else if (frac < 0.72) pa.pitch0 * (frac / 0.72) * (frac / 0.72) * (3.0 - 2.0 * (frac / 0.72)) else pa.pitch0 + (pa.pitch1 - pa.pitch0) * ((frac - 0.72) / 0.28) * ((frac - 0.72) / 0.28);
    k.drawProp(k.faded(cx.b, cur_fade), pa.asset, k.propMat(k.at(cur_p, if (pa.fall_from_y > 0.01) pa.fall_from_y * (1.0 - frac) * (1.0 - frac) else if (pa.pitch0 != 0 or pa.pitch1 != 0) 0.0 else if (pa.start_p.dist(pa.end_p) > 0.25) 0.05 else @sin(frac * k.std.math.pi) * pa.max_h - (1.0 - @sin(frac * k.std.math.pi)) * pa.scale * 0.65), pa.face, pitch, pa.scale), pa.col, pa.tinted, pa.glow, false);
    if (pa.wake_tex) |wtx| if (pa.start_p.dist(pa.end_p) > 0.25) k.drawSegmentRibbon(cx.b, k.at(pa.start_p.lerp(cur_p, 0.55), 0.75), k.at(cur_p, 0.75), 0.34 * pa.scale, pa.col, 0.72 * (1.0 - cur_fade), wtx, cx.v.time * 3.5, frac, if (pa.wake_ink) -0.25 else 0.25, 0);
    return true;
}
fn stepDashWake(cx: anytype, dw: *k.DashWake) bool {
    if (dw.active_this_frame) {
        dw.active_this_frame = false;
        return true;
    }
    dw.t += cx.dt;
    if (dw.t >= dw.dur) return false;
    const rem = 1.0 - dw.t / dw.dur;
    k.drawDashArcRibbon(cx.b, dw.start_p, dw.end_p, 1.0, dw.peak_h, dw.w * (0.35 + 0.65 * rem), dw.col, dw.col2, dw.a * rem * rem, dw.tex);
    return true;
}
pub fn stepAfterimages(v: *k.Vfx, g: *k.Game, b: k.Builder, dt: f32) void {
    k.beams.step(.{ .b = b, .dt = dt }, stepBeam);
    k.afterimages.step(.{ .v = v, .g = g, .b = b, .dt = dt }, stepAfterimage);
    k.prop_anims.step(.{ .v = v, .b = b, .dt = dt }, stepPropAnim);
    k.dash_wakes.step(.{ .b = b, .dt = dt }, stepDashWake);
}

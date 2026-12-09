//! `.zon` lingering effects: beams, afterimages, erupting props and dash wakes, stepped once per frame.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const anim = @import("anim.zig");
const rig = @import("rig.zig");
const style = @import("style.zig");
const state = @import("view_state.zig");
const vfx = @import("vfx.zig");
const Builder = @import("gfx/builder.zig").Builder;

const map = game.map;
const Vec2 = math.Vec2;
const Mat4 = math.Mat4;
const Game = game.Game;
const Vfx = vfx.Vfx;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const toM: f32 = 1.0 / map.unit_per_m;

const kit = @import("vfx_zon_kit.zig");
const BeamFX = kit.BeamFX;
const drawSegmentRibbon = kit.drawSegmentRibbon;
const drawDashArcRibbon = kit.drawDashArcRibbon;
const drawPropOpt = kit.drawPropOpt;

fn drawBeamPass(b: Builder, bm: *const BeamFX, life_t: f32, half_w: f32, col: [3]f32, alpha: f32, rim_w: f32) void {
    const p_end = bm.origin.add(dir3(bm.dir).mul(bm.len));
    drawSegmentRibbon(b, bm.origin, p_end, half_w, col, alpha, bm.tex, bm.t * 4.5, life_t, rim_w, bm.seed);
}

fn stepBeams(b: Builder, dt: f32) void {
    var i: usize = 0;
    while (i < kit.beams.n) {
        const bm = &kit.beams.items[i];
        bm.t += dt;
        if (bm.t >= bm.dur) {
            kit.beams.swapRemove(i);
            continue;
        }
        const u = std.math.clamp(bm.t / bm.dur, 0.0, 1.0);
        const rim_outer: f32 = if (bm.ink) -0.35 else 0.35;
        const rim_fil: f32 = if (bm.ink) -0.25 else 0.25;
        // 1. Outer jagged electric/demonic plasma sheath
        const outer_w = bm.r * (1.0 - 0.80 * std.math.pow(f32, u, 0.75));
        const cool_col = vfx.m3(bm.col_mid, bm.col_cool, @min(u * 1.25, 1.0));
        const outer_col = if (bm.ink or bm.dark_core) vfx.m3(cool_col, style.vfx_pal.shadow, std.math.clamp((u - 0.55) / 0.45, 0.0, 1.0)) else cool_col;
        drawBeamPass(b, bm, u, outer_w, outer_col, (1.0 - u * u) * 0.88, rim_outer);
        // 2. Inner blazing white-cyan core (or dark ink shadow core)
        if (bm.dark_core) {
            const core_w = bm.r * 0.45 * (1.0 - 0.65 * u);
            drawBeamPass(b, bm, u, core_w, style.ink, (1.0 - u * u) * 0.94, -0.25);
        } else if (u < 0.65) {
            const uc = u / 0.65;
            const core_w = bm.r * 0.48 * (1.0 - uc) * (1.0 - uc);
            const base_core = if (bm.no_white_core) bm.col_mid else style.moon;
            const core_k = if (bm.no_white_core) (1.55 - 0.45 * uc) else (2.4 - 0.9 * uc);
            const core_col = k3(vfx.m3(base_core, bm.col_mid, uc), core_k);
            drawBeamPass(b, bm, u, core_w, core_col, (1.0 - uc * uc) * 0.96, 0.20);
        }
        // 3. Lingering slender filament
        const fil_w = bm.r * 0.22 * (1.0 - 0.70 * u);
        const fil_col = vfx.m3(k3(bm.col_mid, 1.3), k3(bm.col_cool, 0.85), u);
        drawBeamPass(b, bm, u, fil_w, fil_col, (1.0 - u) * 0.92, rim_fil);

        // Synchronized subtle ground glow strip and point lights along the beam.
        if (bm.ground_strip) {
            const g0: Vec2 = .{ .x = bm.origin.x, .y = -bm.origin.z };
            const fwd2 = Vec2.fromAngle(bm.dir);
            const mid2 = g0.add(fwd2.mul(bm.len * 0.5));
            const strip_w = bm.r * (0.65 - 0.45 * u);
            b.decalX(mid2, bm.len * 0.5, strip_w, outer_col, (1.0 - u) * 0.55, .strip, bm.dir, 0, 0.08, 1, u, 0);
        }
        for (0..3) |li| {
            const frac = (@as(f32, @floatFromInt(li)) + 0.5) / 3.0;
            const lp = bm.origin.add(dir3(bm.dir).mul(bm.len * frac));
            const l_col = if (bm.no_white_core) bm.col_mid else style.moon;
            b.light(lp, k3(vfx.m3(l_col, bm.col_mid, u), (1.0 - u) * 2.2), 5.0);
        }
        i += 1;
    }
}

pub fn stepAfterimages(v: *Vfx, g: *Game, b: Builder, dt: f32) void {
    stepBeams(b, dt);
    var i: usize = 0;
    while (i < kit.afterimages.n) {
        const a = &kit.afterimages.items[i];
        a.t += dt;
        if (a.t >= a.dur) {
            kit.afterimages.swapRemove(i);
            continue;
        }
        const frac = a.t / a.dur;
        const af_flash: f32 = if (a.tint_override) 0 else 0.25 * (1 - frac);
        if (a.inward_dash) {
            const cur_p = a.origin_p.lerp(a.dest_p, std.math.clamp(frac * 1.15, 0, 1));
            var gb = b;
            gb.fade = std.math.clamp(0.18 + 0.70 * frac, 0, 0.92);
            const m = Mat4.translate(cur_p.x, state.gy(cur_p), -cur_p.y).mul(Mat4.rotY(a.face)).mul(Mat4.scale(anim.hero_scale, anim.hero_scale, anim.hero_scale));
            anim.heroPosedTint(gb, a.kind, a.col, m, a.pose, .{ .time = a.time, .flash = af_flash }, 1, a.tint_override);
            if (a.wake_tex) |wtx| {
                const rim_v: f32 = if (a.wake_ink) -0.25 else 0.25;
                drawSegmentRibbon(b, at(a.origin_p, 0.6), at(cur_p, 0.6), 0.24, a.col, 0.85 * (1 - frac * 0.4), wtx, v.time * 4.0, frac, rim_v, 0);
            }
            i += 1;
            continue;
        }
        if (a.hold_dur > 0 or a.return_dur > 0) {
            const owner_pos: ?Vec2 = if (g.aliveUnit(a.owner) != null) (if (g.w.get(a.owner, .pos)) |ps| ps.p.mul(toM) else null) else null;
            var cur_p = a.origin_p;
            var cur_face = a.face;
            if (a.t > a.hold_dur) {
                if (owner_pos) |op| {
                    const rf = std.math.clamp((a.t - a.hold_dur) / @max(a.return_dur, 0.05), 0, 1);
                    cur_p = a.origin_p.lerp(op, rf * rf);
                    const seg = op.sub(cur_p);
                    if (seg.len() > 0.1) cur_face = seg.angle();
                }
            }
            var gb = b;
            gb.fade = std.math.clamp(0.34 + 0.32 * frac, 0, 0.85);
            const m = Mat4.translate(cur_p.x, state.gy(cur_p), -cur_p.y).mul(Mat4.rotY(cur_face)).mul(Mat4.scale(anim.hero_scale, anim.hero_scale, anim.hero_scale));
            anim.heroPosedTint(gb, a.kind, a.col, m, a.pose, .{ .time = a.time, .flash = if (a.tint_override) 0 else 0.25 }, 1, a.tint_override);
            b.ring(cur_p, 0.72, 0.09, a.col, 0.75 * (1 - frac * 0.4));
            b.light(at(cur_p, 0.9), k3(a.col, 1.5), 3.5);
            if (owner_pos) |op| {
                const seg = op.sub(cur_p);
                const len = seg.len();
                const is_returning = a.t > a.hold_dur;
                if (len > 0.25) {
                    if (is_returning) {
                        b.decalX(cur_p.lerp(op, 0.5), len * 0.5, 0.35, a.col, 0.75 * (1 - frac * 0.3), .strip, seg.angle(), 0, 0.09, 1, frac, 0);
                    } else if (a.hold_strip_a > 0.01) {
                        const add_hold: f32 = if (a.hold_strip_a < 0.35) 0 else 1;
                        b.decalX(cur_p.lerp(op, 0.5), len * 0.5, 0.24, a.col, a.hold_strip_a * (1 - frac * 0.3), .strip, seg.angle(), 0, 0.08, add_hold, frac, 0);
                    }
                    if (is_returning or !a.return_only_wake) {
                        if (a.wake_tex) |wtx| {
                            const rim_v: f32 = if (a.wake_ink) -0.3 else 0.3;
                            drawSegmentRibbon(b, at(cur_p, 0.55), at(op, 0.65), 0.24, a.col, 0.82, wtx, v.time * 4.0, frac, rim_v, 0);
                        }
                    }
                }
            }
            i += 1;
            continue;
        }
        var gb = b;
        gb.fade = std.math.clamp(0.45 + 0.55 * frac, 0, 0.98);
        const m = Mat4.translate(a.p.x, state.gy(a.p), -a.p.y).mul(Mat4.rotY(a.face)).mul(Mat4.scale(anim.hero_scale, anim.hero_scale, anim.hero_scale));
        anim.heroPosedTint(gb, a.kind, a.col, m, a.pose, .{ .time = a.time, .flash = af_flash }, 1, a.tint_override);
        i += 1;
    }
    var pi: usize = 0;
    while (pi < kit.prop_anims.n) {
        const pa = &kit.prop_anims.items[pi];
        pa.t += dt;
        const total_dur = pa.dur + pa.linger_dur;
        if (pa.t >= total_dur) {
            kit.prop_anims.swapRemove(pi);
            continue;
        }
        const frac = std.math.clamp(pa.t / @max(pa.dur, 0.01), 0, 1);
        const cur_p = pa.start_p.lerp(pa.end_p, frac);
        const y_off: f32 = if (pa.fall_from_y > 0.01)
            pa.fall_from_y * (1.0 - frac) * (1.0 - frac)
        else if (pa.pitch0 != 0 or pa.pitch1 != 0)
            0.0
        else if (pa.start_p.dist(pa.end_p) > 0.25)
            0.05
        else blk: {
            const arc = @sin(frac * std.math.pi);
            break :blk arc * pa.max_h - (1.0 - arc) * pa.scale * 0.65;
        };
        var rot_z: f32 = 0;
        if (pa.pitch0 != 0 or pa.pitch1 != 0) {
            if (pa.t <= pa.dur) {
                if (frac < 0.72) {
                    const uz0 = frac / 0.72;
                    rot_z = pa.pitch0 * (uz0 * uz0 * (3.0 - 2.0 * uz0));
                } else {
                    const uz1 = (frac - 0.72) / 0.28;
                    const su = uz1 * uz1;
                    rot_z = pa.pitch0 + (pa.pitch1 - pa.pitch0) * su;
                }
            } else {
                const lf = std.math.clamp((pa.t - pa.dur) / @max(pa.linger_dur, 0.01), 0, 1);
                rot_z = pa.pitch1 * (1.0 - 0.35 * lf);
            }
        }
        var cur_fade = pa.fade;
        if (pa.linger_dur > 0.01 and pa.t > pa.dur) {
            const lf = std.math.clamp((pa.t - pa.dur) / pa.linger_dur, 0, 1);
            cur_fade = std.math.clamp(cur_fade + (1.0 - cur_fade) * lf, 0, 0.98);
        } else if (pa.fade > 0.01) {
            if (frac < 0.12) cur_fade = 1.0 - (1.0 - cur_fade) * (frac / 0.12);
            if (frac > 0.80) cur_fade = std.math.clamp(cur_fade + (1.0 - cur_fade) * ((frac - 0.80) / 0.20), 0, 0.98);
        }
        var pb = b;
        pb.fade = cur_fade;
        const w3 = at(cur_p, y_off);
        const pm = Mat4.translate(w3.x, w3.y, w3.z).mul(Mat4.rotY(pa.face)).mul(Mat4.rotZ(rot_z)).mul(Mat4.scale(pa.scale, pa.scale, pa.scale));
        if (pa.glow > 0.01) pb.propGlow(pa.asset.toAsset(), pm, pa.col, pa.glow) else drawPropOpt(pb, pa.asset, pm, pa.col, pa.tinted);
        if (pa.wake_tex) |wtx| if (pa.start_p.dist(pa.end_p) > 0.25) {
            const tail_p = pa.start_p.lerp(cur_p, 0.55);
            drawSegmentRibbon(b, at(tail_p, 0.75), at(cur_p, 0.75), 0.34 * pa.scale, pa.col, 0.72 * (1.0 - cur_fade), wtx, v.time * 3.5, frac, if (pa.wake_ink) -0.25 else 0.25, 0);
        };
        pi += 1;
    }
    var wi: usize = 0;
    while (wi < kit.dash_wakes.n) {
        const dw = &kit.dash_wakes.items[wi];
        if (dw.active_this_frame) {
            dw.active_this_frame = false;
            wi += 1;
            continue;
        }
        dw.t += dt;
        if (dw.t >= dw.dur) {
            kit.dash_wakes.swapRemove(wi);
            continue;
        }
        const rem = 1.0 - dw.t / dw.dur;
        drawDashArcRibbon(b, dw.start_p, dw.end_p, 1.0, dw.peak_h, dw.w * (0.35 + 0.65 * rem), dw.col, dw.col2, dw.a * rem * rem, dw.tex);
        wi += 1;
    }
}

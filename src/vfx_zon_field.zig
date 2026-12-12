const k = @import("vfx_zon_kit.zig");
const zon_wall = @import("vfx_zon_wall.zig");
const zon_proj = @import("vfx_zon_proj.zig");

fn fieldRiseFrac(elapsed: f32, left: f32, rise_dur: f32, sink_dur: f32) f32 {
    return (if (rise_dur > 0.01) k.std.math.clamp(elapsed / rise_dur, 0, 1) else 1.0) * (if (sink_dur > 0.01 and left < sink_dur) k.std.math.clamp(left / sink_dur, 0, 1) else 1.0);
}
fn skillPart(s: *const k.zon.Slot, slot: usize, comptime part: []const u8) @FieldType(k.zon.SkillVfx, part) {
    if (slot < 4) return @field(s.def.skills[slot], part);
    for (&s.def.skills) |*sk| if (@field(sk, part) != null) return @field(sk, part);
    return null;
}
pub fn field(v: *k.Vfx, b: k.Builder, g: *k.Game, f: *const k.game.field.Field) bool {
    if (f.no_vfx) return true;
    const cx = k.slotCtx(g, f.owner, @intCast(f.team & 1)) orelse return false;
    if (f.kind == .tether) if (skillPart(cx.s, f.slot, "tether")) |tv| return zon_proj.renderTether(cx.s, v, b, g, f, tv, cx.pal);
    const fd = skillPart(cx.s, f.slot, "field") orelse return false;
    const tx_opt = k.zon.resolveTex(cx.s, fd.tex, 0.8, 0, fd.toon, fd.mask, fd.scroll, fd.mscale, fd.distort);
    const col = k.k3(cx.pal.pick(fd.col, fd.pal), fd.k);
    const col2 = cx.pal.pick(fd.col2, fd.pal2);
    var ring_c = cx.pal.pickK(fd.col, fd.ring_col, fd.ring_pal, fd.k, col);
    var ground_c = cx.pal.pickK(fd.col, fd.ground_col, fd.ground_pal, fd.k, col);
    const emit_c = cx.pal.pickK(fd.col, fd.emit_col, fd.emit_pal, fd.k, col);
    const prop_c = cx.pal.pickOr(fd.col, fd.prop_tint_col, fd.prop_tint_pal, col);
    const prop_tinted = fd.prop_tint_col != null or fd.prop_tint_pal != null;
    const p = f.p.mul(k.toM);
    const elapsed = @max(0.0, f.dur - f.left);
    const charge_f: f32 = if (f.charge_dur > 0.01) k.std.math.clamp(elapsed / f.charge_dur, 0, 1) else 1.0;
    if (f.charge_dur > 0.01) {
        ground_c = k.vfx.m3(ground_c, col2, charge_f);
        if (fd.ring_col2 != null or fd.ring_pal2 != null) ring_c = k.vfx.m3(ring_c, k.k3(cx.pal.pick(fd.ring_col2 orelse fd.col, fd.ring_pal2), fd.k), charge_f);
    }
    const stealth_fade: f32 = if (f.kind == .trap and f.fuse_t <= 0 and f.arm_t <= 0 and fd.trap_stealth_fade > 0.001) fd.trap_stealth_fade else 0;
    const fb = k.faded(b, stealth_fade);
    const trap_a_mul: f32 = 1.0 - stealth_fade;
    if (f.shape == .wall_contour) return zon_wall.renderWallContourMist(cx.s, v, b, f, fd, elapsed, p, col, col2, ring_c, ground_c, emit_c, tx_opt);
    if (f.kind == .tether) {
        const op = k.posM(g, f.owner, p);
        const tp = if (!f.target.isNone()) k.posM(g, f.target, f.p2.mul(k.toM)) else f.p2.mul(k.toM);
        if (op.dist(tp) > 0.1) {
            k.drawDualRibbon(b, k.at(op, 1.05), k.at(tp, 1.05), k.std.math.clamp(fd.h * 0.16, 0.14, 0.45), col, 0.90, tx_opt orelse return false, v.time * 4.5, 0.25, false, false, 0.42, k.k3(k.style.moon, 1.4), 0.95);
            k.tetherRings(b, op, tp, col, k.at(op.lerp(tp, 0.5), 1.05));
        }
        return true;
    }
    if (fd.tether_to_owner) if (tx_opt) |tx| if (g.w.get(f.owner, .pos)) |po| if (po.p.mul(k.toM).dist(p) > 0.15) k.drawSegmentRibbon(b, k.slotPoint(v, .chest, po.p.mul(k.toM), po.face, f.owner, 0, 0, 0), k.at(p, 0.45), 0.14, col, 0.85, tx, v.time * 3.0, 0.25, 0.3, 0);
    var dir: f32 = f.dir;
    var seg_ang: f32 = 0;
    var r: f32 = @max(f.radius * k.toM, if (fd.respect_radius or fd.prop_kind != null or fd.center_prop != null or fd.spire_count > 0) @as(f32, 0.3) else 1.2);
    var c_pos = k.at(p, 0);
    const p2m = f.p2.mul(k.toM);
    if (f.shape == .segment) {
        const seg = p2m.sub(p);
        c_pos = k.at(p.lerp(p2m, 0.5), 0);
        r = @max(seg.len() * 0.5, 0.6);
        seg_ang = seg.angle();
        dir = seg_ang + k.std.math.pi * 0.5;
    }
    const gm: k.Vec2 = .{ .x = c_pos.x, .y = -c_pos.z };
    const seg_hw = @max(f.half_width * k.toM, 0.45);
    if (f.shape == .segment) {
        if (fd.ink_ground) b.decalX(gm, r * 1.03, seg_hw * 1.1, k.style.ink, 0.55 * trap_a_mul, .strip, seg_ang, 0, 0.05, 0, 0, 0);
        if (!fd.suppress_segment_ground and fd.ground_a > 0.01) b.decalX(gm, r, seg_hw, ground_c, fd.ground_a * 0.58 * trap_a_mul, .strip, seg_ang, 0, 0.06, 1, 0, 0);
        if (fd.perimeter_rect) k.vfx.drawRectRails(b, p, p2m, gm, r, seg_hw, seg_ang, fd.ring_w, 0.075, ring_c, fd.ring_a * trap_a_mul, 0);
        if (fd.segment_rails) {
            if (if (fd.rail_tex.len > 0) (k.zon.resolveTex(cx.s, fd.rail_tex, 0.8, 0, fd.toon, "", fd.scroll, fd.mscale, false) orelse tx_opt) else tx_opt) |rtx| for ([_]struct { f32, f32, f32, f32 }{ .{ 0.24, fd.rail_r * 0.9, fd.rail_a * 0.98, v.time * 3.0 }, .{ fd.h * 0.92, fd.rail_r, fd.rail_a, -v.time * 3.0 } }) |rl| k.drawSegmentRibbon(b, k.at(p, rl[0]), k.at(p2m, rl[0]), rl[1], ring_c, rl[2], rtx, rl[3], 0.25, 0.25, 0);
            if (k.plainOr(cx.s, fd.post_tex, 0.4, 0, fd.toon, tx_opt)) |ptx| for ([_]k.Vec2{ p, p2m }) |ep| v.shellNow(b, .{ .kind = .pillar, .c = k.at(ep, 0), .r = fd.post_r, .h = fd.h * 1.08, .dir = dir, .dur = 1, .col = ring_c, .col2 = col2, .a = fd.post_a, .tex = ptx, .spin = if (fd.post_tex.len > 0) 0 else fd.spin * 1.5, .ink = fd.post_ink orelse fd.ink, .rim = 1.3 }, 0.35);
        }
        if (fd.ground_crack_tex.len > 0) if (k.plainTex(cx.s, fd.ground_crack_tex, 0.2, 0, fd.toon)) |gctx| k.decalTex(b, gm, r, @max(fd.ground_crack_w * 0.5, 0.35), ground_c, fd.ground_a * trap_a_mul, .strip, seg_ang, 0, 0.06, fd.ground_add, 0, 0, gctx);
        const ega = fd.entry_ground_a orelse fd.ground_a;
        for ([_]struct { k.Vec2, []const u8, f32, f32 }{ .{ p, fd.entry_ground_tex, fd.entry_ground_r, ega }, .{ p2m, fd.endpoint_ground_tex, fd.endpoint_ground_r, ega * trap_a_mul } }) |eg| if (eg[1].len > 0) if (k.plainTex(cx.s, eg[1], 0, 0, fd.toon)) |egtx| k.decalDisc(b, eg[0], eg[2], ground_c, eg[3], v.time * fd.spin * 0.35, fd.ground_add, 0.45, egtx);
        if (fd.endpoint_prop) |epk| {
            const ep_rf = fieldRiseFrac(elapsed, f.left, fd.rise_dur, fd.sink_dur);
            if (ep_rf > 0.02) k.drawPropCluster(k.faded(b, 1.0 - ep_rf), epk, p2m, seg_ang, @max(fd.endpoint_prop_cluster, 1), fd.endpoint_ground_r * 0.55, fd.endpoint_prop_scale, ep_rf, prop_c, prop_tinted, false);
        }
        if (fd.tunnel_beam) if (tx_opt) |tx| k.drawDualRibbon(b, k.at(p, 1.15), k.at(p2m, 1.15), fd.tunnel_r, col, 0.85, tx, v.time * 3.0, 0.25, false, false, 0.42, k.k3(k.style.moon, 1.35), 0.92);
        if (fd.portal_endpoints) if (k.plainOr(cx.s, fd.portal_ring_tex, 0.4, 0, fd.toon, tx_opt)) |tx| for ([_]k.Vec2{ p, p2m }) |ep| v.shellNow(b, .{ .kind = .ring_band, .c = k.at(ep, 1.15), .r = 1.05, .h = 0.42, .dir = seg_ang + k.std.math.pi * 0.5, .tilt = k.std.math.pi * 0.5, .dur = 1, .col = ring_c, .col2 = col2, .a = 0.92, .tex = tx, .spin = fd.spin * 1.4, .ink = fd.ink, .rim = 1.4 }, 0.35);
    } else {
        if (fd.ink_ground) b.decalX(gm, r * 1.04, r * 1.04, k.style.ink, 0.55 * trap_a_mul, .ring, 0, 0.85, 0.05, 0, 0, 0);
        if (fd.perimeter_ring) b.ring(gm, r, fd.ring_w, ring_c, fd.ring_a * trap_a_mul);
        if (fd.charge_dial and charge_f < 0.999) b.decalX(gm, r * 0.96, r * 0.96, col2, 0.82 * trap_a_mul, .dial, 0, charge_f, 0.08, 1, charge_f, 0);
        if (fd.radial_sweep) b.decalX(gm, if (fd.sweep_r > 0.01) fd.sweep_r else r, if (fd.sweep_r > 0.01) fd.sweep_r else r, cx.pal.pickK(fd.col, fd.sweep_col, fd.sweep_pal, fd.k, col), 0.88 * trap_a_mul, .pie, 0, if (f.dur > 0.01) k.std.math.clamp(elapsed / f.dur, 0, 1) else 0, 0.075, 1, 0, if (fd.sweep_hand) 1.0 else 0.0);
    }
    if (fd.spire_count > 0) if (tx_opt) |tx| {
        const rf = fieldRiseFrac(elapsed, f.left, fd.rise_dur, fd.sink_dur);
        const ax_ang = if (f.shape == .segment) seg_ang else dir;
        const ax = k.Vec2.fromAngle(ax_ang);
        const perp_ax = k.Vec2.init(-ax.y, ax.x);
        for (0..fd.spire_count) |si| {
            const sf: f32 = @floatFromInt(si);
            const frac: f32 = if (fd.spire_count > 1) (sf / @as(f32, @floatFromInt(fd.spire_count - 1)) - 0.5) * 2.0 else 0.0;
            const sp_h = fd.h * (0.54 + 0.56 * (1.0 - frac * frac)) * (0.82 + 0.36 * @abs(@sin(sf * 2.13 + 0.4))) * rf;
            if (sp_h > 0.05) v.shellNow(b, .{ .kind = .spire, .c = k.at(gm.add(ax.mul(frac * r * 0.90)).add(perp_ax.mul((@as(f32, @floatFromInt(si % 2)) - 0.5) * @min(seg_hw * 0.45, 0.26))), 0), .r = @max(fd.post_r, r / @as(f32, @floatFromInt(fd.spire_count)) * 1.45) * (0.82 + 0.38 * @abs(@cos(sf * 1.67))), .h = sp_h, .dir = ax_ang + (@as(f32, @floatFromInt(si % 2)) - 0.5) * 0.9, .tilt = 0.26 * frac + (@as(f32, @floatFromInt(si % 3)) - 1.0) * 0.10, .dur = 1, .col = col, .col2 = col2, .a = 0.92, .tex = tx, .ink = fd.ink, .rim = 1.45 }, 0.35);
        }
    };
    if (fd.prop_kind) |pk| {
        if (f.shape == .segment) {
            const cnt: usize = @max(1, @as(usize, @intFromFloat(@ceil(@max(p2m.sub(p).len(), 0.2) / @max(fd.prop_scale * 1.05, 0.9)))));
            for (0..cnt + 1) |pi| {
                const frac = k.stepFrac(pi, cnt);
                const rf = fieldRiseFrac(@max(0.0, elapsed - frac * fd.rise_dur * 0.75), f.left, @max(fd.rise_dur * 0.35, 0.01), fd.sink_dur);
                if (rf <= 0.04) continue;
                const sv = fd.prop_scale * (0.88 + 0.24 * @abs(@sin(@as(f32, @floatFromInt(pi)) * 1.7)));
                k.drawProp(fb, pk, .trs(k.at(p.lerp(p2m, frac), (rf - 1.0) * sv * 1.4), seg_ang + @sin(@as(f32, @floatFromInt(pi)) * 2.3) * 0.35, 0, .init(sv, sv * (0.9 + 0.35 * rf), sv)), prop_c, prop_tinted, 0, false);
            }
        } else {
            const rf = fieldRiseFrac(elapsed, f.left, fd.rise_dur, fd.sink_dur);
            if (rf > 0.04) if (fd.prop_cluster > 1) k.drawPropCluster(fb, pk, gm, dir, fd.prop_cluster, r * 0.56, fd.prop_scale, rf, prop_c, prop_tinted, true) else k.drawProp(fb, pk, .trs(k.at(gm, (rf - 1.0) * fd.prop_scale * 1.6), dir, 0, .init(fd.prop_scale, fd.prop_scale * 1.25 * rf, fd.prop_scale)), prop_c, prop_tinted, 0, false);
        }
    }
    if (fd.grid_prop) |gp| if (f.grid_rows > 0 and f.grid_cols > 0) {
        const fw = k.Vec2.fromAngle(f.dir);
        const rt2 = k.Vec2.init(-fw.y, fw.x);
        for (0..f.grid_rows) |ri| {
            const rf_row = if (f.grid_wave_dur > 0.01) k.std.math.clamp((elapsed - k.stepFrac(ri, f.grid_rows) * f.grid_wave_dur) / 0.14, 0, 1) else 1.0;
            if (rf_row <= 0.04) continue;
            const along = (@as(f32, @floatFromInt(ri)) + 0.5) / @as(f32, @floatFromInt(f.grid_rows)) * r * 2.0;
            for (0..f.grid_cols) |ci| {
                const bit_i = ri * f.grid_cols + ci;
                if (bit_i < 32 and (f.grid_mask & (@as(u32, 1) << @intCast(bit_i))) != 0) continue;
                const off = (@as(f32, @floatFromInt(ci)) + 0.5 + (if (ri % 2 == 1) @as(f32, 0.2) else -0.2)) / @as(f32, @floatFromInt(f.grid_cols)) - 0.5;
                k.drawProp(fb, gp, k.propMat(k.at(p.add(fw.mul(along)).add(rt2.mul(off * seg_hw * 2.0)), (rf_row - 1.0) * 0.4), f.dir + @as(f32, @floatFromInt(bit_i)) * 0.9, 0, fd.grid_prop_scale * rf_row), prop_c, prop_tinted, 0, false);
            }
        }
    };
    if (fd.shell_kind) |skind| if (fd.wall_a > 0.001) if (tx_opt) |tx| v.shellNow(b, .{ .kind = skind, .c = c_pos, .r = r, .h = fd.h, .dir = dir, .dur = 1, .col = col, .col2 = col2, .a = fd.wall_a * trap_a_mul, .tex = tx, .spin = fd.spin, .wrap = if (skind == .curtain or skind == .wall) 1 else 2, .ink = fd.ink, .rim = 1.25 }, 0.35);
    if (fd.center_prop) |cp| {
        const frac = if (f.dur > 0.01) k.std.math.clamp(elapsed / f.dur, 0, 1) else 0;
        k.drawProp(fb, cp, k.propMat(k.at(gm, fd.center_up + (if (fd.center_prop_bob > 0.001) @sin(v.time * 4.2) * fd.center_prop_bob else 0)), dir + v.time * fd.center_prop_spin, if (fd.center_prop_tilt_end != 0) fd.center_prop_tilt + (fd.center_prop_tilt_end - fd.center_prop_tilt) * (frac * frac) else fd.center_prop_tilt, fd.center_prop_scale * (if (f.fuse_t > 0 and f.fuse_dur > 0.01) 1.0 + 0.25 * (1.0 - f.fuse_t / f.fuse_dur) else 1.0)), prop_c, prop_tinted, if (f.fuse_t > 0) fd.trap_trigger_glow else 0, false);
        if (fd.hp_tick_ring and f.hp_ticks > 0) for (0..f.hp_ticks) |hi| v.part1(k.at(gm.add(k.Vec2.fromAngle(@as(f32, @floatFromInt(hi)) * (k.std.math.tau / 3.0) + 0.5).mul(0.68)), 0.14), 0.16, k.k3(ring_c, 1.8));
    }
    if (fd.hero_decoy) k.drawGhostHero(fb, @max(fb.fade, fd.decoy_fade), cx.kind, col, gm, f.dir, k.anim.hero_scale, k.anim.idlePose(cx.kind, .{ .time = v.time, .phase = 0 }), v.time, 0, fd.decoy_tint);
    if (fd.orbit_prop) |opk| for (0..if (fd.orbit_count > 0) fd.orbit_count else 3) |oi| {
        const ang = k.ringAngle(v.time * fd.orbit_speed, oi, if (fd.orbit_count > 0) fd.orbit_count else 3);
        k.drawProp(fb, opk, k.propMat(k.at(gm.add(k.Vec2.fromAngle(ang).mul(r * 0.65)), fd.orbit_up + 0.12 * @sin(v.time * 2.5 + @as(f32, @floatFromInt(oi)))), ang + k.std.math.pi * 0.5, 0, fd.prop_scale), prop_c, prop_tinted, 0, false);
    };
    if (fd.center_shell) |cskind| if (!fd.center_after_charge or charge_f >= 0.999) if (k.zon.resolveTex(cx.s, fd.center_tex, 0.6, 0, fd.toon, fd.mask, fd.scroll, fd.mscale, fd.distort) orelse tx_opt) |ctx| {
        const cc = if (fd.center_orbit_r > 0.01) k.polar3(c_pos.add(.init(0, fd.center_up, 0)), v.time * fd.center_orbit_speed, fd.center_orbit_r, 0) else c_pos.add(.init(0, fd.center_up, 0));
        v.shellNow(b, .{ .kind = cskind, .c = cc, .r = fd.center_r, .h = fd.center_h, .dir = dir + v.time * fd.spin, .dur = 1, .col = col, .col2 = col2, .a = 0.94, .tex = ctx, .spin = fd.spin * 1.4, .ink = fd.ink, .dark_core = fd.center_dark_core, .rim = 1.4 }, 0.28);
        b.light(cc.add(.init(0, fd.center_h * 0.7, 0)), k.k3(col, 2.2), 4.5);
    };
    if (fd.center_fall_tex.len > 0 and fd.center_fall_from_y > 0.01 and charge_f < 0.999) if (k.plainTex(cx.s, fd.center_fall_tex, 0.4, 0, fd.toon)) |ftx| {
        const fp = c_pos.add(.init(0, fd.center_fall_from_y + (fd.center_fall_y - fd.center_fall_from_y) * charge_f, 0));
        const fall_c = cx.pal.pickK(fd.col, fd.center_fall_col, fd.center_fall_pal, fd.k, col);
        v.sprite(fp, ftx, fd.center_fall_size, fd.center_fall_size, 0.03, fall_c, 0.96, v.time * 2.4);
        v.part1(fp, fd.center_fall_size * 0.45, k.k3(fall_c, 1.5));
        b.light(fp, k.k3(fall_c, 1.8), 4.0);
    };
    if (fd.chain_radius_mul > 0) {
        const ctex_opt = if (fd.chain_trail_tex.len > 0) k.plainTex(cx.s, fd.chain_trail_tex, 0.4, 0, fd.toon) else null;
        for (&g.fields.list) |*other| {
            if (@intFromPtr(other) <= @intFromPtr(f) or other.kind != f.kind or other.left <= 0 or !other.owner.eql(f.owner) or other.p.dist(f.p) > f.radius * fd.chain_radius_mul) continue;
            const seg2 = other.p.mul(k.toM).sub(gm);
            if (seg2.len() > 0.1) {
                const mp2 = gm.lerp(other.p.mul(k.toM), 0.5);
                if (ctex_opt) |ctx2| k.decalTex(b, mp2, seg2.len() * 0.5, 0.22, prop_c, 0.78, .strip, seg2.angle(), 0.2, 0.06, 0, 0.3, 0.1, ctx2) else b.decalX(mp2, seg2.len() * 0.5, 0.14, k.style.ink, 0.65, .strip, seg2.angle(), 0, 0.055, 0, 0, 0);
            }
        }
        if (f.chain_t > 0 and f.chain_delay > 0.01) {
            const fp = f.chain_from.lerp(f.p, k.std.math.clamp(1.0 - f.chain_t / f.chain_delay, 0, 1)).mul(k.toM);
            v.part1(k.at(fp, 0.24), 0.34, k.k3(ring_c, 2.2));
            b.light(k.at(fp, 0.4), k.k3(ring_c, 2.0), 3.8);
        }
    }
    if (k.plainTex(cx.s, fd.ground_tex, 0, 0, fd.toon)) |gtx| k.decalTex(b, gm, r, if (f.shape == .segment) seg_hw else r, ground_c, fd.ground_a * trap_a_mul, .disc, if (f.shape == .segment) seg_ang else dir + v.time * fd.spin * 0.25, 0.25, 0.07, fd.ground_add, 0.45, 0.1, gtx);
    if (fd.emit_tex.len > 0) if (k.plainTex(cx.s, fd.emit_tex, 0.3, 0.5, fd.toon)) |etx| {
        if (fd.orbit_emit) {
            const cnt: usize = if (fd.orbit_count > 0) fd.orbit_count else 6;
            for (0..cnt) |oi| {
                const ang = k.ringAngle(v.time * fd.orbit_speed, oi, cnt);
                const ep = gm.add(k.Vec2.fromAngle(ang).mul(r * (0.42 + 0.48 * @abs(@sin(@as(f32, @floatFromInt(oi)) * 1.7 + v.time * 0.8)))));
                const yy = 0.55 + 0.55 * @abs(@sin(v.time * 2.3 + @as(f32, @floatFromInt(oi))));
                const tang = ang + k.std.math.pi * 0.5;
                if (fd.orbit_flat) v.shellNow(b, .{ .kind = .flat_quad, .c = k.at(ep, yy), .r = fd.emit_size, .h = fd.emit_size, .dir = tang, .dur = 1, .col = emit_c, .col2 = col2, .a = 0.90, .tex = etx, .ink = fd.ink, .rim = 1.0 }, 0.35) else v.emit(.{ .kind = .glow, .n = 1, .p = k.at(ep, yy), .dir = k.dir3(tang), .speed = .{ fd.orbit_speed * 0.6, fd.orbit_speed * 0.9 }, .life = .{ 0.028, 0.034 }, .s0 = fd.emit_size, .s1 = fd.emit_size * 0.85, .col = emit_c, .col2 = col2, .alpha = 0.88, .add = fd.emit_add, .rot = tang, .tex = etx });
            }
        } else v.emit(.{ .kind = .glow, .n = v.rate(14, 1.0 / 60.0), .p = k.at(if (f.shape == .segment) p.lerp(p2m, v.rnd()) else gm, 0.25), .jitter = if (f.shape == .segment) @min(seg_hw * 0.85, 0.75) else r * 0.75, .flat = true, .up = 1.6, .speed = .{ 0.3, 1.0 }, .life = .{ 0.4, 0.75 }, .s0 = fd.emit_size, .s1 = fd.emit_size * 0.36, .col = emit_c, .col2 = col2, .alpha = 0.75, .add = fd.emit_add, .tex = etx });
    };
    if (fd.enemy_mark_tex.len > 0) if (k.plainTex(cx.s, fd.enemy_mark_tex, 0.3, 0, fd.toon)) |mtx| {
        var uq = g.w.query(&.{ .unit, .pos });
        while (uq.next()) |ur| {
            const uu = ur.get(.unit);
            if (!uu.alive or uu.kind.structure() or uu.team == f.team) continue;
            if (ur.get(.pos).p.dist(f.p) > f.radius + uu.radius) continue;
            const um = ur.get(.pos).p.mul(k.toM);
            b.ring(um, fd.enemy_mark_r, 0.08, col, 0.85);
            const mc: usize = @max(fd.enemy_mark_count, 1);
            for (0..mc) |mi| {
                const ang = k.ringAngle(v.time * 3.0, mi, mc);
                k.decalTex(b, um.add(k.Vec2.fromAngle(ang).mul(fd.enemy_mark_r)), 0.42, 0.42, col, 0.88, .disc, ang + k.std.math.pi * 0.5, 0.25, 0.09, 1, 0, 0.1, mtx);
            }
        }
    };
    return true;
}

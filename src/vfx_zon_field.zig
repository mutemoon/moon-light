//! `.zon` persistent fields: ground rings, walls, props, portals, orbiting items.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const anim = @import("anim.zig");
const rig = @import("rig.zig");
const style = @import("style.zig");
const state = @import("view_state.zig");
const vfx = @import("vfx.zig");
const vfx_mesh = @import("vfx_mesh.zig");
const zon = @import("vfx_zon.zig");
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
const zon_wall = @import("vfx_zon_wall.zig");
const zon_proj = @import("vfx_zon_proj.zig");
const ensureMgr = kit.ensureMgr;
const drawSegmentRibbon = kit.drawSegmentRibbon;
const slotPoint = kit.slotPoint;
const drawPropOpt = kit.drawPropOpt;
const renderTether = zon_proj.renderTether;

fn fieldRiseFrac(elapsed: f32, left: f32, rise_dur: f32, sink_dur: f32) f32 {
    const up_k: f32 = if (rise_dur > 0.01) std.math.clamp(elapsed / rise_dur, 0, 1) else 1.0;
    const dn_k: f32 = if (sink_dur > 0.01 and left < sink_dur) std.math.clamp(left / sink_dur, 0, 1) else 1.0;
    return up_k * dn_k;
}

/// Skill `slot`'s `part` (`.tether` or `.field`); a slot past the four skills takes the first skill that has one.
fn skillPart(s: *const zon.Slot, slot: usize, comptime part: []const u8) @FieldType(zon.SkillVfx, part) {
    if (slot < 4) return @field(s.def.skills[slot], part);
    for (&s.def.skills) |*sk| if (@field(sk, part) != null) return @field(sk, part);
    return null;
}

pub fn field(v: *Vfx, b: Builder, g: *Game, f: *const game.field.Field) bool {
    if (f.no_vfx) return true;
    const sh = g.w.get(f.owner, .hero) orelse return false;
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(sh.kind) orelse return false;
    const pal = kit.Pal.of(s, sh.kind, state.color(@intCast(f.team & 1)));

    if (f.kind == .tether) {
        if (skillPart(s, f.slot, "tether")) |tv| return renderTether(s, v, b, g, f, tv, pal);
    }

    const fd = skillPart(s, f.slot, "field") orelse return false;
    const tx_opt = zon.resolveTex(s, fd.tex, 0.8, 0, fd.toon, fd.mask, fd.scroll, fd.mscale, fd.distort);
    const col = k3(pal.pick(fd.col, fd.pal), fd.k);
    const col2 = pal.pick(fd.col2, fd.pal2);
    var ring_c = if (fd.ring_col != null or fd.ring_pal != null) k3(pal.pick(fd.ring_col orelse fd.col, fd.ring_pal), fd.k) else col;
    var ground_c = if (fd.ground_col != null or fd.ground_pal != null) k3(pal.pick(fd.ground_col orelse fd.col, fd.ground_pal), fd.k) else col;
    const emit_c = if (fd.emit_col != null or fd.emit_pal != null) k3(pal.pick(fd.emit_col orelse fd.col, fd.emit_pal), fd.k) else col;
    const prop_c = pal.pickOr(fd.col, fd.prop_tint_col, fd.prop_tint_pal, col);
    const p = f.p.mul(toM);
    const elapsed = @max(0.0, f.dur - f.left);
    const charge_f: f32 = if (f.charge_dur > 0.01) std.math.clamp(elapsed / f.charge_dur, 0, 1) else 1.0;
    if (f.charge_dur > 0.01) {
        ground_c = vfx.m3(ground_c, col2, charge_f);
        if (fd.ring_col2 != null or fd.ring_pal2 != null) {
            const ring_c2 = k3(pal.pick(fd.ring_col2 orelse fd.col, fd.ring_pal2), fd.k);
            ring_c = vfx.m3(ring_c, ring_c2, charge_f);
        }
    }
    const stealth_fade: f32 = if (f.kind == .trap and f.fuse_t <= 0 and f.arm_t <= 0 and fd.trap_stealth_fade > 0.001) fd.trap_stealth_fade else 0;
    var fb = b;
    fb.fade = @max(b.fade, stealth_fade);
    const trap_a_mul: f32 = 1.0 - stealth_fade;
    if (f.shape == .wall_contour) {
        return zon_wall.renderWallContourMist(s, v, b, f, fd, elapsed, p, col, col2, ring_c, ground_c, emit_c, tx_opt);
    }
    if (f.kind == .tether) {
        const tx = tx_opt orelse return false;
        const op = if (g.w.get(f.owner, .pos)) |po| po.p.mul(toM) else p;
        const tp = if (!f.target.isNone()) (if (g.w.get(f.target, .pos)) |pt| pt.p.mul(toM) else f.p2.mul(toM)) else f.p2.mul(toM);
        if (op.dist(tp) > 0.1) {
            const r_chain = std.math.clamp(fd.h * 0.16, 0.14, 0.45);
            drawSegmentRibbon(b, at(op, 1.05), at(tp, 1.05), r_chain, col, 0.90, tx, v.time * 4.5, 0.25, 0.35, 0);
            drawSegmentRibbon(b, at(op, 1.05), at(tp, 1.05), r_chain * 0.42, k3(style.moon, 1.4), 0.95, tx, v.time * 4.5, 0.25, 0.20, 0);
            b.ring(op, 0.55, 0.08, col, 0.85);
            b.ring(tp, 0.65, 0.09, col, 0.90);
            b.light(at(op.lerp(tp, 0.5), 1.05), k3(col, 1.8), 4.5);
        }
        return true;
    }

    if (fd.tether_to_owner) {
        if (tx_opt) |tx| if (g.w.get(f.owner, .pos)) |po| {
            const op = po.p.mul(toM);
            if (op.dist(p) > 0.15) {
                const src3 = slotPoint(v, .chest, op, po.face, f.owner, 0, 0, 0);
                drawSegmentRibbon(b, src3, at(p, 0.45), 0.14, col, 0.85, tx, v.time * 3.0, 0.25, 0.3, 0);
            }
        };
    }

    var dir: f32 = f.dir;
    var seg_ang: f32 = 0;
    const r_min: f32 = if (fd.respect_radius or fd.prop_kind != null or fd.center_prop != null or fd.spire_count > 0) 0.3 else 1.2;
    var r: f32 = @max(f.radius * toM, r_min);
    var c_pos = at(p, 0);
    if (f.shape == .segment) {
        const seg = f.p2.mul(toM).sub(p);
        const mid = p.lerp(f.p2.mul(toM), 0.5);
        c_pos = at(mid, 0);
        r = @max(seg.len() * 0.5, 0.6);
        seg_ang = seg.angle();
        dir = seg_ang + std.math.pi * 0.5;
    }
    const gm: math.Vec2 = .{ .x = c_pos.x, .y = -c_pos.z };
    const seg_hw = @max(f.half_width * toM, 0.45);
    if (f.shape == .segment) {
        if (fd.ink_ground) b.decalX(gm, r * 1.03, seg_hw * 1.1, style.ink, 0.55 * trap_a_mul, .strip, seg_ang, 0, 0.05, 0, 0, 0);
        if (!fd.suppress_segment_ground and fd.ground_a > 0.01) b.decalX(gm, r, seg_hw, ground_c, fd.ground_a * 0.58 * trap_a_mul, .strip, seg_ang, 0, 0.06, 1, 0, 0);
        if (fd.perimeter_rect) {
            const p2m = f.p2.mul(toM);
            const segv = p2m.sub(p);
            const slen = @max(segv.len(), 0.2);
            const fw = segv.mul(1.0 / slen);
            const rp = Vec2.init(-fw.y, fw.x);
            b.decalX(gm.add(rp.mul(seg_hw)), r, fd.ring_w, ring_c, fd.ring_a * trap_a_mul, .strip, seg_ang, 0, 0.075, 1, 0, 0);
            b.decalX(gm.sub(rp.mul(seg_hw)), r, fd.ring_w, ring_c, fd.ring_a * trap_a_mul, .strip, seg_ang, 0, 0.075, 1, 0, 0);
            b.decalX(p, seg_hw, fd.ring_w, ring_c, fd.ring_a * trap_a_mul, .strip, seg_ang + std.math.pi * 0.5, 0, 0.075, 1, 0, 0);
            b.decalX(p2m, seg_hw, fd.ring_w, ring_c, fd.ring_a * trap_a_mul, .strip, seg_ang + std.math.pi * 0.5, 0, 0.075, 1, 0, 0);
        }
        if (fd.segment_rails) {
            const rail_tx_opt = if (fd.rail_tex.len > 0) (zon.resolveTex(s, fd.rail_tex, 0.8, 0, fd.toon, "", fd.scroll, fd.mscale, false) orelse tx_opt) else tx_opt;
            const post_tx_opt = if (fd.post_tex.len > 0) (kit.plainTex(s, fd.post_tex, 0.4, 0, fd.toon) orelse tx_opt) else tx_opt;
            const p2m = f.p2.mul(toM);
            if (rail_tx_opt) |rtx| {
                drawSegmentRibbon(b, at(p, 0.24), at(p2m, 0.24), fd.rail_r * 0.9, ring_c, fd.rail_a * 0.98, rtx, v.time * 3.0, 0.25, 0.25, 0);
                drawSegmentRibbon(b, at(p, fd.h * 0.92), at(p2m, fd.h * 0.92), fd.rail_r, ring_c, fd.rail_a, rtx, -v.time * 3.0, 0.25, 0.25, 0);
            }
            if (post_tx_opt) |ptx| {
                for ([_]Vec2{ p, p2m }) |ep| {
                    const post_sh: vfx.Shell = .{
                        .kind = .pillar,
                        .c = at(ep, 0),
                        .r = fd.post_r,
                        .h = fd.h * 1.08,
                        .dir = dir,
                        .dur = 1,
                        .col = ring_c,
                        .col2 = col2,
                        .a = fd.post_a,
                        .tex = ptx,
                        .spin = if (fd.post_tex.len > 0) 0 else fd.spin * 1.5,
                        .ink = fd.post_ink orelse fd.ink,
                        .rim = 1.3,
                    };
                    vfx_mesh.draw(b, &post_sh, 0.35, v.time);
                }
            }
        }
        if (fd.portal_endpoints or fd.entry_ground_tex.len > 0 or fd.tunnel_beam or fd.endpoint_ground_tex.len > 0 or fd.endpoint_prop != null or fd.ground_crack_tex.len > 0) {
            const p2m = f.p2.mul(toM);
            if (fd.ground_crack_tex.len > 0) if (kit.plainTex(s, fd.ground_crack_tex, 0.2, 0, fd.toon)) |gctx| {
                const gc_hw = @max(fd.ground_crack_w * 0.5, 0.35);
                b.decalT(gm, r, gc_hw, ground_c, fd.ground_a * trap_a_mul, .strip, seg_ang, 0, 0.06, fd.ground_add, 0, 0, @as(u16, gctx.layer) + 1, gctx.pack2());
            };
            if (fd.entry_ground_tex.len > 0) if (kit.plainTex(s, fd.entry_ground_tex, 0, 0, fd.toon)) |egtx| {
                const ega = fd.entry_ground_a orelse fd.ground_a;
                b.decalT(p, fd.entry_ground_r, fd.entry_ground_r, ground_c, ega, .disc, v.time * fd.spin * 0.35, 0.25, 0.08, fd.ground_add, 0.45, 0.1, @as(u16, egtx.layer) + 1, egtx.pack2());
            };
            if (fd.endpoint_ground_tex.len > 0) if (kit.plainTex(s, fd.endpoint_ground_tex, 0, 0, fd.toon)) |egtx2| {
                const ega2 = fd.entry_ground_a orelse fd.ground_a;
                b.decalT(p2m, fd.endpoint_ground_r, fd.endpoint_ground_r, ground_c, ega2 * trap_a_mul, .disc, v.time * fd.spin * 0.35, 0.25, 0.08, fd.ground_add, 0.45, 0.1, @as(u16, egtx2.layer) + 1, egtx2.pack2());
            };
            if (fd.endpoint_prop) |epk| {
                const ep_rf = fieldRiseFrac(elapsed, f.left, fd.rise_dur, fd.sink_dur);
                if (ep_rf > 0.02) {
                    const ep_tinted = fd.prop_tint_col != null or fd.prop_tint_pal != null;
                    const ep_c = if (ep_tinted) pal.pick(fd.prop_tint_col orelse fd.col, fd.prop_tint_pal) else col;
                    var efb = b;
                    efb.fade = @max(b.fade, 1.0 - ep_rf);
                    const esc = fd.endpoint_prop_scale;
                    const ecl: usize = @max(fd.endpoint_prop_cluster, 1);
                    for (0..ecl) |ci| {
                        const ring_r = if (ci == 0) 0 else fd.endpoint_ground_r * 0.55;
                        const ang = @as(f32, @floatFromInt(ci)) * 2.39996 + seg_ang;
                        const cp2 = p2m.add(Vec2.fromAngle(ang).mul(ring_r));
                        drawPropOpt(efb, epk, Mat4.trs(at(cp2, (ep_rf - 1.0) * esc * 1.1), seg_ang + @as(f32, @floatFromInt(ci)) * 0.65, 0, .init(esc, esc * ep_rf, esc)), ep_c, ep_tinted);
                    }
                }
            }
            if (fd.tunnel_beam) if (tx_opt) |tx| {
                drawSegmentRibbon(b, at(p, 1.15), at(p2m, 1.15), fd.tunnel_r, col, 0.85, tx, v.time * 3.0, 0.25, 0.35, 0);
                drawSegmentRibbon(b, at(p, 1.15), at(p2m, 1.15), fd.tunnel_r * 0.42, k3(style.moon, 1.35), 0.92, tx, v.time * 3.5, 0.25, 0.2, 0);
            };
            if (fd.portal_endpoints) {
                const pr_tx = if (fd.portal_ring_tex.len > 0) (kit.plainTex(s, fd.portal_ring_tex, 0.4, 0, fd.toon) orelse tx_opt) else tx_opt;
                if (pr_tx) |tx| {
                    for ([_]Vec2{ p, p2m }) |ep| {
                        const pt_sh: vfx.Shell = .{
                            .kind = .ring_band,
                            .c = at(ep, 1.15),
                            .r = 1.05,
                            .h = 0.42,
                            .dir = seg_ang + std.math.pi * 0.5,
                            .tilt = std.math.pi * 0.5,
                            .dur = 1,
                            .col = ring_c,
                            .col2 = col2,
                            .a = 0.92,
                            .tex = tx,
                            .spin = fd.spin * 1.4,
                            .ink = fd.ink,
                            .rim = 1.4,
                        };
                        vfx_mesh.draw(b, &pt_sh, 0.35, v.time);
                    }
                }
            }
        }
    } else {
        if (fd.ink_ground) b.decalX(gm, r * 1.04, r * 1.04, style.ink, 0.55 * trap_a_mul, .ring, 0, 0.85, 0.05, 0, 0, 0);
        if (fd.perimeter_ring) b.ring(gm, r, fd.ring_w, ring_c, fd.ring_a * trap_a_mul);
        if (fd.charge_dial and charge_f < 0.999) {
            b.decalX(gm, r * 0.96, r * 0.96, col2, 0.82 * trap_a_mul, .dial, 0, charge_f, 0.08, 1, charge_f, 0);
        }
        if (fd.radial_sweep) {
            const u_sw = if (f.dur > 0.01) std.math.clamp(elapsed / f.dur, 0, 1) else 0;
            const sr = if (fd.sweep_r > 0.01) fd.sweep_r else r;
            const scol = if (fd.sweep_col != null or fd.sweep_pal != null) k3(pal.pick(fd.sweep_col orelse fd.col, fd.sweep_pal), fd.k) else col;
            b.decalX(gm, sr, sr, scol, 0.88 * trap_a_mul, .pie, 0, u_sw, 0.075, 1, 0, if (fd.sweep_hand) 1.0 else 0.0);
        }
    }

    if (fd.spire_count > 0) if (tx_opt) |tx| {
        const cnt: usize = fd.spire_count;
        const rf = fieldRiseFrac(elapsed, f.left, fd.rise_dur, fd.sink_dur);
        const ax_ang = if (f.shape == .segment) seg_ang else dir;
        const ax = Vec2.fromAngle(ax_ang);
        const perp_ax = Vec2.init(-ax.y, ax.x);
        for (0..cnt) |si| {
            const frac: f32 = if (cnt > 1) (@as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(cnt - 1)) - 0.5) * 2.0 else 0.0;
            const stagger = (@as(f32, @floatFromInt(si % 2)) - 0.5) * @min(seg_hw * 0.45, 0.26);
            const sp_p = gm.add(ax.mul(frac * r * 0.90)).add(perp_ax.mul(stagger));
            const env = 0.54 + 0.56 * (1.0 - frac * frac);
            const h_var = env * (0.82 + 0.36 * @abs(@sin(@as(f32, @floatFromInt(si)) * 2.13 + 0.4)));
            const sp_h = fd.h * h_var * rf;
            if (sp_h <= 0.05) continue;
            const r_base = @max(fd.post_r, r / @as(f32, @floatFromInt(cnt)) * 1.45) * (0.82 + 0.38 * @abs(@cos(@as(f32, @floatFromInt(si)) * 1.67)));
            const sp_sh: vfx.Shell = .{
                .kind = .spire,
                .c = at(sp_p, 0),
                .r = r_base,
                .h = sp_h,
                .dir = ax_ang + (@as(f32, @floatFromInt(si % 2)) - 0.5) * 0.9,
                .tilt = 0.26 * frac + (@as(f32, @floatFromInt(si % 3)) - 1.0) * 0.10,
                .dur = 1,
                .col = col,
                .col2 = col2,
                .a = 0.92,
                .tex = tx,
                .ink = fd.ink,
                .rim = 1.45,
            };
            vfx_mesh.draw(b, &sp_sh, 0.35, v.time);
        }
    };

    if (fd.prop_kind) |pk| {
        const sc = fd.prop_scale;
        const prop_tinted = fd.prop_tint_col != null or fd.prop_tint_pal != null;
        if (f.shape == .segment) {
            const p2m = f.p2.mul(toM);
            const segv = p2m.sub(p);
            const slen = @max(segv.len(), 0.2);
            const step_m = @max(sc * 1.05, 0.9);
            const cnt: usize = @max(1, @as(usize, @intFromFloat(@ceil(slen / step_m))));
            for (0..cnt + 1) |pi| {
                const frac = @as(f32, @floatFromInt(pi)) / @as(f32, @floatFromInt(cnt));
                const rp_el = elapsed - frac * fd.rise_dur * 0.75;
                const rf = fieldRiseFrac(@max(0.0, rp_el), f.left, @max(fd.rise_dur * 0.35, 0.01), fd.sink_dur);
                if (rf <= 0.04) continue;
                const pos_i = p.lerp(p2m, frac);
                const sv = sc * (0.88 + 0.24 * @abs(@sin(@as(f32, @floatFromInt(pi)) * 1.7)));
                drawPropOpt(fb, pk, Mat4.trs(at(pos_i, (rf - 1.0) * sv * 1.4), seg_ang + @sin(@as(f32, @floatFromInt(pi)) * 2.3) * 0.35, 0, .init(sv, sv * (0.9 + 0.35 * rf), sv)), prop_c, prop_tinted);
            }
        } else {
            const rf = fieldRiseFrac(elapsed, f.left, fd.rise_dur, fd.sink_dur);
            if (rf > 0.04) {
                if (fd.prop_cluster > 1) {
                    const cl: usize = fd.prop_cluster;
                    for (0..cl) |ci| {
                        const ring_r = if (ci == 0) 0 else r * 0.56 * (0.65 + 0.35 * @abs(@sin(@as(f32, @floatFromInt(ci)) * 1.9)));
                        const ang = @as(f32, @floatFromInt(ci)) * 2.39996 + dir;
                        const cp2 = gm.add(Vec2.fromAngle(ang).mul(ring_r));
                        const sv = sc * (0.82 + 0.34 * @abs(@cos(@as(f32, @floatFromInt(ci)) * 1.3)));
                        drawPropOpt(fb, pk, Mat4.trs(at(cp2, (rf - 1.0) * sv * 1.2), ang * 1.7, 0, .init(sv, sv * rf, sv)), prop_c, prop_tinted);
                    }
                } else {
                    drawPropOpt(fb, pk, Mat4.trs(at(gm, (rf - 1.0) * sc * 1.6), dir, 0, .init(sc, sc * 1.25 * rf, sc)), prop_c, prop_tinted);
                }
            }
        }
    }

    if (fd.grid_prop) |gp| if (f.grid_rows > 0 and f.grid_cols > 0) {
        const rows: usize = f.grid_rows;
        const cols: usize = f.grid_cols;
        const prop_tinted = fd.prop_tint_col != null or fd.prop_tint_pal != null;
        const fw = Vec2.fromAngle(f.dir);
        const rt2 = Vec2.init(-fw.y, fw.x);
        const len_m = r * 2.0;
        const wid_m = seg_hw * 2.0;
        for (0..rows) |ri| {
            const rf_row = if (f.grid_wave_dur > 0.01) std.math.clamp((elapsed - @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(rows)) * f.grid_wave_dur) / 0.14, 0, 1) else 1.0;
            if (rf_row <= 0.04) continue;
            const along = (@as(f32, @floatFromInt(ri)) + 0.5) / @as(f32, @floatFromInt(rows)) * len_m;
            for (0..cols) |ci| {
                const bit_i = ri * cols + ci;
                if (bit_i < 32 and (f.grid_mask & (@as(u32, 1) << @intCast(bit_i))) != 0) continue;
                const off = (@as(f32, @floatFromInt(ci)) + 0.5 + (if (ri % 2 == 1) @as(f32, 0.2) else -0.2)) / @as(f32, @floatFromInt(cols)) - 0.5;
                const mp = p.add(fw.mul(along)).add(rt2.mul(off * wid_m));
                const gsc = fd.grid_prop_scale * rf_row;
                drawPropOpt(fb, gp, Mat4.trs(at(mp, (rf_row - 1.0) * 0.4), f.dir + @as(f32, @floatFromInt(bit_i)) * 0.9, 0, .init(gsc, gsc, gsc)), prop_c, prop_tinted);
            }
        }
    };

    if (fd.shell_kind) |skind| {
        if (fd.wall_a > 0.001) {
            if (tx_opt) |tx| {
                const temp_sh: vfx.Shell = .{
                    .kind = skind,
                    .c = c_pos,
                    .r = r,
                    .h = fd.h,
                    .dir = dir,
                    .dur = 1,
                    .col = col,
                    .col2 = col2,
                    .a = fd.wall_a * trap_a_mul,
                    .tex = tx,
                    .spin = fd.spin,
                    .wrap = if (skind == .curtain or skind == .wall) 1 else 2,
                    .ink = fd.ink,
                    .rim = 1.25,
                };
                vfx_mesh.draw(b, &temp_sh, 0.35, v.time);
            }
        }
    }
    if (fd.center_prop) |cp| {
        const fuse_pulse: f32 = if (f.fuse_t > 0 and f.fuse_dur > 0.01) 1.0 + 0.25 * (1.0 - f.fuse_t / f.fuse_dur) else 1.0;
        const cs = fd.center_prop_scale * fuse_pulse;
        const bob_y = if (fd.center_prop_bob > 0.001) @sin(v.time * 4.2) * fd.center_prop_bob else 0;
        const frac = if (f.dur > 0.01) std.math.clamp(elapsed / f.dur, 0, 1) else 0;
        const roll = if (fd.center_prop_tilt_end != 0) fd.center_prop_tilt + (fd.center_prop_tilt_end - fd.center_prop_tilt) * (frac * frac) else fd.center_prop_tilt;
        const yaw = dir + v.time * fd.center_prop_spin;
        const pm = Mat4.trs(at(gm, fd.center_up + bob_y), yaw, roll, .init(cs, cs, cs));
        if (f.fuse_t > 0 and fd.trap_trigger_glow > 0.01) {
            fb.propGlow(cp.toAsset(), pm, prop_c, fd.trap_trigger_glow);
        } else {
            drawPropOpt(fb, cp, pm, prop_c, fd.prop_tint_col != null or fd.prop_tint_pal != null);
        }
        if (fd.hp_tick_ring and f.hp_ticks > 0) {
            for (0..f.hp_ticks) |hi| {
                const ang = @as(f32, @floatFromInt(hi)) * (std.math.tau / 3.0) + 0.5;
                const hp = gm.add(Vec2.fromAngle(ang).mul(0.68));
                v.part1(at(hp, 0.14), 0.16, k3(ring_c, 1.8));
            }
        }
    }
    if (fd.hero_decoy) {
        var db = fb;
        db.fade = @max(fb.fade, fd.decoy_fade);
        const dm = Mat4.translate(gm.x, state.gy(gm), -gm.y).mul(Mat4.rotY(f.dir)).mul(Mat4.scale(anim.hero_scale, anim.hero_scale, anim.hero_scale));
        const ap: anim.Pose = .{ .time = v.time, .phase = 0 };
        anim.heroPosedTint(db, sh.kind, col, dm, anim.idlePose(sh.kind, ap), ap, 1, fd.decoy_tint);
    }
    if (fd.orbit_prop) |opk| {
        const ocnt: usize = if (fd.orbit_count > 0) fd.orbit_count else 3;
        const prop_tinted = fd.prop_tint_col != null or fd.prop_tint_pal != null;
        for (0..ocnt) |oi| {
            const ang = v.time * fd.orbit_speed + @as(f32, @floatFromInt(oi)) / @as(f32, @floatFromInt(ocnt)) * std.math.tau;
            const ep = gm.add(Vec2.fromAngle(ang).mul(r * 0.65));
            const osc = fd.prop_scale;
            const yy = fd.orbit_up + 0.12 * @sin(v.time * 2.5 + @as(f32, @floatFromInt(oi)));
            drawPropOpt(fb, opk, Mat4.trs(at(ep, yy), ang + std.math.pi * 0.5, 0, .init(osc, osc, osc)), prop_c, prop_tinted);
        }
    }
    if (fd.center_shell) |cskind| if (!fd.center_after_charge or charge_f >= 0.999) {
        const ctx_opt = zon.resolveTex(s, fd.center_tex, 0.6, 0, fd.toon, fd.mask, fd.scroll, fd.mscale, fd.distort) orelse tx_opt;
        if (ctx_opt) |ctx| {
            var cc = c_pos.add(.init(0, fd.center_up, 0));
            if (fd.center_orbit_r > 0.01) {
                const oa = v.time * fd.center_orbit_speed;
                cc = cc.add(.init(@cos(oa) * fd.center_orbit_r, 0, -@sin(oa) * fd.center_orbit_r));
            }
            const c_sh: vfx.Shell = .{
                .kind = cskind,
                .c = cc,
                .r = fd.center_r,
                .h = fd.center_h,
                .dir = dir + v.time * fd.spin,
                .dur = 1,
                .col = col,
                .col2 = col2,
                .a = 0.94,
                .tex = ctx,
                .spin = fd.spin * 1.4,
                .ink = fd.ink,
                .dark_core = fd.center_dark_core,
                .rim = 1.4,
            };
            vfx_mesh.draw(b, &c_sh, 0.28, v.time);
            b.light(cc.add(.init(0, fd.center_h * 0.7, 0)), k3(col, 2.2), 4.5);
        }
    };
    if (fd.center_fall_tex.len > 0 and fd.center_fall_from_y > 0.01 and charge_f < 0.999) {
        if (kit.plainTex(s, fd.center_fall_tex, 0.4, 0, fd.toon)) |ftx| {
            const fy = fd.center_fall_from_y + (fd.center_fall_y - fd.center_fall_from_y) * charge_f;
            const fp = c_pos.add(.init(0, fy, 0));
            const fall_c = if (fd.center_fall_col != null or fd.center_fall_pal != null) k3(pal.pick(fd.center_fall_col orelse fd.col, fd.center_fall_pal), fd.k) else col;
            v.sprite(fp, ftx, fd.center_fall_size, fd.center_fall_size, 0.03, fall_c, 0.96, v.time * 2.4);
            v.part1(fp, fd.center_fall_size * 0.45, k3(fall_c, 1.5));
            b.light(fp, k3(fall_c, 1.8), 4.0);
        }
    }
    if (fd.chain_radius_mul > 0) {
        const cr = f.radius * fd.chain_radius_mul;
        const ctex_opt = if (fd.chain_trail_tex.len > 0) kit.plainTex(s, fd.chain_trail_tex, 0.4, 0, fd.toon) else null;
        for (&g.fields.list) |*other| {
            if (@intFromPtr(other) <= @intFromPtr(f)) continue;
            if (other.kind != f.kind or other.left <= 0 or !other.owner.eql(f.owner)) continue;
            if (other.p.dist(f.p) > cr) continue;
            const op2 = other.p.mul(toM);
            const seg2 = op2.sub(gm);
            if (seg2.len() > 0.1) {
                const mp2 = gm.lerp(op2, 0.5);
                if (ctex_opt) |ctx2| {
                    b.decalT(mp2, seg2.len() * 0.5, 0.22, prop_c, 0.78, .strip, seg2.angle(), 0.2, 0.06, 0, 0.3, 0.1, @as(u16, ctx2.layer) + 1, ctx2.pack2());
                } else {
                    b.decalX(mp2, seg2.len() * 0.5, 0.14, style.ink, 0.65, .strip, seg2.angle(), 0, 0.055, 0, 0, 0);
                }
            }
        }
        if (f.chain_t > 0 and f.chain_delay > 0.01) {
            const ft = std.math.clamp(1.0 - f.chain_t / f.chain_delay, 0, 1);
            const fp = f.chain_from.lerp(f.p, ft).mul(toM);
            v.part1(at(fp, 0.24), 0.34, k3(ring_c, 2.2));
            b.light(at(fp, 0.4), k3(ring_c, 2.0), 3.8);
        }
    }
    if (kit.plainTex(s, fd.ground_tex, 0, 0, fd.toon)) |gtx| {
        const g_ry = if (f.shape == .segment) seg_hw else r;
        const g_rot = if (f.shape == .segment) seg_ang else dir + v.time * fd.spin * 0.25;
        b.decalT(gm, r, g_ry, ground_c, fd.ground_a * trap_a_mul, .disc, g_rot, 0.25, 0.07, fd.ground_add, 0.45, 0.1, @as(u16, gtx.layer) + 1, gtx.pack2());
    }
    if (fd.emit_tex.len > 0) {
        if (kit.plainTex(s, fd.emit_tex, 0.3, 0.5, fd.toon)) |etx| {
            if (fd.orbit_emit) {
                const cnt: usize = if (fd.orbit_count > 0) fd.orbit_count else 6;
                for (0..cnt) |oi| {
                    const ang = v.time * fd.orbit_speed + @as(f32, @floatFromInt(oi)) / @as(f32, @floatFromInt(cnt)) * std.math.tau;
                    const rr = r * (0.42 + 0.48 * @abs(@sin(@as(f32, @floatFromInt(oi)) * 1.7 + v.time * 0.8)));
                    const ep = gm.add(Vec2.fromAngle(ang).mul(rr));
                    const yy = 0.55 + 0.55 * @abs(@sin(v.time * 2.3 + @as(f32, @floatFromInt(oi))));
                    const tang = ang + std.math.pi * 0.5;
                    if (fd.orbit_flat) {
                        const osh: vfx.Shell = .{
                            .kind = .flat_quad,
                            .c = at(ep, yy),
                            .r = fd.emit_size,
                            .h = fd.emit_size,
                            .dir = tang,
                            .dur = 1,
                            .col = emit_c,
                            .col2 = col2,
                            .a = 0.90,
                            .tex = etx,
                            .spin = 0,
                            .ink = fd.ink,
                            .rim = 1.0,
                        };
                        vfx_mesh.draw(b, &osh, 0.35, v.time);
                    } else {
                        v.emit(.{
                            .kind = .glow,
                            .n = 1,
                            .p = at(ep, yy),
                            .dir = dir3(tang),
                            .speed = .{ fd.orbit_speed * 0.6, fd.orbit_speed * 0.9 },
                            .life = .{ 0.028, 0.034 },
                            .s0 = fd.emit_size,
                            .s1 = fd.emit_size * 0.85,
                            .col = emit_c,
                            .col2 = col2,
                            .alpha = 0.88,
                            .add = fd.emit_add,
                            .rot = tang,
                            .spin = 0,
                            .tex = etx,
                        });
                    }
                }
            } else {
                const ep_pos = if (f.shape == .segment) p.lerp(f.p2.mul(toM), v.rnd()) else gm;
                const ep_jit = if (f.shape == .segment) @min(seg_hw * 0.85, 0.75) else r * 0.75;
                v.emit(.{
                    .kind = .glow,
                    .n = v.rate(14, 1.0 / 60.0),
                    .p = at(ep_pos, 0.25),
                    .jitter = ep_jit,
                    .flat = true,
                    .up = 1.6,
                    .speed = .{ 0.3, 1.0 },
                    .life = .{ 0.4, 0.75 },
                    .s0 = fd.emit_size,
                    .s1 = fd.emit_size * 0.36,
                    .col = emit_c,
                    .col2 = col2,
                    .alpha = 0.75,
                    .add = fd.emit_add,
                    .tex = etx,
                });
            }
        }
    }
    if (fd.enemy_mark_tex.len > 0) {
        if (kit.plainTex(s, fd.enemy_mark_tex, 0.3, 0, fd.toon)) |mtx| {
            var uq = g.w.query(&.{ .unit, .pos });
            while (uq.next()) |ur| {
                const uu = ur.get(.unit);
                if (!uu.alive or uu.kind.structure() or uu.team == f.team) continue;
                const up2 = ur.get(.pos).p;
                if (up2.dist(f.p) > f.radius + uu.radius) continue;
                const um = up2.mul(toM);
                b.ring(um, fd.enemy_mark_r, 0.08, col, 0.85);
                const mc: usize = @max(fd.enemy_mark_count, 1);
                for (0..mc) |mi| {
                    const ang = v.time * 3.0 + @as(f32, @floatFromInt(mi)) / @as(f32, @floatFromInt(mc)) * std.math.tau;
                    const mp = um.add(Vec2.fromAngle(ang).mul(fd.enemy_mark_r));
                    b.decalT(mp, 0.42, 0.42, col, 0.88, .disc, ang + std.math.pi * 0.5, 0.25, 0.09, 1, 0, 0.1, @as(u16, mtx.layer) + 1, mtx.pack2());
                }
            }
        }
    }
    return true;
}

//! `.zon` per-frame hero effects: live rules on the hero, marked enemies, buffed allies, signatures.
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
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Game = game.Game;
const Vfx = vfx.Vfx;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const toM: f32 = 1.0 / map.unit_per_m;

const kit = @import("vfx_zon_kit.zig");
const zon_unit = @import("vfx_zon_unit.zig");
const DashWake = kit.DashWake;
const ensureMgr = kit.ensureMgr;
const spawnAfterimage = kit.spawnAfterimage;
const drawSegmentRibbon = kit.drawSegmentRibbon;
const drawDashArcRibbon = kit.drawDashArcRibbon;
const slotPoint = kit.slotPoint;
const liveRuleActive = kit.liveRuleActive;
const wallGrad = kit.wallGrad;
const dashArcLift = kit.dashArcLift;
const drawPropOpt = kit.drawPropOpt;
const drawMarkedEnemyExtras = zon_unit.drawMarkedEnemyExtras;

fn liveXerathQ(s: *const zon.Slot, v: *Vfx, b: Builder, h: *const game.comp.Hero, p: Vec2, face: f32, dt: f32) void {
    const q_state = h.kit.dyn.u[0];
    if (q_state == 0) return;
    const orb_tx = zon.resolveTex(s, "stun_orb", 0.6, 0, true, "plasma_mask", .{ 1.2, 0.4 }, 1.5, true);
    const ring_tx = kit.plainTex(s, "eye_reticle", 0, 0, true);
    const spark_tx = kit.plainTex(s, "arcane_sparks", 0.2, 0.3, true);

    if (q_state == 1) {
        const frac = std.math.clamp(h.spell.charges[0].timer / 1.5, 0.0, 1.0);
        const orb_c = at(p, 1.60 + 0.25 * frac).add(dir3(face).mul(0.22));
        if (orb_tx) |otx| {
            const outer_sh: vfx.Shell = .{
                .kind = .sphere,
                .c = orb_c,
                .r = 0.24 + 0.34 * frac,
                .h = 0,
                .dir = face,
                .dur = 1,
                .col = vfx.m3(style.ui.mp, style.vfx_pal.ice, frac),
                .col2 = style.moon,
                .a = 0.85,
                .tex = otx,
                .spin = 2.0 + 3.5 * frac,
                .ink = true,
                .rim = 1.4,
            };
            vfx_mesh.draw(b, &outer_sh, 0.22, v.time);
            const core_sh: vfx.Shell = .{
                .kind = .sphere,
                .c = orb_c,
                .r = 0.12 + 0.18 * frac,
                .h = 0,
                .dir = face,
                .dur = 1,
                .col = k3(style.moon, 1.5 + 0.8 * frac),
                .col2 = style.vfx_pal.ice,
                .a = 0.92,
                .tex = otx,
                .spin = -(3.0 + 4.0 * frac),
                .ink = false,
                .rim = 1.6,
            };
            vfx_mesh.draw(b, &core_sh, 0.12, v.time);
            const r_tx = ring_tx orelse otx;
            const ring1: vfx.Shell = .{
                .kind = .ring_band,
                .c = orb_c,
                .r = 0.36 + 0.40 * frac,
                .h = 0.14 + 0.12 * frac,
                .dir = face + v.time * 2.8,
                .tilt = 0.65,
                .dur = 1,
                .col = style.vfx_pal.ice,
                .col2 = style.moon,
                .a = 0.72 + 0.22 * frac,
                .tex = r_tx,
                .spin = 2.0,
                .ink = false,
                .rim = 1.2,
            };
            vfx_mesh.draw(b, &ring1, 0.20, v.time);
            const ring2: vfx.Shell = .{
                .kind = .ring_band,
                .c = orb_c,
                .r = 0.32 + 0.36 * frac,
                .h = 0.12 + 0.10 * frac,
                .dir = face - v.time * 3.4,
                .tilt = -0.75,
                .dur = 1,
                .col = style.moon,
                .col2 = style.ui.mp,
                .a = 0.60 + 0.25 * frac,
                .tex = otx,
                .spin = -2.4,
                .ink = false,
                .rim = 1.2,
            };
            vfx_mesh.draw(b, &ring2, 0.20, v.time);
        }
        if (spark_tx) |sptx| {
            const n_sp = v.rate(14.0 + 18.0 * frac, dt);
            if (n_sp > 0) {
                const ang = v.rnd() * std.math.tau;
                const rad = 0.65 + 0.55 * frac;
                const sp_p = orb_c.add(.init(@cos(ang) * rad, (v.rnd() - 0.5) * 0.5, -@sin(ang) * rad));
                const in_dir = orb_c.sub(sp_p).norm();
                v.emit(.{
                    .kind = .spark,
                    .n = n_sp,
                    .p = sp_p,
                    .dir = in_dir,
                    .speed = .{ 2.2, 4.2 },
                    .spread = 0.4,
                    .life = .{ 0.12, 0.22 },
                    .s0 = 0.14,
                    .s1 = 0.03,
                    .col = k3(style.moon, 1.3),
                    .col2 = style.vfx_pal.ice,
                    .alpha = 0.85,
                    .tex = sptx,
                    .ramp = &vfx.ramp.strike,
                });
            }
        }
        b.light(orb_c, k3(style.vfx_pal.ice, 1.4 + 1.4 * frac), 3.5 + 3.0 * frac);
    } else if (q_state == 2) {
        const prog = std.math.clamp(1.0 - h.kit.dyn.f[2] / 0.52, 0.0, 1.0);
        const dir_ang = h.kit.dyn.f[1];
        const orb_c = at(p, 1.85 - 0.77 * prog).add(dir3(dir_ang).mul(0.22 + 0.35 * prog));
        if (orb_tx) |otx| {
            const tight = 0.58 - 0.32 * prog * prog;
            const comp_sh: vfx.Shell = .{
                .kind = .sphere,
                .c = orb_c,
                .r = tight,
                .h = 0,
                .dir = dir_ang,
                .dur = 1,
                .col = k3(vfx.m3(style.vfx_pal.ice, style.moon, prog), 1.4 + 1.0 * prog),
                .col2 = style.moon,
                .a = 0.94,
                .tex = otx,
                .spin = 4.0 + 6.0 * prog,
                .ink = false,
                .rim = 1.6,
            };
            vfx_mesh.draw(b, &comp_sh, 0.16, v.time);
        }
        b.light(orb_c, k3(style.moon, 1.8 + 1.4 * prog), 5.0);
    }
}

fn renderLiveRuleOnUnit(
    s: *const zon.Slot,
    v: *Vfx,
    b: Builder,
    g: *Game,
    h: *const game.comp.Hero,
    unit_e: game.Entity,
    lr: *const zon.LiveRule,
    pal: kit.Pal,
    dt: f32,
    buff_time: f32,
    buff_dur: f32,
) void {
    const ps = g.w.get(unit_e, .pos) orelse return;
    const p = ps.p.mul(toM);
    const face = ps.face;
    const ref_face: f32 = if (lr.world_aligned) 0.0 else face;
    const col = k3(pal.pick(lr.col, lr.pal), lr.k);
    const col2 = pal.second(lr.col, lr.col2, lr.pal2, col);
    var eff_r = lr.r;
    if (lr.r_dyn_f_idx < h.kit.dyn.f.len and lr.r_max > lr.r) {
        const t_frac = std.math.clamp(h.kit.dyn.f[lr.r_dyn_f_idx] / @max(lr.r_dyn_f_max_t, 0.01), 0, 1);
        eff_r = lr.r + (lr.r_max - lr.r) * t_frac;
    }
    const eff_fwd = if (lr.fwd_from_r) lr.fwd + eff_r * 0.95 else lr.fwd;
    var center = slotPoint(v, lr.pt, p, ref_face, unit_e, eff_fwd, lr.up, lr.right);
    const needs_dash_lift = (lr.pt == .ground and lr.follow_dash_arc) or (lr.pt != .ground and v.anims.get(unit_e).out == null);
    if (needs_dash_lift) center.y += dashArcLift(g, unit_e);
    const g2: Vec2 = .{ .x = center.x, .y = -center.z };
    const tx_opt = zon.resolveTex(s, lr.tex, 0.5, 0, lr.toon, lr.mask, .{ 1.1, 0.3 }, 1.4, lr.distort);

    if (lr.body_glow > 0) {
        v.anims.get(unit_e).heat = @max(v.anims.get(unit_e).heat, lr.body_glow);
    }
    if (lr.ghost_pt_idx < h.kit.dyn.pt.len) {
        const gp_raw = h.kit.dyn.pt[lr.ghost_pt_idx];
        if (gp_raw.x != 0 or gp_raw.y != 0) {
            const gp = gp_raw.mul(toM);
            var gb = b;
            var gfade = lr.ghost_fade;
            if (lr.ghost_dur > 0.01 and lr.when_dyn_f_pos < h.kit.dyn.f.len) {
                const rem_u = std.math.clamp(h.kit.dyn.f[lr.when_dyn_f_pos] / lr.ghost_dur, 0, 1);
                gfade = std.math.clamp(1.0 - (1.0 - lr.ghost_fade) * rem_u, 0, 0.99);
            }
            gb.fade = gfade;
            const gm = Mat4.translate(gp.x, state.gy(gp), -gp.y).mul(Mat4.rotY(face)).mul(Mat4.scale(anim.hero_scale, anim.hero_scale, anim.hero_scale));
            const ap: anim.Pose = .{ .time = v.time, .phase = v.time * 2.0 };
            anim.heroPosedTint(gb, h.kind, col, gm, anim.idlePose(h.kind, ap), .{ .time = v.time, .phase = v.time * 2.0, .flash = if (lr.ghost_tint) 0.10 else 0 }, 1, lr.ghost_tint);
            if (lr.ghost_ribbon_tex.len > 0) {
                if (zon.resolveTex(s, lr.ghost_ribbon_tex, 0.5, 0, lr.toon, "", .{ 1.2, 0.2 }, 1.4, false)) |rtx| {
                    drawSegmentRibbon(b, at(gp, 0.85), at(p, 0.85), 0.16, col, 0.72, rtx, v.time * 2.8, 0.25, 0.2, 0);
                }
            }
        }
    }
    if (lr.afterimage_col != null or lr.afterimage_pal != null) {
        if (@mod(v.time, 0.09) < dt) {
            const acol = pal.pick(lr.afterimage_col orelse lr.col, lr.afterimage_pal);
            spawnAfterimage(v, g, unit_e, acol, 0.28);
        }
    }
    if (lr.fill_progress) {
        if (tx_opt) |tx| {
            const clk = buffClock(g, unit_e, lr, buff_time, buff_dur);
            const dmax = if (clk[1] > 0.01) clk[1] else 2.5;
            const fill_u = std.math.clamp(1.0 - clk[0] / dmax, 0, 1);
            b.s.particles_top.append(b.gpa, .{
                .pos_size = .{ center.x, center.y, center.z, eff_r },
                .color = .{ col[0], col[1], col[2], lr.a },
                .axis = .{ 0, 0, 0, lr.fixed_rot orelse 0 },
                .param = .{ 10.0 + fill_u, 0, fill_u, lr.add },
                .tex = tx.pack(),
                .tex2 = tx.pack2(),
            }) catch {};
        }
    }
    if (lr.count_from_dyn_u >= h.kit.dyn.u.len) {
        if (lr.shell_kind) |skind| {
            if (tx_opt) |tx| {
                const temp_sh: vfx.Shell = .{
                    .kind = skind,
                    .c = center,
                    .r = eff_r,
                    .h = lr.h,
                    .dir = if (lr.yaw_locked) ref_face + lr.rot_rel else ref_face + lr.rot_rel + v.time * lr.spin,
                    .half = lr.half,
                    .tilt = lr.tilt,
                    .ground_rest = lr.ground_rest,
                    .pitch_roll = if (lr.roll_speed != 0) v.time * lr.roll_speed else 0,
                    .dur = 1,
                    .col = col,
                    .col2 = col2,
                    .a = lr.a,
                    .tex = tx,
                    .spin = if (lr.yaw_locked) 0 else lr.spin,
                    .ink = lr.ink,
                    .rim = 1.25,
                };
                vfx_mesh.draw(b, &temp_sh, 0.30, v.time);
            }
        }
    }
    if (lr.decal_kind) |dk| {
        if (dk == .ring) {
            if (lr.add < 0.5) {
                b.decalX(g2, eff_r, eff_r, col, lr.a, .ring, 0, @min(lr.h, 0.25), 0.07, lr.add, 0.45, 0);
            } else {
                b.ring(g2, eff_r, @min(lr.h, 0.25), col, lr.a);
            }
        } else if (tx_opt) |tx| {
            b.decalT(g2, eff_r, eff_r, col, lr.a, dk, ref_face + lr.rot_rel + v.time * lr.spin, 0.25, 0.08, lr.add, 0.45, 0.1, @as(u16, tx.layer) + 1, tx.pack2());
        } else if (dk == .arc_band) {
            b.decalX(g2, eff_r, eff_r, col, lr.a, .arc_band, ref_face + lr.rot_rel, lr.half, 0.08, lr.add, 1.0, 0.78);
        } else {
            b.decalX(g2, eff_r, eff_r, col, lr.a, dk, ref_face + lr.rot_rel, 0.25, 0.08, lr.add, 0.45, 0);
        }
    }
    if (lr.count_from_dyn_u < h.kit.dyn.u.len) {
        if (tx_opt) |tx| {
            const cnt: usize = @min(h.kit.dyn.u[lr.count_from_dyn_u], 10);
            var aim_dir: f32 = ref_face + lr.rot_rel;
            if (lr.aim_target) {
                const tgt = kit.kitTarget(h);
                if (!tgt.isNone() and g.aliveUnit(tgt) != null) if (g.w.get(tgt, .pos)) |tp| {
                    aim_dir = tp.p.mul(toM).sub(g2).angle();
                };
            }
            for (0..cnt) |oi| {
                const ang = if (lr.arc_span) |span| blk: {
                    const frac: f32 = if (cnt <= 1) 0.0 else (@as(f32, @floatFromInt(oi)) / @as(f32, @floatFromInt(cnt - 1)) - 0.5);
                    break :blk aim_dir + frac * span;
                } else v.time * lr.spin + @as(f32, @floatFromInt(oi)) / @as(f32, @floatFromInt(@max(cnt, 1))) * std.math.tau;
                const y_bob: f32 = if (lr.arc_span != null) @sin(v.time * 3.0 + @as(f32, @floatFromInt(oi))) * 0.03 else @sin(ang * 2.0 + v.time) * 0.08;
                const op = center.add(.init(@cos(ang) * lr.r, y_bob, -@sin(ang) * lr.r));
                if (lr.orient_to_target) {
                    const sk = lr.shell_kind orelse .beam;
                    const item_sh: vfx.Shell = .{
                        .kind = sk,
                        .c = op,
                        .r = if (sk == .flat_quad) lr.emit_size * 2.2 else lr.emit_size,
                        .h = if (lr.h != 0.6) lr.h else if (sk == .flat_quad) lr.emit_size * 0.85 else lr.emit_size * 4.2,
                        .dir = aim_dir,
                        .dur = 1,
                        .col = k3(col, 1.15),
                        .col2 = col2,
                        .a = lr.a,
                        .tex = tx,
                        .spin = if (sk == .flat_quad) 0 else lr.spin,
                        .ink = lr.ink,
                        .rim = 1.25,
                    };
                    vfx_mesh.draw(b, &item_sh, 0.30, v.time);
                } else {
                    v.emit(.{
                        .kind = .glow,
                        .n = 1,
                        .p = op,
                        .life = .{ 0.05, 0.07 },
                        .s0 = lr.emit_size,
                        .s1 = lr.emit_size,
                        .col = k3(col, 1.2),
                        .col2 = col2,
                        .alpha = lr.a,
                        .spin = lr.spin,
                        .tex = tx,
                    });
                }
            }
        }
    }
    if (lr.emit_pk) |epk| {
        v.emit(.{
            .kind = epk,
            .n = v.rate(lr.emit_rate, dt),
            .p = center,
            .jitter = lr.r * 0.45,
            .dir = dir3(face + lr.rot_rel),
            .speed = .{ lr.emit_speed * 0.5, lr.emit_speed },
            .spread = lr.emit_spread,
            .up = lr.emit_up,
            .grav = lr.emit_grav,
            .life = lr.emit_life,
            .s0 = lr.emit_size,
            .s1 = lr.emit_size * 0.3,
            .col = col,
            .col2 = col2,
            .alpha = lr.a,
            .add = lr.add,
            .stretch = lr.emit_stretch,
            .rot = lr.fixed_rot orelse (if (lr.face_rot) face + lr.rot_rel else null),
            .tex = tx_opt,
        });
    }
    if (lr.target_reticle) {
        const tgt = kit.kitTarget(h);
        if (!tgt.isNone() and g.aliveUnit(tgt) != null) if (g.w.get(tgt, .pos)) |tp| {
            const tm = tp.p.mul(toM);
            if (tx_opt) |tx| {
                b.decalT(tm, lr.r, lr.r, col, lr.a, .disc, @mod(v.time * lr.spin, std.math.tau), 0.25, 0.08, lr.add, 0.45, 0.1, @as(u16, tx.layer) + 1, tx.pack2());
            }
            const line_tx_opt = if (lr.line_tex.len > 0) (kit.plainTex(s, lr.line_tex, 0.8, 0, lr.toon) orelse tx_opt) else tx_opt;
            if (line_tx_opt) |ltx| {
                const tgt3 = at(tm, 1.05);
                drawSegmentRibbon(b, center, tgt3, lr.line_w, col, 0.78, ltx, v.time * 2.5, 0.25, 0.2, 0);
                if (lr.rail_w > 0.01) {
                    const seg2 = tm.sub(g2);
                    const dist = seg2.len();
                    if (dist > 0.2) {
                        const n2 = seg2.mul(1.0 / dist);
                        const perp = Vec3.init(-n2.y * lr.rail_w, 0, -n2.x * lr.rail_w);
                        const rail_r = @max(lr.line_w * 0.55, 0.04);
                        drawSegmentRibbon(b, center.add(perp), tgt3.add(perp), rail_r, col, lr.a * 0.42, ltx, v.time * 2.5, 0.25, 0.15, 0);
                        drawSegmentRibbon(b, center.sub(perp), tgt3.sub(perp), rail_r, col, lr.a * 0.42, ltx, v.time * 2.5, 0.25, 0.15, 0);
                    }
                }
            }
            if (lr.reticle_ring) b.ring(tm, lr.r * 0.92, 0.09, col, lr.a);
        };
    } else if (lr.wall_edge_orb) {
        if (game.map.terrain.wall(p) < 0.5) {
            var ep = p;
            for (0..16) |_| {
                if (game.map.terrain.wall(ep) >= 0.05) break;
                ep = ep.add(wallGrad(ep).mul(0.5));
            }
            const orb3 = at(ep, 0.95);
            v.part1(orb3, 0.34, k3(col, 2.2));
            b.ring(ep, lr.r, 0.08, col, 0.92);
            b.light(at(ep, 1.0), k3(col, 2.0), 4.5);
            if (tx_opt) |tx| v.sprite(orb3, tx, lr.r * 0.9, lr.r * 0.9, 0.05, col, lr.a, v.time * lr.spin);
        }
    } else if (lr.dash_arc_ribbon) {
        if (g.w.get(unit_e, .mover)) |mv| if (mv.dash_t > 0 and mv.dash_dur > 0.01) {
            const el = mv.dash_dur - mv.dash_t;
            const cur_u = std.math.clamp(el / mv.dash_dur, 0.05, 1.0);
            const start_p = p.sub(mv.dash_vel.mul(toM * el));
            const end_p = p.add(mv.dash_vel.mul(toM * mv.dash_t));
            const peak_h = @max(mv.dash_arc_h, lr.h);
            drawDashArcRibbon(b, start_p, end_p, cur_u, peak_h, lr.dash_arc_w, col, col2, lr.a, tx_opt);
            if (lr.dash_wake_dur > 0.01) {
                const wake: DashWake = .{
                    .owner = unit_e,
                    .start_p = start_p,
                    .end_p = end_p,
                    .peak_h = peak_h,
                    .w = lr.dash_arc_w,
                    .col = col,
                    .col2 = col2,
                    .a = lr.a,
                    .tex = tx_opt,
                    .t = 0,
                    .dur = lr.dash_wake_dur,
                    .active_this_frame = true,
                };
                // Refresh this unit's wake, else start one.
                for (kit.dash_wakes.live()) |*dw| {
                    if (dw.owner.eql(unit_e)) {
                        dw.* = wake;
                        break;
                    }
                } else kit.dash_wakes.push(wake);
            }
        };
    } else if (lr.radial_countdown) {
        const clk = buffClock(g, unit_e, lr, buff_time, buff_dur);
        const dmax = if (clk[1] > 0.01) clk[1] else 1.4;
        const rem_u = std.math.clamp(clk[0] / dmax, 0, 1);
        if (rem_u > 0.002) {
            b.decalX(g2, eff_r, eff_r, col, lr.a, .pie, 0, rem_u, 0.08, lr.add, 0, 1.0);
        }
    } else if (lr.attach_prop) |apk| {
        const sc = lr.attach_prop_scale;
        const bob_y = if (lr.attach_prop_bob > 0.001) @sin(v.time * 7.0) * lr.attach_prop_bob else 0;
        const pm = Mat4.translate(center.x, center.y + bob_y, center.z)
            .mul(Mat4.rotY(ref_face + lr.rot_rel + v.time * lr.spin))
            .mul(Mat4.rotZ(lr.tilt))
            .mul(Mat4.scale(sc, sc, sc));
        if (lr.attach_prop_preserve_mats) {
            b.prop(apk.toAsset(), pm, col);
        } else if (lr.attach_prop_glow > 0.01) {
            b.propGlow(apk.toAsset(), pm, col, lr.attach_prop_glow);
        } else {
            drawPropOpt(b, apk, pm, col, lr.pal != null);
        }
    } else if (lr.orbit_prop) |opk| {
        const cnt: usize = @max(lr.orbit_prop_count, 1);
        const osc = lr.orbit_prop_scale;
        for (0..cnt) |oi| {
            const ang = v.time * lr.spin + @as(f32, @floatFromInt(oi)) / @as(f32, @floatFromInt(cnt)) * std.math.tau;
            const op3 = Vec3.init(center.x + @cos(ang) * eff_r, center.y + 0.08 * @sin(v.time * 3.0 + @as(f32, @floatFromInt(oi))), center.z - @sin(ang) * eff_r);
            drawPropOpt(b, opk, Mat4.trs(op3, ang + std.math.pi * 0.5, lr.orbit_prop_tilt, .init(osc, osc, osc)), col, true);
        }
    } else if (lr.shell_kind == null and lr.decal_kind == null and lr.emit_pk == null and lr.count_from_dyn_u >= h.kit.dyn.u.len and !lr.fill_progress and lr.ghost_pt_idx >= h.kit.dyn.pt.len and !lr.wall_edge_orb and !lr.dash_arc_ribbon and !lr.radial_countdown and lr.orbit_prop == null and lr.attach_prop == null and lr.pet_body == null and lr.stack_embed_prop == null and lr.paranoia_vignette <= 0.001) {
        if (tx_opt) |tx| {
            if (v.visible(.{ .x = center.x, .y = -center.z })) {
                const list = if (v.overlay) &b.s.particles_top else &b.s.particles;
                const rot = lr.fixed_rot orelse (if (lr.face_rot) face + lr.rot_rel else if (lr.spin != 0) @mod(v.time * lr.spin, std.math.tau) else 0);
                const seed = @mod(@as(f32, @floatFromInt(unit_e.index)) * 0.37, 1.0);
                const life_t = @mod(v.time * 1.5, 1.0);
                var pos = center;
                var sz = eff_r;
                var c_out = col;
                var a_out = lr.a;
                if (lr.flicker > 0.001) {
                    const amp = std.math.clamp(lr.flicker, 0.0, 0.35);
                    const tick = @floor(v.time * 18.0);
                    const raw = @sin(tick * 12.9898 + 78.233 + @as(f32, @floatFromInt(unit_e.index)) * 1.7) * 43758.5453;
                    const h0 = raw - @floor(raw);
                    const flk = 1.0 - amp * (0.25 + 0.75 * h0);
                    c_out = k3(col, flk);
                    a_out = lr.a * (0.90 + 0.10 * flk);
                    sz = eff_r * (1.0 + (h0 - 0.5) * amp * 0.22);
                    if (h0 > 0.78) pos.x += (if (h0 > 0.89) @as(f32, 0.028) else @as(f32, -0.028));
                }
                list.append(b.gpa, .{
                    .pos_size = .{ pos.x, pos.y, pos.z, @max(sz, 0.004) },
                    .color = .{ c_out[0], c_out[1], c_out[2], a_out },
                    .axis = .{ 0, 0, 0, rot },
                    .param = .{ 0, seed, life_t, lr.add },
                    .tex = tx.pack(),
                    .tex2 = tx.pack2(),
                }) catch {};
            }
        }
    }
}

/// The buff of `kind` that `src` put on a unit and that passes the rule's value filter.
fn srcBuff(bf: *const game.comp.Buffs, kind: game.comp.BuffKind, src: game.Entity, lr: *const zon.LiveRule) ?game.comp.Buff {
    for (bf.list) |bx| if (bx.kind == kind and bx.src.eql(src) and kit.markValOk(lr, bx.value)) return bx;
    return null;
}

/// Elapsed time and duration of the buff a rule shows: the caller's, else the unit's `when_buff`.
fn buffClock(g: *Game, unit_e: game.Entity, lr: *const zon.LiveRule, time: f32, dur: f32) [2]f32 {
    if (time > 0.001 or dur > 0.001) return .{ time, dur };
    const wb = lr.when_buff orelse return .{ time, dur };
    const bf = g.w.get(unit_e, .buffs) orelse return .{ time, dur };
    for (bf.list) |bx| if (bx.kind == wb) return .{ bx.time, bx.dur };
    return .{ time, dur };
}

pub fn live(v: *Vfx, b: Builder, g: *Game, h: *const game.comp.Hero, e: game.Entity, team: u8, p: Vec2, face: f32, dash: ?f32, dt: f32) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(h.kind) orelse return false;
    const pal = kit.Pal.of(s, h.kind, state.color(@intCast(team)));
    const hue = pal.hue;

    if (s.def.dash_afterimage and dash != null and @mod(v.time, 0.09) < dt) {
        spawnAfterimage(v, g, e, k3(hue, 1.1), 0.28);
    }
    if (h.kind == .xerath) {
        liveXerathQ(s, v, b, h, p, face, dt);
    }

    for (s.def.live_vfx) |*lr| {
        const who: enum { self, enemies, shielded, allies } = if (lr.on_marked_enemies) .enemies else if (lr.on_shielded_allies) .shielded else if (lr.on_buffed_allies) .allies else .self;
        const want: game.comp.BuffKind = switch (who) {
            .self => {
                if (liveRuleActive(g, h, e, lr)) renderLiveRuleOnUnit(s, v, b, g, h, e, lr, pal, dt, 0, 0);
                continue;
            },
            .enemies => lr.when_buff orelse .stats,
            .shielded => .shield,
            .allies => lr.when_buff orelse .ms,
        };
        // Marked enemies also get stack rings, scent trails and pointers back to the hero.
        const col = k3(pal.pick(lr.col, lr.pal), lr.k);
        const tx_opt = if (who == .enemies) zon.resolveTex(s, lr.tex, 0.5, 0, lr.toon, lr.mask, .{ 1.1, 0.3 }, 1.4, lr.distort) else null;
        var q = g.w.query(&.{ .unit, .pos, .buffs });
        while (q.next()) |row| {
            const ru = row.get(.unit);
            if (!ru.alive) continue;
            switch (who) {
                .enemies => if (ru.kind.structure() or ru.team == team) continue,
                .allies => if (ru.kind.structure() or ru.team != team) continue,
                else => {},
            }
            const bf = row.get(.buffs);
            if (!bf.has(want)) continue;
            const bx = srcBuff(bf, want, e, lr) orelse continue;
            renderLiveRuleOnUnit(s, v, b, g, h, row.e, lr, pal, dt, bx.time, bx.dur);
            if (who == .enemies) drawMarkedEnemyExtras(v, b, s, p, row.get(.pos).p.mul(toM), lr, bx.value, col, pal.second(lr.col, lr.col2, lr.pal2, col), tx_opt);
        }
    }

    for (s.def.signature) |*sg| {
        if (sg.min_stacks > 0 and h.kit.dyn.stacks.count < sg.min_stacks) continue;
        if (sg.dyn_u_idx < h.kit.dyn.u.len and h.kit.dyn.u[sg.dyn_u_idx] != sg.dyn_u_val) continue;
        const col = zon.pickCol(sg.col, pal.hue, pal.accent, pal.team);
        const tx = kit.plainTex(s, sg.tex, 0.4, 0, sg.toon) orelse continue;
        const center = slotPoint(v, sg.pt, p, face, e, 0, sg.up, 0);
        if (sg.shell_kind) |skind| {
            const n_sh: usize = if (sg.shell_r > 0.001 or sg.count > 1) @max(sg.count, 1) else 1;
            if (n_sh == 1 and sg.shell_r <= 0.001 and sg.orbit_r <= 0.05) {
                const temp_sh: vfx.Shell = .{
                    .kind = skind,
                    .c = center,
                    .r = sg.size * 0.5,
                    .h = sg.size,
                    .dir = face + v.time * sg.speed,
                    .tilt = 0.35,
                    .dur = 1,
                    .col = col,
                    .a = 0.72,
                    .tex = tx,
                    .spin = sg.spin,
                    .ink = sg.ink,
                    .dark_core = sg.dark_core,
                    .rim = 1.1,
                };
                vfx_mesh.draw(b, &temp_sh, 0.35, v.time);
            } else {
                const sr: f32 = if (sg.shell_r > 0.001) sg.shell_r else sg.size * 0.5;
                const sh_h: f32 = if (sg.shell_r > 0.001) sg.shell_r * 2.0 else sg.size;
                for (0..n_sh) |oi| {
                    const ang = v.time * sg.speed + @as(f32, @floatFromInt(oi)) / @as(f32, @floatFromInt(n_sh)) * std.math.tau;
                    const op = center.add(.init(@cos(ang) * sg.orbit_r, @sin(ang * 2) * 0.08, -@sin(ang) * sg.orbit_r));
                    const temp_sh: vfx.Shell = .{
                        .kind = skind,
                        .c = op,
                        .r = sr,
                        .h = sh_h,
                        .dir = ang + v.time * sg.spin,
                        .tilt = 0.35,
                        .dur = 1,
                        .col = col,
                        .a = 0.88,
                        .tex = tx,
                        .spin = sg.spin,
                        .ink = sg.ink,
                        .dark_core = sg.dark_core,
                        .rim = 1.35,
                    };
                    vfx_mesh.draw(b, &temp_sh, 0.35, v.time);
                }
            }
            continue;
        }
        const n: usize = @max(sg.count, 1);
        for (0..n) |oi| {
            const ang = v.time * sg.speed + @as(f32, @floatFromInt(oi)) / @as(f32, @floatFromInt(n)) * std.math.tau;
            const op = center.add(.init(@cos(ang) * sg.orbit_r, @sin(ang * 2) * 0.08, -@sin(ang) * sg.orbit_r));
            v.emit(.{
                .kind = .glow,
                .n = v.rate(18, dt),
                .p = op,
                .life = .{ 0.14, 0.22 },
                .s0 = sg.size,
                .s1 = sg.size * 0.75,
                .col = k3(col, 1.15),
                .alpha = 0.85,
                .spin = sg.spin,
                .tex = tx,
            });
        }
    }
    return true;
}

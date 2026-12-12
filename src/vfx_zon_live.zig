const k = @import("vfx_zon_kit.zig");
const zon_unit = @import("vfx_zon_unit.zig");

fn liveXerathQ(s: *const k.zon.Slot, v: *k.Vfx, b: k.Builder, h: *const k.game.comp.Hero, p: k.Vec2, face: f32, dt: f32) void {
    if (h.kit.dyn.u[0] == 0) return;
    const orb_tx = k.zon.resolveTex(s, "stun_orb", 0.6, 0, true, "plasma_mask", .{ 1.2, 0.4 }, 1.5, true);
    if (h.kit.dyn.u[0] == 1) {
        const frac = k.std.math.clamp(h.spell.charges[0].timer / 1.5, 0.0, 1.0);
        const orb_c = k.at(p, 1.60 + 0.25 * frac).add(k.dir3(face).mul(0.22));
        if (orb_tx) |otx| {
            v.shellNow(b, .{ .kind = .sphere, .c = orb_c, .r = 0.24 + 0.34 * frac, .h = 0, .dir = face, .dur = 1, .col = k.vfx.m3(k.style.ui.mp, k.style.vfx_pal.ice, frac), .col2 = k.style.moon, .a = 0.85, .tex = otx, .spin = 2.0 + 3.5 * frac, .ink = true, .rim = 1.4 }, 0.22);
            v.shellNow(b, .{ .kind = .sphere, .c = orb_c, .r = 0.12 + 0.18 * frac, .h = 0, .dir = face, .dur = 1, .col = k.k3(k.style.moon, 1.5 + 0.8 * frac), .col2 = k.style.vfx_pal.ice, .a = 0.92, .tex = otx, .spin = -(3.0 + 4.0 * frac), .rim = 1.6 }, 0.12);
            for ([_]struct { f32, f32, f32, f32, [3]f32, [3]f32, f32, k.vfx.Tex, f32 }{
                .{ 0.36 + 0.40 * frac, 0.14 + 0.12 * frac, face + v.time * 2.8, 0.65, k.style.vfx_pal.ice, k.style.moon, 0.72 + 0.22 * frac, k.plainOr(s, "eye_reticle", 0, 0, true, otx).?, 2.0 },
                .{ 0.32 + 0.36 * frac, 0.12 + 0.10 * frac, face - v.time * 3.4, -0.75, k.style.moon, k.style.ui.mp, 0.60 + 0.25 * frac, otx, -2.4 },
            }) |rg| v.shellNow(b, .{ .kind = .ring_band, .c = orb_c, .r = rg[0], .h = rg[1], .dir = rg[2], .tilt = rg[3], .dur = 1, .col = rg[4], .col2 = rg[5], .a = rg[6], .tex = rg[7], .spin = rg[8], .rim = 1.2 }, 0.20);
        }
        if (k.plainTex(s, "arcane_sparks", 0.2, 0.3, true)) |sptx| {
            const n_sp = v.rate(14.0 + 18.0 * frac, dt);
            if (n_sp > 0) {
                const sp_p = k.polar3(orb_c, v.rnd() * k.std.math.tau, 0.65 + 0.55 * frac, (v.rnd() - 0.5) * 0.5);
                v.emit(.{ .kind = .spark, .n = n_sp, .p = sp_p, .dir = orb_c.sub(sp_p).norm(), .speed = .{ 2.2, 4.2 }, .spread = 0.4, .life = .{ 0.12, 0.22 }, .s0 = 0.14, .s1 = 0.03, .col = k.k3(k.style.moon, 1.3), .col2 = k.style.vfx_pal.ice, .alpha = 0.85, .tex = sptx, .ramp = &k.vfx.ramp.strike });
            }
        }
        b.light(orb_c, k.k3(k.style.vfx_pal.ice, 1.4 + 1.4 * frac), 3.5 + 3.0 * frac);
    } else if (h.kit.dyn.u[0] == 2) {
        const prog = k.std.math.clamp(1.0 - h.kit.dyn.f[2] / 0.52, 0.0, 1.0);
        const orb_c = k.at(p, 1.85 - 0.77 * prog).add(k.dir3(h.kit.dyn.f[1]).mul(0.22 + 0.35 * prog));
        if (orb_tx) |otx| v.shellNow(b, .{ .kind = .sphere, .c = orb_c, .r = 0.58 - 0.32 * prog * prog, .h = 0, .dir = h.kit.dyn.f[1], .dur = 1, .col = k.k3(k.vfx.m3(k.style.vfx_pal.ice, k.style.moon, prog), 1.4 + 1.0 * prog), .col2 = k.style.moon, .a = 0.94, .tex = otx, .spin = 4.0 + 6.0 * prog, .rim = 1.6 }, 0.16);
        b.light(orb_c, k.k3(k.style.moon, 1.8 + 1.4 * prog), 5.0);
    }
}
fn buffClock(g: *k.Game, unit_e: k.game.Entity, lr: *const k.zon.LiveRule, time: f32, dur: f32) [2]f32 {
    if (time > 0.001 or dur > 0.001) return .{ time, dur };
    const wb = lr.when_buff orelse return .{ time, dur };
    for ((g.w.get(unit_e, .buffs) orelse return .{ time, dur }).list) |bx| if (bx.kind == wb) return .{ bx.time, bx.dur };
    return .{ time, dur };
}
fn renderLiveRuleOnUnit(s: *const k.zon.Slot, v: *k.Vfx, b: k.Builder, g: *k.Game, h: *const k.game.comp.Hero, unit_e: k.game.Entity, lr: *const k.zon.LiveRule, pal: k.Pal, dt: f32, buff_time: f32, buff_dur: f32) void {
    const ps = g.w.get(unit_e, .pos) orelse return;
    const p = ps.p.mul(k.toM);
    const ref_face: f32 = if (lr.world_aligned) 0.0 else ps.face;
    const col = k.k3(pal.pick(lr.col, lr.pal), lr.k);
    const col2 = pal.second(lr.col, lr.col2, lr.pal2, col);
    const eff_r = lr.r + if (lr.r_dyn_f_idx < h.kit.dyn.f.len and lr.r_max > lr.r) (lr.r_max - lr.r) * k.std.math.clamp(h.kit.dyn.f[lr.r_dyn_f_idx] / @max(lr.r_dyn_f_max_t, 0.01), 0, 1) else 0;
    var center = k.slotPoint(v, lr.pt, p, ref_face, unit_e, if (lr.fwd_from_r) lr.fwd + eff_r * 0.95 else lr.fwd, lr.up, lr.right);
    if ((lr.pt == .ground and lr.follow_dash_arc) or (lr.pt != .ground and v.anims.get(unit_e).out == null)) if (g.w.get(unit_e, .mover)) |mv| if (mv.dash_t > 0) {
        center.y += mv.dash_surf_y + @sin((if (mv.dash_dur > 0.01) k.std.math.clamp(1.0 - mv.dash_t / mv.dash_dur, 0, 1) else 0) * k.std.math.pi) * mv.dash_arc_h;
    };
    const g2: k.Vec2 = .{ .x = center.x, .y = -center.z };
    const tx_opt = k.zon.resolveTex(s, lr.tex, 0.5, 0, lr.toon, lr.mask, .{ 1.1, 0.3 }, 1.4, lr.distort);
    if (lr.body_glow > 0) v.anims.get(unit_e).heat = @max(v.anims.get(unit_e).heat, lr.body_glow);
    if (lr.ghost_pt_idx < h.kit.dyn.pt.len) {
        const gp_raw = h.kit.dyn.pt[lr.ghost_pt_idx];
        if (gp_raw.x != 0 or gp_raw.y != 0) {
            const gp = gp_raw.mul(k.toM);
            k.drawGhostHero(b, if (lr.ghost_dur > 0.01 and lr.when_dyn_f_pos < h.kit.dyn.f.len) k.std.math.clamp(1.0 - (1.0 - lr.ghost_fade) * k.std.math.clamp(h.kit.dyn.f[lr.when_dyn_f_pos] / lr.ghost_dur, 0, 1), 0, 0.99) else lr.ghost_fade, h.kind, col, gp, ps.face, k.anim.hero_scale, k.anim.idlePose(h.kind, .{ .time = v.time, .phase = v.time * 2.0 }), v.time, if (lr.ghost_tint) 0.10 else 0, lr.ghost_tint);
            if (lr.ghost_ribbon_tex.len > 0) if (k.zon.resolveTex(s, lr.ghost_ribbon_tex, 0.5, 0, lr.toon, "", .{ 1.2, 0.2 }, 1.4, false)) |rtx| k.drawSegmentRibbon(b, k.at(gp, 0.85), k.at(p, 0.85), 0.16, col, 0.72, rtx, v.time * 2.8, 0.25, 0.2, 0);
        }
    }
    if ((lr.afterimage_col != null or lr.afterimage_pal != null) and @mod(v.time, 0.09) < dt) k.spawnPhantom(v, g, unit_e, pal.pick(lr.afterimage_col orelse lr.col, lr.afterimage_pal), 0.28, .{});
    if (lr.fill_progress) if (tx_opt) |tx| {
        const clk = buffClock(g, unit_e, lr, buff_time, buff_dur);
        const fill_u = k.std.math.clamp(1.0 - clk[0] / (if (clk[1] > 0.01) clk[1] else 2.5), 0, 1);
        k.vfx.addParticle(b, true, .{ center.x, center.y, center.z, eff_r }, .{ col[0], col[1], col[2], lr.a }, .{ 0, 0, 0, lr.fixed_rot orelse 0 }, .{ 10.0 + fill_u, 0, fill_u, lr.add }, tx.pack(), tx.pack2());
    };
    if (lr.count_from_dyn_u >= h.kit.dyn.u.len) if (lr.shell_kind) |skind| if (tx_opt) |tx| v.shellNow(b, .{ .kind = skind, .c = center, .r = eff_r, .h = lr.h, .dir = if (lr.yaw_locked) ref_face + lr.rot_rel else ref_face + lr.rot_rel + v.time * lr.spin, .half = lr.half, .tilt = lr.tilt, .ground_rest = lr.ground_rest, .pitch_roll = if (lr.roll_speed != 0) v.time * lr.roll_speed else 0, .dur = 1, .col = col, .col2 = col2, .a = lr.a, .tex = tx, .spin = if (lr.yaw_locked) 0 else lr.spin, .ink = lr.ink, .rim = 1.25 }, 0.30);
    if (lr.decal_kind) |dk| if (dk == .ring) {
        if (lr.add < 0.5) b.decalX(g2, eff_r, eff_r, col, lr.a, .ring, 0, @min(lr.h, 0.25), 0.07, lr.add, 0.45, 0) else b.ring(g2, eff_r, @min(lr.h, 0.25), col, lr.a);
    } else if (tx_opt) |tx|
        k.decalDisc(b, g2, eff_r, col, lr.a, ref_face + lr.rot_rel + v.time * lr.spin, lr.add, 0.45, tx)
    else
        b.decalX(g2, eff_r, eff_r, col, lr.a, dk, ref_face + lr.rot_rel, if (dk == .arc_band) lr.half else 0.25, 0.08, lr.add, if (dk == .arc_band) 1.0 else 0.45, if (dk == .arc_band) 0.78 else 0);
    if (lr.count_from_dyn_u < h.kit.dyn.u.len) if (tx_opt) |tx| {
        const cnt: usize = @min(h.kit.dyn.u[lr.count_from_dyn_u], 10);
        var aim_dir: f32 = ref_face + lr.rot_rel;
        if (lr.aim_target and g.aliveUnit(k.kitTarget(h)) != null) if (g.w.get(k.kitTarget(h), .pos)) |tp| {
            aim_dir = tp.p.mul(k.toM).sub(g2).angle();
        };
        for (0..cnt) |oi| {
            const ang = if (lr.arc_span) |span| aim_dir + (if (cnt <= 1) @as(f32, 0.0) else k.stepFrac(oi, cnt - 1) - 0.5) * span else k.ringAngle(v.time * lr.spin, oi, @max(cnt, 1));
            const op = k.polar3(center, ang, lr.r, if (lr.arc_span != null) @sin(v.time * 3.0 + @as(f32, @floatFromInt(oi))) * 0.03 else @sin(ang * 2.0 + v.time) * 0.08);
            if (lr.orient_to_target) {
                const sk = lr.shell_kind orelse .beam;
                v.shellNow(b, .{ .kind = sk, .c = op, .r = if (sk == .flat_quad) lr.emit_size * 2.2 else lr.emit_size, .h = if (lr.h != 0.6) lr.h else if (sk == .flat_quad) lr.emit_size * 0.85 else lr.emit_size * 4.2, .dir = aim_dir, .dur = 1, .col = k.k3(col, 1.15), .col2 = col2, .a = lr.a, .tex = tx, .spin = if (sk == .flat_quad) 0 else lr.spin, .ink = lr.ink, .rim = 1.25 }, 0.30);
            } else v.emit(.{ .kind = .glow, .n = 1, .p = op, .life = .{ 0.05, 0.07 }, .s0 = lr.emit_size, .s1 = lr.emit_size, .col = k.k3(col, 1.2), .col2 = col2, .alpha = lr.a, .spin = lr.spin, .tex = tx });
        }
    };
    if (lr.emit_pk) |epk| v.emit(.{ .kind = epk, .n = v.rate(lr.emit_rate, dt), .p = center, .jitter = lr.r * 0.45, .dir = k.dir3(ps.face + lr.rot_rel), .speed = .{ lr.emit_speed * 0.5, lr.emit_speed }, .spread = lr.emit_spread, .up = lr.emit_up, .grav = lr.emit_grav, .life = lr.emit_life, .s0 = lr.emit_size, .s1 = lr.emit_size * 0.3, .col = col, .col2 = col2, .alpha = lr.a, .add = lr.add, .stretch = lr.emit_stretch, .rot = lr.fixed_rot orelse (if (lr.face_rot) ps.face + lr.rot_rel else null), .tex = tx_opt });
    if (lr.target_reticle) {
        if (g.aliveUnit(k.kitTarget(h)) != null) if (g.w.get(k.kitTarget(h), .pos)) |tp| {
            const tm = tp.p.mul(k.toM);
            if (tx_opt) |tx| k.decalDisc(b, tm, lr.r, col, lr.a, @mod(v.time * lr.spin, k.std.math.tau), lr.add, 0.45, tx);
            if (k.plainOr(s, lr.line_tex, 0.8, 0, lr.toon, tx_opt)) |ltx| {
                const tgt3 = k.at(tm, 1.05);
                k.drawSegmentRibbon(b, center, tgt3, lr.line_w, col, 0.78, ltx, v.time * 2.5, 0.25, 0.2, 0);
                if (lr.rail_w > 0.01 and tm.sub(g2).len() > 0.2) {
                    const n2 = tm.sub(g2).mul(1.0 / tm.sub(g2).len());
                    for ([_]f32{ 1, -1 }) |sn| k.drawSegmentRibbon(b, center.add(.init(-n2.y * lr.rail_w * sn, 0, -n2.x * lr.rail_w * sn)), tgt3.add(.init(-n2.y * lr.rail_w * sn, 0, -n2.x * lr.rail_w * sn)), @max(lr.line_w * 0.55, 0.04), col, lr.a * 0.42, ltx, v.time * 2.5, 0.25, 0.15, 0);
                }
            }
            if (lr.reticle_ring) b.ring(tm, lr.r * 0.92, 0.09, col, lr.a);
        };
    } else if (lr.wall_edge_orb) {
        if (k.game.map.terrain.wall(p) < 0.5) {
            var ep = p;
            for (0..16) |_| {
                if (k.game.map.terrain.wall(ep) >= 0.05) break;
                ep = ep.add(k.wallGrad(ep).mul(0.5));
            }
            v.part1(k.at(ep, 0.95), 0.34, k.k3(col, 2.2));
            b.ring(ep, lr.r, 0.08, col, 0.92);
            b.light(k.at(ep, 1.0), k.k3(col, 2.0), 4.5);
            if (tx_opt) |tx| v.sprite(k.at(ep, 0.95), tx, lr.r * 0.9, lr.r * 0.9, 0.05, col, lr.a, v.time * lr.spin);
        }
    } else if (lr.dash_arc_ribbon) {
        if (g.w.get(unit_e, .mover)) |mv| if (mv.dash_t > 0 and mv.dash_dur > 0.01) {
            const el = mv.dash_dur - mv.dash_t;
            const start_p = p.sub(mv.dash_vel.mul(k.toM * el));
            const end_p = p.add(mv.dash_vel.mul(k.toM * mv.dash_t));
            const peak_h = @max(mv.dash_arc_h, lr.h);
            k.drawDashArcRibbon(b, start_p, end_p, k.std.math.clamp(el / mv.dash_dur, 0.05, 1.0), peak_h, lr.dash_arc_w, col, col2, lr.a, tx_opt);
            if (lr.dash_wake_dur > 0.01) {
                const wake: k.DashWake = .{ .owner = unit_e, .start_p = start_p, .end_p = end_p, .peak_h = peak_h, .w = lr.dash_arc_w, .col = col, .col2 = col2, .a = lr.a, .tex = tx_opt, .dur = lr.dash_wake_dur, .active_this_frame = true };
                for (k.dash_wakes.live()) |*dw| {
                    if (dw.owner.eql(unit_e)) {
                        dw.* = wake;
                        break;
                    }
                } else k.dash_wakes.push(wake);
            }
        };
    } else if (lr.radial_countdown) {
        const clk = buffClock(g, unit_e, lr, buff_time, buff_dur);
        const rem_u = k.std.math.clamp(clk[0] / (if (clk[1] > 0.01) clk[1] else 1.4), 0, 1);
        if (rem_u > 0.002) b.decalX(g2, eff_r, eff_r, col, lr.a, .pie, 0, rem_u, 0.08, lr.add, 0, 1.0);
    } else if (lr.attach_prop) |apk| {
        k.drawProp(b, apk, k.propMat(.init(center.x, center.y + (if (lr.attach_prop_bob > 0.001) @sin(v.time * 7.0) * lr.attach_prop_bob else 0), center.z), ref_face + lr.rot_rel + v.time * lr.spin, lr.tilt, lr.attach_prop_scale), col, lr.pal != null, lr.attach_prop_glow, lr.attach_prop_preserve_mats);
    } else if (lr.orbit_prop) |opk| {
        const cnt: usize = @max(lr.orbit_prop_count, 1);
        for (0..cnt) |oi| k.drawProp(b, opk, k.propMat(k.polar3(center, k.ringAngle(v.time * lr.spin, oi, cnt), eff_r, 0.08 * @sin(v.time * 3.0 + @as(f32, @floatFromInt(oi)))), k.ringAngle(v.time * lr.spin, oi, cnt) + k.std.math.pi * 0.5, lr.orbit_prop_tilt, lr.orbit_prop_scale), col, true, 0, false);
    } else if (lr.shell_kind == null and lr.decal_kind == null and lr.emit_pk == null and lr.count_from_dyn_u >= h.kit.dyn.u.len and !lr.fill_progress and lr.ghost_pt_idx >= h.kit.dyn.pt.len and lr.pet_body == null and lr.stack_embed_prop == null and lr.paranoia_vignette <= 0.001) {
        if (tx_opt) |tx| if (v.visible(.{ .x = center.x, .y = -center.z })) {
            var pos = center;
            var sz = eff_r;
            var c_out = col;
            var a_out = lr.a;
            if (lr.flicker > 0.001) {
                const raw = @sin(@floor(v.time * 18.0) * 12.9898 + 78.233 + @as(f32, @floatFromInt(unit_e.index)) * 1.7) * 43758.5453;
                const h0 = raw - @floor(raw);
                const flk = 1.0 - k.std.math.clamp(lr.flicker, 0.0, 0.35) * (0.25 + 0.75 * h0);
                c_out = k.k3(col, flk);
                a_out = lr.a * (0.90 + 0.10 * flk);
                sz = eff_r * (1.0 + (h0 - 0.5) * k.std.math.clamp(lr.flicker, 0.0, 0.35) * 0.22);
                if (h0 > 0.78) pos.x += if (h0 > 0.89) @as(f32, 0.028) else @as(f32, -0.028);
            }
            k.vfx.addParticle(b, v.overlay, .{ pos.x, pos.y, pos.z, @max(sz, 0.004) }, .{ c_out[0], c_out[1], c_out[2], a_out }, .{ 0, 0, 0, lr.fixed_rot orelse (if (lr.face_rot) ps.face + lr.rot_rel else if (lr.spin != 0) @mod(v.time * lr.spin, k.std.math.tau) else 0) }, .{ 0, @mod(@as(f32, @floatFromInt(unit_e.index)) * 0.37, 1.0), @mod(v.time * 1.5, 1.0), lr.add }, tx.pack(), tx.pack2());
        };
    }
}
pub fn live(v: *k.Vfx, b: k.Builder, g: *k.Game, h: *const k.game.comp.Hero, e: k.game.Entity, team: u8, p: k.Vec2, face: f32, dash: ?f32, dt: f32) bool {
    const cx = k.slotCtx(g, e, team) orelse return false;
    if (cx.s.def.dash_afterimage and dash != null and @mod(v.time, 0.09) < dt) k.spawnPhantom(v, g, e, k.k3(cx.pal.hue, 1.1), 0.28, .{});
    if (h.kind == .xerath) liveXerathQ(cx.s, v, b, h, p, face, dt);
    for (cx.s.def.live_vfx) |*lr| {
        const want = k.liveBuffKind(lr) orelse {
            if (k.liveRuleActive(g, h, e, lr)) renderLiveRuleOnUnit(cx.s, v, b, g, h, e, lr, cx.pal, dt, 0, 0);
            continue;
        };
        const col = k.k3(cx.pal.pick(lr.col, lr.pal), lr.k);
        const tx_opt = if (lr.on_marked_enemies) k.zon.resolveTex(cx.s, lr.tex, 0.5, 0, lr.toon, lr.mask, .{ 1.1, 0.3 }, 1.4, lr.distort) else null;
        var q = g.w.query(&.{ .unit, .pos, .buffs });
        while (q.next()) |row| {
            const ru = row.get(.unit);
            if (!ru.alive or ru.kind.structure() or (lr.on_marked_enemies and ru.team == team) or (!lr.on_marked_enemies and ru.team != team)) continue;
            const bx = for (row.get(.buffs).list) |x| {
                if (x.kind == want and x.src.eql(e) and k.markValOk(lr, x.value)) break x;
            } else continue;
            renderLiveRuleOnUnit(cx.s, v, b, g, h, row.e, lr, cx.pal, dt, bx.time, bx.dur);
            if (lr.on_marked_enemies) zon_unit.drawMarkedEnemyExtras(v, b, cx.s, p, row.get(.pos).p.mul(k.toM), lr, bx.value, col, cx.pal.second(lr.col, lr.col2, lr.pal2, col), tx_opt);
        }
    }
    for (cx.s.def.signature) |*sg| {
        if ((sg.min_stacks > 0 and h.kit.dyn.stacks.count < sg.min_stacks) or (sg.dyn_u_idx < h.kit.dyn.u.len and h.kit.dyn.u[sg.dyn_u_idx] != sg.dyn_u_val)) continue;
        const col = k.zon.pickCol(sg.col, cx.pal.hue, cx.pal.accent, cx.pal.team);
        const tx = k.plainTex(cx.s, sg.tex, 0.4, 0, sg.toon) orelse continue;
        const center = k.slotPoint(v, sg.pt, p, face, e, 0, sg.up, 0);
        const n: usize = if (sg.shell_kind != null and (sg.shell_r > 0.001 or sg.count > 1)) @max(sg.count, 1) else if (sg.shell_kind != null) 1 else @max(sg.count, 1);
        for (0..n) |oi| {
            const ang = k.ringAngle(v.time * sg.speed, oi, n);
            if (sg.shell_kind) |skind| {
                const single = n == 1 and sg.shell_r <= 0.001 and sg.orbit_r <= 0.05;
                v.shellNow(b, .{ .kind = skind, .c = if (single) center else k.polar3(center, ang, sg.orbit_r, @sin(ang * 2) * 0.08), .r = if (sg.shell_r > 0.001) sg.shell_r else sg.size * 0.5, .h = if (!single and sg.shell_r > 0.001) sg.shell_r * 2.0 else sg.size, .dir = if (single) face + v.time * sg.speed else ang + v.time * sg.spin, .tilt = 0.35, .dur = 1, .col = col, .a = if (single) 0.72 else 0.88, .tex = tx, .spin = sg.spin, .ink = sg.ink, .dark_core = sg.dark_core, .rim = if (single) 1.1 else 1.35 }, 0.35);
            } else v.emit(.{ .kind = .glow, .n = v.rate(18, dt), .p = k.polar3(center, ang, sg.orbit_r, @sin(ang * 2) * 0.08), .life = .{ 0.14, 0.22 }, .s0 = sg.size, .s1 = sg.size * 0.75, .col = k.k3(col, 1.15), .alpha = 0.85, .spin = sg.spin, .tex = tx });
        }
    }
    return true;
}

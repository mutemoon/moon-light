const k = @import("vfx_zon_kit.zig");

fn sourceDrawsBuff(g: *k.Game, target: k.game.Entity, kind: k.game.comp.BuffKind) bool {
    const bf = g.w.get(target, .buffs) orelse return false;
    for (bf.list) |x| {
        if (x.kind != kind or x.src.isNone()) continue;
        const s = k.slot((g.w.get(x.src, .hero) orelse continue).kind) orelse continue;
        for (s.def.live_vfx) |*lr| if ((kind == .fear and lr.on_marked_enemies and lr.when_buff == .fear) or (kind == .shield and (lr.on_shielded_allies or lr.when_buff == .shield))) return true;
    }
    return false;
}
pub fn hasCustomFear(g: *k.Game, target: k.game.Entity) bool {
    return sourceDrawsBuff(g, target, .fear);
}
pub fn hasCustomShield(g: *k.Game, target: k.game.Entity) bool {
    return sourceDrawsBuff(g, target, .shield);
}
pub const UnitOverride = struct { freeze_pose: bool = false, petrify: bool = false, hide_body: bool = false, surf_y: f32 = 0, surf_prop: ?k.zon.PropKind = null, surf_vertical: bool = false, surf_tint: [3]f32 = k.style.vfx_pal.sand, body_tint: ?[3]f32 = null, body_tint_alpha: f32 = 1.0, body_rim_col: ?[3]f32 = null, body_rim_k: f32 = 0, body_fade: f32 = 0, submerge_y: f32 = 0, body_scale: f32 = 1.0, pet_body: ?k.anim.PetBody = null, pet_col: [3]f32 = k.style.moon, pet_scale: f32 = 0.85, pet_glow: f32 = 0.35, pet_tint_override: bool = false, body_spin: f32 = 0, whirl_pose: bool = false, whirl_tilt: f32 = 0, bounce_y: f32 = 0, scale_xz: f32 = 1.0, scale_y: f32 = 1.0, pull_back: f32 = 0 };

fn applyOverrideRule(ov: *UnitOverride, g: *k.Game, e: k.game.Entity, s: *const k.zon.Slot, kind: k.data.HeroKind, team: u8, lr: *const k.zon.LiveRule) void {
    const pal = k.Pal.of(s, kind, k.state.color(@intCast(team)));
    if (lr.freeze_pose) ov.freeze_pose = true;
    if (lr.stone_tint > 0) ov.petrify = true;
    if (lr.hide_body) ov.hide_body = true;
    if (lr.surf_y > ov.surf_y) ov.surf_y = lr.surf_y;
    if (lr.surf_prop) |sp| ov.surf_prop = sp;
    if (lr.surf_vertical) ov.surf_vertical = true;
    if (lr.surf_tint_pal) |sp_pal| ov.surf_tint = k.zon.palRgb(sp_pal);
    if (lr.body_tint_pal) |btp| {
        ov.body_tint = k.zon.palRgb(btp);
        ov.body_tint_alpha = lr.body_tint_alpha;
    }
    if (lr.body_rim_k > ov.body_rim_k) {
        ov.body_rim_k = lr.body_rim_k;
        ov.body_rim_col = pal.pick(lr.col, lr.body_rim_pal orelse lr.pal);
    }
    ov.body_fade = @max(ov.body_fade, lr.body_fade);
    if (lr.submerge_y != 0) ov.submerge_y += lr.submerge_y;
    if (lr.body_scale != 1.0) ov.body_scale = @max(ov.body_scale, lr.body_scale);
    if (lr.body_spin != 0) ov.body_spin = lr.body_spin;
    if (lr.whirl_pose) {
        ov.whirl_pose = true;
        ov.whirl_tilt = lr.whirl_tilt;
    }
    if (lr.pet_body) |pb| {
        ov.pet_body = pb;
        ov.pet_scale = lr.pet_scale;
        ov.pet_glow = lr.pet_glow;
        ov.pet_tint_override = lr.pet_tint_override;
        ov.pet_col = pal.pick(lr.col, lr.pal);
    }
    if (lr.wall_submerge_y != 0) if (g.w.get(e, .pos)) |ps| if (k.game.map.terrain.wall(ps.p.mul(k.toM)) < 0.35) {
        ov.submerge_y = lr.wall_submerge_y;
    };
    if (lr.bounce_h > 0.01 and lr.bounce_period > 0.01) if (g.w.get(e, .hero)) |hr| if (lr.bounce_dyn_f_idx < hr.kit.dyn.f.len) {
        const arc = @sin(@mod(@max(0.0, hr.kit.dyn.f[lr.bounce_dyn_f_idx]) / lr.bounce_period, 1.0) * k.std.math.pi);
        ov.bounce_y = @max(ov.bounce_y, arc * lr.bounce_h);
        if (lr.bounce_squash > 0.01) {
            if (arc < 0.35) {
                ov.scale_y *= @max(0.28, 1.0 - (1.0 - arc / 0.35) * lr.bounce_squash);
                ov.scale_xz *= 1.0 + (1.0 - arc / 0.35) * lr.bounce_squash * 0.85;
            } else if (arc > 0.55) {
                ov.scale_y *= 1.0 + ((arc - 0.55) / 0.45) * lr.bounce_squash * 0.45;
                ov.scale_xz *= @max(0.65, 1.0 - ((arc - 0.55) / 0.45) * lr.bounce_squash * 0.45 * 0.45);
            }
        }
    };
    ov.scale_xz *= lr.body_scale_xz;
    ov.scale_y *= lr.body_scale_y;
    if (lr.pull_back_max > 0.01) if (g.w.get(e, .hero)) |hr| {
        const pb_t = if (lr.pull_back_dyn_f_idx < hr.kit.dyn.f.len) hr.kit.dyn.f[lr.pull_back_dyn_f_idx] else @max(0.0, hr.kit.dyn.channel.dur - hr.kit.dyn.channel.t);
        ov.pull_back = @max(ov.pull_back, lr.pull_back_max * k.std.math.clamp(pb_t / @max(lr.pull_back_max_t, 0.01), 0, 1));
    };
}
pub fn unitOverrides(g: *k.Game, e: k.game.Entity) UnitOverride {
    var ov: UnitOverride = .{};
    if (k.g_mgr == null) return ov;
    const eu_team = k.unitTeam(g, e);
    if (g.w.get(e, .hero)) |h| if (k.slot(h.kind)) |s| for (s.def.live_vfx) |*lr| if (!lr.on_marked_enemies and !lr.on_shielded_allies and !lr.on_buffed_allies and k.liveRuleActive(g, h, e, lr)) applyOverrideRule(&ov, g, e, s, h.kind, eu_team, lr);
    if (g.w.get(e, .buffs)) |bf| for (bf.list) |bx| {
        if (bx.kind == .none or bx.src.isNone()) continue;
        const sh = g.w.get(bx.src, .hero) orelse continue;
        const su_team = k.unitTeam(g, bx.src);
        const ss = k.slot(sh.kind) orelse continue;
        for (ss.def.live_vfx) |*lr| {
            const want_kind = k.liveBuffKind(lr) orelse continue;
            if ((lr.on_marked_enemies and su_team == eu_team) or ((lr.on_buffed_allies or lr.on_shielded_allies) and su_team != eu_team)) continue;
            if (bx.kind == want_kind and k.markValOk(lr, bx.value)) applyOverrideRule(&ov, g, e, ss, sh.kind, su_team, lr);
        }
    };
    return ov;
}
fn stackCount(val: f32, lo: u8, maxv: u8) usize {
    return k.std.math.clamp(@as(usize, @intFromFloat(@round(val))), 1, @max(maxv, lo));
}
pub fn drawMarkedEnemyExtras(v: *k.Vfx, b: k.Builder, s: *const k.zon.Slot, owner_p: k.Vec2, tgt_p: k.Vec2, lr: *const k.zon.LiveRule, buff_val: f32, col: [3]f32, col2: [3]f32, tx_opt: ?k.vfx.Tex) void {
    if (lr.stack_ring_max > 0 and !lr.stack_orbit and lr.stack_embed_prop == null) {
        const sec = k.std.math.tau / @as(f32, @floatFromInt(@max(lr.stack_ring_max, 1)));
        b.ring(tgt_p, lr.r * 1.06, 0.06, k.style.ink, 0.45);
        for (0..stackCount(buff_val, 1, lr.stack_ring_max)) |si| b.decalX(tgt_p, lr.r, lr.r, col, 0.92, .arc_band, @as(f32, @floatFromInt(si)) * sec + v.time * 0.8, sec * 0.38, 0.09, 1, 1.0, 0.78);
    }
    if (lr.stack_orbit) {
        const cur_s = stackCount(buff_val, 3, lr.stack_ring_max);
        for (0..cur_s) |si| {
            const ang = k.ringAngle(v.time * lr.stack_orbit_speed, si, cur_s);
            v.emit(.{ .kind = .glow, .n = 1, .p = k.polar3(k.at(tgt_p, lr.stack_orbit_up), ang, lr.r, @sin(ang * 2.0 + v.time) * 0.08), .life = .{ 0.05, 0.07 }, .s0 = lr.stack_orbit_size, .s1 = lr.stack_orbit_size, .col = k.k3(col, 1.2), .col2 = col2, .alpha = lr.a, .spin = lr.spin, .tex = tx_opt });
        }
    }
    if (lr.stack_embed_prop) |epk| for (0..stackCount(buff_val, 8, lr.stack_ring_max)) |si| {
        const sf: f32 = @floatFromInt(si);
        k.drawProp(b, epk, k.propMat(k.polar3(k.at(tgt_p, lr.stack_orbit_up + 0.15 * @cos(sf * 2.1)), sf * 2.3999632 + 0.45, 0.14, 0), sf * 2.3999632 + 0.45, 0.24 + 0.26 * @sin(sf * 1.7 + 0.5), lr.stack_embed_scale), col, true, 0, false);
    };
    if (lr.scent_trail) {
        const delta = tgt_p.sub(owner_p);
        const dist = delta.len();
        if (dist > 0.6) {
            const fwd2 = delta.mul(1.0 / dist);
            var prev = owner_p;
            for (0..10) |si| {
                const frac = k.stepFrac(si + 1, 10);
                const pt2 = owner_p.add(fwd2.mul(dist * frac)).add(k.Vec2.init(-fwd2.y, fwd2.x).mul(@sin(frac * k.std.math.pi * 3.0 + v.time * 3.0) * 0.65 * @sin(frac * k.std.math.pi)));
                const seg = pt2.sub(prev);
                if (seg.len() > 0.05) {
                    const sc = @mod(frac - v.time * 0.8, 1);
                    if (tx_opt) |tx| k.decalTex(b, prev.lerp(pt2, 0.5), seg.len() * 0.55, 0.24, col, 0.68, .strip, seg.angle(), 0.2, 0.07, 1, sc, 0.1, tx) else b.decalX(prev.lerp(pt2, 0.5), seg.len() * 0.55, 0.22, col, 0.72, .strip, seg.angle(), 0, 0.07, 1, sc, 0);
                }
                if ((si % 3 == 1) and tx_opt != null) v.emit(.{ .kind = .glow, .n = 1, .p = k.at(pt2, 0.25), .up = 0.7, .life = .{ 0.16, 0.28 }, .s0 = 0.22, .s1 = 0.08, .col = col, .col2 = col2, .alpha = 0.75, .tex = tx_opt });
                prev = pt2;
            }
        }
    }
    if (lr.owner_pointer) {
        const origin = if (lr.pointer_from_target) tgt_p else owner_p;
        const delta = if (lr.pointer_from_target) owner_p.sub(tgt_p) else tgt_p.sub(owner_p);
        const dist = delta.len();
        if (dist > 0.1) {
            const pp = origin.add(delta.mul(lr.pointer_dist / dist));
            if (k.plainOr(s, lr.pointer_tex, 0.4, 0, lr.toon, tx_opt)) |ptx|
                k.decalDisc(b, pp, lr.pointer_r, col, lr.a, delta.angle(), lr.add, 0.0, ptx)
            else {
                const fwd = delta.mul(1.0 / dist);
                const perp = k.Vec2.init(-fwd.y, fwd.x);
                const base2 = origin.add(fwd.mul(@max(0.25, lr.pointer_dist - lr.pointer_r * 0.45)));
                const tip2 = origin.add(fwd.mul(lr.pointer_dist + lr.pointer_r * 0.85));
                k.vfx.addQuadBand(b, base2, perp, lr.pointer_r * 0.36, k.state.gy(base2) + 0.10, tip2, perp, 0.025, k.state.gy(tip2) + 0.10, -1.0, -1.0, .{ col[0] * 1.4, col[1] * 1.4, col[2] * 1.4, lr.a });
            }
            if (lr.pointer_dark_core) b.decalX(pp, lr.pointer_r * 0.72, lr.pointer_r * 0.14, k.style.ink, 0.86, .strip, delta.angle(), 0, 0.085, 0, 0, 0);
        }
    }
}
pub fn drawSummon(g: *k.Game, b: k.Builder, se: k.game.Entity, sm: *const k.game.comp.summon.Comp, p: k.Vec2, face: f32, pose: k.anim.Pose, st: *k.anim.State, dt: f32) bool {
    const cx = k.summonCtx(g, sm) orelse return false;
    const sv = cx.sv;
    const col = cx.pal.pick(sv.col, sv.pal);
    var spose = pose;
    if (sv.instant_spawn) spose.spawn = 1.0;
    const scol = if (sv.clone_dark and sv.pal == null) k.style.vfx_pal.shadow else col;
    if (sv.clone_target and !sm.mimic_target.isNone()) {
        if (g.w.get(sm.mimic_target, .hero)) |th|
            k.drawGhostHero(b, sv.clone_fade, th.kind, scol, p, face, k.anim.heroScale(th.kind) * sv.scale, k.anim.idlePose(th.kind, spose), spose.time, spose.flash, sv.clone_tint_override)
        else if (g.w.get(sm.mimic_target, .unit)) |tu| k.anim.minion(k.faded(b, sv.clone_fade), tu.kind, tu.team, tu.empowered, p, face, spose);
    } else if (sv.owner_hero) {
        if (sv.clone_tint_override or sv.clone_dark or sv.pal != null) {
            if (st.clip) |cl| {
                st.clip_t += dt;
                if (st.clip_t >= cl.length()) st.clip = null;
            }
            k.drawGhostHero(b, sv.clone_fade, cx.kind, scol, p, face, k.anim.hero_scale * sv.scale, if (st.clip) |cl| cl.sample(st.clip_t) else k.anim.idlePose(cx.kind, spose), spose.time, spose.flash, sv.clone_tint_override);
        } else k.anim.hero(b, cx.kind, cx.team, p, face, spose, st, dt, sv.clone_fade);
    } else if (sv.prop_asset) |pa| {
        const mv = g.w.get(se, .mover);
        const at_c = g.w.get(se, .attack);
        const pitch: f32 = if (!sv.slam_hinge) 0 else if (mv != null and mv.?.stuck > 0) 0.58 * k.std.math.clamp(1.0 - mv.?.stuck / 0.50, 0, 1) else if (at_c != null and at_c.?.anim > 0.01) -1.52 * @sin(k.std.math.clamp(at_c.?.anim, 0, 1) * k.std.math.pi * 0.5) else 0.08 * @sin(spose.time * 2.4 + p.x);
        k.drawProp(b, pa, k.propMat(.init(p.x, k.state.gy(p) + sv.prop_y, -p.y), face, pitch, sv.prop_scale), col, sv.pal != null, 0, false);
    } else if (sv.body) |bd| k.anim.pet(b, bd, col, sv.scale, sv.glow, p, face, spose);
    if (sv.ring_r > 0.01) b.ring(p, sv.ring_r, 0.07, cx.pal.pickOr(sv.col, sv.ring_col, sv.ring_pal, col), 0.78);
    return true;
}
pub fn liveSummon(v: *k.Vfx, b: k.Builder, g: *k.Game, se: k.game.Entity, sm: *const k.game.comp.summon.Comp, p: k.Vec2, face: f32, dt: f32) void {
    const cx = k.summonCtx(g, sm) orelse return;
    const sv = cx.sv;
    const col = cx.pal.pick(sv.col, sv.pal);
    const col2 = cx.pal.second(sv.col, sv.col2, sv.pal2, col);
    const cpos = k.at(p, sv.up);
    if (sm.kind == .turret or sv.body == .turret or sv.body == .apex_turret) if (g.w.get(se, .attack)) |at_c| if (at_c.windup > 0) v.part1(k.at(p.add(k.Vec2.fromAngle(face).mul(0.48 * sv.scale)), 0.74 * sv.scale), 0.22 * sv.scale, k.k3(col2, 2.2));
    if (sv.shell_kind) |skind| if (k.plainTex(cx.s, sv.tex, 0.4, 0, sv.toon)) |tx| v.shellNow(b, .{ .kind = skind, .c = cpos, .r = sv.r, .h = sv.h, .dir = if (sv.spin_mesh) face + v.time * sv.spin else face, .dur = 1, .col = col, .col2 = col2, .a = 0.72, .tex = tx, .spin = if (sv.spin_mesh) sv.spin else 0, .ink = sv.ink, .rim = 1.25 }, 0.35);
    if (sv.emit_pk) |epk| v.emit(.{ .kind = epk, .n = v.rate(sv.emit_rate, dt), .p = cpos, .jitter = sv.r * 0.5, .up = 0.8, .speed = .{ 0.4, 1.4 }, .life = .{ 0.22, 0.40 }, .s0 = sv.emit_size, .s1 = sv.emit_size * 0.3, .col = cx.pal.pickOr(sv.col, sv.emit_col, sv.emit_pal, col), .col2 = col2, .alpha = 0.78, .add = sv.emit_add, .tex = if (sv.emit_tex.len > 0) k.plainTex(cx.s, sv.emit_tex, 0.3, 0.4, sv.toon) else null });
    if (sv.vision_cone) {
        const ccol = cx.pal.pickOr(sv.col, sv.cone_col, sv.cone_pal, col);
        b.decalX(p, sv.cone_r, sv.cone_r, ccol, 0.34, .cone, face, sv.cone_half, 0.06, 1, 0, 0);
        b.decalX(p, sv.cone_r, sv.cone_r, ccol, 0.82, .arc_band, face, sv.cone_half, 0.08, 1, 1.0, 0.94);
        b.decalX(p, sv.cone_r * 0.55, sv.cone_r * 0.55, ccol, 0.45, .arc_band, face, sv.cone_half, 0.07, 1, 1.0, 0.92);
    }
    b.light(k.at(p, 0.6), k.k3(col, 1.3), 3.0);
}
pub fn globalParanoia(g: *k.Game) f32 {
    if (k.g_mgr == null) return 0;
    var max_p: f32 = 0;
    var q = g.w.query(&.{ .unit, .hero });
    while (q.next()) |row| if (row.get(.unit).alive) if (k.slot(row.get(.hero).kind)) |s| for (s.def.live_vfx) |*lr| if (lr.paranoia_vignette > max_p and k.liveRuleActive(g, row.get(.hero), row.e, lr)) {
        max_p = lr.paranoia_vignette;
    };
    return k.std.math.clamp(max_p, 0, 1);
}

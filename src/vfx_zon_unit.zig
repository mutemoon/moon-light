//! `.zon` effects that change how a unit is drawn: overrides, marked-enemy extras, summons.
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

const data = game.data;
const map = game.map;
const Vec2 = math.Vec2;
const Mat4 = math.Mat4;
const Game = game.Game;
const Vfx = vfx.Vfx;
const at = vfx.at;
const k3 = vfx.k3;
const toM: f32 = 1.0 / map.unit_per_m;

const kit = @import("vfx_zon_kit.zig");
const ensureMgr = kit.ensureMgr;
const liveRuleActive = kit.liveRuleActive;
const findSummonDef = kit.findSummonDef;
const drawPropOpt = kit.drawPropOpt;

/// Does a live rule of whoever applied `kind` to `target` draw that buff itself (so the stock icon steps aside)?
fn sourceDrawsBuff(g: *Game, target: game.Entity, kind: game.comp.BuffKind, comptime drawsIt: fn (*const zon.LiveRule) bool) bool {
    const m = ensureMgr() orelse return false;
    const bf = g.w.get(target, .buffs) orelse return false;
    if (!bf.has(kind)) return false;
    for (bf.list) |x| {
        if (x.kind != kind or x.src.isNone()) continue;
        const sh = g.w.get(x.src, .hero) orelse continue;
        const s = m.ensureLoaded(sh.kind) orelse continue;
        for (s.def.live_vfx) |*lr| if (drawsIt(lr)) return true;
    }
    return false;
}

pub fn hasCustomFear(g: *Game, target: game.Entity) bool {
    return sourceDrawsBuff(g, target, .fear, struct {
        fn f(lr: *const zon.LiveRule) bool {
            return lr.on_marked_enemies and lr.when_buff == .fear;
        }
    }.f);
}

pub fn hasCustomShield(g: *Game, target: game.Entity) bool {
    return sourceDrawsBuff(g, target, .shield, struct {
        fn f(lr: *const zon.LiveRule) bool {
            return lr.on_shielded_allies or lr.when_buff == .shield;
        }
    }.f);
}

pub const UnitOverride = struct {
    freeze_pose: bool = false,
    petrify: bool = false,
    hide_body: bool = false,
    surf_y: f32 = 0,
    surf_prop: ?zon.PropKind = null,
    surf_vertical: bool = false,
    surf_tint: [3]f32 = style.vfx_pal.sand,
    body_tint: ?[3]f32 = null,
    body_tint_alpha: f32 = 1.0,
    body_rim_col: ?[3]f32 = null,
    body_rim_k: f32 = 0,
    body_fade: f32 = 0,
    submerge_y: f32 = 0,
    body_scale: f32 = 1.0,
    pet_body: ?anim.PetBody = null,
    pet_col: [3]f32 = style.moon,
    pet_scale: f32 = 0.85,
    pet_glow: f32 = 0.35,
    pet_tint_override: bool = false,
    body_spin: f32 = 0,
    whirl_pose: bool = false,
    whirl_tilt: f32 = 0,
    bounce_y: f32 = 0,
    scale_xz: f32 = 1.0,
    scale_y: f32 = 1.0,
    pull_back: f32 = 0,
};

fn applyOverrideRule(ov: *UnitOverride, g: *Game, e: game.Entity, s: *const zon.Slot, kind: data.HeroKind, team: u8, lr: *const zon.LiveRule) void {
    const pal = kit.Pal.of(s, kind, state.color(@intCast(team)));
    if (lr.freeze_pose) ov.freeze_pose = true;
    if (lr.stone_tint > 0) ov.petrify = true;
    if (lr.hide_body) ov.hide_body = true;
    if (lr.surf_y > ov.surf_y) ov.surf_y = lr.surf_y;
    if (lr.surf_prop) |sp| ov.surf_prop = sp;
    if (lr.surf_vertical) ov.surf_vertical = true;
    if (lr.surf_tint_pal) |sp_pal| ov.surf_tint = zon.palRgb(sp_pal);
    if (lr.body_tint_pal) |btp| {
        ov.body_tint = zon.palRgb(btp);
        ov.body_tint_alpha = lr.body_tint_alpha;
    }
    if (lr.body_rim_k > ov.body_rim_k) {
        ov.body_rim_k = lr.body_rim_k;
        ov.body_rim_col = pal.pick(lr.col, lr.body_rim_pal orelse lr.pal);
    }
    if (lr.body_fade > ov.body_fade) ov.body_fade = lr.body_fade;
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
    if (lr.wall_submerge_y != 0) if (g.w.get(e, .pos)) |ps| {
        if (game.map.terrain.wall(ps.p.mul(toM)) < 0.35) ov.submerge_y = lr.wall_submerge_y;
    };
    if (lr.bounce_h > 0.01 and lr.bounce_period > 0.01) if (g.w.get(e, .hero)) |hr| {
        if (lr.bounce_dyn_f_idx < hr.kit.dyn.f.len) {
            const ph = @mod(@max(0.0, hr.kit.dyn.f[lr.bounce_dyn_f_idx]) / lr.bounce_period, 1.0);
            const arc = @sin(ph * std.math.pi);
            ov.bounce_y = @max(ov.bounce_y, arc * lr.bounce_h);
            if (lr.bounce_squash > 0.01) {
                if (arc < 0.35) {
                    const sq = (1.0 - arc / 0.35) * lr.bounce_squash;
                    ov.scale_y *= @max(0.28, 1.0 - sq);
                    ov.scale_xz *= 1.0 + sq * 0.85;
                } else if (arc > 0.55) {
                    const st = ((arc - 0.55) / 0.45) * lr.bounce_squash * 0.45;
                    ov.scale_y *= 1.0 + st;
                    ov.scale_xz *= @max(0.65, 1.0 - st * 0.45);
                }
            }
        }
    };
    if (lr.body_scale_xz != 1.0) ov.scale_xz *= lr.body_scale_xz;
    if (lr.body_scale_y != 1.0) ov.scale_y *= lr.body_scale_y;
    if (lr.pull_back_max > 0.01) if (g.w.get(e, .hero)) |hr| {
        const pb_t = if (lr.pull_back_dyn_f_idx < hr.kit.dyn.f.len) hr.kit.dyn.f[lr.pull_back_dyn_f_idx] else @max(0.0, hr.kit.dyn.channel.dur - hr.kit.dyn.channel.t);
        const frac = std.math.clamp(pb_t / @max(lr.pull_back_max_t, 0.01), 0, 1);
        ov.pull_back = @max(ov.pull_back, lr.pull_back_max * frac);
    };
}

pub fn unitOverrides(g: *Game, e: game.Entity) UnitOverride {
    var ov: UnitOverride = .{};
    const m = ensureMgr() orelse return ov;
    const eu_team: u8 = if (g.w.get(e, .unit)) |eu| eu.team else 0;
    if (g.w.get(e, .hero)) |h| {
        if (m.ensureLoaded(h.kind)) |s| {
            for (s.def.live_vfx) |*lr| {
                if (lr.on_marked_enemies or lr.on_shielded_allies or lr.on_buffed_allies) continue;
                if (liveRuleActive(g, h, e, lr)) applyOverrideRule(&ov, g, e, s, h.kind, eu_team, lr);
            }
        }
    }
    if (g.w.get(e, .buffs)) |bf| {
        for (bf.list) |bx| {
            if (bx.kind == .none or bx.src.isNone()) continue;
            const sh = g.w.get(bx.src, .hero) orelse continue;
            const su_team: u8 = if (g.w.get(bx.src, .unit)) |su| su.team else 0;
            const ss = m.ensureLoaded(sh.kind) orelse continue;
            for (ss.def.live_vfx) |*lr| {
                const want_kind: game.comp.BuffKind = if (lr.on_marked_enemies)
                    (lr.when_buff orelse .stats)
                else if (lr.on_buffed_allies)
                    (lr.when_buff orelse .ms)
                else if (lr.on_shielded_allies)
                    .shield
                else
                    continue;
                if (lr.on_marked_enemies and su_team == eu_team) continue;
                if ((lr.on_buffed_allies or lr.on_shielded_allies) and su_team != eu_team) continue;
                if (bx.kind != want_kind) continue;
                if (!kit.markValOk(lr, bx.value)) continue;
                applyOverrideRule(&ov, g, e, ss, sh.kind, su_team, lr);
            }
        }
    }
    return ov;
}

pub fn drawMarkedEnemyExtras(
    v: *Vfx,
    b: Builder,
    s: *const zon.Slot,
    owner_p: Vec2,
    tgt_p: Vec2,
    lr: *const zon.LiveRule,
    buff_val: f32,
    col: [3]f32,
    col2: [3]f32,
    tx_opt: ?vfx.Tex,
) void {
    if (lr.stack_ring_max > 0 and !lr.stack_orbit and lr.stack_embed_prop == null) {
        const max_s: usize = @max(lr.stack_ring_max, 1);
        const cur_s: usize = std.math.clamp(@as(usize, @intFromFloat(@round(buff_val))), 1, max_s);
        const sec = std.math.tau / @as(f32, @floatFromInt(max_s));
        const half_arc = sec * 0.38;
        b.ring(tgt_p, lr.r * 1.06, 0.06, style.ink, 0.45);
        for (0..cur_s) |si| {
            const ang = @as(f32, @floatFromInt(si)) * sec + v.time * 0.8;
            b.decalX(tgt_p, lr.r, lr.r, col, 0.92, .arc_band, ang, half_arc, 0.09, 1, 1.0, 0.78);
        }
    }
    if (lr.stack_orbit) {
        const max_s: usize = @max(lr.stack_ring_max, 3);
        const cur_s: usize = std.math.clamp(@as(usize, @intFromFloat(@round(buff_val))), 1, max_s);
        for (0..cur_s) |si| {
            const ang = v.time * lr.stack_orbit_speed + @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(cur_s)) * std.math.tau;
            const op = at(tgt_p, lr.stack_orbit_up).add(.init(@cos(ang) * lr.r, @sin(ang * 2.0 + v.time) * 0.08, -@sin(ang) * lr.r));
            v.emit(.{
                .kind = .glow,
                .n = 1,
                .p = op,
                .life = .{ 0.05, 0.07 },
                .s0 = lr.stack_orbit_size,
                .s1 = lr.stack_orbit_size,
                .col = k3(col, 1.2),
                .col2 = col2,
                .alpha = lr.a,
                .spin = lr.spin,
                .tex = tx_opt,
            });
        }
    }
    if (lr.stack_embed_prop) |epk| {
        const max_s: usize = @max(lr.stack_ring_max, 8);
        const cur_s: usize = std.math.clamp(@as(usize, @intFromFloat(@round(buff_val))), 1, max_s);
        const sc = lr.stack_embed_scale;
        for (0..cur_s) |si| {
            const sf = @as(f32, @floatFromInt(si));
            const yaw = sf * 2.3999632 + 0.45;
            const pitch = 0.24 + 0.26 * @sin(sf * 1.7 + 0.5);
            const y_off = lr.stack_orbit_up + 0.15 * @cos(sf * 2.1);
            const ep3 = at(tgt_p, y_off).add(.init(@cos(yaw) * 0.14, 0, -@sin(yaw) * 0.14));
            drawPropOpt(b, epk, Mat4.translate(ep3.x, ep3.y, ep3.z).mul(Mat4.rotY(yaw)).mul(Mat4.rotZ(pitch)).mul(Mat4.scale(sc, sc, sc)), col, true);
        }
    }
    if (lr.scent_trail) {
        const delta = tgt_p.sub(owner_p);
        const dist = delta.len();
        if (dist > 0.6) {
            const fwd2 = delta.mul(1.0 / dist);
            const right2 = Vec2.init(-fwd2.y, fwd2.x);
            const nseg: usize = 10;
            var prev = owner_p;
            for (0..nseg) |si| {
                const frac = @as(f32, @floatFromInt(si + 1)) / @as(f32, @floatFromInt(nseg));
                const wave = @sin(frac * std.math.pi * 3.0 + v.time * 3.0) * 0.65 * @sin(frac * std.math.pi);
                const pt2 = owner_p.add(fwd2.mul(dist * frac)).add(right2.mul(wave));
                const seg = pt2.sub(prev);
                const sl = seg.len();
                if (sl > 0.05) {
                    const mid = prev.lerp(pt2, 0.5);
                    if (tx_opt) |tx| {
                        b.decalT(mid, sl * 0.55, 0.24, col, 0.68, .strip, seg.angle(), 0.2, 0.07, 1, @mod(frac - v.time * 0.8, 1), 0.1, @as(u16, tx.layer) + 1, tx.pack2());
                    } else {
                        b.decalX(mid, sl * 0.55, 0.22, col, 0.72, .strip, seg.angle(), 0, 0.07, 1, @mod(frac - v.time * 0.8, 1), 0);
                    }
                }
                if ((si % 3 == 1) and tx_opt != null) {
                    v.emit(.{ .kind = .glow, .n = 1, .p = at(pt2, 0.25), .up = 0.7, .life = .{ 0.16, 0.28 }, .s0 = 0.22, .s1 = 0.08, .col = col, .col2 = col2, .alpha = 0.75, .tex = tx_opt });
                }
                prev = pt2;
            }
        }
    }
    if (lr.owner_pointer) {
        const origin = if (lr.pointer_from_target) tgt_p else owner_p;
        const delta = if (lr.pointer_from_target) owner_p.sub(tgt_p) else tgt_p.sub(owner_p);
        const dist = delta.len();
        if (dist > 0.1) {
            const ang = delta.angle();
            const pp = origin.add(delta.mul(lr.pointer_dist / dist));
            const ptx_opt = if (lr.pointer_tex.len > 0) (kit.plainTex(s, lr.pointer_tex, 0.4, 0, lr.toon) orelse tx_opt) else tx_opt;
            if (ptx_opt) |ptx| {
                b.decalT(pp, lr.pointer_r, lr.pointer_r, col, lr.a, .disc, ang, 0.0, 0.08, lr.add, 0.0, 0.1, @as(u16, ptx.layer) + 1, ptx.pack2());
            } else {
                const fwd = delta.mul(1.0 / dist);
                const perp = Vec2.init(-fwd.y, fwd.x);
                const base2 = origin.add(fwd.mul(@max(0.25, lr.pointer_dist - lr.pointer_r * 0.45)));
                const tip2 = origin.add(fwd.mul(lr.pointer_dist + lr.pointer_r * 0.85));
                const bw = lr.pointer_r * 0.36;
                const tw: f32 = 0.025;
                const yb = state.gy(base2) + 0.10;
                const yt = state.gy(tip2) + 0.10;
                b.s.ribbons.append(b.gpa, .{
                    .a = .{ base2.x + perp.x * bw, yb, -(base2.y + perp.y * bw), -1.0 },
                    .b = .{ base2.x - perp.x * bw, yb, -(base2.y - perp.y * bw), -1.0 },
                    .c = .{ tip2.x + perp.x * tw, yt, -(tip2.y + perp.y * tw), -1.0 },
                    .d = .{ tip2.x - perp.x * tw, yt, -(tip2.y - perp.y * tw), -1.0 },
                    .color = .{ col[0] * 1.4, col[1] * 1.4, col[2] * 1.4, lr.a },
                }) catch {};
            }
            if (lr.pointer_dark_core) {
                b.decalX(pp, lr.pointer_r * 0.72, lr.pointer_r * 0.14, style.ink, 0.86, .strip, ang, 0, 0.085, 0, 0, 0);
            }
        }
    }
}

pub fn drawSummon(g: *Game, b: Builder, se: game.Entity, sm: *const game.comp.summon.Comp, p: Vec2, face: f32, pose: anim.Pose, st: *anim.State, dt: f32) bool {
    if (sm.owner.isNone()) return false;
    const sh = g.w.get(sm.owner, .hero) orelse return false;
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(sh.kind) orelse return false;
    const sv = findSummonDef(s, sm.tag) orelse return false;
    const u = g.w.get(sm.owner, .unit);
    const pal = kit.Pal.of(s, sh.kind, kit.teamColor(g, sm.owner));
    const col = pal.pick(sv.col, sv.pal);
    var spose = pose;
    if (sv.instant_spawn) spose.spawn = 1.0;
    if (sv.clone_target and !sm.mimic_target.isNone()) {
        var gb = b;
        gb.fade = sv.clone_fade;
        const scol = if (sv.clone_dark and sv.pal == null) style.vfx_pal.shadow else col;
        if (g.w.get(sm.mimic_target, .hero)) |th| {
            const sc = anim.heroScale(th.kind) * sv.scale;
            const mat = Mat4.translate(p.x, state.gy(p), -p.y).mul(Mat4.rotY(face)).mul(Mat4.scale(sc, sc, sc));
            anim.heroPosedTint(gb, th.kind, scol, mat, anim.idlePose(th.kind, spose), spose, 1, sv.clone_tint_override);
        } else if (g.w.get(sm.mimic_target, .unit)) |tu| {
            anim.minion(gb, tu.kind, tu.team, tu.empowered, p, face, spose);
        }
    } else if (sv.owner_hero) {
        if (sv.clone_tint_override or sv.clone_dark or sv.pal != null) {
            if (st.clip) |cl| {
                st.clip_t += dt;
                if (st.clip_t >= cl.length()) st.clip = null;
            }
            const rp = if (st.clip) |cl| cl.sample(st.clip_t) else anim.idlePose(sh.kind, spose);
            var gb = b;
            gb.fade = sv.clone_fade;
            const scol = if (sv.clone_dark and sv.pal == null) style.vfx_pal.shadow else col;
            const sc = anim.hero_scale * sv.scale;
            const mat = Mat4.translate(p.x, state.gy(p), -p.y).mul(Mat4.rotY(face)).mul(Mat4.scale(sc, sc, sc));
            anim.heroPosedTint(gb, sh.kind, scol, mat, rp, spose, 1, sv.clone_tint_override);
        } else {
            anim.hero(b, sh.kind, if (u) |uu| uu.team else 0, p, face, spose, st, dt, sv.clone_fade);
        }
    } else if (sv.prop_asset) |pa| {
        var pitch: f32 = 0;
        if (sv.slam_hinge) {
            const mv = g.w.get(se, .mover);
            const at_c = g.w.get(se, .attack);
            if (mv != null and mv.?.stuck > 0) {
                pitch = 0.58 * std.math.clamp(1.0 - mv.?.stuck / 0.50, 0, 1);
            } else if (at_c != null and at_c.?.anim > 0.01) {
                pitch = -1.52 * @sin(std.math.clamp(at_c.?.anim, 0, 1) * std.math.pi * 0.5);
            } else {
                pitch = 0.08 * @sin(spose.time * 2.4 + p.x);
            }
        }
        const ps = sv.prop_scale;
        const m_prop = Mat4.translate(p.x, state.gy(p) + sv.prop_y, -p.y).mul(Mat4.rotY(face)).mul(Mat4.rotZ(pitch)).mul(Mat4.scale(ps, ps, ps));
        drawPropOpt(b, pa, m_prop, col, sv.pal != null);
    } else if (sv.body) |bd| {
        anim.pet(b, bd, col, sv.scale, sv.glow, p, face, spose);
    }
    if (sv.ring_r > 0.01) {
        const rcol = pal.pickOr(sv.col, sv.ring_col, sv.ring_pal, col);
        b.ring(p, sv.ring_r, 0.07, rcol, 0.78);
    }
    return true;
}

pub fn liveSummon(v: *Vfx, b: Builder, g: *Game, se: game.Entity, sm: *const game.comp.summon.Comp, p: Vec2, face: f32, dt: f32) void {
    if (sm.owner.isNone()) return;
    const sh = g.w.get(sm.owner, .hero) orelse return;
    const m = ensureMgr() orelse return;
    const s = m.ensureLoaded(sh.kind) orelse return;
    const sv = findSummonDef(s, sm.tag) orelse return;
    const pal = kit.Pal.of(s, sh.kind, kit.teamColor(g, sm.owner));
    const col = pal.pick(sv.col, sv.pal);
    const col2 = pal.second(sv.col, sv.col2, sv.pal2, col);
    const cpos = at(p, sv.up);
    if (sm.kind == .turret or sv.body == .turret or sv.body == .apex_turret) {
        if (g.w.get(se, .attack)) |at_c| if (at_c.windup > 0) {
            const mp = at(p.add(Vec2.fromAngle(face).mul(0.48 * sv.scale)), 0.74 * sv.scale);
            v.part1(mp, 0.22 * sv.scale, k3(col2, 2.2));
        };
    }
    if (sv.shell_kind) |skind| {
        if (kit.plainTex(s, sv.tex, 0.4, 0, sv.toon)) |tx| {
            const temp_sh: vfx.Shell = .{
                .kind = skind,
                .c = cpos,
                .r = sv.r,
                .h = sv.h,
                .dir = if (sv.spin_mesh) face + v.time * sv.spin else face,
                .dur = 1,
                .col = col,
                .col2 = col2,
                .a = 0.72,
                .tex = tx,
                .spin = if (sv.spin_mesh) sv.spin else 0,
                .ink = sv.ink,
                .rim = 1.25,
            };
            vfx_mesh.draw(b, &temp_sh, 0.35, v.time);
        }
    }
    if (sv.emit_pk) |epk| {
        const etx = if (sv.emit_tex.len > 0) kit.plainTex(s, sv.emit_tex, 0.3, 0.4, sv.toon) else null;
        const ecol = pal.pickOr(sv.col, sv.emit_col, sv.emit_pal, col);
        v.emit(.{
            .kind = epk,
            .n = v.rate(sv.emit_rate, dt),
            .p = cpos,
            .jitter = sv.r * 0.5,
            .up = 0.8,
            .speed = .{ 0.4, 1.4 },
            .life = .{ 0.22, 0.40 },
            .s0 = sv.emit_size,
            .s1 = sv.emit_size * 0.3,
            .col = ecol,
            .col2 = col2,
            .alpha = 0.78,
            .add = sv.emit_add,
            .tex = etx,
        });
    }
    if (sv.vision_cone) {
        const ccol = pal.pickOr(sv.col, sv.cone_col, sv.cone_pal, col);
        b.decalX(p, sv.cone_r, sv.cone_r, ccol, 0.34, .cone, face, sv.cone_half, 0.06, 1, 0, 0);
        b.decalX(p, sv.cone_r, sv.cone_r, ccol, 0.82, .arc_band, face, sv.cone_half, 0.08, 1, 1.0, 0.94);
        b.decalX(p, sv.cone_r * 0.55, sv.cone_r * 0.55, ccol, 0.45, .arc_band, face, sv.cone_half, 0.07, 1, 1.0, 0.92);
    }
    b.light(at(p, 0.6), k3(col, 1.3), 3.0);
}

pub fn globalParanoia(g: *Game) f32 {
    const m = ensureMgr() orelse return 0;
    var max_p: f32 = 0;
    var q = g.w.query(&.{ .unit, .hero });
    while (q.next()) |row| {
        if (!row.get(.unit).alive) continue;
        const h = row.get(.hero);
        const s = m.ensureLoaded(h.kind) orelse continue;
        for (s.def.live_vfx) |*lr| {
            if (lr.paranoia_vignette > max_p and liveRuleActive(g, h, row.e, lr)) {
                max_p = lr.paranoia_vignette;
            }
        }
    }
    return std.math.clamp(max_p, 0, 1);
}

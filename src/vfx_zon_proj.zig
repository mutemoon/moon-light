//! `.zon` projectiles and tethers.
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
const findOrInitProjTrail = kit.findOrInitProjTrail;
const ensureMgr = kit.ensureMgr;
const heroPrimary = kit.heroPrimary;
const drawSegmentRibbon = kit.drawSegmentRibbon;
const slotPoint = kit.slotPoint;
const matchAbility = kit.matchAbility;
const drawPropOpt = kit.drawPropOpt;
const unitOverrides = zon_unit.unitOverrides;

pub fn projectile(v: *Vfx, b: Builder, g: *Game, proj_e: game.Entity, pr: *const game.comp.Projectile, w_in: Vec3, p: Vec2, face: f32, h_fly_in: f32, prog: f32) bool {
    const sh = g.w.get(pr.src, .hero) orelse return false;
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(sh.kind) orelse return false;
    const d = data.hero(sh.kind);
    const hue = heroPrimary(s, sh.kind);
    const slot: usize = if (pr.vfx_slot < 4) pr.vfx_slot else blk: {
        const ab = pr.ability orelse return false;
        break :blk matchAbility(d, ab.name).slot;
    };
    const sk = &s.def.skills[slot];
    const pv = if (pr.vfx_variant > 0 and pr.vfx_variant - 1 < sk.proj_variants.len) sk.proj_variants[pr.vfx_variant - 1] else (sk.proj orelse return false);
    const arc_lift: f32 = if (pr.arc_h > 0 and pr.max_range > 1.0)
        pr.arc_h * 4.0 * prog * (1.0 - prog)
    else
        0;
    const h_fly: f32 = if (pv.fly_h) |fh| fh + arc_lift else h_fly_in;
    const w = if (pv.fly_h != null) at(p, h_fly) else w_in;
    const pal: kit.Pal = .{ .hue = hue, .accent = zon.palRgb(s.def.accent), .team = state.color(@intCast(pr.team)) };
    const col = k3(pal.pick(pv.col, pv.pal), pv.k / 1.25);
    const col2 = pal.second(pv.col, pv.col2, pv.pal2, col);
    const tx = zon.resolveTex(s, pv.tex, pv.flow, 0, pv.toon, pv.mask, .{ 1.2, 0.4 }, 1.6, pv.distort) orelse return false;
    const sz_scale = if (pv.scale_from_proj_size) @max(pr.size * toM / @max(pv.r, 0.25), 0.2) else 1.0;
    const eff_r = if (pv.scale_from_proj_size) pr.size * toM else pv.r;
    if (pv.render_victim_mesh and pr.has_victim_mesh) {
        var vb = b;
        vb.fade = 0.06;
        if (pr.victim_hero < data.hero_count) {
            const vk: data.HeroKind = @enumFromInt(pr.victim_hero);
            const vsc = anim.heroScale(vk) * 0.92;
            const vmat = Mat4.translate(w.x, w.y, w.z).mul(Mat4.rotY(face)).mul(Mat4.rotZ(std.math.pi * 0.42)).mul(Mat4.scale(vsc, vsc, vsc));
            anim.heroPosed(vb, vk, state.color(@intCast(pr.victim_team)), vmat, anim.idlePose(vk, .{}), .{}, 1);
        } else {
            const vmat = Mat4.translate(w.x, w.y, w.z).mul(Mat4.rotY(face)).mul(Mat4.scale(0.85, 0.85, 0.85));
            vb.propTinted(.critter, vmat, state.color(@intCast(pr.victim_team)));
        }
    }
    if (pv.prop_asset) |pa| {
        const pitch: f32 = if (pv.prop_tumble and pv.spin != 0)
            -v.time * pv.spin
        else if (pv.pitch_to_vel and pr.max_range > 1.0) blk: {
            const dy = pr.arc_h * 4.0 * (1.0 - 2.0 * prog);
            break :blk std.math.atan2(dy, @max(pr.max_range * toM, 1.0)) - std.math.pi * 0.5;
        } else 0;
        const ps = pv.prop_scale * sz_scale;
        const pm = Mat4.translate(w.x, w.y, w.z).mul(Mat4.rotY(face)).mul(Mat4.rotZ(pitch)).mul(Mat4.scale(ps, ps, ps));
        if (pv.prop_glow > 0.01) b.propGlow(pa.toAsset(), pm, col, pv.prop_glow) else drawPropOpt(b, pa, pm, col, pv.pal != null);
    } else if (pv.shell_kind) |skind| {
        const temp_sh: vfx.Shell = .{
            .kind = skind,
            .c = if (!pv.follow_arc and (skind == .tornado or skind == .pillar)) at(p, 0) else if (pv.follow_arc and skind == .pillar) w.add(.init(0, -pv.h * 0.5, 0)) else w,
            .r = eff_r,
            .h = pv.h,
            .dir = if (skind == .flat_quad) face + v.time * pv.spin else face,
            .ground_rest = pv.ground_rest,
            .pitch_roll = if (pv.roll_speed != 0) v.time * pv.roll_speed else 0,
            .dur = 1,
            .col = col,
            .col2 = col2,
            .a = pv.a,
            .tex = tx,
            .spin = if (skind == .flat_quad) 0 else pv.spin,
            .ink = pv.ink,
            .dark_core = pv.dark_core,
            .rim = 1.2,
        };
        vfx_mesh.draw(b, &temp_sh, 0.35, v.time);
    } else {
        v.emit(.{
            .kind = .glow,
            .n = 1,
            .p = w,
            .life = .{ 0.025, 0.035 },
            .s0 = eff_r * 2.4,
            .s1 = eff_r * 2.4,
            .col = k3(col, pv.k),
            .col2 = col2,
            .alpha = pv.a,
            .add = pv.add,
            .rot = pv.fixed_rot orelse (if (pv.spin != 0) @mod(v.time * pv.spin, std.math.tau) else 0),
            .spin = 0,
            .tex = tx,
        });
    }
    if (pv.emit_pk) |epk| {
        const etx = if (pv.emit_tex.len > 0) kit.plainTex(s, pv.emit_tex, 0.3, 0.5, pv.toon) else null;
        const cnt: usize = @max(pv.emit_count, 1);
        const s0 = if (pv.emit_size > 0.01) pv.emit_size else @min(pv.r * 0.45, 0.32);
        const eadd = pv.emit_add orelse pv.add;
        const perp = Vec3.init(-@sin(face), 0, -@cos(face));
        for (0..cnt) |_| {
            const ep_off = if (pv.emit_span > 0.01) perp.mul((v.rnd() * 2.0 - 1.0) * pv.emit_span) else Vec3{};
            v.emit(.{
                .kind = epk,
                .n = 1,
                .p = w.add(ep_off),
                .jitter = pv.r * 0.35,
                .dir = dir3(face + std.math.pi),
                .speed = .{ 1.0, 2.8 },
                .spread = 0.5,
                .life = .{ 0.16, 0.30 },
                .s0 = s0,
                .s1 = s0 * 0.25,
                .col = col,
                .col2 = col2,
                .alpha = 0.78,
                .add = eadd,
                .tex = etx,
            });
        }
    }
    if (pv.curve_trail) {
        const tr = findOrInitProjTrail(proj_e, p, v.time);
        if (tr.npts == 0 or tr.pts[tr.npts - 1].dist(w) >= 0.16) {
            if (tr.npts >= 16) {
                for (0..15) |si| tr.pts[si] = tr.pts[si + 1];
                tr.pts[15] = w;
            } else {
                tr.pts[tr.npts] = w;
                tr.npts += 1;
            }
        }
        var poly: [17]Vec3 = undefined;
        var n_poly: usize = tr.npts;
        if (n_poly > 0) @memcpy(poly[0..n_poly], tr.pts[0..n_poly]);
        if (n_poly == 0 or poly[n_poly - 1].dist(w) > 0.02) {
            poly[n_poly] = w;
            n_poly += 1;
        }
        if (n_poly >= 2) {
            const tcol = pal.pickOr(pv.col, pv.trail_col, pv.trail_pal, col);
            const tcol2 = pal.pickOr(pv.col, pv.trail_col2, pv.trail_pal2, style.moon);
            const inv_den = 1.0 / @as(f32, @floatFromInt(n_poly - 1));
            for (0..n_poly - 1) |si| {
                const f0 = @as(f32, @floatFromInt(si)) * inv_den;
                const f1 = @as(f32, @floatFromInt(si + 1)) * inv_den;
                const age0 = 1.0 - f0;
                const age1 = 1.0 - f1;
                const p0 = poly[si];
                const p1 = poly[si + 1];
                const dx = p1.x - p0.x;
                const dz = p1.z - p0.z;
                const dlen = @sqrt(dx * dx + dz * dz);
                const side = if (dlen > 1e-4) Vec3.init(-dz / dlen, 0, dx / dlen) else Vec3.init(0, 0, 1);
                const hw0 = pv.trail_w * 0.5 * (0.12 + 0.88 * f0);
                const hw1 = pv.trail_w * 0.5 * (0.12 + 0.88 * f1);
                const a0 = p0.add(side.mul(hw0));
                const b0 = p0.sub(side.mul(hw0));
                const c0 = p1.add(side.mul(hw1));
                const d0 = p1.sub(side.mul(hw1));
                b.s.ribbons.append(b.gpa, .{
                    .a = .{ a0.x, a0.y, a0.z, age0 },
                    .b = .{ b0.x, b0.y, b0.z, age0 },
                    .c = .{ c0.x, c0.y, c0.z, age1 },
                    .d = .{ d0.x, d0.y, d0.z, age1 },
                    .color = .{ tcol[0], tcol[1], tcol[2], pv.a * 0.92 },
                }) catch {};
                const ca0 = p0.add(side.mul(hw0 * 0.42));
                const cb0 = p0.sub(side.mul(hw0 * 0.42));
                const cc0 = p1.add(side.mul(hw1 * 0.42));
                const cd0 = p1.sub(side.mul(hw1 * 0.42));
                b.s.ribbons.append(b.gpa, .{
                    .a = .{ ca0.x, ca0.y, ca0.z, age0 },
                    .b = .{ cb0.x, cb0.y, cb0.z, age0 },
                    .c = .{ cc0.x, cc0.y, cc0.z, age1 },
                    .d = .{ cd0.x, cd0.y, cd0.z, age1 },
                    .color = .{ tcol2[0] * 1.45, tcol2[1] * 1.45, tcol2[2] * 1.45, pv.a },
                }) catch {};
                b.s.ribbons.append(b.gpa, .{
                    .a = .{ p0.x, p0.y + hw0 * 0.65, p0.z, age0 },
                    .b = .{ p0.x, p0.y - hw0 * 0.65, p0.z, age0 },
                    .c = .{ p1.x, p1.y + hw1 * 0.65, p1.z, age1 },
                    .d = .{ p1.x, p1.y - hw1 * 0.65, p1.z, age1 },
                    .color = .{ tcol[0], tcol[1], tcol[2], pv.a * 0.72 },
                }) catch {};
            }
        }
    }
    if (pv.trail_strip) {
        const tcol = pal.pickOr(pv.col, pv.trail_col, pv.trail_pal, col);
        b.decalX(p.sub(Vec2.fromAngle(face).mul(pv.trail_l * 0.7)), pv.trail_l, pv.trail_w, tcol, 0.9, .trail, face, 0, h_fly, pv.trail_add, 0, 2);
    }
    if (pv.target_tex.len > 0 and !pr.target.isNone()) if (g.w.get(pr.target, .pos)) |tp| {
        if (kit.plainTex(s, pv.target_tex, 0.3, 0, pv.toon)) |ttx| {
            const tpm = tp.p.mul(toM);
            const tcol = pal.pick(pv.target_col, pv.pal);
            b.decalT(tpm, pv.target_r, pv.target_r, tcol, 0.85, .disc, @mod(v.time * pv.target_spin, std.math.tau), 0.25, 0.08, 1, @mod(v.time, 1), 0.1, @as(u16, ttx.layer) + 1, ttx.pack2());
            b.ring(tpm, pv.target_r * 0.94, 0.09, tcol, 0.90);
        }
    };
    if (pv.step_dist > 0) {
        const tr = findOrInitProjTrail(proj_e, p, v.time);
        if (p.dist(tr.last_p) >= pv.step_dist) {
            const prev_p = tr.last_p;
            tr.last_p = p;
            tr.steps += 1;
            const scol = pal.pickOr(pv.col, pv.step_col, pv.step_pal, col);
            if (pv.step_fissure) {
                const seg = p.sub(prev_p);
                const sl = seg.len();
                const sa = if (sl > 0.02) seg.angle() else face;
                const mid = prev_p.lerp(p, 0.5);
                v.mark(.{ .p = mid, .r = @max(sl * 0.58, pv.step_r * 0.6), .ry = pv.step_r * 0.48, .rot = sa, .dur = pv.step_dur, .col = style.ink, .a = 0.85, .add = 0, .kind = .strip, .ramp = &vfx.ramp.mark });
                v.mark(.{ .p = mid, .r = @max(sl * 0.56, pv.step_r * 0.55), .ry = pv.step_r * 0.22, .rot = sa, .dur = pv.step_dur * 0.9, .col = scol, .col2 = col2, .a = 0.95, .add = 1, .kind = .strip, .ramp = &vfx.ramp.strike });
            } else {
                const stx = if (pv.step_tex.len > 0) (kit.plainTex(s, pv.step_tex, 0.5, 0.4, pv.toon) orelse tx) else tx;
                const sh_h = pv.step_h * (0.75 + 0.14 * @as(f32, @floatFromInt(@min(tr.steps, 4))));
                v.mark(.{
                    .p = p,
                    .r = pv.step_r * 1.15,
                    .ry = pv.step_r * 1.15,
                    .dur = pv.step_dur * 1.25,
                    .col = style.ink,
                    .col2 = col2,
                    .a = 0.72,
                    .kind = .scorch,
                    .ramp = &vfx.ramp.mark,
                });
                v.shell(.{
                    .kind = pv.step_shell,
                    .c = at(p, 0),
                    .r = pv.step_r,
                    .h = sh_h,
                    .dir = face,
                    .dur = pv.step_dur,
                    .col = scol,
                    .col2 = col2,
                    .a = 0.92,
                    .tex = stx,
                    .ramp = &vfx.ramp.strike,
                    .s0 = 0.55,
                    .ink = pv.ink,
                    .dark_core = pv.dark_core,
                    .rim = 1.3,
                });
                v.emit(.{
                    .kind = .spark,
                    .n = 8,
                    .p = at(p, 0.4),
                    .jitter = pv.step_r * 0.45,
                    .up = 4.2,
                    .speed = .{ 1.5, 4.0 },
                    .grav = 6.0,
                    .life = .{ 0.25, 0.48 },
                    .s0 = 0.24,
                    .s1 = 0.08,
                    .col = scol,
                    .col2 = col2,
                    .tex = stx,
                });
            }
        }
    }
    if (pv.tether_to_src) {
        if (g.w.get(pr.src, .pos)) |sp| {
            const src_m = sp.p.mul(toM);
            if (p.dist(src_m) > 0.15) {
                const ttx = if (pv.tether_tex.len > 0) (zon.resolveTex(s, pv.tether_tex, 0.8, 0, pv.toon, pv.tether_mask, .{ 1.2, 0.4 }, 1.6, pv.distort) orelse tx) else tx;
                const src3 = slotPoint(v, pv.tether_src_pt, src_m, sp.face, pr.src, 0, 0, 0);
                const r_chain = if (pv.tether_r > 0) pv.tether_r else std.math.clamp(pv.r * 0.45, 0.12, 0.36);
                const tcol = pal.pickOr(pv.col, pv.tether_col, pv.tether_pal, col);
                drawSegmentRibbon(b, src3, w, r_chain, tcol, 0.88, ttx, v.time * 4.5, 0.25, if (pv.ink) -0.35 else 0.35, 0);
                if (pv.tether_dark) {
                    drawSegmentRibbon(b, src3, w, r_chain * 0.42, style.ink, 0.90, ttx, v.time * 4.5, 0.25, -0.25, 0);
                } else {
                    drawSegmentRibbon(b, src3, w, r_chain * 0.40, k3(style.moon, 1.35), 0.92, ttx, v.time * 4.5, 0.25, 0.20, 0);
                }
            }
        }
    }
    b.light(w, k3(col, 2.0), 5.0);
    return true;
}

pub fn renderTether(
    s: *const zon.Slot,
    v: *Vfx,
    b: Builder,
    g: *Game,
    f: *const game.field.Field,
    tv: zon.TetherVfx,
    pal: kit.Pal,
) bool {
    const tx = zon.resolveTex(s, tv.tex, 0.8, 0, tv.toon, tv.mask, tv.scroll, tv.mscale, tv.distort) orelse return false;
    const p = f.p.mul(toM);
    const op2 = if (g.w.get(f.owner, .pos)) |po| po.p.mul(toM) else p;
    const o_face = if (g.w.get(f.owner, .pos)) |po| po.face else 0;
    const src3 = if (tv.use_field_origin or !f.anchor_ent.isNone()) blk: {
        const anchor_p2 = if (!f.anchor_ent.isNone()) (if (g.w.get(f.anchor_ent, .pos)) |ap| ap.p.mul(toM) else p) else p;
        break :blk at(anchor_p2, tv.src_y);
    } else slotPoint(v, tv.src_pt, op2, o_face, f.owner, 0, 0, 0);
    const tp2 = if (!f.target.isNone()) (if (g.w.get(f.target, .pos)) |pt| pt.p.mul(toM) else f.p2.mul(toM)) else f.p2.mul(toM);
    const raw_dst3 = at(tp2, tv.dst_y);
    if (src3.dist(raw_dst3) <= 0.1) return true;

    const u = std.math.clamp(1.0 - f.left / @max(f.dur, 0.01), 0, 1);
    const prog_u: f32 = if (tv.progress_dyn_u_idx < 4) blk: {
        if (g.w.get(f.owner, .hero)) |oh| {
            break :blk std.math.clamp(@as(f32, @floatFromInt(oh.kit.dyn.u[tv.progress_dyn_u_idx])) / @max(tv.progress_dyn_u_max, 1.0), 0, 1);
        }
        break :blk u;
    } else u;
    const f2 = Vec2.fromAngle(o_face);
    const r2 = Vec2.init(f2.y, -f2.x);
    const pb_off = if (!tv.use_field_origin) unitOverrides(g, f.owner).pull_back else 0;
    const pb_v = Vec3.init(f2.x * pb_off, 0, -f2.y * pb_off);
    const eff_src3 = src3.sub(pb_v);
    const base_dst3 = if (tv.extend_over_life) eff_src3.add(raw_dst3.sub(eff_src3).mul(std.math.clamp(u * 1.15, 0.06, 1.0))) else raw_dst3;
    const sep_v = if (tv.dst_sep > 0.01 and tv.twin_src_pt != null) Vec3.init(r2.x * tv.dst_sep, 0, -r2.y * tv.dst_sep) else Vec3{};
    const dst3 = base_dst3.add(sep_v);
    const dst3_b = base_dst3.sub(sep_v);
    const c1 = k3(pal.pick(tv.col, tv.pal), tv.k);
    const c2 = if (tv.col2 != null or tv.pal2 != null) k3(pal.pick(tv.col2 orelse tv.col, tv.pal2), tv.k) else c1;
    const c3 = if (tv.col3 != null or tv.pal3 != null) k3(pal.pick(tv.col3 orelse tv.col2 orelse tv.col, tv.pal3), tv.k) else c2;
    const col = if (prog_u < 0.5) vfx.m3(c1, c2, prog_u * 2.0) else vfx.m3(c2, c3, (prog_u - 0.5) * 2.0);
    const t_w = tv.r * (1.0 + if (tv.progress_dyn_u_idx < 4) 0.35 * prog_u else 0);
    const scr = if (tv.scroll_speed != 0) tv.scroll_speed else 4.5;
    const dir_scroll = if (tv.reverse_flow) -v.time * scr else v.time * scr;
    const outer_rim: f32 = if (tv.ink) -0.35 else 0.35;

    drawSegmentRibbon(b, eff_src3, dst3, t_w, col, 0.90, tx, dir_scroll, u, outer_rim, 0);
    if (!tv.dark_core) {
        drawSegmentRibbon(b, eff_src3, dst3, t_w * 0.42, k3(style.moon, tv.core_k), 0.95, tx, dir_scroll, u, 0.20, 0);
    } else {
        drawSegmentRibbon(b, eff_src3, dst3, t_w * 0.42, style.ink, 0.92, tx, dir_scroll, u, -0.25, 0);
    }
    if (tv.twin_src_pt) |tpt| {
        const src3_b = slotPoint(v, tpt, op2, o_face, f.owner, 0, 0, 0).sub(pb_v);
        if (src3_b.dist(dst3_b) > 0.1) {
            drawSegmentRibbon(b, src3_b, dst3_b, t_w * 0.85, col, 0.88, tx, dir_scroll, u, outer_rim, 0);
            if (!tv.dark_core) {
                drawSegmentRibbon(b, src3_b, dst3_b, t_w * 0.36, k3(style.moon, tv.core_k), 0.92, tx, dir_scroll, u, 0.20, 0);
            } else {
                drawSegmentRibbon(b, src3_b, dst3_b, t_w * 0.36, style.ink, 0.88, tx, dir_scroll, u, -0.25, 0);
            }
        }
    }
    if (tv.src_tip_pal) |stp| {
        const tcol = k3(zon.palRgb(stp), 1.35);
        v.emit(.{ .kind = .glow, .n = 1, .p = eff_src3, .life = .{ 0.025, 0.032 }, .s0 = t_w * 2.2, .s1 = t_w * 2.2, .col = tcol, .col2 = col, .alpha = 0.92, .add = 1.0 });
    }
    if (tv.endpoint_rings) {
        b.ring(op2, 0.55, 0.08, col, 0.85);
        b.ring(tp2, 0.65, 0.09, col, 0.90);
    }
    if (tv.emit_tex.len > 0) {
        if (kit.plainTex(s, tv.emit_tex, 0.3, 0.4, tv.toon)) |etx| {
            const frac = @mod(v.time * 1.8, 1.0);
            const wp = if (tv.reverse_flow) dst3.add(src3.sub(dst3).mul(frac)) else src3.add(dst3.sub(src3).mul(frac));
            v.emit(.{ .kind = .glow, .n = 1, .p = wp, .life = .{ 0.14, 0.24 }, .s0 = tv.r * 1.4, .s1 = tv.r * 0.5, .col = col, .col2 = c2, .alpha = 0.85, .tex = etx });
        }
    }
    b.light(src3.add(dst3).mul(0.5), k3(col, 1.8), 4.5);
    return true;
}

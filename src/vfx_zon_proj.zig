const k = @import("vfx_zon_kit.zig");
const zon_unit = @import("vfx_zon_unit.zig");

pub fn projectile(v: *k.Vfx, b: k.Builder, g: *k.Game, proj_e: k.game.Entity, pr: *const k.game.comp.Projectile, w_in: k.Vec3, p: k.Vec2, face: f32, h_fly_in: f32, prog: f32) bool {
    const cx = k.slotCtx(g, pr.src, @intCast(pr.team)) orelse return false;
    const slot: usize = if (pr.vfx_slot < 4) pr.vfx_slot else k.matchAbility(k.data.hero(cx.kind), (pr.ability orelse return false).name).slot;
    const sk = &cx.s.def.skills[slot];
    const pv = if (pr.vfx_variant > 0 and pr.vfx_variant - 1 < sk.proj_variants.len) sk.proj_variants[pr.vfx_variant - 1] else (sk.proj orelse return false);
    const h_fly: f32 = if (pv.fly_h) |fh| fh + (if (pr.arc_h > 0 and pr.max_range > 1.0) pr.arc_h * 4.0 * prog * (1.0 - prog) else 0) else h_fly_in;
    const w = if (pv.fly_h != null) k.at(p, h_fly) else w_in;
    const col = k.k3(cx.pal.pick(pv.col, pv.pal), pv.k / 1.25);
    const col2 = cx.pal.second(pv.col, pv.col2, pv.pal2, col);
    const tx = k.zon.resolveTex(cx.s, pv.tex, pv.flow, 0, pv.toon, pv.mask, .{ 1.2, 0.4 }, 1.6, pv.distort) orelse return false;
    const eff_r = if (pv.scale_from_proj_size) pr.size * k.toM else pv.r;
    if (pv.render_victim_mesh and pr.has_victim_mesh) {
        const vb = k.faded(b, 0.06);
        if (pr.victim_hero < k.data.hero_count) {
            const vk: k.data.HeroKind = @fromBackingInt(@intCast(pr.victim_hero));
            k.anim.heroPosed(vb, vk, k.state.color(@intCast(pr.victim_team)), k.propMat(w, face, k.std.math.pi * 0.42, k.anim.heroScale(vk) * 0.92), k.anim.idlePose(vk, .{}), .{}, 1);
        } else vb.propTinted(.critter, k.propMat(w, face, 0, 0.85), k.state.color(@intCast(pr.victim_team)));
    }
    if (pv.prop_asset) |pa| {
        const pitch: f32 = if (pv.prop_tumble and pv.spin != 0) -v.time * pv.spin else if (pv.pitch_to_vel and pr.max_range > 1.0) k.std.math.atan2(pr.arc_h * 4.0 * (1.0 - 2.0 * prog), @max(pr.max_range * k.toM, 1.0)) - k.std.math.pi * 0.5 else 0;
        k.drawProp(b, pa, k.propMat(w, face, pitch, pv.prop_scale * (if (pv.scale_from_proj_size) @max(pr.size * k.toM / @max(pv.r, 0.25), 0.2) else 1.0)), col, pv.pal != null, pv.prop_glow, false);
    } else if (pv.shell_kind) |skind|
        v.shellNow(b, .{ .kind = skind, .c = if (!pv.follow_arc and (skind == .tornado or skind == .pillar)) k.at(p, 0) else if (pv.follow_arc and skind == .pillar) w.add(.init(0, -pv.h * 0.5, 0)) else w, .r = eff_r, .h = pv.h, .dir = if (skind == .flat_quad) face + v.time * pv.spin else face, .ground_rest = pv.ground_rest, .pitch_roll = if (pv.roll_speed != 0) v.time * pv.roll_speed else 0, .dur = 1, .col = col, .col2 = col2, .a = pv.a, .tex = tx, .spin = if (skind == .flat_quad) 0 else pv.spin, .ink = pv.ink, .dark_core = pv.dark_core, .rim = 1.2 }, 0.35)
    else
        v.emit(.{ .kind = .glow, .n = 1, .p = w, .life = .{ 0.025, 0.035 }, .s0 = eff_r * 2.4, .s1 = eff_r * 2.4, .col = k.k3(col, pv.k), .col2 = col2, .alpha = pv.a, .add = pv.add, .rot = pv.fixed_rot orelse (if (pv.spin != 0) @mod(v.time * pv.spin, k.std.math.tau) else 0), .tex = tx });
    if (pv.emit_pk) |epk| {
        const etx = if (pv.emit_tex.len > 0) k.plainTex(cx.s, pv.emit_tex, 0.3, 0.5, pv.toon) else null;
        const s0 = if (pv.emit_size > 0.01) pv.emit_size else @min(pv.r * 0.45, 0.32);
        const perp = k.Vec3.init(-@sin(face), 0, -@cos(face));
        for (0..@max(pv.emit_count, 1)) |_| v.emit(.{ .kind = epk, .n = 1, .p = w.add(if (pv.emit_span > 0.01) perp.mul((v.rnd() * 2.0 - 1.0) * pv.emit_span) else k.Vec3{}), .jitter = pv.r * 0.35, .dir = k.dir3(face + k.std.math.pi), .speed = .{ 1.0, 2.8 }, .spread = 0.5, .life = .{ 0.16, 0.30 }, .s0 = s0, .s1 = s0 * 0.25, .col = col, .col2 = col2, .alpha = 0.78, .add = pv.emit_add orelse pv.add, .tex = etx });
    }
    if (pv.curve_trail) {
        const tr = k.findOrInitProjTrail(proj_e, p, v.time);
        if (tr.npts == 0 or tr.pts[tr.npts - 1].dist(w) >= 0.16) {
            if (tr.npts == 16) k.std.mem.copyForwards(k.Vec3, tr.pts[0..15], tr.pts[1..16]);
            tr.pts[@min(tr.npts, 15)] = w;
            tr.npts = @min(tr.npts + 1, 16);
        }
        var poly: [17]k.Vec3 = undefined;
        @memcpy(poly[0..tr.npts], tr.pts[0..tr.npts]);
        var n_poly: usize = tr.npts;
        if (n_poly == 0 or poly[n_poly - 1].dist(w) > 0.02) {
            poly[n_poly] = w;
            n_poly += 1;
        }
        if (n_poly >= 2) {
            const tcol = cx.pal.pickOr(pv.col, pv.trail_col, pv.trail_pal, col);
            const tcol2 = cx.pal.pickOr(pv.col, pv.trail_col2, pv.trail_pal2, k.style.moon);
            for (0..n_poly - 1) |si| {
                const f0 = k.stepFrac(si, n_poly - 1);
                const f1 = k.stepFrac(si + 1, n_poly - 1);
                const p0 = poly[si];
                const p1 = poly[si + 1];
                const dlen = @sqrt((p1.x - p0.x) * (p1.x - p0.x) + (p1.z - p0.z) * (p1.z - p0.z));
                const side = if (dlen > 1e-4) k.Vec3.init(-(p1.z - p0.z) / dlen, 0, (p1.x - p0.x) / dlen) else k.Vec3.init(0, 0, 1);
                const hw0 = pv.trail_w * 0.5 * (0.12 + 0.88 * f0);
                const hw1 = pv.trail_w * 0.5 * (0.12 + 0.88 * f1);
                inline for (.{ .{ side.mul(hw0), side.mul(hw1), tcol, pv.a * 0.92 }, .{ side.mul(hw0 * 0.42), side.mul(hw1 * 0.42), k.k3(tcol2, 1.45), pv.a }, .{ k.Vec3.init(0, hw0 * 0.65, 0), k.Vec3.init(0, hw1 * 0.65, 0), tcol, pv.a * 0.72 } }) |rb|
                    k.vfx.addQuadRibbon(b, p0.add(rb[0]), p0.sub(rb[0]), p1.add(rb[1]), p1.sub(rb[1]), 1.0 - f0, 1.0 - f1, .{ rb[2][0], rb[2][1], rb[2][2], rb[3] });
            }
        }
    }
    if (pv.trail_strip) b.decalX(p.sub(k.Vec2.fromAngle(face).mul(pv.trail_l * 0.7)), pv.trail_l, pv.trail_w, cx.pal.pickOr(pv.col, pv.trail_col, pv.trail_pal, col), 0.9, .trail, face, 0, h_fly, pv.trail_add, 0, 2);
    if (pv.target_tex.len > 0 and !pr.target.isNone()) if (g.w.get(pr.target, .pos)) |tp| if (k.plainTex(cx.s, pv.target_tex, 0.3, 0, pv.toon)) |ttx| {
        const tpm = tp.p.mul(k.toM);
        const tcol = cx.pal.pick(pv.target_col, pv.pal);
        k.decalDisc(b, tpm, pv.target_r, tcol, 0.85, @mod(v.time * pv.target_spin, k.std.math.tau), 1, @mod(v.time, 1), ttx);
        b.ring(tpm, pv.target_r * 0.94, 0.09, tcol, 0.90);
    };
    if (pv.step_dist > 0) {
        const tr = k.findOrInitProjTrail(proj_e, p, v.time);
        if (p.dist(tr.last_p) >= pv.step_dist) {
            const prev_p = tr.last_p;
            tr.last_p = p;
            tr.steps += 1;
            const scol = cx.pal.pickOr(pv.col, pv.step_col, pv.step_pal, col);
            if (pv.step_fissure) {
                const seg = p.sub(prev_p);
                const sl = seg.len();
                const sa = if (sl > 0.02) seg.angle() else face;
                const mid = prev_p.lerp(p, 0.5);
                v.mark(.{ .p = mid, .r = @max(sl * 0.58, pv.step_r * 0.6), .ry = pv.step_r * 0.48, .rot = sa, .dur = pv.step_dur, .col = k.style.ink, .a = 0.85, .add = 0, .kind = .strip, .ramp = &k.vfx.ramp.mark });
                v.mark(.{ .p = mid, .r = @max(sl * 0.56, pv.step_r * 0.55), .ry = pv.step_r * 0.22, .rot = sa, .dur = pv.step_dur * 0.9, .col = scol, .col2 = col2, .a = 0.95, .add = 1, .kind = .strip, .ramp = &k.vfx.ramp.strike });
            } else {
                const stx = k.plainOr(cx.s, pv.step_tex, 0.5, 0.4, pv.toon, tx).?;
                v.mark(.{ .p = p, .r = pv.step_r * 1.15, .ry = pv.step_r * 1.15, .dur = pv.step_dur * 1.25, .col = k.style.ink, .col2 = col2, .a = 0.72, .kind = .scorch, .ramp = &k.vfx.ramp.mark });
                v.shell(.{ .kind = pv.step_shell, .c = k.at(p, 0), .r = pv.step_r, .h = pv.step_h * (0.75 + 0.14 * @as(f32, @floatFromInt(@min(tr.steps, 4)))), .dir = face, .dur = pv.step_dur, .col = scol, .col2 = col2, .a = 0.92, .tex = stx, .ramp = &k.vfx.ramp.strike, .s0 = 0.55, .ink = pv.ink, .dark_core = pv.dark_core, .rim = 1.3 });
                v.emit(.{ .kind = .spark, .n = 8, .p = k.at(p, 0.4), .jitter = pv.step_r * 0.45, .up = 4.2, .speed = .{ 1.5, 4.0 }, .grav = 6.0, .life = .{ 0.25, 0.48 }, .s0 = 0.24, .s1 = 0.08, .col = scol, .col2 = col2, .tex = stx });
            }
        }
    }
    if (pv.tether_to_src) if (g.w.get(pr.src, .pos)) |sp| if (p.dist(sp.p.mul(k.toM)) > 0.15) {
        const ttx = if (pv.tether_tex.len > 0) (k.zon.resolveTex(cx.s, pv.tether_tex, 0.8, 0, pv.toon, pv.tether_mask, .{ 1.2, 0.4 }, 1.6, pv.distort) orelse tx) else tx;
        k.drawDualRibbon(b, k.slotPoint(v, pv.tether_src_pt, sp.p.mul(k.toM), sp.face, pr.src, 0, 0, 0), w, if (pv.tether_r > 0) pv.tether_r else k.std.math.clamp(pv.r * 0.45, 0.12, 0.36), cx.pal.pickOr(pv.col, pv.tether_col, pv.tether_pal, col), 0.88, ttx, v.time * 4.5, 0.25, pv.ink, pv.tether_dark, if (pv.tether_dark) 0.42 else 0.40, k.k3(k.style.moon, 1.35), if (pv.tether_dark) 0.90 else 0.92);
    };
    b.light(w, k.k3(col, 2.0), 5.0);
    return true;
}
pub fn renderTether(s: *const k.zon.Slot, v: *k.Vfx, b: k.Builder, g: *k.Game, f: *const k.game.field.Field, tv: k.zon.TetherVfx, pal: k.Pal) bool {
    const tx = k.zon.resolveTex(s, tv.tex, 0.8, 0, tv.toon, tv.mask, tv.scroll, tv.mscale, tv.distort) orelse return false;
    const p = f.p.mul(k.toM);
    const op2 = k.posM(g, f.owner, p);
    const o_face = if (g.w.get(f.owner, .pos)) |po| po.face else 0;
    const src3 = if (tv.use_field_origin or !f.anchor_ent.isNone()) k.at(if (!f.anchor_ent.isNone()) k.posM(g, f.anchor_ent, p) else p, tv.src_y) else k.slotPoint(v, tv.src_pt, op2, o_face, f.owner, 0, 0, 0);
    const tp2 = if (!f.target.isNone()) k.posM(g, f.target, f.p2.mul(k.toM)) else f.p2.mul(k.toM);
    const raw_dst3 = k.at(tp2, tv.dst_y);
    if (src3.dist(raw_dst3) <= 0.1) return true;
    const u = k.std.math.clamp(1.0 - f.left / @max(f.dur, 0.01), 0, 1);
    const prog_u: f32 = if (tv.progress_dyn_u_idx < 4) (if (g.w.get(f.owner, .hero)) |oh| k.std.math.clamp(@as(f32, @floatFromInt(oh.kit.dyn.u[tv.progress_dyn_u_idx])) / @max(tv.progress_dyn_u_max, 1.0), 0, 1) else u) else u;
    const f2 = k.Vec2.fromAngle(o_face);
    const pb_off = if (!tv.use_field_origin) zon_unit.unitOverrides(g, f.owner).pull_back else 0;
    const pb_v = k.Vec3.init(f2.x * pb_off, 0, -f2.y * pb_off);
    const eff_src3 = src3.sub(pb_v);
    const base_dst3 = if (tv.extend_over_life) eff_src3.add(raw_dst3.sub(eff_src3).mul(k.std.math.clamp(u * 1.15, 0.06, 1.0))) else raw_dst3;
    const sep_v = if (tv.dst_sep > 0.01 and tv.twin_src_pt != null) k.Vec3.init(f2.y * tv.dst_sep, 0, f2.x * tv.dst_sep) else k.Vec3{};
    const c1 = k.k3(pal.pick(tv.col, tv.pal), tv.k);
    const c2 = pal.pickK(tv.col, tv.col2, tv.pal2, tv.k, c1);
    const c3 = pal.pickK(tv.col2 orelse tv.col, tv.col3, tv.pal3, tv.k, c2);
    const col = if (prog_u < 0.5) k.vfx.m3(c1, c2, prog_u * 2.0) else k.vfx.m3(c2, c3, (prog_u - 0.5) * 2.0);
    const t_w = tv.r * (1.0 + if (tv.progress_dyn_u_idx < 4) 0.35 * prog_u else 0);
    const dir_scroll = (if (tv.reverse_flow) -v.time else v.time) * (if (tv.scroll_speed != 0) tv.scroll_speed else 4.5);
    k.drawDualRibbon(b, eff_src3, base_dst3.add(sep_v), t_w, col, 0.90, tx, dir_scroll, u, tv.ink, tv.dark_core, 0.42, k.k3(k.style.moon, tv.core_k), if (tv.dark_core) 0.92 else 0.95);
    if (tv.twin_src_pt) |tpt| {
        const src3_b = k.slotPoint(v, tpt, op2, o_face, f.owner, 0, 0, 0).sub(pb_v);
        if (src3_b.dist(base_dst3.sub(sep_v)) > 0.1) k.drawDualRibbon(b, src3_b, base_dst3.sub(sep_v), t_w * 0.85, col, 0.88, tx, dir_scroll, u, tv.ink, tv.dark_core, 0.42, k.k3(k.style.moon, tv.core_k), if (tv.dark_core) 0.88 else 0.92);
    }
    if (tv.src_tip_pal) |stp| v.emit(.{ .kind = .glow, .n = 1, .p = eff_src3, .life = .{ 0.025, 0.032 }, .s0 = t_w * 2.2, .s1 = t_w * 2.2, .col = k.k3(k.zon.palRgb(stp), 1.35), .col2 = col, .alpha = 0.92 });
    if (tv.endpoint_rings) k.tetherRings(b, op2, tp2, col, src3.add(base_dst3.add(sep_v)).mul(0.5)) else b.light(src3.add(base_dst3.add(sep_v)).mul(0.5), k.k3(col, 1.8), 4.5);
    if (tv.emit_tex.len > 0) if (k.plainTex(s, tv.emit_tex, 0.3, 0.4, tv.toon)) |etx| {
        const frac = @mod(v.time * 1.8, 1.0);
        v.emit(.{ .kind = .glow, .n = 1, .p = if (tv.reverse_flow) base_dst3.add(sep_v).add(src3.sub(base_dst3.add(sep_v)).mul(frac)) else src3.add(base_dst3.add(sep_v).sub(src3).mul(frac)), .life = .{ 0.14, 0.24 }, .s0 = tv.r * 1.4, .s1 = tv.r * 0.5, .col = col, .col2 = c2, .alpha = 0.85, .tex = etx });
    };
    return true;
}

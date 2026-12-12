pub const std = @import("std");
pub const game = @import("sim/game.zig");
pub const anim = @import("anim.zig");
pub const style = @import("style.zig");
pub const state = @import("view_state.zig");
pub const vfx = @import("vfx.zig");
pub const zon = @import("vfx_zon.zig");
pub const Builder = @import("gfx/builder.zig").Builder;
pub const data = game.data;
pub const Vec2 = @import("math").Vec2;
pub const Vec3 = @import("math").Vec3;
pub const Mat4 = @import("math").Mat4;
const RigPose = @import("rig.zig").Pose;
pub const Game = game.Game;
pub const Vfx = vfx.Vfx;
pub const at = vfx.at;
pub const dir3 = vfx.dir3;
pub const k3 = vfx.k3;
pub const toM: f32 = 1.0 / game.map.unit_per_m;
const Afterimage = struct { kind: data.HeroKind = .warden, owner: game.Entity = .none, team: u8 = 0, p: Vec2 = .{}, origin_p: Vec2 = .{}, dest_p: Vec2 = .{}, face: f32 = 0, pose: RigPose = .{}, time: f32 = 0, t: f32 = 0, dur: f32 = 0, hold_dur: f32 = 0, return_dur: f32 = 0, col: [3]f32 = style.moon, wake_tex: ?vfx.Tex = null, hold_strip_a: f32 = 0.75, return_only_wake: bool = false, tint_override: bool = false, inward_dash: bool = false, wake_ink: bool = false };
const PropAnim = struct { asset: zon.PropKind = .boulder, start_p: Vec2 = .{}, end_p: Vec2 = .{}, face: f32 = 0, scale: f32 = 1.0, max_h: f32 = 2.0, col: [3]f32 = style.moon, tinted: bool = false, t: f32 = 0, dur: f32 = 0.6, fall_from_y: f32 = 0, linger_dur: f32 = 0, pitch0: f32 = 0, pitch1: f32 = 0, fade: f32 = 0, glow: f32 = 0, wake_tex: ?vfx.Tex = null, wake_ink: bool = false };
const ProjTrailState = struct { e_idx: u32 = 0, e_gen: u16 = 0, active: bool = false, last_time: f32 = -10, last_p: Vec2 = .{}, steps: u16 = 0, pts: [16]Vec3 = @splat(.{}), npts: u8 = 0 };
pub const BeamFX = struct { origin: Vec3 = .{}, dir: f32 = 0, len: f32 = 1.0, r: f32 = 0.72, t: f32 = 0, dur: f32 = 0.42, tex: vfx.Tex = .{ .layer = 0 }, col_mid: [3]f32 = style.vfx_pal.ice, col_cool: [3]f32 = style.ui.mp, seed: f32 = 0, ink: bool = false, dark_core: bool = false, ground_strip: bool = true, no_white_core: bool = false };
pub const BeatCtx = struct { e: game.Entity = .none, p: Vec2 = .{}, dir: f32 = 0, sim_r: f32 = 1, sim_range: f32 = 1, sim_dur: f32 = 0.35, hue: [3]f32 = style.moon, team_col: [3]f32 = style.moon, variant: u8 = 0 };
const PendingBeat = struct { kind: data.HeroKind = .warden, mtime: i96 = 0, beat: zon.BeatDef = .{}, ctx: BeatCtx = .{}, delay: f32 = 0 };
pub const DashWake = struct { owner: game.Entity = .none, start_p: Vec2 = .{}, end_p: Vec2 = .{}, peak_h: f32 = 0.25, w: f32 = 0.35, col: [3]f32 = style.moon, col2: [3]f32 = style.moon, a: f32 = 0.9, tex: ?vfx.Tex = null, t: f32 = 0, dur: f32 = 0.35, active_this_frame: bool = false };
pub const Phantom = struct { hold_dur: f32 = 0, return_dur: f32 = 0, wake_tex: ?vfx.Tex = null, hold_strip_a: f32 = 0.75, return_only_wake: bool = false, pos: ?Vec2 = null, dest: ?Vec2 = null, face: ?f32 = null, tint_override: bool = false, inward_dash: bool = false, wake_ink: bool = false };

pub var g_mgr: ?zon.Manager = null;
pub var afterimages: vfx.Pool(Afterimage, 24) = .{};
pub var dash_wakes: vfx.Pool(DashWake, 12) = .{};
pub var prop_anims: vfx.Pool(PropAnim, 32) = .{};
pub var beams: vfx.Pool(BeamFX, 16) = .{};
pub var pending: vfx.Pool(PendingBeat, 256) = .{};
pub var proj_trails: [64]ProjTrailState = @splat(.{});

pub fn slot(kind: data.HeroKind) ?*const zon.Slot {
    return if (g_mgr) |*m| m.ensureLoaded(kind) else null;
}
pub fn faded(b: Builder, fade: f32) Builder {
    var out = b;
    out.fade = @max(b.fade, fade);
    return out;
}
pub fn liveBuffKind(lr: *const zon.LiveRule) ?game.comp.BuffKind {
    return if (lr.on_marked_enemies) (lr.when_buff orelse .stats) else if (lr.on_shielded_allies) .shield else if (lr.on_buffed_allies) (lr.when_buff orelse .ms) else null;
}
pub fn summonCtx(g: *Game, sm: *const game.comp.summon.Comp) ?struct { team: u8, s: *const zon.Slot, kind: data.HeroKind, pal: Pal, sv: zon.SummonVfx } {
    if (sm.owner.isNone()) return null;
    const tm = unitTeam(g, sm.owner);
    const cx = slotCtx(g, sm.owner, tm) orelse return null;
    var fallback: ?zon.SummonVfx = null;
    const sv = for (cx.s.def.summons) |sv| {
        if (sv.tag == sm.tag) break sv;
        if (sv.tag == 255 and fallback == null) fallback = sv;
    } else fallback orelse return null;
    return .{ .team = tm, .s = cx.s, .kind = cx.kind, .pal = cx.pal, .sv = sv };
}
pub fn heroPrimary(s: *const zon.Slot, kind: data.HeroKind) [3]f32 {
    return if (s.def.primary) |pp| zon.palRgb(pp) else data.hero(kind).color;
}
pub fn unitTeam(g: *Game, e: game.Entity) u8 {
    return if (g.w.get(e, .unit)) |uu| uu.team else 0;
}
pub fn posM(g: *Game, e: game.Entity, fb: Vec2) Vec2 {
    return if (g.w.get(e, .pos)) |ps| ps.p.mul(toM) else fb;
}
pub const Pal = struct {
    hue: [3]f32,
    accent: [3]f32,
    team: [3]f32,
    pub fn of(s: *const zon.Slot, kind: data.HeroKind, team: [3]f32) Pal {
        return .{ .hue = heroPrimary(s, kind), .accent = zon.palRgb(s.def.accent), .team = team };
    }
    pub fn pick(p: Pal, cs: zon.ColSlot, pal: ?zon.PalColor) [3]f32 {
        return if (pal) |pl| zon.palRgb(pl) else zon.pickCol(cs, p.hue, p.accent, p.team);
    }
    pub fn pickOr(p: Pal, base: zon.ColSlot, over: ?zon.ColSlot, pal: ?zon.PalColor, fallback: [3]f32) [3]f32 {
        return if (over != null or pal != null) p.pick(over orelse base, pal) else fallback;
    }
    pub fn pickK(p: Pal, base: zon.ColSlot, over: ?zon.ColSlot, pal: ?zon.PalColor, k: f32, fallback: [3]f32) [3]f32 {
        return if (over != null or pal != null) k3(p.pick(over orelse base, pal), k) else fallback;
    }
    pub fn second(p: Pal, base: zon.ColSlot, over: ?zon.ColSlot, pal: ?zon.PalColor, first: [3]f32) [3]f32 {
        return p.pickOr(base, over, pal, vfx.cool(first));
    }
};
pub fn slotCtx(g: *Game, e: game.Entity, team: u8) ?struct { s: *const zon.Slot, kind: data.HeroKind, pal: Pal } {
    const sh = g.w.get(e, .hero) orelse return null;
    const s = slot(sh.kind) orelse return null;
    return .{ .s = s, .kind = sh.kind, .pal = Pal.of(s, sh.kind, state.color(@intCast(team))) };
}
pub fn stepFrac(i: usize, n: usize) f32 {
    return @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n));
}
pub fn ringRadius(ring_r: f32, ring_r_mul: f32, sim_r: f32, fallback: f32) f32 {
    return if (ring_r > 0 or ring_r_mul > 0) ring_r + @min(sim_r, 8.5) * ring_r_mul else fallback;
}
pub fn ringAngle(base: f32, i: usize, n: usize) f32 {
    return base + stepFrac(i, n) * std.math.tau;
}
pub fn polar3(c: Vec3, ang: f32, r: f32, y: f32) Vec3 {
    return c.add(.init(@cos(ang) * r, y, -@sin(ang) * r));
}
pub fn propMat(p: Vec3, yaw: f32, roll: f32, sc: f32) Mat4 {
    return Mat4.trs(p, yaw, roll, .init(sc, sc, sc));
}
pub fn markValOk(lr: *const zon.LiveRule, value: f32) bool {
    if (lr.mark_val > 0) return @abs(value - lr.mark_val) < 0.02;
    if (lr.mark_val_max > 0) return value > 0.01 and value <= lr.mark_val_max;
    return true;
}
pub fn kitTarget(h: *const game.comp.Hero) game.Entity {
    return if (!h.kit.dyn.ent[0].isNone()) h.kit.dyn.ent[0] else h.kit.dyn.channel.target;
}
pub fn plainTex(s: *const zon.Slot, name: []const u8, flow: f32, erode: f32, toon: bool) ?vfx.Tex {
    return zon.resolveTex(s, name, flow, erode, toon, "", .{ 0, 0 }, 1, false);
}
pub fn plainOr(s: *const zon.Slot, name: []const u8, flow: f32, erode: f32, toon: bool, fb: ?vfx.Tex) ?vfx.Tex {
    return if (name.len > 0) (plainTex(s, name, flow, erode, toon) orelse fb) else fb;
}
pub fn decalTex(b: Builder, p: Vec2, r: f32, ry: f32, col: [3]f32, a: f32, dk: vfx.DK, rot: f32, param: f32, h: f32, add: f32, t: f32, seed: f32, tx: vfx.Tex) void {
    b.decalT(p, r, ry, col, a, dk, rot, param, h, add, t, seed, @as(u16, tx.layer) + 1, tx.pack2());
}
pub fn decalDisc(b: Builder, p: Vec2, r: f32, col: [3]f32, a: f32, rot: f32, add: f32, t: f32, tx: vfx.Tex) void {
    decalTex(b, p, r, r, col, a, .disc, rot, 0.25, 0.08, add, t, 0.1, tx);
}
pub fn tetherRings(b: Builder, p0: Vec2, p1: Vec2, col: [3]f32, light_p: Vec3) void {
    b.ring(p0, 0.55, 0.08, col, 0.85);
    b.ring(p1, 0.65, 0.09, col, 0.90);
    b.light(light_p, k3(col, 1.8), 4.5);
}
pub fn findOrInitProjTrail(e: game.Entity, p: Vec2, now: f32) *ProjTrailState {
    var free: ?*ProjTrailState = null;
    for (&proj_trails) |*tr| {
        if (tr.active and tr.e_idx == e.index and tr.e_gen == e.gen and now >= tr.last_time and (now - tr.last_time) < 0.25) {
            tr.last_time = now;
            return tr;
        }
        if (free == null and (!tr.active or now < tr.last_time or (now - tr.last_time) >= 0.25)) free = tr;
    }
    const out = free orelse &proj_trails[0];
    out.* = .{ .e_idx = e.index, .e_gen = e.gen, .active = true, .last_time = now, .last_p = p };
    return out;
}
pub fn spawnPhantom(v: *Vfx, g: *Game, e: game.Entity, col: [3]f32, dur: f32, o: Phantom) void {
    if (afterimages.full()) return;
    const h = g.w.get(e, .hero) orelse return;
    const ps = g.w.get(e, .pos) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const wp = o.pos orelse ps.p.mul(toM);
    if (!v.visible(wp)) return;
    const st = v.anims.get(e);
    afterimages.push(.{ .kind = h.kind, .owner = e, .team = u.team, .p = wp, .origin_p = wp, .dest_p = o.dest orelse wp, .face = o.face orelse ps.face, .pose = if (st.clip) |cl| cl.sample(st.clip_t) else anim.idlePose(h.kind, .{ .time = v.time, .phase = st.phase, .run = st.run, .stride = st.stride, .turn = st.turn, .accel = st.accel }), .time = v.time, .dur = @max(dur, 0.12), .hold_dur = o.hold_dur, .return_dur = o.return_dur, .col = col, .wake_tex = o.wake_tex, .hold_strip_a = o.hold_strip_a, .return_only_wake = o.return_only_wake, .tint_override = o.tint_override, .inward_dash = o.inward_dash, .wake_ink = o.wake_ink });
}
pub fn drawGhostHero(b: Builder, fade: f32, kind: data.HeroKind, col: [3]f32, p: Vec2, face: f32, scale: f32, rpose: RigPose, time: f32, flash: f32, tint_override: bool) void {
    anim.heroPosedTint(faded(b, fade), kind, col, propMat(.init(p.x, state.gy(p), -p.y), face, 0, scale), rpose, .{ .time = time, .flash = flash }, 1, tint_override);
}
pub fn drawSegmentRibbon(b: Builder, p_start: Vec3, p_end: Vec3, half_w: f32, col: [3]f32, alpha: f32, tex: vfx.Tex, scroll_u: f32, life_t: f32, rim_w: f32, seed: f32) void {
    const seg = p_end.sub(p_start);
    const len = seg.len();
    if (half_w <= 0.01 or alpha <= 0.004 or len <= 0.05) return;
    const fwd = seg.mul(1.0 / len);
    var right3 = Vec3.init(-fwd.z, 0, fwd.x);
    right3 = if (right3.len() < 1e-4) Vec3.init(1, 0, 0) else right3.norm();
    const up3 = right3.cross(fwd).norm();
    const tile = @max(len / 2.6, 1.0);
    for (0..3) |pi| {
        const ang = @as(f32, @floatFromInt(pi)) * (std.math.pi / 3.0);
        const perp = right3.mul(@cos(ang)).add(up3.mul(@sin(ang))).mul(half_w);
        for (0..12) |si| {
            const f0 = stepFrac(si, 12);
            const f1 = stepFrac(si + 1, 12);
            const p0 = p_start.add(fwd.mul(f0 * len));
            const p1 = p_start.add(fwd.mul(f1 * len));
            const ctr = p0.add(p1).mul(0.5);
            if (!vfx.addRibbon(b, p0.add(perp), p0.sub(perp), p1.add(perp), p1.sub(perp), f0 * tile - scroll_u, f1 * tile - scroll_u, .{ col[0], col[1], col[2], alpha }, tex.pack(), .{ life_t, seed, 0, 1 }, .{ ctr.x, ctr.y, ctr.z, rim_w }, tex.pack2())) return;
        }
    }
}
pub fn drawDualRibbon(b: Builder, p0: Vec3, p1: Vec3, r: f32, col: [3]f32, alpha: f32, tx: vfx.Tex, scroll: f32, u: f32, ink: bool, dark_core: bool, core_r_mul: f32, core_col: [3]f32, core_alpha: f32) void {
    drawSegmentRibbon(b, p0, p1, r, col, alpha, tx, scroll, u, if (ink) -0.35 else 0.35, 0);
    drawSegmentRibbon(b, p0, p1, r * core_r_mul, if (dark_core) style.ink else core_col, core_alpha, tx, scroll, u, if (dark_core) -0.25 else 0.20, 0);
}
pub fn drawDashArcRibbon(b: Builder, start_p: Vec2, end_p: Vec2, cur_u: f32, peak_h: f32, w: f32, col: [3]f32, col2: [3]f32, a: f32, tx_opt: ?vfx.Tex) void {
    var prev3 = Vec3.init(start_p.x, state.gy(start_p) + 0.65, -start_p.y);
    var prev_hh: f32 = 0;
    for (0..14) |si| {
        const uu1 = stepFrac(si + 1, 14);
        const u_pos = cur_u * uu1;
        const pos1 = start_p.lerp(end_p, u_pos);
        const cur3 = Vec3.init(pos1.x, state.gy(pos1) + 0.65 + @sin(u_pos * std.math.pi) * peak_h, -pos1.y);
        const hh1 = @sin(uu1 * std.math.pi) * w;
        const uv0 = (1.0 - stepFrac(si, 14)) * 0.85;
        const uv1 = (1.0 - uu1) * 0.85;
        const ctr = prev3.add(cur3).mul(0.5);
        _ = vfx.addRibbon(b, .init(prev3.x, prev3.y + prev_hh, prev3.z), .init(prev3.x, prev3.y - prev_hh, prev3.z), .init(cur3.x, cur3.y + hh1, cur3.z), .init(cur3.x, cur3.y - hh1, cur3.z), uv0, uv1, .{ col[0], col[1], col[2], a }, vfx.txPack(tx_opt), [4]f32{ 0.25, 0, 0, 1 }, .{ ctr.x, ctr.y, ctr.z, 0.35 }, vfx.txPack2(tx_opt));
        vfx.addQuadRibbon(b, .init(prev3.x, prev3.y + prev_hh * 0.42, prev3.z), .init(prev3.x, prev3.y - prev_hh * 0.42, prev3.z), .init(cur3.x, cur3.y + hh1 * 0.42, cur3.z), .init(cur3.x, cur3.y - hh1 * 0.42, cur3.z), uv0, uv1, .{ col2[0] * 1.4, col2[1] * 1.4, col2[2] * 1.4, a });
        prev3 = cur3;
        prev_hh = hh1;
    }
}
pub fn slotPoint(v: *Vfx, pt: zon.Pt, base_p: Vec2, face: f32, e: game.Entity, fwd: f32, up: f32, right: f32) Vec3 {
    const f2 = Vec2.fromAngle(face);
    const r2 = Vec2.init(f2.y, -f2.x);
    const off2 = f2.mul(fwd).add(r2.mul(right));
    var w = at(base_p, 0);
    if (pt != .ground and !e.isNone()) {
        w = if (v.anims.get(e).out) |o|
            ([10]Vec3{ w, o.chest, o.skull, o.skull, o.head, o.grip, o.off_head, o.off_grip, o.chest.add(.init(-f2.x * 0.28 - r2.x * 0.42, 0.18, f2.y * 0.28 + r2.y * 0.42)), o.chest.add(.init(-f2.x * 0.28 + r2.x * 0.42, 0.18, f2.y * 0.28 - r2.y * 0.42)) })[@backingInt(pt)]
        else
            at(base_p, ([10]f32{ 0, 1.1, 2.1, 2.1, 1.2, 1.2, 1.2, 1.2, 1.28, 1.28 })[@backingInt(pt)]);
    }
    return w.add(.init(off2.x, up, -off2.y));
}
pub fn matchAbility(d: *const data.HeroDef, name: []const u8) struct { slot: usize, is_alt: bool } {
    for (d.abilities, 0..) |ab, idx| if (std.mem.eql(u8, ab.name, name)) return .{ .slot = idx, .is_alt = false };
    if (d.alt_abilities) |alts| for (alts, 0..) |ab, idx| if (std.mem.eql(u8, ab.name, name)) return .{ .slot = idx, .is_alt = true };
    return .{ .slot = 3, .is_alt = false };
}
pub fn liveRuleActive(g: *Game, h: *const game.comp.Hero, e: game.Entity, lr: *const zon.LiveRule) bool {
    if (lr.when_dashing and (g.w.get(e, .mover) orelse return false).dash_t <= 0) return false;
    if (lr.when_buff) |bk| if (!(g.w.get(e, .buffs) orelse return false).has(bk)) return false;
    if (lr.dyn_u_idx < h.kit.dyn.u.len) {
        const uv = h.kit.dyn.u[lr.dyn_u_idx];
        if (if (lr.dyn_u_ge) uv < lr.dyn_u_val else uv != lr.dyn_u_val) return false;
    }
    if (lr.when_dyn_f_pos < h.kit.dyn.f.len and h.kit.dyn.f[lr.when_dyn_f_pos] <= 0) return false;
    if (lr.when_dyn_f_zero < h.kit.dyn.f.len and h.kit.dyn.f[lr.when_dyn_f_zero] > 0) return false;
    return !lr.when_channel or h.kit.dyn.channel.active;
}
pub fn wallGrad(p: Vec2) Vec2 {
    const t = game.map.terrain;
    const gx = t.wall(.{ .x = p.x + 0.25, .y = p.y }) - t.wall(.{ .x = p.x - 0.25, .y = p.y });
    const gy = t.wall(.{ .x = p.x, .y = p.y + 0.25 }) - t.wall(.{ .x = p.x, .y = p.y - 0.25 });
    const l = @sqrt(gx * gx + gy * gy);
    return if (l < 1e-4) Vec2.init(1, 0) else Vec2.init(gx / l, gy / l);
}
pub fn drawProp(b: Builder, pk: zon.PropKind, m: Mat4, col: [3]f32, tinted: bool, glow: f32, preserve: bool) void {
    if (preserve) b.prop(pk.toAsset(), m, col) else if (glow > 0.01) b.propGlow(pk.toAsset(), m, col, glow) else if (tinted or pk == .boulder or pk == .crag or pk == .ledge) b.propTinted(pk.toAsset(), m, col) else b.prop(pk.toAsset(), m, col);
}
pub fn drawPropCluster(b: Builder, pk: zon.PropKind, center: Vec2, base_ang: f32, cnt: usize, rad: f32, sc: f32, rf: f32, col: [3]f32, tinted: bool, vary: bool) void {
    for (0..cnt) |ci| {
        const cf: f32 = @floatFromInt(ci);
        const rr = if (ci == 0) 0 else rad * (if (vary) 0.65 + 0.35 * @abs(@sin(cf * 1.9)) else 1.0);
        const ang = cf * 2.39996 + base_ang;
        const sv = sc * (if (vary) 0.82 + 0.34 * @abs(@cos(cf * 1.3)) else 1.0);
        drawProp(b, pk, .trs(at(center.add(Vec2.fromAngle(ang).mul(rr)), (rf - 1.0) * sv * (if (vary) @as(f32, 1.2) else 1.1)), if (vary) ang * 1.7 else base_ang + cf * 0.65, 0, .init(sv, sv * rf, sv)), col, tinted, 0, false);
    }
}

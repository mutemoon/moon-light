//! Shared state and drawing helpers for the `.zon` effect player (vfx_zon_play.zig).
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const anim = @import("anim.zig");
const rig = @import("rig.zig");
const style = @import("style.zig");
const state = @import("view_state.zig");
const vfx = @import("vfx.zig");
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
const toM: f32 = 1.0 / map.unit_per_m;

const Afterimage = struct {
    kind: data.HeroKind = .warden,
    owner: game.Entity = .none,
    team: u8 = 0,
    p: Vec2 = .{},
    origin_p: Vec2 = .{},
    dest_p: Vec2 = .{},
    face: f32 = 0,
    pose: rig.Pose = .{},
    time: f32 = 0,
    t: f32 = 0,
    dur: f32 = 0,
    hold_dur: f32 = 0,
    return_dur: f32 = 0,
    col: [3]f32 = style.moon,
    wake_tex: ?vfx.Tex = null,
    hold_strip_a: f32 = 0.75,
    return_only_wake: bool = false,
    tint_override: bool = false,
    inward_dash: bool = false,
    wake_ink: bool = false,
};

const PropAnim = struct {
    asset: zon.PropKind = .boulder,
    start_p: Vec2 = .{},
    end_p: Vec2 = .{},
    face: f32 = 0,
    scale: f32 = 1.0,
    max_h: f32 = 2.0,
    col: [3]f32 = style.moon,
    tinted: bool = false,
    t: f32 = 0,
    dur: f32 = 0.6,
    fall_from_y: f32 = 0,
    linger_dur: f32 = 0,
    pitch0: f32 = 0,
    pitch1: f32 = 0,
    fade: f32 = 0,
    glow: f32 = 0,
    wake_tex: ?vfx.Tex = null,
    wake_ink: bool = false,
};

const ProjTrailState = struct {
    e_idx: u32 = 0,
    e_gen: u16 = 0,
    active: bool = false,
    last_time: f32 = -10,
    last_p: Vec2 = .{},
    steps: u16 = 0,
    pts: [16]Vec3 = @splat(.{}),
    npts: u8 = 0,
};

pub const BeamFX = struct {
    origin: Vec3 = .{},
    dir: f32 = 0,
    len: f32 = 1.0,
    r: f32 = 0.72,
    t: f32 = 0,
    dur: f32 = 0.42,
    tex: vfx.Tex = .{ .layer = 0 },
    col_mid: [3]f32 = style.vfx_pal.ice,
    col_cool: [3]f32 = style.ui.mp,
    seed: f32 = 0,
    ink: bool = false,
    dark_core: bool = false,
    ground_strip: bool = true,
    no_white_core: bool = false,
};

/// Where a beat list plays: the caster (or the unit hit), the point and facing, and the ability's sim size.
pub const BeatCtx = struct {
    e: game.Entity = .none,
    p: Vec2 = .{},
    dir: f32 = 0,
    sim_r: f32 = 1,
    sim_range: f32 = 1,
    sim_dur: f32 = 0.35,
    hue: [3]f32 = style.moon,
    team_col: [3]f32 = style.moon,
    variant: u8 = 0,
};

/// A beat with `at > 0` waiting its turn; dropped if its `.zon` was hot-reloaded meanwhile.
const PendingBeat = struct {
    kind: data.HeroKind = .warden,
    mtime: i96 = 0,
    beat: zon.BeatDef = .{},
    ctx: BeatCtx = .{},
    delay: f32 = 0,
};

pub const DashWake = struct {
    owner: game.Entity = .none,
    start_p: Vec2 = .{},
    end_p: Vec2 = .{},
    peak_h: f32 = 0.25,
    w: f32 = 0.35,
    col: [3]f32 = style.moon,
    col2: [3]f32 = style.moon,
    a: f32 = 0.9,
    tex: ?vfx.Tex = null,
    t: f32 = 0,
    dur: f32 = 0.35,
    active_this_frame: bool = false,
};

/// A fixed-capacity list: `push` drops the item when full, `swapRemove` moves the last item into the gap.
fn Pool(comptime T: type, comptime cap: usize) type {
    return struct {
        items: [cap]T = @splat(.{}),
        n: usize = 0,
        const Self = @This();
        pub fn push(p: *Self, x: T) void {
            if (p.n >= cap) return;
            p.items[p.n] = x;
            p.n += 1;
        }
        pub fn full(p: *const Self) bool {
            return p.n >= cap;
        }
        pub fn live(p: *Self) []T {
            return p.items[0..p.n];
        }
        /// Removes item `i`; the last item takes its place, so visit `i` again.
        pub fn swapRemove(p: *Self, i: usize) void {
            p.n -= 1;
            p.items[i] = p.items[p.n];
        }
    };
}

pub var g_mgr: ?zon.Manager = null;
pub var afterimages: Pool(Afterimage, 24) = .{};
pub var dash_wakes: Pool(DashWake, 12) = .{};
pub var prop_anims: Pool(PropAnim, 32) = .{};
pub var beams: Pool(BeamFX, 16) = .{};
pub var pending: Pool(PendingBeat, 256) = .{};
var proj_trails: [64]ProjTrailState = @splat(.{});

/// Drops every live effect (not the loaded `.zon` slots).
pub fn reset() void {
    afterimages = .{};
    dash_wakes = .{};
    prop_anims = .{};
    beams = .{};
    pending = .{};
    proj_trails = @splat(.{});
}

pub fn ensureMgr() ?*zon.Manager {
    return if (g_mgr) |*m| m else null;
}

pub fn heroPrimary(s: *const zon.Slot, kind: data.HeroKind) [3]f32 {
    return if (s.def.primary) |pp| zon.palRgb(pp) else data.hero(kind).color;
}

/// Team colour of `e` (team 0 when it has no unit).
pub fn teamColor(g: *Game, e: game.Entity) [3]f32 {
    const u = g.w.get(e, .unit);
    return state.color(@intCast(if (u) |uu| uu.team else 0));
}

/// The three colours a `.zon` colour slot resolves against.
pub const Pal = struct {
    hue: [3]f32,
    accent: [3]f32,
    team: [3]f32,

    pub fn of(s: *const zon.Slot, kind: data.HeroKind, team: [3]f32) Pal {
        return .{ .hue = heroPrimary(s, kind), .accent = zon.palRgb(s.def.accent), .team = team };
    }
    /// A fixed palette colour wins over the slot.
    pub fn pick(p: Pal, slot: zon.ColSlot, pal: ?zon.PalColor) [3]f32 {
        return if (pal) |pl| zon.palRgb(pl) else zon.pickCol(slot, p.hue, p.accent, p.team);
    }
    /// An optional override colour (`over` slot or `pal`), else `fallback`.
    pub fn pickOr(p: Pal, base: zon.ColSlot, over: ?zon.ColSlot, pal: ?zon.PalColor, fallback: [3]f32) [3]f32 {
        return if (over != null or pal != null) p.pick(over orelse base, pal) else fallback;
    }
    /// The second colour of a rule: explicit `col2`/`pal2`, else `first` cooled.
    pub fn second(p: Pal, base: zon.ColSlot, over: ?zon.ColSlot, pal: ?zon.PalColor, first: [3]f32) [3]f32 {
        return p.pickOr(base, over, pal, vfx.cool(first));
    }
};

/// Radius of a radial ring: `ring_r` + `ring_r_mul` x sim radius when either is set, else `fallback`.
pub fn ringRadius(ring_r: f32, ring_r_mul: f32, sim_r: f32, fallback: f32) f32 {
    return if (ring_r > 0 or ring_r_mul > 0) ring_r + @min(sim_r, 8.5) * ring_r_mul else fallback;
}

/// Angle of item `i` of `n` spaced evenly round a circle, starting at `base`.
pub fn ringAngle(base: f32, i: usize, n: usize) f32 {
    return base + @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n)) * std.math.tau;
}

/// Does a buff's value pass a rule's `mark_val` (exact) / `mark_val_max` (ceiling) filter?
pub fn markValOk(lr: *const zon.LiveRule, value: f32) bool {
    if (lr.mark_val > 0) return @abs(value - lr.mark_val) < 0.02;
    if (lr.mark_val_max > 0) return value > 0.01 and value <= lr.mark_val_max;
    return true;
}

/// The hero's current kit target: its first stored entity, else its channel target.
pub fn kitTarget(h: *const game.comp.Hero) game.Entity {
    if (!h.kit.dyn.ent[0].isNone()) return h.kit.dyn.ent[0];
    return h.kit.dyn.channel.target;
}

/// Texture with no mask, scroll or distortion.
pub fn plainTex(s: *const zon.Slot, name: []const u8, flow: f32, erode: f32, toon: bool) ?vfx.Tex {
    return zon.resolveTex(s, name, flow, erode, toon, "", .{ 0, 0 }, 1, false);
}

pub fn findOrInitProjTrail(e: game.Entity, p: Vec2, now: f32) *ProjTrailState {
    for (&proj_trails) |*tr| {
        if (tr.active and tr.e_idx == e.index and tr.e_gen == e.gen and now >= tr.last_time and (now - tr.last_time) < 0.25) {
            tr.last_time = now;
            return tr;
        }
    }
    var free: *ProjTrailState = &proj_trails[0];
    for (&proj_trails) |*tr| {
        if (!tr.active or now < tr.last_time or (now - tr.last_time) >= 0.25) {
            free = tr;
            break;
        }
    }
    free.* = .{ .e_idx = e.index, .e_gen = e.gen, .active = true, .last_time = now, .last_p = p, .steps = 0, .pts = @splat(.{}), .npts = 0 };
    return free;
}

/// How a phantom copy of a hero moves and trails; the defaults give a plain fading copy in place.
pub const Phantom = struct {
    /// Stays put for `hold_dur`, then flies back to its owner over `return_dur`.
    hold_dur: f32 = 0,
    return_dur: f32 = 0,
    wake_tex: ?vfx.Tex = null,
    hold_strip_a: f32 = 0.75,
    return_only_wake: bool = false,
    pos: ?Vec2 = null,
    /// With `inward_dash`, glides from `pos` to `dest`.
    dest: ?Vec2 = null,
    face: ?f32 = null,
    tint_override: bool = false,
    inward_dash: bool = false,
    wake_ink: bool = false,
};

pub fn spawnAfterimage(v: *Vfx, g: *Game, e: game.Entity, col: [3]f32, dur: f32) void {
    spawnPhantom(v, g, e, col, dur, .{});
}

pub fn spawnPhantom(v: *Vfx, g: *Game, e: game.Entity, col: [3]f32, dur: f32, o: Phantom) void {
    if (afterimages.full()) return;
    const h = g.w.get(e, .hero) orelse return;
    const ps = g.w.get(e, .pos) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const wp = o.pos orelse ps.p.mul(toM);
    if (!v.visible(wp)) return;
    const st = v.anims.get(e);
    const ap: anim.Pose = .{ .time = v.time, .phase = st.phase, .run = st.run, .stride = st.stride, .turn = st.turn, .accel = st.accel };
    const rp = if (st.clip) |cl| cl.sample(st.clip_t) else anim.idlePose(h.kind, ap);
    afterimages.push(.{
        .kind = h.kind,
        .owner = e,
        .team = u.team,
        .p = wp,
        .origin_p = wp,
        .dest_p = o.dest orelse wp,
        .face = o.face orelse ps.face,
        .pose = rp,
        .time = v.time,
        .dur = @max(dur, 0.12),
        .hold_dur = o.hold_dur,
        .return_dur = o.return_dur,
        .col = col,
        .wake_tex = o.wake_tex,
        .hold_strip_a = o.hold_strip_a,
        .return_only_wake = o.return_only_wake,
        .tint_override = o.tint_override,
        .inward_dash = o.inward_dash,
        .wake_ink = o.wake_ink,
    });
}

pub fn drawSegmentRibbon(b: Builder, p_start: Vec3, p_end: Vec3, half_w: f32, col: [3]f32, alpha: f32, tex: vfx.Tex, scroll_u: f32, life_t: f32, rim_w: f32, seed: f32) void {
    if (half_w <= 0.01 or alpha <= 0.004) return;
    const seg = p_end.sub(p_start);
    const len = seg.len();
    if (len <= 0.05) return;
    const fwd = seg.mul(1.0 / len);
    var right3 = Vec3.init(-fwd.z, 0, fwd.x);
    if (right3.len() < 1e-4) right3 = Vec3.init(1, 0, 0) else right3 = right3.norm();
    const up3 = right3.cross(fwd).norm();
    const segs: usize = 12;
    const tile = @max(len / 2.6, 1.0);
    const fx_pk = tex.pack();
    const m_pk = tex.pack2();
    for (0..3) |pi| {
        const ang = @as(f32, @floatFromInt(pi)) * (std.math.pi / 3.0);
        const perp = right3.mul(@cos(ang)).add(up3.mul(@sin(ang))).mul(half_w);
        for (0..segs) |si| {
            const f0 = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(segs));
            const f1 = @as(f32, @floatFromInt(si + 1)) / @as(f32, @floatFromInt(segs));
            const p0 = p_start.add(fwd.mul(f0 * len));
            const p1 = p_start.add(fwd.mul(f1 * len));
            const ctr = p0.add(p1).mul(0.5);
            const uv_u0 = f0 * tile - scroll_u;
            const uv_u1 = f1 * tile - scroll_u;
            const pa = p0.add(perp);
            const pb = p0.sub(perp);
            const pc = p1.add(perp);
            const pd = p1.sub(perp);
            b.s.ribbons.append(b.gpa, .{
                .a = .{ pa.x, pa.y, pa.z, uv_u0 },
                .b = .{ pb.x, pb.y, pb.z, uv_u0 },
                .c = .{ pc.x, pc.y, pc.z, uv_u1 },
                .d = .{ pd.x, pd.y, pd.z, uv_u1 },
                .color = .{ col[0], col[1], col[2], alpha },
                .fx = fx_pk,
                .sh = .{ life_t, seed, 0, 1 },
                .ctr = .{ ctr.x, ctr.y, ctr.z, rim_w },
                .m = m_pk,
            }) catch return;
        }
    }
}

pub fn drawDashArcRibbon(b: Builder, start_p: Vec2, end_p: Vec2, cur_u: f32, peak_h: f32, w: f32, col: [3]f32, col2: [3]f32, a: f32, tx_opt: ?vfx.Tex) void {
    const nseg: usize = 14;
    const fx_pk = if (tx_opt) |tx| tx.pack() else [4]f32{ -1, 0, 0, 0 };
    const m_pk = if (tx_opt) |tx| tx.pack2() else [4]f32{ -1, 0, 0, 1 };
    var prev3 = Vec3.init(start_p.x, state.gy(start_p) + 0.65, -start_p.y);
    var prev_hh: f32 = 0;
    for (0..nseg) |si| {
        const uu1 = @as(f32, @floatFromInt(si + 1)) / @as(f32, @floatFromInt(nseg));
        const u_pos = cur_u * uu1;
        const pos1 = start_p.lerp(end_p, u_pos);
        const cur3 = Vec3.init(pos1.x, state.gy(pos1) + 0.65 + @sin(u_pos * std.math.pi) * peak_h, -pos1.y);
        const hh1 = @sin(uu1 * std.math.pi) * w;
        const uv0 = (1.0 - @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(nseg))) * 0.85;
        const uv1 = (1.0 - uu1) * 0.85;
        const ctr = prev3.add(cur3).mul(0.5);
        b.s.ribbons.append(b.gpa, .{
            .a = .{ prev3.x, prev3.y + prev_hh, prev3.z, uv0 },
            .b = .{ prev3.x, prev3.y - prev_hh, prev3.z, uv0 },
            .c = .{ cur3.x, cur3.y + hh1, cur3.z, uv1 },
            .d = .{ cur3.x, cur3.y - hh1, cur3.z, uv1 },
            .color = .{ col[0], col[1], col[2], a },
            .fx = fx_pk,
            .sh = .{ 0.25, 0, 0, 1 }, // lint:ok ribbon params, not a colour
            .ctr = .{ ctr.x, ctr.y, ctr.z, 0.35 },
            .m = m_pk,
        }) catch {};
        b.s.ribbons.append(b.gpa, .{
            .a = .{ prev3.x, prev3.y + prev_hh * 0.42, prev3.z, uv0 },
            .b = .{ prev3.x, prev3.y - prev_hh * 0.42, prev3.z, uv0 },
            .c = .{ cur3.x, cur3.y + hh1 * 0.42, cur3.z, uv1 },
            .d = .{ cur3.x, cur3.y - hh1 * 0.42, cur3.z, uv1 },
            .color = .{ col2[0] * 1.4, col2[1] * 1.4, col2[2] * 1.4, a },
        }) catch {};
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
        if (v.anims.get(e).out) |o| {
            w = switch (pt) {
                .ground => w,
                .chest => o.chest,
                .head, .skull => o.skull,
                .weapon_tip => o.head,
                .grip => o.grip,
                .off_head => o.off_head,
                .off_grip => o.off_grip,
                .back_l => o.chest.add(.init(-f2.x * 0.28 - r2.x * 0.42, 0.18, f2.y * 0.28 + r2.y * 0.42)),
                .back_r => o.chest.add(.init(-f2.x * 0.28 + r2.x * 0.42, 0.18, f2.y * 0.28 - r2.y * 0.42)),
            };
        } else {
            const dh: f32 = switch (pt) {
                .ground => 0,
                .chest => 1.1,
                .head, .skull => 2.1,
                .grip, .off_head, .off_grip, .weapon_tip => 1.2,
                .back_l, .back_r => 1.28,
            };
            w = at(base_p, dh);
        }
    }
    return w.add(.init(off2.x, up, -off2.y));
}

pub fn matchAbility(d: *const data.HeroDef, name: []const u8) struct { slot: usize, is_alt: bool } {
    for (d.abilities, 0..) |ab, idx| if (std.mem.eql(u8, ab.name, name)) return .{ .slot = idx, .is_alt = false };
    if (d.alt_abilities) |alts| {
        for (alts, 0..) |ab, idx| if (std.mem.eql(u8, ab.name, name)) return .{ .slot = idx, .is_alt = true };
    }
    return .{ .slot = 3, .is_alt = false };
}

pub fn liveRuleActive(g: *Game, h: *const game.comp.Hero, e: game.Entity, lr: *const zon.LiveRule) bool {
    if (lr.when_dashing) {
        const mv = g.w.get(e, .mover) orelse return false;
        if (mv.dash_t <= 0) return false;
    }
    if (lr.when_buff) |bk| {
        const bf = g.w.get(e, .buffs) orelse return false;
        if (!bf.has(bk)) return false;
    }
    if (lr.dyn_u_idx < h.kit.dyn.u.len) {
        const uv = h.kit.dyn.u[lr.dyn_u_idx];
        if (lr.dyn_u_ge) {
            if (uv < lr.dyn_u_val) return false;
        } else if (uv != lr.dyn_u_val) return false;
    }
    if (lr.when_dyn_f_pos < h.kit.dyn.f.len and h.kit.dyn.f[lr.when_dyn_f_pos] <= 0) return false;
    if (lr.when_dyn_f_zero < h.kit.dyn.f.len and h.kit.dyn.f[lr.when_dyn_f_zero] > 0) return false;
    if (lr.when_channel and !h.kit.dyn.channel.active) return false;
    return true;
}

pub fn wallGrad(p: Vec2) Vec2 {
    const e: f32 = 0.25;
    const gx = game.map.terrain.wall(.{ .x = p.x + e, .y = p.y }) - game.map.terrain.wall(.{ .x = p.x - e, .y = p.y });
    const gy = game.map.terrain.wall(.{ .x = p.x, .y = p.y + e }) - game.map.terrain.wall(.{ .x = p.x, .y = p.y - e });
    const l = @sqrt(gx * gx + gy * gy);
    return if (l < 1e-4) Vec2.init(1, 0) else Vec2.init(gx / l, gy / l);
}

pub fn dashArcLift(g: *Game, e: game.Entity) f32 {
    const mv = g.w.get(e, .mover) orelse return 0;
    if (mv.dash_t <= 0) return 0;
    const prg = if (mv.dash_dur > 0.01) std.math.clamp(1.0 - mv.dash_t / mv.dash_dur, 0, 1) else 0;
    return mv.dash_surf_y + @sin(prg * std.math.pi) * mv.dash_arc_h;
}

pub fn findSummonDef(s: *const zon.Slot, tag: u8) ?zon.SummonVfx {
    var fallback: ?zon.SummonVfx = null;
    for (s.def.summons) |sv| {
        if (sv.tag == tag) return sv;
        if (sv.tag == 255 and fallback == null) fallback = sv;
    }
    return fallback;
}

pub fn drawPropOpt(b: Builder, pk: zon.PropKind, m: Mat4, col: [3]f32, tinted: bool) void {
    const is_rock = pk == .boulder or pk == .crag or pk == .ledge;
    if (tinted or is_rock) b.propTinted(pk.toAsset(), m, col) else b.prop(pk.toAsset(), m, col);
}

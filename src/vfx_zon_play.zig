//! Playback engine for data-driven `.zon` hero VFX + 3D hero afterimage pool.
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
const Renderer = @import("gfx/renderer.zig").Renderer;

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

const BeamFX = struct {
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

const PendingBeat = struct {
    kind: data.HeroKind = .warden,
    mtime: i96 = 0,
    beat: zon.BeatDef = .{},
    e: game.Entity = .none,
    p: Vec2 = .{},
    dir: f32 = 0,
    sim_r: f32 = 1,
    sim_range: f32 = 1,
    sim_dur: f32 = 0.35,
    hue: [3]f32 = style.moon,
    team_col: [3]f32 = style.moon,
    delay: f32 = 0,
    variant: u8 = 0,
};

const WallArm = struct {
    pts: [64]Vec2 = @splat(.{}),
    normals: [64]Vec2 = @splat(.{}),
    arc: [64]f32 = @splat(0),
    len: usize = 0,
};

const WallContour = struct {
    valid: bool = false,
    wall_id: u16 = 0,
    seed_qx: i32 = 0,
    seed_qy: i32 = 0,
    arm_cw: WallArm = .{},
    arm_ccw: WallArm = .{},
};

const DashWake = struct {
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

var g_mgr: ?zon.Manager = null;
var afterimages: [24]Afterimage = @splat(.{});
var nafter: usize = 0;
var dash_wakes: [12]DashWake = @splat(.{});
var ndash_wakes: usize = 0;
var prop_anims: [32]PropAnim = @splat(.{});
var nprop_anims: usize = 0;
var wcontours: [8]WallContour = @splat(.{});
var wcontour_next: usize = 0;
var beams: [16]BeamFX = @splat(.{});
var nbeams: usize = 0;
var pending: [256]PendingBeat = @splat(.{});
var npending: usize = 0;
var proj_trails: [64]ProjTrailState = @splat(.{});

fn resolveColor(slot: zon.ColSlot, pal_opt: ?zon.PalColor, hue: [3]f32, accent: [3]f32, team_col: [3]f32) [3]f32 {
    return if (pal_opt) |pl| zon.palRgb(pl) else zon.pickCol(slot, hue, accent, team_col);
}

fn vec3Len(a: Vec3) f32 {
    return @sqrt(a.dot(a));
}

fn vec3Dist(a: Vec3, b: Vec3) f32 {
    return vec3Len(a.sub(b));
}

fn findOrInitProjTrail(e: game.Entity, p: Vec2, now: f32) *ProjTrailState {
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

pub fn initGlobal(gpa: std.mem.Allocator, io: std.Io) void {
    if (g_mgr != null) return;
    g_mgr = zon.Manager.init(gpa, io);
}

pub fn deinitGlobal() void {
    if (g_mgr) |*m| {
        m.deinit();
        g_mgr = null;
    }
    nafter = 0;
    ndash_wakes = 0;
    nprop_anims = 0;
    wcontours = @splat(.{});
    wcontour_next = 0;
    nbeams = 0;
    npending = 0;
    proj_trails = @splat(.{});
}

fn ensureMgr() ?*zon.Manager {
    return if (g_mgr) |*m| m else null;
}

pub fn pollHotReload(dt: f32) void {
    if (g_mgr) |*m| m.pollHotReload(dt);
}

pub fn lastError() []const u8 {
    return if (g_mgr) |*m| m.lastError() else "";
}

pub fn collectDirty(out: *[16]Renderer.PendingVfx) []const Renderer.PendingVfx {
    var raw: [16]zon.Manager.DirtyUpload = undefined;
    const list = collectDirtyRaw(&raw);
    for (list, 0..) |item, i| out[i] = .{ .slot = item.slot, .bytes = item.bytes };
    return out[0..list.len];
}

pub fn collectDirtyRaw(out: *[16]zon.Manager.DirtyUpload) []const zon.Manager.DirtyUpload {
    const m = &(g_mgr orelse return &.{});
    return m.collectDirty(out);
}

pub fn resetAfterimages() void {
    nafter = 0;
    ndash_wakes = 0;
    nprop_anims = 0;
    wcontours = @splat(.{});
    wcontour_next = 0;
    nbeams = 0;
    npending = 0;
    proj_trails = @splat(.{});
}

fn heroPrimary(s: *const zon.Slot, kind: data.HeroKind) [3]f32 {
    return if (s.def.primary) |pp| zon.palRgb(pp) else data.hero(kind).color;
}

pub fn spawnAfterimage(v: *Vfx, g: *Game, e: game.Entity, col: [3]f32, dur: f32) void {
    spawnPhantomEx(v, g, e, col, dur, 0, 0, null, 0.75, false, null, null, null, false, false, false);
}

fn spawnPhantomEx(
    v: *Vfx,
    g: *Game,
    e: game.Entity,
    col: [3]f32,
    dur: f32,
    hold_dur: f32,
    return_dur: f32,
    wake_tex: ?vfx.Tex,
    hold_strip_a: f32,
    return_only_wake: bool,
    pos_ov: ?Vec2,
    dest_ov: ?Vec2,
    face_ov: ?f32,
    tint_override: bool,
    inward_dash: bool,
    wake_ink: bool,
) void {
    if (nafter >= afterimages.len) return;
    const h = g.w.get(e, .hero) orelse return;
    const ps = g.w.get(e, .pos) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const wp = pos_ov orelse ps.p.mul(toM);
    if (!v.visible(wp)) return;
    const st = v.anims.get(e);
    const ap: anim.Pose = .{ .time = v.time, .phase = st.phase, .run = st.run, .stride = st.stride, .turn = st.turn, .accel = st.accel };
    const rp = if (st.clip) |cl| cl.sample(st.clip_t) else anim.idlePose(h.kind, ap);
    afterimages[nafter] = .{
        .kind = h.kind,
        .owner = e,
        .team = u.team,
        .p = wp,
        .origin_p = wp,
        .dest_p = dest_ov orelse wp,
        .face = face_ov orelse ps.face,
        .pose = rp,
        .time = v.time,
        .dur = @max(dur, 0.12),
        .hold_dur = hold_dur,
        .return_dur = return_dur,
        .col = col,
        .wake_tex = wake_tex,
        .hold_strip_a = hold_strip_a,
        .return_only_wake = return_only_wake,
        .tint_override = tint_override,
        .inward_dash = inward_dash,
        .wake_ink = wake_ink,
    };
    nafter += 1;
}

fn drawSegmentRibbon(b: Builder, p_start: Vec3, p_end: Vec3, half_w: f32, col: [3]f32, alpha: f32, tex: vfx.Tex, scroll_u: f32, life_t: f32, rim_w: f32, seed: f32) void {
    if (half_w <= 0.01 or alpha <= 0.004) return;
    const seg = p_end.sub(p_start);
    const len = vec3Len(seg);
    if (len <= 0.05) return;
    const fwd = seg.mul(1.0 / len);
    var right3 = Vec3.init(-fwd.z, 0, fwd.x);
    if (vec3Len(right3) < 1e-4) right3 = Vec3.init(1, 0, 0) else right3 = right3.norm();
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

fn drawBeamPass(b: Builder, bm: *const BeamFX, life_t: f32, half_w: f32, col: [3]f32, alpha: f32, rim_w: f32) void {
    const p_end = bm.origin.add(dir3(bm.dir).mul(bm.len));
    drawSegmentRibbon(b, bm.origin, p_end, half_w, col, alpha, bm.tex, bm.t * 4.5, life_t, rim_w, bm.seed);
}

fn stepBeams(b: Builder, dt: f32) void {
    var i: usize = 0;
    while (i < nbeams) {
        const bm = &beams[i];
        bm.t += dt;
        if (bm.t >= bm.dur) {
            nbeams -= 1;
            beams[i] = beams[nbeams];
            continue;
        }
        const u = std.math.clamp(bm.t / bm.dur, 0.0, 1.0);
        const rim_outer: f32 = if (bm.ink) -0.35 else 0.35;
        const rim_fil: f32 = if (bm.ink) -0.25 else 0.25;
        // 1. Outer jagged electric/demonic plasma sheath
        const outer_w = bm.r * (1.0 - 0.80 * std.math.pow(f32, u, 0.75));
        const outer_col = vfx.m3(vfx.m3(bm.col_mid, bm.col_cool, @min(u * 1.3, 1.0)), style.vfx_pal.shadow, std.math.clamp((u - 0.55) / 0.45, 0.0, 1.0));
        drawBeamPass(b, bm, u, outer_w, outer_col, (1.0 - u * u) * 0.88, rim_outer);
        // 2. Inner blazing white-cyan core (or dark ink shadow core)
        if (bm.dark_core) {
            const core_w = bm.r * 0.45 * (1.0 - 0.65 * u);
            drawBeamPass(b, bm, u, core_w, style.ink, (1.0 - u * u) * 0.94, -0.25);
        } else if (u < 0.65) {
            const uc = u / 0.65;
            const core_w = bm.r * 0.48 * (1.0 - uc) * (1.0 - uc);
            const base_core = if (bm.no_white_core) bm.col_mid else style.moon;
            const core_k = if (bm.no_white_core) (1.55 - 0.45 * uc) else (2.4 - 0.9 * uc);
            const core_col = k3(vfx.m3(base_core, bm.col_mid, uc), core_k);
            drawBeamPass(b, bm, u, core_w, core_col, (1.0 - uc * uc) * 0.96, 0.20);
        }
        // 3. Lingering slender filament
        const fil_w = bm.r * 0.22 * (1.0 - 0.70 * u);
        const fil_col = vfx.m3(k3(bm.col_mid, 1.3), k3(bm.col_cool, 0.85), u);
        drawBeamPass(b, bm, u, fil_w, fil_col, (1.0 - u) * 0.92, rim_fil);

        // Synchronized subtle ground glow strip and point lights along the beam.
        if (bm.ground_strip) {
            const g0: Vec2 = .{ .x = bm.origin.x, .y = -bm.origin.z };
            const fwd2 = Vec2.fromAngle(bm.dir);
            const mid2 = g0.add(fwd2.mul(bm.len * 0.5));
            const strip_w = bm.r * (0.65 - 0.45 * u);
            b.decalX(mid2, bm.len * 0.5, strip_w, outer_col, (1.0 - u) * 0.55, .strip, bm.dir, 0, 0.08, 1, u, 0);
        }
        for (0..3) |li| {
            const frac = (@as(f32, @floatFromInt(li)) + 0.5) / 3.0;
            const lp = bm.origin.add(dir3(bm.dir).mul(bm.len * frac));
            const l_col = if (bm.no_white_core) bm.col_mid else style.moon;
            b.light(lp, k3(vfx.m3(l_col, bm.col_mid, u), (1.0 - u) * 2.2), 5.0);
        }
        i += 1;
    }
}

pub fn stepAfterimages(v: *Vfx, g: *Game, b: Builder, dt: f32) void {
    stepBeams(b, dt);
    var i: usize = 0;
    while (i < nafter) {
        const a = &afterimages[i];
        a.t += dt;
        if (a.t >= a.dur) {
            nafter -= 1;
            afterimages[i] = afterimages[nafter];
            continue;
        }
        const frac = a.t / a.dur;
        const af_flash: f32 = if (a.tint_override) 0 else 0.25 * (1 - frac);
        if (a.inward_dash) {
            const cur_p = a.origin_p.lerp(a.dest_p, std.math.clamp(frac * 1.15, 0, 1));
            var gb = b;
            gb.fade = std.math.clamp(0.18 + 0.70 * frac, 0, 0.92);
            const m = Mat4.translate(cur_p.x, state.gy(cur_p), -cur_p.y).mul(Mat4.rotY(a.face)).mul(Mat4.scale(anim.hero_scale, anim.hero_scale, anim.hero_scale));
            anim.heroPosedTint(gb, a.kind, a.col, m, a.pose, .{ .time = a.time, .flash = af_flash }, 1, a.tint_override);
            if (a.wake_tex) |wtx| {
                const rim_v: f32 = if (a.wake_ink) -0.25 else 0.25;
                drawSegmentRibbon(b, at(a.origin_p, 0.6), at(cur_p, 0.6), 0.24, a.col, 0.85 * (1 - frac * 0.4), wtx, v.time * 4.0, frac, rim_v, 0);
            }
            i += 1;
            continue;
        }
        if (a.hold_dur > 0 or a.return_dur > 0) {
            const owner_pos: ?Vec2 = if (g.aliveUnit(a.owner) != null) (if (g.w.get(a.owner, .pos)) |ps| ps.p.mul(toM) else null) else null;
            var cur_p = a.origin_p;
            var cur_face = a.face;
            if (a.t > a.hold_dur) {
                if (owner_pos) |op| {
                    const rf = std.math.clamp((a.t - a.hold_dur) / @max(a.return_dur, 0.05), 0, 1);
                    cur_p = a.origin_p.lerp(op, rf * rf);
                    const seg = op.sub(cur_p);
                    if (seg.len() > 0.1) cur_face = seg.angle();
                }
            }
            var gb = b;
            gb.fade = std.math.clamp(0.34 + 0.32 * frac, 0, 0.85);
            const m = Mat4.translate(cur_p.x, state.gy(cur_p), -cur_p.y).mul(Mat4.rotY(cur_face)).mul(Mat4.scale(anim.hero_scale, anim.hero_scale, anim.hero_scale));
            anim.heroPosedTint(gb, a.kind, a.col, m, a.pose, .{ .time = a.time, .flash = if (a.tint_override) 0 else 0.25 }, 1, a.tint_override);
            b.ring(cur_p, 0.72, 0.09, a.col, 0.75 * (1 - frac * 0.4));
            b.light(at(cur_p, 0.9), k3(a.col, 1.5), 3.5);
            if (owner_pos) |op| {
                const seg = op.sub(cur_p);
                const len = seg.len();
                const is_returning = a.t > a.hold_dur;
                if (len > 0.25) {
                    if (is_returning) {
                        b.decalX(cur_p.lerp(op, 0.5), len * 0.5, 0.35, a.col, 0.75 * (1 - frac * 0.3), .strip, seg.angle(), 0, 0.09, 1, frac, 0);
                    } else if (a.hold_strip_a > 0.01) {
                        const add_hold: f32 = if (a.hold_strip_a < 0.35) 0 else 1;
                        b.decalX(cur_p.lerp(op, 0.5), len * 0.5, 0.24, a.col, a.hold_strip_a * (1 - frac * 0.3), .strip, seg.angle(), 0, 0.08, add_hold, frac, 0);
                    }
                    if (is_returning or !a.return_only_wake) {
                        if (a.wake_tex) |wtx| {
                            const rim_v: f32 = if (a.wake_ink) -0.3 else 0.3;
                            drawSegmentRibbon(b, at(cur_p, 0.55), at(op, 0.65), 0.24, a.col, 0.82, wtx, v.time * 4.0, frac, rim_v, 0);
                        }
                    }
                }
            }
            i += 1;
            continue;
        }
        var gb = b;
        gb.fade = std.math.clamp(0.45 + 0.55 * frac, 0, 0.98);
        const m = Mat4.translate(a.p.x, state.gy(a.p), -a.p.y).mul(Mat4.rotY(a.face)).mul(Mat4.scale(anim.hero_scale, anim.hero_scale, anim.hero_scale));
        anim.heroPosedTint(gb, a.kind, a.col, m, a.pose, .{ .time = a.time, .flash = af_flash }, 1, a.tint_override);
        i += 1;
    }
    var pi: usize = 0;
    while (pi < nprop_anims) {
        const pa = &prop_anims[pi];
        pa.t += dt;
        const total_dur = pa.dur + pa.linger_dur;
        if (pa.t >= total_dur) {
            nprop_anims -= 1;
            prop_anims[pi] = prop_anims[nprop_anims];
            continue;
        }
        const frac = std.math.clamp(pa.t / @max(pa.dur, 0.01), 0, 1);
        const cur_p = pa.start_p.lerp(pa.end_p, frac);
        const y_off: f32 = if (pa.fall_from_y > 0.01)
            pa.fall_from_y * (1.0 - frac) * (1.0 - frac)
        else if (pa.pitch0 != 0 or pa.pitch1 != 0)
            0.0
        else if (pa.start_p.dist(pa.end_p) > 0.25)
            0.05
        else blk: {
            const arc = @sin(frac * std.math.pi);
            break :blk arc * pa.max_h - (1.0 - arc) * pa.scale * 0.65;
        };
        var rot_z: f32 = 0;
        if (pa.pitch0 != 0 or pa.pitch1 != 0) {
            if (pa.t <= pa.dur) {
                if (frac < 0.72) {
                    const uz0 = frac / 0.72;
                    rot_z = pa.pitch0 * (uz0 * uz0 * (3.0 - 2.0 * uz0));
                } else {
                    const uz1 = (frac - 0.72) / 0.28;
                    const su = uz1 * uz1;
                    rot_z = pa.pitch0 + (pa.pitch1 - pa.pitch0) * su;
                }
            } else {
                const lf = std.math.clamp((pa.t - pa.dur) / @max(pa.linger_dur, 0.01), 0, 1);
                rot_z = pa.pitch1 * (1.0 - 0.35 * lf);
            }
        }
        var cur_fade = pa.fade;
        if (pa.linger_dur > 0.01 and pa.t > pa.dur) {
            const lf = std.math.clamp((pa.t - pa.dur) / pa.linger_dur, 0, 1);
            cur_fade = std.math.clamp(cur_fade + (1.0 - cur_fade) * lf, 0, 0.98);
        } else if (pa.fade > 0.01) {
            if (frac < 0.12) cur_fade = 1.0 - (1.0 - cur_fade) * (frac / 0.12);
            if (frac > 0.80) cur_fade = std.math.clamp(cur_fade + (1.0 - cur_fade) * ((frac - 0.80) / 0.20), 0, 0.98);
        }
        var pb = b;
        pb.fade = cur_fade;
        const w3 = at(cur_p, y_off);
        const pm = Mat4.translate(w3.x, w3.y, w3.z).mul(Mat4.rotY(pa.face)).mul(Mat4.rotZ(rot_z)).mul(Mat4.scale(pa.scale, pa.scale, pa.scale));
        if (pa.glow > 0.01) pb.propGlow(pa.asset.toAsset(), pm, pa.col, pa.glow) else drawPropOpt(pb, pa.asset, pm, pa.col, pa.tinted);
        if (pa.wake_tex) |wtx| if (pa.start_p.dist(pa.end_p) > 0.25) {
            const tail_p = pa.start_p.lerp(cur_p, 0.55);
            drawSegmentRibbon(b, at(tail_p, 0.75), at(cur_p, 0.75), 0.34 * pa.scale, pa.col, 0.72 * (1.0 - cur_fade), wtx, v.time * 3.5, frac, if (pa.wake_ink) -0.25 else 0.25, 0);
        };
        pi += 1;
    }
    var wi: usize = 0;
    while (wi < ndash_wakes) {
        const dw = &dash_wakes[wi];
        if (dw.active_this_frame) {
            dw.active_this_frame = false;
            wi += 1;
            continue;
        }
        dw.t += dt;
        if (dw.t >= dw.dur) {
            ndash_wakes -= 1;
            dash_wakes[wi] = dash_wakes[ndash_wakes];
            continue;
        }
        const rem = 1.0 - dw.t / dw.dur;
        drawDashArcRibbon(b, dw.start_p, dw.end_p, 1.0, dw.peak_h, dw.w * (0.35 + 0.65 * rem), dw.col, dw.col2, dw.a * rem * rem, dw.tex);
        wi += 1;
    }
}

fn drawDashArcRibbon(b: Builder, start_p: Vec2, end_p: Vec2, cur_u: f32, peak_h: f32, w: f32, col: [3]f32, col2: [3]f32, a: f32, tx_opt: ?vfx.Tex) void {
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
            .sh = .{ 0.25, 0, 0, 1 },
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

fn slotPoint(v: *Vfx, pt: zon.Pt, base_p: Vec2, face: f32, e: game.Entity, fwd: f32, up: f32, right: f32) Vec3 {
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

fn hasNativeDelay(what: zon.BeatKind) bool {
    return switch (what) {
        .shell, .stamp, .tiles => true,
        else => false,
    };
}

fn execBeat(
    s: *const zon.Slot,
    v: *Vfx,
    g: *Game,
    e: game.Entity,
    b: zon.BeatDef,
    p: Vec2,
    dir: f32,
    sim_r: f32,
    sim_range: f32,
    sim_dur: f32,
    hue: [3]f32,
    team_col: [3]f32,
    variant: u8,
) void {
    if (b.when_variant) |wv| if (wv != variant) return;
    if (b.when_target_buff) |bk| {
        if (e.isNone()) return;
        const bf = g.w.get(e, .buffs) orelse return;
        if (!bf.has(bk)) return;
    }
    const accent = zon.palRgb(s.def.accent);
    const col = k3(resolveColor(b.col, b.pal, hue, accent, team_col), b.k);
    const col2 = if (b.col2 != null or b.pal2 != null) resolveColor(b.col2 orelse b.col, b.pal2, hue, accent, team_col) else vfx.cool(col);
    const radius = @max(0.15, b.r + @min(sim_r, 8.5) * b.r_mul);
    const height = b.h + @min(sim_range, 16.0) * b.h_mul;
    const dur = @max(0.06, b.dur + sim_dur * b.dur_mul);
    const w = slotPoint(v, b.pt, p, if (b.what == .beam_fx) dir + b.rot_rel else dir, e, b.fwd, b.up, b.right);
    const g2: Vec2 = .{ .x = w.x, .y = -w.z };
    const tex_opt = zon.resolveTex(s, b.tex, b.flow, b.erode, b.toon, b.mask, b.scroll, b.mscale, b.distort);
    if (b.shake > 0) v.shake = @max(v.shake, b.shake);
    if (b.what != .afterimage and b.after_count > 0 and !e.isNone()) spawnAfterimage(v, g, e, col, dur);
    switch (b.what) {
        .shell => if (tex_opt) |tx| {
            if (b.radial and b.count > 1) {
                const cnt: usize = @min(b.count, 16);
                const rr = if (b.ring_r > 0 or b.ring_r_mul > 0) (b.ring_r + @min(sim_r, 8.5) * b.ring_r_mul) else radius;
                for (0..cnt) |ri| {
                    const ang = dir + b.rot_rel + @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(cnt)) * std.math.tau;
                    const wp = w.add(.init(@cos(ang) * rr, 0, -@sin(ang) * rr));
                    v.shell(.{
                        .kind = b.shell_kind,
                        .c = wp,
                        .r = radius,
                        .h = height,
                        .dir = ang,
                        .half = b.half,
                        .tilt = b.tilt,
                        .roll = b.roll,
                        .delay = b.at,
                        .dur = dur,
                        .col = col,
                        .col2 = col2,
                        .a = b.a,
                        .tex = tx,
                        .ramp = zon.pickRamp(b.ramp orelse .bloom),
                        .s0 = b.s0,
                        .spin = b.spin,
                        .wrap = b.wrap,
                        .rim = b.rim,
                        .ink = b.ink,
                        .dark_core = b.dark_core,
                        .seed = v.rnd(),
                    });
                }
            } else {
                v.shell(.{
                    .kind = b.shell_kind,
                    .c = w,
                    .r = radius,
                    .h = height,
                    .dir = dir + b.rot_rel,
                    .half = b.half,
                    .tilt = b.tilt,
                    .roll = b.roll,
                    .delay = b.at,
                    .dur = dur,
                    .col = col,
                    .col2 = col2,
                    .a = b.a,
                    .tex = tx,
                    .ramp = zon.pickRamp(b.ramp orelse .bloom),
                    .s0 = b.s0,
                    .spin = b.spin,
                    .wrap = b.wrap,
                    .rim = b.rim,
                    .ink = b.ink,
                    .dark_core = b.dark_core,
                    .seed = v.rnd(),
                });
            }
        },
        .stamp => {
            const cnt: usize = if (b.radial and b.count > 1) @min(b.count, 16) else 1;
            const rr = if (b.ring_r > 0 or b.ring_r_mul > 0) (b.ring_r + @min(sim_r, 8.5) * b.ring_r_mul) else radius;
            for (0..cnt) |ri| {
                const ang = dir + b.rot_rel + if (cnt > 1) @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(cnt)) * std.math.tau else 0;
                const sp_pos = if (cnt > 1) g2.add(Vec2.fromAngle(ang).mul(rr)) else g2;
                if (tex_opt) |tx| v.mark(.{
                    .p = sp_pos,
                    .r = radius,
                    .ry = if (b.h > 0.01 and b.h != 1.0) b.h else radius,
                    .rot = ang,
                    .delay = b.at,
                    .dur = dur,
                    .col = col,
                    .col2 = col2,
                    .a = b.a,
                    .kind = .scorch,
                    .param = b.spin,
                    .height = b.height,
                    .add = b.add,
                    .grow = b.grow,
                    .tex = tx.layer + 1,
                    .tex2 = tx.pack2(),
                    .ramp = zon.pickRamp(b.ramp orelse .mark),
                }) else v.mark(.{
                    .p = sp_pos,
                    .r = radius,
                    .ry = if (b.h > 0.01 and b.h != 1.0) b.h else radius,
                    .rot = ang,
                    .delay = b.at,
                    .dur = dur,
                    .col = col,
                    .col2 = col2,
                    .a = b.a,
                    .kind = b.dk orelse .shock,
                    .param = if (b.half != 1.2) b.half else b.spin,
                    .height = b.height,
                    .add = b.add,
                    .grow = b.grow,
                    .ramp = zon.pickRamp(b.ramp orelse .mark),
                });
            }
        },
        .sprite => if (tex_opt) |tx| v.emit(.{
            .kind = .glow,
            .n = 1,
            .p = w,
            .life = .{ dur, dur },
            .s0 = b.s0 * radius * 0.65,
            .s1 = (b.s1 orelse 0.95) * radius,
            .col = col,
            .col2 = col2,
            .alpha = b.a,
            .add = b.add,
            .spin = b.spin,
            .over = b.over,
            .tex = tx,
            .ramp = zon.pickRamp(b.ramp orelse .bloom),
        }),
        .emit => {
            const es0 = @min(b.s0, 0.55);
            const es1 = if (b.s1) |explicit_s1| @min(explicit_s1, 0.95) else if (b.pk == .smoke) es0 * 2.1 else es0 * 0.25;
            const em_r: *const vfx.Ramp = if (b.ramp) |rk| zon.pickRamp(rk) else if (b.pk == .smoke) &vfx.ramp.smoke else &vfx.ramp.ember;
            const drag_val: f32 = if (b.drag > 0) b.drag else if (b.pk == .smoke) 2.4 else 1.8;
            const stretch_val: f32 = if (b.stretch > 0.12) @min(b.stretch * 0.045, 0.09) else if (b.stretch > 0) b.stretch else if (tex_opt == null and b.pk == .spark) 0.035 else 0;
            if (b.radial) {
                const cnt = @max(b.count, 1);
                const rr = if (b.ring_r > 0 or b.ring_r_mul > 0) (b.ring_r + @min(sim_r, 8.5) * b.ring_r_mul) else b.jitter;
                for (0..cnt) |ri| {
                    const ang = dir + b.rot_rel + @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(cnt)) * std.math.tau;
                    const wp = w.add(.init(@cos(ang) * rr, 0, -@sin(ang) * rr));
                    const d_raw = if (b.inward) dir3(ang + std.math.pi).add(dir3(ang + std.math.pi * 0.5).mul(b.swirl_tan)) else dir3(ang);
                    const dl = vec3Len(d_raw);
                    const d_emit = if (dl > 0.01) d_raw.mul(1.0 / dl) else dir3(ang);
                    v.emit(.{
                        .kind = b.pk,
                        .n = 1,
                        .p = wp,
                        .flat = b.flat,
                        .dir = d_emit,
                        .speed = b.speed,
                        .spread = @min(b.spread, 0.35),
                        .up = b.up_vel,
                        .grav = b.grav,
                        .drag = drag_val,
                        .life = b.life,
                        .s0 = es0,
                        .s1 = es1,
                        .col = col,
                        .col2 = col2,
                        .alpha = b.a,
                        .add = b.add,
                        .stretch = stretch_val,
                        .spin = b.spin,
                        .over = b.over,
                        .tex = tex_opt,
                        .ramp = em_r,
                    });
                }
            } else {
                const f2 = Vec2.fromAngle(dir + b.rot_rel);
                v.emit(.{
                    .kind = b.pk,
                    .n = b.count,
                    .p = w,
                    .jitter = b.jitter * @min(radius, 1.8),
                    .flat = b.flat,
                    .dir = .init(f2.x, 0.35, -f2.y),
                    .speed = b.speed,
                    .spread = b.spread,
                    .up = b.up_vel,
                    .grav = b.grav,
                    .drag = drag_val,
                    .life = b.life,
                    .s0 = es0,
                    .s1 = es1,
                    .col = col,
                    .col2 = col2,
                    .alpha = b.a,
                    .add = b.add,
                    .stretch = stretch_val,
                    .spin = b.spin,
                    .over = b.over,
                    .tex = tex_opt,
                    .ramp = em_r,
                });
            }
        },
        .flash => v.flash(w, radius, col, dur),
        .shock => v.shock(g2, radius, dur, col),
        .light => v.light(w, k3(col, 2.2), radius, dur),
        .fissure => v.fissure(g2, dir + b.rot_rel, radius, b.h * 0.2, dur, col),
        .afterimage => if (!e.isNone()) {
            const wtex = if (b.wake_tex.len > 0) zon.resolveTex(s, b.wake_tex, 0.6, 0.3, b.toon, "", .{ 0, 0 }, 1, false) else null;
            const w_ink = b.wake_ink or b.dark_tint or b.ink;
            if (b.radial and b.after_count > 1) {
                const cnt: usize = @min(b.after_count, 8);
                const rr = if (b.ring_r > 0 or b.ring_r_mul > 0) (b.ring_r + @min(sim_r, 8.5) * b.ring_r_mul) else @max(radius, 3.0);
                for (0..cnt) |ri| {
                    const ang = dir + b.rot_rel + @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(cnt)) * std.math.tau;
                    spawnPhantomEx(v, g, e, col, dur, 0, 0, wtex, b.hold_strip_a, false, g2.add(Vec2.fromAngle(ang).mul(rr)), g2, ang + std.math.pi, b.dark_tint, true, w_ink);
                }
            } else if (b.to_dest and b.after_count > 1) {
                const cnt: usize = @min(b.after_count, 8);
                const hp = if (g.w.get(e, .pos)) |ps| ps.p.mul(toM) else p;
                const dest2 = if (b.fwd > 0.01 or g2.dist(hp) > 0.3) g2 else hp.add(Vec2.fromAngle(dir + b.rot_rel).mul(@max(radius, sim_range)));
                for (0..cnt) |ri| {
                    const frac = @as(f32, @floatFromInt(ri + 1)) / @as(f32, @floatFromInt(cnt));
                    const pos_i = hp.lerp(dest2, frac);
                    spawnPhantomEx(v, g, e, col, dur, 0, 0, wtex, b.hold_strip_a, false, pos_i, pos_i, dir + b.rot_rel, b.dark_tint, false, w_ink);
                }
            } else if (b.hold_dur > 0 or b.return_dur > 0) {
                spawnPhantomEx(v, g, e, col, b.hold_dur + b.return_dur, b.hold_dur, b.return_dur, wtex, b.hold_strip_a, b.return_only_wake, null, null, null, b.dark_tint, false, w_ink);
            } else {
                for (0..@max(b.after_count, 1)) |_| spawnPhantomEx(v, g, e, col, dur, 0, 0, null, 0.75, false, null, null, null, b.dark_tint, false, w_ink);
            }
        },
        .arc => v.mark(.{
            .p = g2,
            .r = radius,
            .ry = 0,
            .dur = dur,
            .col = col,
            .col2 = col2,
            .a = b.a,
            .kind = .arc,
            .rot = dir + b.rot_rel,
            .param = b.half,
            .height = b.height,
            .add = b.add,
            .grow = b.grow,
            .ramp = zon.pickRamp(b.ramp orelse .strike),
        }),
        .sweep => if (tex_opt) |tx| v.mark(.{
            .p = g2,
            .r = radius,
            .ry = radius,
            .rot = dir + b.rot_rel - std.math.pi * 0.5,
            .dur = dur,
            .col = col,
            .col2 = col2,
            .a = b.a,
            .kind = .scorch,
            .param = b.spin,
            .height = b.height,
            .add = b.add,
            .grow = b.grow,
            .tex = tx.layer + 1,
            .tex2 = tx.pack2(),
            .ramp = zon.pickRamp(b.ramp orelse .strike),
        }),
        .splinter => v.splinter(w, dir3(dir + b.rot_rel), radius, @max(height * 0.25, 0.14), col, dur, b.pk),
        .bolt => if (tex_opt) |tx| v.bolt(w, dir3(dir + b.rot_rel), @max(b.speed[1], 6.0), radius, @max(height * 0.35, 0.22), tx, dur, col),
        .shards => v.shards(g2, radius, b.count, col, @max(b.speed[1], 4.0), @max(b.s0, 0.14)),
        .teeth => v.teeth(g2, radius, b.count, col, @max(b.s0, 0.18), dur, b.tilt),
        .tiles => v.tiles(g2, radius, dir + b.rot_rel, b.half, b.count, col, @max(b.s0, 0.18), dur, b.at),
        .recall => v.recall(g2, radius, b.count, col, @max(b.s0, 0.15)),
        .halo => v.halo(w, radius, col, dur),
        .dial => v.dial(g2, radius, dur, col, b.half),
        .ripple => v.ripple(g2, radius, dur, col, if (b.spin == 0) 1.0 else b.spin),
        .seam => v.seam(g2, radius, dur, col),
        .mist => v.mist(g2, radius, b.count, @max(b.speed[1], 2.5)),
        .flecks => v.flecks(w, dir3(dir + b.rot_rel), b.count, col, @max(b.speed[1], 5.0)),
        .motes => v.motes(w, b.count, radius, col, @max(b.up_vel, 2.0)),
        .beam_fx => if (tex_opt) |tx| {
            const raw_len = if (b.h_mul > 0) (if (sim_r > 1.5) sim_r else sim_range) * b.h_mul else 0;
            const beam_len = @max(b.h + raw_len, 1.0);
            if (nbeams < beams.len) {
                beams[nbeams] = .{
                    .origin = w,
                    .dir = dir + b.rot_rel,
                    .len = beam_len,
                    .r = radius,
                    .t = 0,
                    .dur = dur,
                    .tex = tx,
                    .col_mid = col,
                    .col_cool = col2,
                    .seed = v.rnd() * 10.0,
                    .ink = b.ink,
                    .dark_core = b.dark_core,
                    .ground_strip = b.ground_strip,
                    .no_white_core = b.no_white_core,
                };
                nbeams += 1;
            }
            if (b.count > 0) {
                const fwd3 = dir3(dir + b.rot_rel);
                const cnt: usize = @min(b.count, 8);
                const star_tx = if (s.def.hit.tex.len > 0) (zon.resolveTex(s, s.def.hit.tex, 0, 0.45, true, "", .{ 0, 0 }, 1, false) orelse tx) else tx;
                for (0..cnt) |ni| {
                    const frac = if (cnt == 1) 0.5 else 0.15 + 0.75 * (@as(f32, @floatFromInt(ni)) / @as(f32, @floatFromInt(cnt - 1)));
                    const np = w.add(fwd3.mul(beam_len * frac));
                    v.sprite(np, star_tx, 0.55, 1.35, 0.22, k3(style.moon, 1.35), 0.92, @as(f32, @floatFromInt(ni)) * 0.7);
                    v.emit(.{
                        .kind = .spark,
                        .n = 4,
                        .p = np,
                        .jitter = 0.25,
                        .dir = fwd3,
                        .speed = .{ 2.0, 5.2 },
                        .spread = 1.4,
                        .up = 0.8,
                        .grav = 3.5,
                        .drag = 2.0,
                        .life = .{ 0.16, 0.30 },
                        .s0 = 0.20,
                        .s1 = 0.06,
                        .col = k3(style.moon, 1.25),
                        .col2 = col,
                        .alpha = 0.88,
                        .tex = tx,
                        .ramp = &vfx.ramp.strike,
                    });
                }
            }
        },
        .erupt_prop => if (b.prop_asset) |pa| {
            const tinted = b.pal != null or b.dark_tint or b.pal2 != null;
            const pcol = if (b.dark_tint and b.pal == null) style.ink else col;
            const wtx = if (b.wake_tex.len > 0) zon.resolveTex(s, b.wake_tex, 0.4, 0, b.toon, "", .{ 1.0, 0.2 }, 1.2, false) else tex_opt;
            if (b.formation_v) {
                const cnt: usize = @min(@max(b.count, 4), 6);
                const ang = dir + b.rot_rel;
                const fwd = Vec2.fromAngle(ang);
                const perp = Vec2.init(-fwd.y, fwd.x);
                const dist = @max(height, 6.0);
                const pf = if (b.prop_fade > 0.01) b.prop_fade else 0.42;
                for (0..cnt) |ri| {
                    if (nprop_anims >= prop_anims.len) break;
                    const side: f32 = if ((ri & 1) == 0) 1.0 else -1.0;
                    const rk = @as(f32, @floatFromInt(ri / 2 + 1));
                    const sp = g2.sub(fwd.mul(0.85 * rk)).add(perp.mul(side * 1.35 * rk));
                    prop_anims[nprop_anims] = .{
                        .asset = pa,
                        .start_p = sp,
                        .end_p = sp.add(fwd.mul(dist)),
                        .face = ang,
                        .scale = b.prop_scale,
                        .max_h = height,
                        .col = pcol,
                        .tinted = tinted,
                        .t = 0,
                        .dur = dur,
                        .fade = pf,
                        .glow = b.prop_glow,
                        .wake_tex = wtx,
                        .wake_ink = b.wake_ink,
                    };
                    nprop_anims += 1;
                }
            } else if (nprop_anims < prop_anims.len) {
                prop_anims[nprop_anims] = .{
                    .asset = pa,
                    .start_p = g2,
                    .end_p = g2,
                    .face = dir + b.rot_rel,
                    .scale = b.prop_scale,
                    .max_h = height,
                    .col = pcol,
                    .tinted = tinted,
                    .t = 0,
                    .dur = dur,
                    .fall_from_y = b.fall_from_y,
                    .linger_dur = b.linger_dur,
                    .pitch0 = b.pitch0,
                    .pitch1 = b.pitch1,
                    .fade = b.prop_fade,
                    .glow = b.prop_glow,
                    .wake_tex = wtx,
                    .wake_ink = b.wake_ink,
                };
                nprop_anims += 1;
            }
        },
    }
}

pub fn stepPending(v: *Vfx, g: *Game, dt: f32) void {
    const m = ensureMgr() orelse return;
    var i: usize = 0;
    while (i < npending) {
        const pb = &pending[i];
        pb.delay -= dt;
        if (pb.delay > 0) {
            i += 1;
            continue;
        }
        const item = pb.*;
        npending -= 1;
        pending[i] = pending[npending];
        if (m.ensureLoaded(item.kind)) |s| {
            if (s.mtime == item.mtime) {
                var b = item.beat;
                b.at = 0;
                execBeat(s, v, g, item.e, b, item.p, item.dir, item.sim_r, item.sim_range, item.sim_dur, item.hue, item.team_col, item.variant);
            }
        }
    }
}

fn playBeats(
    kind: data.HeroKind,
    s: *const zon.Slot,
    v: *Vfx,
    g: *Game,
    e: game.Entity,
    beats: []const zon.BeatDef,
    p: Vec2,
    dir: f32,
    sim_r: f32,
    sim_range: f32,
    sim_dur: f32,
    hue: [3]f32,
    team_col: [3]f32,
    variant: u8,
) void {
    for (beats) |b| {
        if (b.when_variant) |wv| if (wv != variant) continue;
        if (b.at > 0.001 and !hasNativeDelay(b.what)) {
            if (npending < pending.len) {
                pending[npending] = .{
                    .kind = kind,
                    .mtime = s.mtime,
                    .beat = b,
                    .e = e,
                    .p = p,
                    .dir = dir,
                    .sim_r = sim_r,
                    .sim_range = sim_range,
                    .sim_dur = sim_dur,
                    .hue = hue,
                    .team_col = team_col,
                    .delay = b.at,
                    .variant = variant,
                };
                npending += 1;
            }
            continue;
        }
        execBeat(s, v, g, e, b, p, dir, sim_r, sim_range, sim_dur, hue, team_col, variant);
    }
}

pub fn cast(v: *Vfx, g: *Game, kind: data.HeroKind, c: anytype) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    const clip = anim.clips(kind).casts[c.slot];
    v.anims.get(c.src).play(clip);
    var sq = g.w.query(&.{ .summon, .unit });
    while (sq.next()) |sr| {
        if (sr.get(.unit).alive and sr.get(.summon).kind == .clone and sr.get(.summon).owner.eql(c.src)) {
            v.anims.get(sr.e).play(clip);
        }
    }
    if (c.slot >= 4) return true;
    const u = g.w.get(c.src, .unit);
    const tc = state.color(@intCast(if (u) |uu| uu.team else 0));
    playBeats(kind, s, v, g, c.src, s.def.skills[c.slot].cast, c.p.mul(toM), c.dir, c.a.radius * toM, c.a.range * toM, c.a.windup, heroPrimary(s, kind), tc, c.variant);
    return true;
}

pub fn release(v: *Vfx, g: *Game, kind: data.HeroKind, c: anytype) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    if (c.slot >= 4) return true;
    const u = g.w.get(c.src, .unit);
    const tc = state.color(@intCast(if (u) |uu| uu.team else 0));
    playBeats(kind, s, v, g, c.src, s.def.skills[c.slot].release, c.p.mul(toM), c.dir, c.a.radius * toM, c.a.range * toM, 0.35, heroPrimary(s, kind), tc, c.variant);
    return true;
}

fn matchAbility(d: *const data.HeroDef, name: []const u8) struct { slot: usize, is_alt: bool } {
    for (d.abilities, 0..) |ab, idx| if (std.mem.eql(u8, ab.name, name)) return .{ .slot = idx, .is_alt = false };
    if (d.alt_abilities) |alts| {
        for (alts, 0..) |ab, idx| if (std.mem.eql(u8, ab.name, name)) return .{ .slot = idx, .is_alt = true };
    }
    return .{ .slot = 3, .is_alt = false };
}

pub fn area(v: *Vfx, g: *Game, kind: data.HeroKind, a: anytype) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    const hit = matchAbility(data.hero(kind), a.a.name);
    const eff_var: u8 = if (a.variant > 0) a.variant else if (hit.is_alt) 1 else 0;
    const u = g.w.get(a.src, .unit);
    const tc = state.color(@intCast(if (u) |uu| uu.team else 0));
    playBeats(kind, s, v, g, a.src, s.def.skills[hit.slot].area, a.p.mul(toM), a.dir, a.radius * toM, a.a.range * toM, 0.35, heroPrimary(s, kind), tc, eff_var);
    return true;
}

pub fn onHit(v: *Vfx, g: *Game, kind: data.HeroKind, dst: game.Entity, hit: Vec3, p: Vec2, push: f32, size: f32, crit: bool, basic: bool, hit_style: ?data.Style, variant: u8) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    const hue = heroPrimary(s, kind);
    const accent = zon.palRgb(s.def.accent);
    const col = k3(zon.pickCol(s.def.hit.col, hue, accent, hue), s.def.hit.k);
    const big = (if (crit) @as(f32, 1.45) else 1.0) * s.def.hit.scale;
    if (basic) {
        if (zon.resolveTex(s, s.def.hit.slash_tex, 0, 0.5, s.def.hit.toon, "", .{ 0, 0 }, 1, false)) |tx| {
            v.sprite(hit, tx, 0.65 * size * big, 1.35 * size * big, 0.16, k3(col, 1.15), 0.9, (v.rnd() - 0.5) * 2.2);
        }
    }
    if (zon.resolveTex(s, s.def.hit.tex, 0, 0.55, s.def.hit.toon, "", .{ 0, 0 }, 1, false)) |tx| {
        v.sprite(hit, tx, 0.50 * size * big, 1.25 * size * big, 0.18, k3(col, 1.2), 0.95, 0.35);
    }
    if (!basic) {
        var matched = false;
        if (hit_style) |hs| {
            const d = data.hero(kind);
            for (d.abilities, 0..) |ab, idx| {
                if (ab.style == hs and s.def.skills[idx].on_hit.len > 0) {
                    playBeats(kind, s, v, g, dst, s.def.skills[idx].on_hit, p, push, size, 1.0, 0.35, hue, col, variant);
                    matched = true;
                    break;
                }
            }
            if (!matched) if (d.alt_abilities) |alts| {
                for (alts, 0..) |ab, idx| {
                    if (ab.style == hs and s.def.skills[idx].on_hit.len > 0) {
                        const eff_var: u8 = if (variant > 0) variant else 1;
                        playBeats(kind, s, v, g, dst, s.def.skills[idx].on_hit, p, push, size, 1.0, 0.35, hue, col, eff_var);
                        matched = true;
                        break;
                    }
                }
            };
        }
        if (!matched) {
            for (&s.def.skills) |*sk| if (sk.on_hit.len > 0) {
                playBeats(kind, s, v, g, dst, sk.on_hit, p, push, size, 1.0, 0.35, hue, col, variant);
                break;
            };
        }
    }
    return true;
}

fn liveXerathQ(s: *const zon.Slot, v: *Vfx, b: Builder, h: *const game.comp.Hero, p: Vec2, face: f32, dt: f32) void {
    const q_state = h.kit.dyn.u[0];
    if (q_state == 0) return;
    const orb_tx = zon.resolveTex(s, "stun_orb", 0.6, 0, true, "plasma_mask", .{ 1.2, 0.4 }, 1.5, true);
    const ring_tx = zon.resolveTex(s, "eye_reticle", 0, 0, true, "", .{ 0, 0 }, 1, false);
    const spark_tx = zon.resolveTex(s, "arcane_sparks", 0.2, 0.3, true, "", .{ 0, 0 }, 1, false);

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
            @import("vfx_mesh.zig").draw(b, &outer_sh, 0.22, v.time);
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
            @import("vfx_mesh.zig").draw(b, &core_sh, 0.12, v.time);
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
            @import("vfx_mesh.zig").draw(b, &ring1, 0.20, v.time);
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
            @import("vfx_mesh.zig").draw(b, &ring2, 0.20, v.time);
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
            @import("vfx_mesh.zig").draw(b, &comp_sh, 0.16, v.time);
        }
        b.light(orb_c, k3(style.moon, 1.8 + 1.4 * prog), 5.0);
    }
}

pub fn hasCustomFear(g: *Game, target: game.Entity) bool {
    const m = ensureMgr() orelse return false;
    const bf = g.w.get(target, .buffs) orelse return false;
    if (!bf.has(.fear)) return false;
    for (bf.list) |x| {
        if (x.kind != .fear or x.src.isNone()) continue;
        const sh = g.w.get(x.src, .hero) orelse continue;
        const s = m.ensureLoaded(sh.kind) orelse continue;
        for (s.def.live_vfx) |*lr| {
            if (lr.on_marked_enemies and lr.when_buff == .fear) return true;
        }
    }
    return false;
}

pub fn hasCustomShield(g: *Game, target: game.Entity) bool {
    const m = ensureMgr() orelse return false;
    const bf = g.w.get(target, .buffs) orelse return false;
    if (!bf.has(.shield)) return false;
    for (bf.list) |x| {
        if (x.kind != .shield or x.src.isNone()) continue;
        const sh = g.w.get(x.src, .hero) orelse continue;
        const s = m.ensureLoaded(sh.kind) orelse continue;
        for (s.def.live_vfx) |*lr| {
            if (lr.on_shielded_allies or lr.when_buff == .shield) return true;
        }
    }
    return false;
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
    const hue = heroPrimary(s, kind);
    const accent = zon.palRgb(s.def.accent);
    const tc = state.color(@intCast(team));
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
        ov.body_rim_col = resolveColor(lr.col, lr.body_rim_pal orelse lr.pal, hue, accent, tc);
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
        ov.pet_col = resolveColor(lr.col, lr.pal, hue, accent, tc);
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
                const ok_val = if (lr.mark_val > 0) @abs(bx.value - lr.mark_val) < 0.02 else if (lr.mark_val_max > 0) (bx.value > 0.01 and bx.value <= lr.mark_val_max) else true;
                if (!ok_val) continue;
                applyOverrideRule(&ov, g, e, ss, sh.kind, su_team, lr);
            }
        }
    }
    return ov;
}

fn liveRuleActive(g: *Game, h: *const game.comp.Hero, e: game.Entity, lr: *const zon.LiveRule) bool {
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

fn wallGrad(p: Vec2) Vec2 {
    const e: f32 = 0.25;
    const gx = game.map.terrain.wall(.{ .x = p.x + e, .y = p.y }) - game.map.terrain.wall(.{ .x = p.x - e, .y = p.y });
    const gy = game.map.terrain.wall(.{ .x = p.x, .y = p.y + e }) - game.map.terrain.wall(.{ .x = p.x, .y = p.y - e });
    const l = @sqrt(gx * gx + gy * gy);
    return if (l < 1e-4) Vec2.init(1, 0) else Vec2.init(gx / l, gy / l);
}

fn dashArcLift(g: *Game, e: game.Entity) f32 {
    const mv = g.w.get(e, .mover) orelse return 0;
    if (mv.dash_t <= 0) return 0;
    const prg = if (mv.dash_dur > 0.01) std.math.clamp(1.0 - mv.dash_t / mv.dash_dur, 0, 1) else 0;
    return mv.dash_surf_y + @sin(prg * std.math.pi) * mv.dash_arc_h;
}

fn renderLiveRuleOnUnit(
    s: *const zon.Slot,
    v: *Vfx,
    b: Builder,
    g: *Game,
    h: *const game.comp.Hero,
    unit_e: game.Entity,
    lr: *const zon.LiveRule,
    hue: [3]f32,
    accent: [3]f32,
    tc: [3]f32,
    dt: f32,
    buff_time: f32,
    buff_dur: f32,
) void {
    const ps = g.w.get(unit_e, .pos) orelse return;
    const p = ps.p.mul(toM);
    const face = ps.face;
    const ref_face: f32 = if (lr.world_aligned) 0.0 else face;
    const col = k3(resolveColor(lr.col, lr.pal, hue, accent, tc), lr.k);
    const col2 = if (lr.col2 != null or lr.pal2 != null) resolveColor(lr.col2 orelse lr.col, lr.pal2, hue, accent, tc) else vfx.cool(col);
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
            const acol = resolveColor(lr.afterimage_col orelse lr.col, lr.afterimage_pal, hue, accent, tc);
            spawnAfterimage(v, g, unit_e, acol, 0.28);
        }
    }
    if (lr.fill_progress) {
        if (tx_opt) |tx| {
            var b_time = buff_time;
            var b_dur = buff_dur;
            if (b_time <= 0.001 and b_dur <= 0.001) if (lr.when_buff) |wb| if (g.w.get(unit_e, .buffs)) |bf| {
                for (bf.list) |bx| if (bx.kind == wb) {
                    b_time = bx.time;
                    b_dur = bx.dur;
                    break;
                };
            };
            const dmax = if (b_dur > 0.01) b_dur else 2.5;
            const fill_u = std.math.clamp(1.0 - b_time / dmax, 0, 1);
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
                @import("vfx_mesh.zig").draw(b, &temp_sh, 0.30, v.time);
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
                const tgt = if (!h.kit.dyn.ent[0].isNone()) h.kit.dyn.ent[0] else if (!h.kit.dyn.channel.target.isNone()) h.kit.dyn.channel.target else game.Entity.none;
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
                    @import("vfx_mesh.zig").draw(b, &item_sh, 0.30, v.time);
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
        const tgt = if (!h.kit.dyn.ent[0].isNone()) h.kit.dyn.ent[0] else if (!h.kit.dyn.channel.target.isNone()) h.kit.dyn.channel.target else game.Entity.none;
        if (!tgt.isNone() and g.aliveUnit(tgt) != null) if (g.w.get(tgt, .pos)) |tp| {
            const tm = tp.p.mul(toM);
            if (tx_opt) |tx| {
                b.decalT(tm, lr.r, lr.r, col, lr.a, .disc, @mod(v.time * lr.spin, std.math.tau), 0.25, 0.08, lr.add, 0.45, 0.1, @as(u16, tx.layer) + 1, tx.pack2());
            }
            const line_tx_opt = if (lr.line_tex.len > 0) (zon.resolveTex(s, lr.line_tex, 0.8, 0, lr.toon, "", .{ 0, 0 }, 1, false) orelse tx_opt) else tx_opt;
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
                var slot: ?*DashWake = null;
                for (dash_wakes[0..ndash_wakes]) |*dw| {
                    if (dw.owner.eql(unit_e)) {
                        slot = dw;
                        break;
                    }
                }
                if (slot == null and ndash_wakes < dash_wakes.len) {
                    slot = &dash_wakes[ndash_wakes];
                    ndash_wakes += 1;
                }
                if (slot) |dw| {
                    dw.* = .{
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
                }
            }
        };
    } else if (lr.radial_countdown) {
        var b_time = buff_time;
        var b_dur = buff_dur;
        if (b_time <= 0.001 and b_dur <= 0.001) if (lr.when_buff) |wb| if (g.w.get(unit_e, .buffs)) |bf| {
            for (bf.list) |bx| if (bx.kind == wb) {
                b_time = bx.time;
                b_dur = bx.dur;
                break;
            };
        };
        const dmax = if (b_dur > 0.01) b_dur else 1.4;
        const rem_u = std.math.clamp(b_time / dmax, 0, 1);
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
            v.emit(.{
                .kind = .glow,
                .n = 1,
                .p = center,
                .life = .{ 0.025, 0.032 },
                .s0 = eff_r,
                .s1 = eff_r,
                .col = col,
                .col2 = col2,
                .alpha = lr.a,
                .add = lr.add,
                .rot = lr.fixed_rot,
                .spin = if (lr.fixed_rot != null) 0 else lr.spin,
                .tex = tx,
            });
        }
    }
}

fn drawMarkedEnemyExtras(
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
            const ptx_opt = if (lr.pointer_tex.len > 0) (zon.resolveTex(s, lr.pointer_tex, 0.4, 0, lr.toon, "", .{ 0, 0 }, 1, false) orelse tx_opt) else tx_opt;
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

fn findSummonDef(s: *const zon.Slot, tag: u8) ?zon.SummonVfx {
    var fallback: ?zon.SummonVfx = null;
    for (s.def.summons) |sv| {
        if (sv.tag == tag) return sv;
        if (sv.tag == 255 and fallback == null) fallback = sv;
    }
    return fallback;
}

fn drawPropOpt(b: Builder, pk: zon.PropKind, m: Mat4, col: [3]f32, tinted: bool) void {
    const is_rock = pk == .boulder or pk == .crag or pk == .ledge;
    if (tinted or is_rock) b.propTinted(pk.toAsset(), m, col) else b.prop(pk.toAsset(), m, col);
}

pub fn drawSummon(g: *Game, b: Builder, se: game.Entity, sm: *const game.comp.summon.Comp, p: Vec2, face: f32, pose: anim.Pose, st: *anim.State, dt: f32) bool {
    if (sm.owner.isNone()) return false;
    const sh = g.w.get(sm.owner, .hero) orelse return false;
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(sh.kind) orelse return false;
    const sv = findSummonDef(s, sm.tag) orelse return false;
    const hue = heroPrimary(s, sh.kind);
    const accent = zon.palRgb(s.def.accent);
    const u = g.w.get(sm.owner, .unit);
    const tc = state.color(@intCast(if (u) |uu| uu.team else 0));
    const col = resolveColor(sv.col, sv.pal, hue, accent, tc);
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
        const rcol = if (sv.ring_col != null or sv.ring_pal != null) resolveColor(sv.ring_col orelse sv.col, sv.ring_pal, hue, accent, tc) else col;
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
    const hue = heroPrimary(s, sh.kind);
    const accent = zon.palRgb(s.def.accent);
    const u = g.w.get(sm.owner, .unit);
    const tc = state.color(@intCast(if (u) |uu| uu.team else 0));
    const col = resolveColor(sv.col, sv.pal, hue, accent, tc);
    const col2 = if (sv.col2 != null or sv.pal2 != null) resolveColor(sv.col2 orelse sv.col, sv.pal2, hue, accent, tc) else vfx.cool(col);
    const cpos = at(p, sv.up);
    if (sm.kind == .turret or sv.body == .turret or sv.body == .apex_turret) {
        if (g.w.get(se, .attack)) |at_c| if (at_c.windup > 0) {
            const mp = at(p.add(Vec2.fromAngle(face).mul(0.48 * sv.scale)), 0.74 * sv.scale);
            v.part1(mp, 0.22 * sv.scale, k3(col2, 2.2));
        };
    }
    if (sv.shell_kind) |skind| {
        if (zon.resolveTex(s, sv.tex, 0.4, 0, sv.toon, "", .{ 0, 0 }, 1, false)) |tx| {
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
            @import("vfx_mesh.zig").draw(b, &temp_sh, 0.35, v.time);
        }
    }
    if (sv.emit_pk) |epk| {
        const etx = if (sv.emit_tex.len > 0) zon.resolveTex(s, sv.emit_tex, 0.3, 0.4, sv.toon, "", .{ 0, 0 }, 1, false) else null;
        const ecol = if (sv.emit_col != null or sv.emit_pal != null) resolveColor(sv.emit_col orelse sv.col, sv.emit_pal, hue, accent, tc) else col;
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
        const ccol = if (sv.cone_col != null or sv.cone_pal != null) resolveColor(sv.cone_col orelse sv.col, sv.cone_pal, hue, accent, tc) else col;
        b.decalX(p, sv.cone_r, sv.cone_r, ccol, 0.34, .cone, face, sv.cone_half, 0.06, 1, 0, 0);
        b.decalX(p, sv.cone_r, sv.cone_r, ccol, 0.82, .arc_band, face, sv.cone_half, 0.08, 1, 1.0, 0.94);
        b.decalX(p, sv.cone_r * 0.55, sv.cone_r * 0.55, ccol, 0.45, .arc_band, face, sv.cone_half, 0.07, 1, 1.0, 0.92);
    }
    b.light(at(p, 0.6), k3(col, 1.3), 3.0);
}

pub fn live(v: *Vfx, b: Builder, g: *Game, h: *const game.comp.Hero, e: game.Entity, team: u8, p: Vec2, face: f32, dash: ?f32, dt: f32) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(h.kind) orelse return false;
    const hue = heroPrimary(s, h.kind);
    const accent = zon.palRgb(s.def.accent);
    const tc = state.color(@intCast(team));

    if (s.def.dash_afterimage and dash != null and @mod(v.time, 0.09) < dt) {
        spawnAfterimage(v, g, e, k3(hue, 1.1), 0.28);
    }
    if (h.kind == .xerath) {
        liveXerathQ(s, v, b, h, p, face, dt);
    }

    for (s.def.live_vfx) |*lr| {
        if (lr.on_marked_enemies) {
            const want_kind = lr.when_buff orelse .stats;
            const col = k3(resolveColor(lr.col, lr.pal, hue, accent, tc), lr.k);
            const col2 = if (lr.col2 != null or lr.pal2 != null) resolveColor(lr.col2 orelse lr.col, lr.pal2, hue, accent, tc) else vfx.cool(col);
            const tx_opt = zon.resolveTex(s, lr.tex, 0.5, 0, lr.toon, lr.mask, .{ 1.1, 0.3 }, 1.4, lr.distort);
            var mq = g.w.query(&.{ .unit, .pos, .buffs });
            while (mq.next()) |row| {
                const ru = row.get(.unit);
                if (!ru.alive or ru.kind.structure() or ru.team == team) continue;
                const bf = row.get(.buffs);
                if (!bf.has(want_kind)) continue;
                var hit_val: ?f32 = null;
                var hit_time: f32 = 0;
                var hit_dur: f32 = 0;
                for (bf.list) |bx| {
                    if (bx.kind == want_kind and bx.src.eql(e)) {
                        const ok_val = if (lr.mark_val > 0) @abs(bx.value - lr.mark_val) < 0.02 else if (lr.mark_val_max > 0) (bx.value > 0.01 and bx.value <= lr.mark_val_max) else true;
                        if (ok_val) {
                            hit_val = bx.value;
                            hit_time = bx.time;
                            hit_dur = bx.dur;
                            break;
                        }
                    }
                }
                if (hit_val) |bv| {
                    renderLiveRuleOnUnit(s, v, b, g, h, row.e, lr, hue, accent, tc, dt, hit_time, hit_dur);
                    drawMarkedEnemyExtras(v, b, s, p, row.get(.pos).p.mul(toM), lr, bv, col, col2, tx_opt);
                }
            }
        } else if (lr.on_shielded_allies) {
            var q = g.w.query(&.{ .unit, .pos, .buffs });
            while (q.next()) |row| {
                if (!row.get(.unit).alive) continue;
                const bf = row.get(.buffs);
                if (!bf.has(.shield)) continue;
                var hit_t: f32 = 0;
                var hit_d: f32 = 0;
                const has_src = for (bf.list) |bx| {
                    if (bx.kind == .shield and bx.src.eql(e)) {
                        const ok_val = if (lr.mark_val > 0) @abs(bx.value - lr.mark_val) < 0.02 else if (lr.mark_val_max > 0) (bx.value > 0.01 and bx.value <= lr.mark_val_max) else true;
                        if (ok_val) {
                            hit_t = bx.time;
                            hit_d = bx.dur;
                            break true;
                        }
                    }
                } else false;
                if (has_src) renderLiveRuleOnUnit(s, v, b, g, h, row.e, lr, hue, accent, tc, dt, hit_t, hit_d);
            }
        } else if (lr.on_buffed_allies) {
            const want_kind = lr.when_buff orelse .ms;
            var q = g.w.query(&.{ .unit, .pos, .buffs });
            while (q.next()) |row| {
                const ru = row.get(.unit);
                if (!ru.alive or ru.kind.structure() or ru.team != team) continue;
                const bf = row.get(.buffs);
                if (!bf.has(want_kind)) continue;
                var hit_t: f32 = 0;
                var hit_d: f32 = 0;
                const has_src = for (bf.list) |bx| {
                    if (bx.kind == want_kind and bx.src.eql(e)) {
                        const ok_val = if (lr.mark_val > 0) @abs(bx.value - lr.mark_val) < 0.02 else if (lr.mark_val_max > 0) (bx.value > 0.01 and bx.value <= lr.mark_val_max) else true;
                        if (ok_val) {
                            hit_t = bx.time;
                            hit_d = bx.dur;
                            break true;
                        }
                    }
                } else false;
                if (has_src) renderLiveRuleOnUnit(s, v, b, g, h, row.e, lr, hue, accent, tc, dt, hit_t, hit_d);
            }
        } else if (liveRuleActive(g, h, e, lr)) {
            renderLiveRuleOnUnit(s, v, b, g, h, e, lr, hue, accent, tc, dt, 0, 0);
        }
    }

    for (s.def.signature) |*sg| {
        if (sg.min_stacks > 0 and h.kit.dyn.stacks.count < sg.min_stacks) continue;
        if (sg.dyn_u_idx < h.kit.dyn.u.len and h.kit.dyn.u[sg.dyn_u_idx] != sg.dyn_u_val) continue;
        const col = zon.pickCol(sg.col, hue, accent, tc);
        const tx = zon.resolveTex(s, sg.tex, 0.4, 0, sg.toon, "", .{ 0, 0 }, 1, false) orelse continue;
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
                @import("vfx_mesh.zig").draw(b, &temp_sh, 0.35, v.time);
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
                    @import("vfx_mesh.zig").draw(b, &temp_sh, 0.35, v.time);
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
    const accent = zon.palRgb(s.def.accent);
    const tc = state.color(@intCast(pr.team));
    const col = k3(resolveColor(pv.col, pv.pal, hue, accent, tc), pv.k / 1.25);
    const col2 = if (pv.col2 != null or pv.pal2 != null) resolveColor(pv.col2 orelse pv.col, pv.pal2, hue, accent, tc) else vfx.cool(col);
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
        @import("vfx_mesh.zig").draw(b, &temp_sh, 0.35, v.time);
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
            .rot = pv.fixed_rot,
            .spin = if (pv.fixed_rot != null) 0 else pv.spin,
            .tex = tx,
        });
    }
    if (pv.emit_pk) |epk| {
        const etx = if (pv.emit_tex.len > 0) zon.resolveTex(s, pv.emit_tex, 0.3, 0.5, pv.toon, "", .{ 0, 0 }, 1, false) else null;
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
        if (tr.npts == 0 or vec3Dist(tr.pts[tr.npts - 1], w) >= 0.16) {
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
        if (n_poly == 0 or vec3Dist(poly[n_poly - 1], w) > 0.02) {
            poly[n_poly] = w;
            n_poly += 1;
        }
        if (n_poly >= 2) {
            const tcol = if (pv.trail_col != null or pv.trail_pal != null) resolveColor(pv.trail_col orelse pv.col, pv.trail_pal, hue, accent, tc) else col;
            const tcol2 = if (pv.trail_col2 != null or pv.trail_pal2 != null) resolveColor(pv.trail_col2 orelse pv.col, pv.trail_pal2, hue, accent, tc) else style.moon;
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
        const tcol = if (pv.trail_col != null or pv.trail_pal != null) resolveColor(pv.trail_col orelse pv.col, pv.trail_pal, hue, accent, tc) else col;
        b.decalX(p.sub(Vec2.fromAngle(face).mul(pv.trail_l * 0.7)), pv.trail_l, pv.trail_w, tcol, 0.9, .trail, face, 0, h_fly, pv.trail_add, 0, 2);
    }
    if (pv.target_tex.len > 0 and !pr.target.isNone()) if (g.w.get(pr.target, .pos)) |tp| {
        if (zon.resolveTex(s, pv.target_tex, 0.3, 0, pv.toon, "", .{ 0, 0 }, 1, false)) |ttx| {
            const tpm = tp.p.mul(toM);
            const tcol = resolveColor(pv.target_col, pv.pal, hue, accent, tc);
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
            const scol = if (pv.step_col != null or pv.step_pal != null) resolveColor(pv.step_col orelse pv.col, pv.step_pal, hue, accent, tc) else col;
            if (pv.step_fissure) {
                const seg = p.sub(prev_p);
                const sl = seg.len();
                const sa = if (sl > 0.02) seg.angle() else face;
                const mid = prev_p.lerp(p, 0.5);
                v.mark(.{ .p = mid, .r = @max(sl * 0.58, pv.step_r * 0.6), .ry = pv.step_r * 0.48, .rot = sa, .dur = pv.step_dur, .col = style.ink, .a = 0.85, .add = 0, .kind = .strip, .ramp = &vfx.ramp.mark });
                v.mark(.{ .p = mid, .r = @max(sl * 0.56, pv.step_r * 0.55), .ry = pv.step_r * 0.22, .rot = sa, .dur = pv.step_dur * 0.9, .col = scol, .col2 = col2, .a = 0.95, .add = 1, .kind = .strip, .ramp = &vfx.ramp.strike });
            } else {
                const stx = if (pv.step_tex.len > 0) (zon.resolveTex(s, pv.step_tex, 0.5, 0.4, pv.toon, "", .{ 0, 0 }, 1, false) orelse tx) else tx;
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
                const tcol = if (pv.tether_col != null or pv.tether_pal != null) resolveColor(pv.tether_col orelse pv.col, pv.tether_pal, hue, accent, tc) else col;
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

fn renderTether(
    s: *const zon.Slot,
    v: *Vfx,
    b: Builder,
    g: *Game,
    f: *const game.field.Field,
    tv: zon.TetherVfx,
    hue: [3]f32,
    accent: [3]f32,
    tc: [3]f32,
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
    if (vec3Dist(src3, raw_dst3) <= 0.1) return true;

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
    const c1 = k3(resolveColor(tv.col, tv.pal, hue, accent, tc), tv.k);
    const c2 = if (tv.col2 != null or tv.pal2 != null) k3(resolveColor(tv.col2 orelse tv.col, tv.pal2, hue, accent, tc), tv.k) else c1;
    const c3 = if (tv.col3 != null or tv.pal3 != null) k3(resolveColor(tv.col3 orelse tv.col2 orelse tv.col, tv.pal3, hue, accent, tc), tv.k) else c2;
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
        if (vec3Dist(src3_b, dst3_b) > 0.1) {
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
        if (zon.resolveTex(s, tv.emit_tex, 0.3, 0.4, tv.toon, "", .{ 0, 0 }, 1, false)) |etx| {
            const frac = @mod(v.time * 1.8, 1.0);
            const wp = if (tv.reverse_flow) dst3.add(src3.sub(dst3).mul(frac)) else src3.add(dst3.sub(src3).mul(frac));
            v.emit(.{ .kind = .glow, .n = 1, .p = wp, .life = .{ 0.14, 0.24 }, .s0 = tv.r * 1.4, .s1 = tv.r * 0.5, .col = col, .col2 = c2, .alpha = 0.85, .tex = etx });
        }
    }
    b.light(src3.add(dst3).mul(0.5), k3(col, 1.8), 4.5);
    return true;
}

fn fieldRiseFrac(elapsed: f32, left: f32, rise_dur: f32, sink_dur: f32) f32 {
    const up_k: f32 = if (rise_dur > 0.01) std.math.clamp(elapsed / rise_dur, 0, 1) else 1.0;
    const dn_k: f32 = if (sink_dur > 0.01 and left < sink_dur) std.math.clamp(left / sink_dur, 0, 1) else 1.0;
    return up_k * dn_k;
}

fn traceWallArm(start: Vec2, sign: f32, stop_pt: ?Vec2) WallArm {
    var arm: WallArm = .{};
    const ds: f32 = 0.9;
    arm.pts[0] = start;
    arm.normals[0] = wallGrad(start);
    arm.arc[0] = 0;
    arm.len = 1;
    var prev = start;
    var cur_arc: f32 = 0;
    while (arm.len < arm.pts.len) {
        const n_prev = arm.normals[arm.len - 1];
        const tang = Vec2.init(-n_prev.y * sign, n_prev.x * sign);
        var next = prev.add(tang.mul(ds));
        for (0..3) |_| {
            const w = game.map.terrain.wall(next);
            next = next.sub(wallGrad(next).mul(std.math.clamp(w, -0.6, 0.6)));
        }
        const sl = next.dist(prev);
        if (sl < 0.15) break;
        cur_arc += sl;
        arm.pts[arm.len] = next;
        arm.normals[arm.len] = wallGrad(next);
        arm.arc[arm.len] = cur_arc;
        arm.len += 1;
        prev = next;
        if (arm.len > 4 and next.dist(start) < ds * 1.15) break;
        if (stop_pt) |sp| if (arm.len > 2 and next.dist(sp) < ds * 1.15) break;
    }
    return arm;
}

fn getOrTraceWallContour(wall_id: u16, seed_m: Vec2) *const WallContour {
    const qx: i32 = @intFromFloat(@round(seed_m.x * 2.0));
    const qy: i32 = @intFromFloat(@round(seed_m.y * 2.0));
    for (&wcontours) |*wc| {
        if (wc.valid and wc.wall_id == wall_id and wc.seed_qx == qx and wc.seed_qy == qy) return wc;
    }
    var p0 = seed_m;
    for (0..12) |_| {
        const w = game.map.terrain.wall(p0);
        if (@abs(w) < 0.05) break;
        p0 = p0.sub(wallGrad(p0).mul(std.math.clamp(w, -0.5, 0.5)));
    }
    const arm_cw = traceWallArm(p0, 1.0, null);
    const stop_cw: ?Vec2 = if (arm_cw.len > 2) arm_cw.pts[arm_cw.len - 1] else null;
    const arm_ccw = traceWallArm(p0, -1.0, stop_cw);
    const slot = &wcontours[wcontour_next % wcontours.len];
    wcontour_next +%= 1;
    slot.* = .{
        .valid = true,
        .wall_id = wall_id,
        .seed_qx = qx,
        .seed_qy = qy,
        .arm_cw = arm_cw,
        .arm_ccw = arm_ccw,
    };
    return slot;
}

fn renderWallContourMist(
    s: *const zon.Slot,
    v: *Vfx,
    b: Builder,
    f: *const game.field.Field,
    fd: zon.FieldVfx,
    elapsed: f32,
    seed_m: Vec2,
    col: [3]f32,
    col2: [3]f32,
    ring_c: [3]f32,
    ground_c: [3]f32,
    emit_c: [3]f32,
    tx_opt: ?vfx.Tex,
) bool {
    const wc = getOrTraceWallContour(f.wall_id, seed_m);
    const wave_dist: f32 = if (f.spread_speed > 0.01) elapsed * (f.spread_speed * toM) else 999.0;
    const band_w: f32 = @max(f.radius * toM, 1.4);
    const etx_opt = if (fd.emit_tex.len > 0) zon.resolveTex(s, fd.emit_tex, 0.3, 0.4, fd.toon, "", .{ 0, 0 }, 1, false) else tx_opt;
    const fx_pk = if (tx_opt) |tx| tx.pack() else [4]f32{ -1, 0, 0, 0 };
    const m_pk = if (tx_opt) |tx| tx.pack2() else [4]f32{ -1, 0, 0, 1 };

    for ([_]*const WallArm{ &wc.arm_cw, &wc.arm_ccw }) |arm| {
        if (arm.len < 2) continue;
        const total_arc = arm.arc[arm.len - 1];
        var tip_pos: ?Vec2 = null;
        for (0..arm.len - 1) |i| {
            if (arm.arc[i] > wave_dist) break;
            const p0 = arm.pts[i];
            const p1 = arm.pts[i + 1];
            const n0 = arm.normals[i];
            const n1 = arm.normals[i + 1];
            const seg_end_t = std.math.clamp((wave_dist - arm.arc[i]) / @max(arm.arc[i + 1] - arm.arc[i], 0.1), 0, 1);
            const q1 = p0.lerp(p1, seg_end_t);
            const qn1 = n0.lerp(n1, seg_end_t);
            const edge_k = std.math.clamp((wave_dist - arm.arc[i]) / 1.4, 0.25, 1.0);
            const uv_u0 = arm.arc[i] * 0.24 - v.time * fd.scroll[0];
            const uv_u1 = (arm.arc[i] + (arm.arc[i + 1] - arm.arc[i]) * seg_end_t) * 0.24 - v.time * fd.scroll[0];
            const y0 = state.gy(p0);
            const y1 = state.gy(q1);
            const o0 = p0.add(n0.mul(band_w));
            const o1 = q1.add(qn1.mul(band_w));
            const oy0 = state.gy(o0);
            const oy1 = state.gy(o1);
            const ctr = p0.lerp(o1, 0.5);

            // Dark ground shadow base + textured billowing ground shroud.
            b.s.ribbons.append(b.gpa, .{
                .a = .{ p0.x, y0 + 0.06, -p0.y, uv_u0 },
                .b = .{ o0.x, oy0 + 0.06, -o0.y, uv_u0 },
                .c = .{ q1.x, y1 + 0.06, -q1.y, uv_u1 },
                .d = .{ o1.x, oy1 + 0.06, -o1.y, uv_u1 },
                .color = .{ style.ink[0], style.ink[1], style.ink[2], 0.56 * edge_k },
            }) catch {};
            b.s.ribbons.append(b.gpa, .{
                .a = .{ p0.x, y0 + 0.10, -p0.y, uv_u0 },
                .b = .{ o0.x, oy0 + 0.10, -o0.y, uv_u0 },
                .c = .{ q1.x, y1 + 0.10, -q1.y, uv_u1 },
                .d = .{ o1.x, oy1 + 0.10, -o1.y, uv_u1 },
                .color = .{ ground_c[0], ground_c[1], ground_c[2], fd.ground_a * edge_k },
                .fx = fx_pk,
                .sh = .{ 0.25, 0, 0, 1 },
                .ctr = .{ ctr.x, y0 + 0.1, -ctr.y, 0.18 },
                .m = m_pk,
            }) catch {};
            // Vertical billowing wall mist curtain.
            const c0 = p0.add(n0.mul(band_w * 0.18));
            const c1 = q1.add(qn1.mul(band_w * 0.18));
            b.s.ribbons.append(b.gpa, .{
                .a = .{ c0.x, y0 + 0.05, -c0.y, uv_u0 },
                .b = .{ c0.x, y0 + fd.h, -c0.y, uv_u0 },
                .c = .{ c1.x, y1 + 0.05, -c1.y, uv_u1 },
                .d = .{ c1.x, y1 + fd.h, -c1.y, uv_u1 },
                .color = .{ col[0], col[1], col[2], fd.wall_a * edge_k },
                .fx = fx_pk,
                .sh = .{ 0.30, 0, 0, 1 },
                .ctr = .{ ctr.x, y0 + fd.h * 0.5, -ctr.y, 0.25 },
                .m = m_pk,
            }) catch {};
            // Crisp outer rim line along mist boundary.
            if (fd.perimeter_ring and fd.ring_a > 0.01) {
                const seg_o = o1.sub(o0);
                const sl_o = seg_o.len();
                if (sl_o > 0.04) {
                    const rw = fd.ring_w;
                    const rn = Vec2.init(-seg_o.y / sl_o * rw, seg_o.x / sl_o * rw);
                    b.s.ribbons.append(b.gpa, .{
                        .a = .{ o0.x + rn.x, oy0 + 0.12, -(o0.y + rn.y), uv_u0 },
                        .b = .{ o0.x - rn.x, oy0 + 0.12, -(o0.y - rn.y), uv_u0 },
                        .c = .{ o1.x + rn.x, oy1 + 0.12, -(o1.y + rn.y), uv_u1 },
                        .d = .{ o1.x - rn.x, oy1 + 0.12, -(o1.y - rn.y), uv_u1 },
                        .color = .{ ring_c[0], ring_c[1], ring_c[2], fd.ring_a * edge_k },
                    }) catch {};
                }
            }
            if (arm.arc[i + 1] > wave_dist) {
                tip_pos = q1.add(qn1.mul(band_w * 0.45));
            } else if ((i % 4 == 0) and etx_opt != null) {
                const wp = p0.add(n0.mul(band_w * 0.42));
                v.emit(.{
                    .kind = .glow,
                    .n = v.rate(4.0, 1.0 / 60.0),
                    .p = at(wp, 0.35),
                    .jitter = 0.45,
                    .flat = true,
                    .up = 1.4,
                    .life = .{ 0.35, 0.65 },
                    .s0 = fd.emit_size,
                    .s1 = fd.emit_size * 0.35,
                    .col = emit_c,
                    .col2 = col2,
                    .alpha = 0.72,
                    .add = fd.emit_add,
                    .tex = etx_opt,
                });
            }
        }
        if (tip_pos) |tp| if (wave_dist < total_arc) {
            v.part1(at(tp, 0.55), 0.45, k3(ring_c, 2.3));
            b.light(at(tp, 0.75), k3(col, 2.2), 5.0);
            if (etx_opt) |etx| v.emit(.{
                .kind = .glow,
                .n = 2,
                .p = at(tp, 0.4),
                .jitter = 0.35,
                .up = 1.6,
                .life = .{ 0.22, 0.42 },
                .s0 = fd.emit_size * 1.4,
                .s1 = fd.emit_size * 0.4,
                .col = ring_c,
                .col2 = col,
                .alpha = 0.88,
                .add = fd.emit_add,
                .tex = etx,
            });
        };
    }
    return true;
}

pub fn field(v: *Vfx, b: Builder, g: *Game, f: *const game.field.Field) bool {
    if (f.no_vfx) return true;
    const sh = g.w.get(f.owner, .hero) orelse return false;
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(sh.kind) orelse return false;
    const hue = heroPrimary(s, sh.kind);
    const accent = zon.palRgb(s.def.accent);
    const tc = state.color(@intCast(f.team & 1));

    if (f.kind == .tether) {
        var chosen_t: ?zon.TetherVfx = null;
        if (f.slot < 4) {
            chosen_t = s.def.skills[f.slot].tether;
        } else {
            for (&s.def.skills) |*sk| if (sk.tether) |tv| {
                chosen_t = tv;
                break;
            };
        }
        if (chosen_t) |tv| return renderTether(s, v, b, g, f, tv, hue, accent, tc);
    }

    var chosen: ?zon.FieldVfx = null;
    if (f.slot < 4) {
        chosen = s.def.skills[f.slot].field;
    } else {
        for (&s.def.skills) |*sk| if (sk.field) |fd| {
            chosen = fd;
            break;
        };
    }
    const fd = chosen orelse return false;
    const tx_opt = zon.resolveTex(s, fd.tex, 0.8, 0, fd.toon, fd.mask, fd.scroll, fd.mscale, fd.distort);
    const col = k3(resolveColor(fd.col, fd.pal, hue, accent, tc), fd.k);
    const col2 = resolveColor(fd.col2, fd.pal2, hue, accent, tc);
    var ring_c = if (fd.ring_col != null or fd.ring_pal != null) k3(resolveColor(fd.ring_col orelse fd.col, fd.ring_pal, hue, accent, tc), fd.k) else col;
    var ground_c = if (fd.ground_col != null or fd.ground_pal != null) k3(resolveColor(fd.ground_col orelse fd.col, fd.ground_pal, hue, accent, tc), fd.k) else col;
    const emit_c = if (fd.emit_col != null or fd.emit_pal != null) k3(resolveColor(fd.emit_col orelse fd.col, fd.emit_pal, hue, accent, tc), fd.k) else col;
    const prop_c = if (fd.prop_tint_col != null or fd.prop_tint_pal != null) resolveColor(fd.prop_tint_col orelse fd.col, fd.prop_tint_pal, hue, accent, tc) else col;
    const p = f.p.mul(toM);
    const elapsed = @max(0.0, f.dur - f.left);
    const charge_f: f32 = if (f.charge_dur > 0.01) std.math.clamp(elapsed / f.charge_dur, 0, 1) else 1.0;
    if (f.charge_dur > 0.01) {
        ground_c = vfx.m3(ground_c, col2, charge_f);
        if (fd.ring_col2 != null or fd.ring_pal2 != null) {
            const ring_c2 = k3(resolveColor(fd.ring_col2 orelse fd.col, fd.ring_pal2, hue, accent, tc), fd.k);
            ring_c = vfx.m3(ring_c, ring_c2, charge_f);
        }
    }
    const stealth_fade: f32 = if (f.kind == .trap and f.fuse_t <= 0 and f.arm_t <= 0 and fd.trap_stealth_fade > 0.001) fd.trap_stealth_fade else 0;
    var fb = b;
    fb.fade = @max(b.fade, stealth_fade);
    const trap_a_mul: f32 = 1.0 - stealth_fade;
    if (f.shape == .wall_contour) {
        return renderWallContourMist(s, v, b, f, fd, elapsed, p, col, col2, ring_c, ground_c, emit_c, tx_opt);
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
            const post_tx_opt = if (fd.post_tex.len > 0) (zon.resolveTex(s, fd.post_tex, 0.4, 0, fd.toon, "", .{ 0, 0 }, 1, false) orelse tx_opt) else tx_opt;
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
                    @import("vfx_mesh.zig").draw(b, &post_sh, 0.35, v.time);
                }
            }
        }
        if (fd.portal_endpoints or fd.entry_ground_tex.len > 0 or fd.tunnel_beam or fd.endpoint_ground_tex.len > 0 or fd.endpoint_prop != null or fd.ground_crack_tex.len > 0) {
            const p2m = f.p2.mul(toM);
            if (fd.ground_crack_tex.len > 0) if (zon.resolveTex(s, fd.ground_crack_tex, 0.2, 0, fd.toon, "", .{ 0, 0 }, 1, false)) |gctx| {
                const gc_hw = @max(fd.ground_crack_w * 0.5, 0.35);
                b.decalT(gm, r, gc_hw, ground_c, fd.ground_a * trap_a_mul, .strip, seg_ang, 0, 0.06, fd.ground_add, 0, 0, @as(u16, gctx.layer) + 1, gctx.pack2());
            };
            if (fd.entry_ground_tex.len > 0) if (zon.resolveTex(s, fd.entry_ground_tex, 0, 0, fd.toon, "", .{ 0, 0 }, 1, false)) |egtx| {
                const ega = fd.entry_ground_a orelse fd.ground_a;
                b.decalT(p, fd.entry_ground_r, fd.entry_ground_r, ground_c, ega, .disc, v.time * fd.spin * 0.35, 0.25, 0.08, fd.ground_add, 0.45, 0.1, @as(u16, egtx.layer) + 1, egtx.pack2());
            };
            if (fd.endpoint_ground_tex.len > 0) if (zon.resolveTex(s, fd.endpoint_ground_tex, 0, 0, fd.toon, "", .{ 0, 0 }, 1, false)) |egtx2| {
                const ega2 = fd.entry_ground_a orelse fd.ground_a;
                b.decalT(p2m, fd.endpoint_ground_r, fd.endpoint_ground_r, ground_c, ega2 * trap_a_mul, .disc, v.time * fd.spin * 0.35, 0.25, 0.08, fd.ground_add, 0.45, 0.1, @as(u16, egtx2.layer) + 1, egtx2.pack2());
            };
            if (fd.endpoint_prop) |epk| {
                const ep_rf = fieldRiseFrac(elapsed, f.left, fd.rise_dur, fd.sink_dur);
                if (ep_rf > 0.02) {
                    const ep_tinted = fd.prop_tint_col != null or fd.prop_tint_pal != null;
                    const ep_c = if (ep_tinted) resolveColor(fd.prop_tint_col orelse fd.col, fd.prop_tint_pal, hue, accent, tc) else col;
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
                const pr_tx = if (fd.portal_ring_tex.len > 0) (zon.resolveTex(s, fd.portal_ring_tex, 0.4, 0, fd.toon, "", .{ 0, 0 }, 1, false) orelse tx_opt) else tx_opt;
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
                        @import("vfx_mesh.zig").draw(b, &pt_sh, 0.35, v.time);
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
            const scol = if (fd.sweep_col != null or fd.sweep_pal != null) k3(resolveColor(fd.sweep_col orelse fd.col, fd.sweep_pal, hue, accent, tc), fd.k) else col;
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
            @import("vfx_mesh.zig").draw(b, &sp_sh, 0.35, v.time);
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
                @import("vfx_mesh.zig").draw(b, &temp_sh, 0.35, v.time);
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
            @import("vfx_mesh.zig").draw(b, &c_sh, 0.28, v.time);
            b.light(cc.add(.init(0, fd.center_h * 0.7, 0)), k3(col, 2.2), 4.5);
        }
    };
    if (fd.center_fall_tex.len > 0 and fd.center_fall_from_y > 0.01 and charge_f < 0.999) {
        if (zon.resolveTex(s, fd.center_fall_tex, 0.4, 0, fd.toon, "", .{ 0, 0 }, 1, false)) |ftx| {
            const fy = fd.center_fall_from_y + (fd.center_fall_y - fd.center_fall_from_y) * charge_f;
            const fp = c_pos.add(.init(0, fy, 0));
            const fall_c = if (fd.center_fall_col != null or fd.center_fall_pal != null) k3(resolveColor(fd.center_fall_col orelse fd.col, fd.center_fall_pal, hue, accent, tc), fd.k) else col;
            v.sprite(fp, ftx, fd.center_fall_size, fd.center_fall_size, 0.03, fall_c, 0.96, v.time * 2.4);
            v.part1(fp, fd.center_fall_size * 0.45, k3(fall_c, 1.5));
            b.light(fp, k3(fall_c, 1.8), 4.0);
        }
    }
    if (fd.chain_radius_mul > 0) {
        const cr = f.radius * fd.chain_radius_mul;
        const ctex_opt = if (fd.chain_trail_tex.len > 0) zon.resolveTex(s, fd.chain_trail_tex, 0.4, 0, fd.toon, "", .{ 0, 0 }, 1, false) else null;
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
    if (zon.resolveTex(s, fd.ground_tex, 0, 0, fd.toon, "", .{ 0, 0 }, 1, false)) |gtx| {
        const g_ry = if (f.shape == .segment) seg_hw else r;
        const g_rot = if (f.shape == .segment) seg_ang else dir + v.time * fd.spin * 0.25;
        b.decalT(gm, r, g_ry, ground_c, fd.ground_a * trap_a_mul, .disc, g_rot, 0.25, 0.07, fd.ground_add, 0.45, 0.1, @as(u16, gtx.layer) + 1, gtx.pack2());
    }
    if (fd.emit_tex.len > 0) {
        if (zon.resolveTex(s, fd.emit_tex, 0.3, 0.5, fd.toon, "", .{ 0, 0 }, 1, false)) |etx| {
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
                        @import("vfx_mesh.zig").draw(b, &osh, 0.35, v.time);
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
        if (zon.resolveTex(s, fd.enemy_mark_tex, 0.3, 0, fd.toon, "", .{ 0, 0 }, 1, false)) |mtx| {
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

pub fn screenHurtW(g: *Game, raw_hurt: f32) f32 {
    const gp = globalParanoia(g);
    return if (gp > 0.01) -gp else std.math.clamp(raw_hurt, 0, 0.85);
}

pub fn suppressFormSwapDial(kind: data.HeroKind) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    return s.def.suppress_form_swap_dial;
}

pub fn syncPetOut(st: *anim.State, p: Vec2, face: f32, scale: f32, lift_y: f32) void {
    const f2 = Vec2.fromAngle(face);
    const r2 = Vec2.init(f2.y, -f2.x);
    const head_p = at(p.add(f2.mul(1.15 * scale)), lift_y + 1.08 * scale);
    const chest_p = at(p, lift_y + 0.85 * scale);
    st.out = .{
        .skin = @splat(Mat4.identity),
        .head = head_p,
        .skull = at(p.add(f2.mul(0.88 * scale)), lift_y + 1.32 * scale),
        .grip = at(p.add(f2.mul(0.45 * scale)).add(r2.mul(0.42 * scale)), lift_y + 0.55 * scale),
        .off_head = head_p,
        .off_grip = at(p.add(f2.mul(0.45 * scale)).sub(r2.mul(0.42 * scale)), lift_y + 0.55 * scale),
        .foot_r = at(p.add(r2.mul(0.32 * scale)), lift_y),
        .foot_l = at(p.sub(r2.mul(0.32 * scale)), lift_y),
        .shield = chest_p,
        .chest = chest_p,
    };
}

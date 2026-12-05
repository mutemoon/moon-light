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
    team: u8 = 0,
    p: Vec2 = .{},
    face: f32 = 0,
    pose: rig.Pose = .{},
    time: f32 = 0,
    t: f32 = 0,
    dur: f32 = 0,
    col: [3]f32 = style.moon,
};

var g_mgr: ?zon.Manager = null;
var afterimages: [24]Afterimage = @splat(.{});
var nafter: usize = 0;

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
    const m = &(g_mgr orelse return &.{});
    var raw: [16]zon.Manager.DirtyUpload = undefined;
    const list = m.collectDirty(&raw);
    for (list, 0..) |item, i| out[i] = .{ .slot = item.slot, .bytes = item.bytes };
    return out[0..list.len];
}

pub fn resetAfterimages() void {
    nafter = 0;
}

pub fn spawnAfterimage(v: *Vfx, g: *Game, e: game.Entity, col: [3]f32, dur: f32) void {
    if (nafter >= afterimages.len) return;
    const h = g.w.get(e, .hero) orelse return;
    const ps = g.w.get(e, .pos) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const wp = ps.p.mul(toM);
    if (!v.visible(wp)) return;
    const st = v.anims.get(e);
    const ap: anim.Pose = .{ .time = v.time, .phase = st.phase, .run = st.run, .stride = st.stride, .turn = st.turn, .accel = st.accel };
    const rp = if (st.clip) |cl| cl.sample(st.clip_t) else anim.idlePose(h.kind, ap);
    afterimages[nafter] = .{
        .kind = h.kind,
        .team = u.team,
        .p = wp,
        .face = ps.face,
        .pose = rp,
        .time = v.time,
        .dur = @max(dur, 0.12),
        .col = col,
    };
    nafter += 1;
}

pub fn stepAfterimages(b: Builder, dt: f32) void {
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
        var gb = b;
        gb.fade = std.math.clamp(0.45 + 0.55 * frac, 0, 0.98);
        const m = Mat4.translate(a.p.x, state.gy(a.p), -a.p.y).mul(Mat4.rotY(a.face)).mul(Mat4.scale(anim.hero_scale, anim.hero_scale, anim.hero_scale));
        anim.heroPosed(gb, a.kind, a.col, m, a.pose, .{ .time = a.time, .flash = 0.25 * (1 - frac) }, 1);
        i += 1;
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
                .head => o.head,
                .grip => o.grip,
                .off_head => o.off_head,
            };
        } else {
            const dh: f32 = switch (pt) {
                .ground => 0,
                .chest => 1.1,
                .head => 2.1,
                .grip, .off_head => 1.2,
            };
            w = at(base_p, dh);
        }
    }
    return w.add(.init(off2.x, up, -off2.y));
}

fn playBeats(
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
) void {
    const accent = zon.palRgb(s.def.accent);
    for (beats) |b| {
        const col = k3(zon.pickCol(b.col, hue, accent, team_col), b.k);
        const col2 = if (b.col2) |c2| zon.pickCol(c2, hue, accent, team_col) else vfx.cool(col);
        const radius = @max(0.15, b.r + @min(sim_r, 8.5) * b.r_mul);
        const height = b.h + @min(sim_range, 16.0) * b.h_mul;
        const dur = @max(0.06, b.dur + sim_dur * b.dur_mul);
        const w = slotPoint(v, b.pt, p, dir, e, b.fwd, b.up, b.right);
        const g2: Vec2 = .{ .x = w.x, .y = -w.z };
        const tex_opt = zon.resolveTex(s, b.tex, b.flow, b.erode, b.toon, b.mask, b.scroll, b.mscale, b.distort);
        const ramp_ptr = zon.pickRamp(b.ramp);
        if (b.shake > 0) v.shake = @max(v.shake, b.shake);
        if (b.what != .afterimage and b.after_count > 0 and !e.isNone()) spawnAfterimage(v, g, e, col, dur);
        switch (b.what) {
            .shell => if (tex_opt) |tx| v.shell(.{
                .kind = b.shell_kind,
                .c = w,
                .r = radius,
                .h = height,
                .dir = dir + b.rot_rel,
                .half = b.half,
                .tilt = b.tilt,
                .delay = b.at,
                .dur = dur,
                .col = col,
                .col2 = col2,
                .a = b.a,
                .tex = tx,
                .ramp = ramp_ptr,
                .s0 = b.s0,
                .spin = b.spin,
                .wrap = b.wrap,
                .rim = b.rim,
                .ink = b.ink,
                .seed = v.rnd(),
            }),
            .stamp => if (tex_opt) |tx| v.mark(.{
                .p = g2,
                .r = radius,
                .ry = if (b.h > 0.01 and b.h != 1.0) b.h else radius,
                .rot = dir + b.rot_rel,
                .delay = b.at,
                .dur = dur,
                .col = col,
                .col2 = col2,
                .a = b.a,
                .kind = .scorch,
                .param = b.spin,
                .height = 0.09,
                .add = b.add,
                .tex = tx.layer + 1,
                .tex2 = tx.pack2(),
                .ramp = ramp_ptr,
            }) else v.shock(g2, radius, dur, col),
            .sprite => if (tex_opt) |tx| v.emit(.{
                .kind = .glow,
                .n = 1,
                .p = w,
                .life = .{ dur, dur },
                .s0 = b.s0 * radius,
                .s1 = b.s1 * radius,
                .col = col,
                .col2 = col2,
                .alpha = b.a,
                .add = b.add,
                .spin = b.spin,
                .over = b.over,
                .tex = tx,
                .ramp = ramp_ptr,
            }),
            .emit => {
                const f2 = Vec2.fromAngle(dir);
                v.emit(.{
                    .kind = b.pk,
                    .n = b.count,
                    .p = w,
                    .jitter = b.jitter * radius,
                    .dir = .init(f2.x, 0.35, -f2.y),
                    .speed = b.speed,
                    .spread = b.spread,
                    .life = b.life,
                    .s0 = b.s0,
                    .s1 = b.s1,
                    .col = col,
                    .col2 = col2,
                    .alpha = b.a,
                    .add = b.add,
                    .spin = b.spin,
                    .over = b.over,
                    .tex = tex_opt,
                    .ramp = ramp_ptr,
                });
            },
            .flash => v.flash(w, radius, col, dur),
            .shock => v.shock(g2, radius, dur, col),
            .light => v.light(w, k3(col, 2.2), radius, dur),
            .fissure => v.fissure(g2, dir + b.rot_rel, radius, b.h * 0.2, dur, col),
            .afterimage => if (!e.isNone()) {
                for (0..@max(b.after_count, 1)) |ai| {
                    _ = ai;
                    spawnAfterimage(v, g, e, col, dur);
                }
            },
        }
    }
}

pub fn cast(v: *Vfx, g: *Game, kind: data.HeroKind, c: anytype) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    v.anims.get(c.src).play(anim.clips(kind).casts[c.slot]);
    if (c.slot >= 4) return true;
    const u = g.w.get(c.src, .unit);
    const tc = state.color(@intCast(if (u) |uu| uu.team else 0));
    playBeats(s, v, g, c.src, s.def.skills[c.slot].cast, c.p.mul(toM), c.dir, c.a.radius * toM, c.a.range * toM, c.a.windup, data.hero(kind).color, tc);
    return true;
}

pub fn release(v: *Vfx, g: *Game, kind: data.HeroKind, c: anytype) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    if (c.slot >= 4) return true;
    const u = g.w.get(c.src, .unit);
    const tc = state.color(@intCast(if (u) |uu| uu.team else 0));
    playBeats(s, v, g, c.src, s.def.skills[c.slot].release, c.p.mul(toM), c.dir, c.a.radius * toM, c.a.range * toM, 0.35, data.hero(kind).color, tc);
    return true;
}

pub fn area(v: *Vfx, g: *Game, kind: data.HeroKind, a: anytype) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    var slot: usize = 3;
    const d = data.hero(kind);
    for (d.abilities, 0..) |ab, idx| if (std.mem.eql(u8, ab.name, a.a.name)) {
        slot = idx;
        break;
    };
    const u = g.w.get(a.src, .unit);
    const tc = state.color(@intCast(if (u) |uu| uu.team else 0));
    playBeats(s, v, g, a.src, s.def.skills[slot].area, a.p.mul(toM), a.dir, a.radius * toM, a.a.range * toM, 0.35, d.color, tc);
    return true;
}

pub fn onHit(v: *Vfx, g: *Game, kind: data.HeroKind, src: game.Entity, hit: Vec3, p: Vec2, push: f32, size: f32, crit: bool, basic: bool) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    const d = data.hero(kind);
    const accent = zon.palRgb(s.def.accent);
    const col = zon.pickCol(s.def.hit.col, d.color, accent, d.color);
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
        // Trigger on_hit beats on slot matching ability style/nearest slot if desired
        for (&s.def.skills) |*sk| if (sk.on_hit.len > 0) {
            playBeats(s, v, g, src, sk.on_hit, p, push, size, 1.0, 0.35, d.color, col);
            break;
        };
    }
    return true;
}

pub fn live(v: *Vfx, b: Builder, g: *Game, h: *const game.comp.Hero, e: game.Entity, team: u8, p: Vec2, face: f32, dash: ?f32, dt: f32) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(h.kind) orelse return false;
    const d = data.hero(h.kind);
    const accent = zon.palRgb(s.def.accent);
    const tc = state.color(@intCast(team));

    if (dash != null and @mod(v.time, 0.09) < dt) {
        spawnAfterimage(v, g, e, k3(d.color, 1.1), 0.28);
    }

    for (s.def.signature) |*sg| {
        if (sg.min_stacks > 0 and h.kit.dyn.stacks.count < sg.min_stacks) continue;
        const col = zon.pickCol(sg.col, d.color, accent, tc);
        const tx = zon.resolveTex(s, sg.tex, 0.4, 0, sg.toon, "", .{ 0, 0 }, 1, false) orelse continue;
        const center = slotPoint(v, sg.pt, p, face, e, 0, sg.up, 0);
        if (sg.shell_kind) |skind| {
            const temp_sh: vfx.Shell = .{
                .kind = skind,
                .c = center,
                .r = sg.orbit_r,
                .h = sg.size,
                .dir = face + v.time * sg.speed,
                .tilt = 0.35,
                .dur = 1,
                .col = col,
                .a = 0.72,
                .tex = tx,
                .spin = sg.spin,
                .ink = sg.ink,
                .rim = 1.1,
            };
            @import("vfx_mesh.zig").draw(b, &temp_sh, 0.35, v.time);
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

pub fn projectile(v: *Vfx, b: Builder, g: *Game, pr: *const game.comp.Projectile, w: Vec3, p: Vec2, face: f32, h_fly: f32) bool {
    const ab = pr.ability orelse return false;
    const sh = g.w.get(pr.src, .hero) orelse return false;
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(sh.kind) orelse return false;
    const d = data.hero(sh.kind);
    var slot: usize = 0;
    for (d.abilities, 0..) |da, i| if (std.mem.eql(u8, da.name, ab.name)) {
        slot = i;
        break;
    };
    const pv = s.def.skills[slot].proj orelse return false;
    const accent = zon.palRgb(s.def.accent);
    const col = zon.pickCol(pv.col, d.color, accent, state.color(@intCast(pr.team)));
    const tx = zon.resolveTex(s, pv.tex, 0.8, 0, pv.toon, pv.mask, .{ 1.2, 0.4 }, 1.6, pv.distort) orelse return false;
    if (pv.shell_kind) |skind| {
        const temp_sh: vfx.Shell = .{
            .kind = skind,
            .c = if (skind == .tornado or skind == .pillar) at(p, 0) else w,
            .r = pv.r,
            .h = pv.h,
            .dir = face,
            .dur = 1,
            .col = col,
            .a = 0.92,
            .tex = tx,
            .spin = pv.spin,
            .ink = pv.ink,
            .rim = 1.2,
        };
        @import("vfx_mesh.zig").draw(b, &temp_sh, 0.35, v.time);
    } else {
        v.emit(.{
            .kind = .glow,
            .n = 1,
            .p = w,
            .life = .{ 0.04, 0.06 },
            .s0 = pv.r * 2.4,
            .s1 = pv.r * 2.4,
            .col = k3(col, 1.3),
            .spin = pv.spin,
            .tex = tx,
        });
    }
    b.decalX(p.sub(Vec2.fromAngle(face).mul(pv.trail_l * 0.7)), pv.trail_l, pv.trail_w, col, 0.9, .trail, face, 0, h_fly, 1, 0, 2);
    b.light(w, k3(col, 2.0), 5.0);
    return true;
}

pub fn field(v: *Vfx, b: Builder, g: *Game, f: *const game.field.Field) bool {
    const sh = g.w.get(f.owner, .hero) orelse return false;
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(sh.kind) orelse return false;
    const d = data.hero(sh.kind);
    const accent = zon.palRgb(s.def.accent);
    const tc = state.color(@intCast(f.team & 1));
    var chosen: ?zon.FieldVfx = null;
    for (&s.def.skills) |*sk| if (sk.field) |fd| {
        chosen = fd;
        break;
    };
    const fd = chosen orelse return false;
    const tx = zon.resolveTex(s, fd.tex, 0.8, 0, fd.toon, fd.mask, fd.scroll, fd.mscale, fd.distort) orelse return false;
    const col = zon.pickCol(fd.col, d.color, accent, tc);
    const col2 = zon.pickCol(fd.col2, d.color, accent, tc);
    const p = f.p.mul(toM);
    var dir: f32 = 0;
    var r: f32 = @max(f.radius * toM, 1.2);
    var c_pos = at(p, 0);
    if (f.shape == .segment) {
        const seg = f.p2.mul(toM).sub(p);
        const mid = p.lerp(f.p2.mul(toM), 0.5);
        c_pos = at(mid, 0);
        r = @max(seg.len() * 0.5, 1.0);
        dir = seg.angle() + std.math.pi * 0.5;
    }
    const temp_sh: vfx.Shell = .{
        .kind = fd.shell_kind,
        .c = c_pos,
        .r = r,
        .h = fd.h,
        .dir = dir,
        .dur = 1,
        .col = col,
        .col2 = col2,
        .a = 0.88,
        .tex = tx,
        .spin = fd.spin,
        .wrap = if (fd.shell_kind == .curtain) 1 else 2,
        .ink = fd.ink,
        .rim = 1.25,
    };
    @import("vfx_mesh.zig").draw(b, &temp_sh, 0.35, v.time);
    if (zon.resolveTex(s, fd.ground_tex, 0, 0, fd.toon, "", .{ 0, 0 }, 1, false)) |gtx| {
        const gm: math.Vec2 = .{ .x = c_pos.x, .y = -c_pos.z };
        b.decalT(gm, r, r, col, 0.72, .disc, dir, 0.25, 0.07, 1, @mod(v.time * 0.4, 1), 0.1, @as(u16, gtx.layer) + 1, gtx.pack2());
    }
    return true;
}

//! Turns simulation state into a draw list: world meshes, decals and camera maths.
const std = @import("std");
const math = @import("math.zig");
const game = @import("sim/game.zig");
const rnd = @import("gfx/renderer.zig");
const style = @import("style.zig");
const assets = @import("assets.zig");
const Asset = assets.Asset;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const rig = @import("rig.zig");
const data = game.data;
const map = game.map;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Game = game.Game;

pub const ally = style.team[0];
pub const enemy = style.team[1];

pub fn teamColor(t: u8) [3]f32 {
    return if (t == 0) ally else enemy;
}

/// Dev close-up of a single hero in a fixed pose.
pub const Stage = struct { kind: data.HeroKind, spin: f32 = 0, fy: f32 = 1.35, fd: f32 = 5.6, pose: anim.Pose = .{ .time = 1 }, rig: ?rig.Pose = null, hidden: bool = false, lod: u8 = 0, pan: f32 = 0 };

pub const Camera = struct {
    at: Vec2 = .{ .x = 1800, .y = 1800 }, // simulation units
    zoom: f32 = 21,
    locked: bool = true,
    vp: Mat4 = .identity,
    eye: Vec3 = .{},
    right: Vec3 = .{},
    up: Vec3 = .{},
    fwd: Vec3 = .{},
    shake: Vec2 = .{},
    pitch: f32 = 0.98, // radians below the horizon
    up0: f32 = 0, // look-at height (dev close-ups)
    const fov: f32 = 0.72;

    pub fn update(c: *Camera, aspect: f32) void {
        c.at.x = std.math.clamp(c.at.x, 0, map.wf);
        c.at.y = std.math.clamp(c.at.y, 0, map.hf);
        // `at` is in simulation units; the camera works in metres.
        const t = Vec3.init(c.at.x / map.unit_per_m + c.shake.x, c.up0, -c.at.y / map.unit_per_m - c.shake.y);
        c.eye = t.add(.init(0, @sin(c.pitch) * c.zoom, @cos(c.pitch) * c.zoom));
        c.vp = Mat4.perspective(fov, aspect, 1, 220).mul(Mat4.lookAt(c.eye, t, .init(0, 1, 0)));
        c.fwd = t.sub(c.eye).norm();
        c.right = c.fwd.cross(.init(0, 1, 0)).norm();
        c.up = c.right.cross(c.fwd);
    }

    /// Studio framing for the hero-select screen, or a close-up of one subject.
    pub const stage: Vec3 = .{ .x = 70, .y = 0, .z = -150 };
    pub fn studio(c: *Camera, aspect: f32, one: ?Stage) void {
        var at = stage.add(.init(0.12, 1.12, 0));
        var dist: f32 = 9.6;
        var asp = aspect;
        if (one) |o| {
            at = stage.add(.init(o.pan, o.fy, 0));
            dist = o.fd;
            asp = 1; // sheets are square
        }
        c.eye = at.add(.init(0, dist * 0.06, dist));
        c.vp = Mat4.perspective(0.62, asp, 0.1, 80).mul(Mat4.lookAt(c.eye, at, .init(0, 1, 0)));
    }

    /// Screen pixel -> point on the ground plane.
    pub fn pick(c: *const Camera, mx: f32, my: f32, w: f32, h: f32) Vec2 {
        const t = @tan(fov / 2);
        const nx = (mx / w * 2 - 1) * t * w / h;
        const ny = (1 - my / h * 2) * t;
        const d = c.fwd.add(c.right.mul(nx)).add(c.up.mul(ny));
        const k = if (d.y < -0.01) -c.eye.y / d.y else 500;
        const p = c.eye.add(d.mul(k));
        return .{ .x = p.x * map.unit_per_m, .y = -p.z * map.unit_per_m };
    }

    pub fn project(c: *const Camera, p: Vec2, height: f32, w: f32, h: f32) ?Vec2 {
        const q = c.vp.apply(.init(p.x / map.unit_per_m, height, -p.y / map.unit_per_m));
        if (q[3] < 0.1) return null;
        return .{ .x = (q[0] / q[3] * 0.5 + 0.5) * w, .y = (q[1] / q[3] * 0.5 + 0.5) * h };
    }
};

/// Lane/water/base mask sampled by the ground shader.
pub const ground_w = 700; // one texel per 20 units
pub const ground_h = 700;
pub fn groundMask(gpa: std.mem.Allocator) ![]u8 {
    const px = try gpa.alloc(u8, ground_w * ground_h * 4);
    for (0..ground_h) |y| for (0..ground_w) |x| {
        const p = Vec2.init((@as(f32, @floatFromInt(x)) + 0.5) * map.wf / ground_w, (@as(f32, @floatFromInt(y)) + 0.5) * map.hf / ground_h);
        var d: f32 = 999;
        for (map.lanes) |l| for (1..l.len) |i| {
            d = @min(d, p.segDist(l[i - 1], l[i]));
        };
        // River runs along the anti-diagonal x + y = S, meandering across it.
        const along = (p.x - p.y) * 0.7071;
        const bend = @sin(along * 0.0011) * 350;
        const river = @abs((p.x + p.y - map.wf) * 0.7071 - bend);
        const bd = @min(p.dist(map.core), p.dist(map.mirror(map.core)));
        const fd = @min(p.dist(map.fountain), p.dist(map.mirror(map.fountain)));
        const o = px[(y * ground_w + x) * 4 ..][0..4];
        o.* = .{ fall(d, 260, 440), fall(river, 300, 550), @max(fall(bd, 850, 950), fall(fd, 600, 700)), 255 };
    };
    return px;
}

fn fall(d: f32, a: f32, b: f32) u8 {
    return @intFromFloat(255 * std.math.clamp((b - d) / (b - a), 0, 1));
}

pub const Builder = struct {
    gpa: std.mem.Allocator,
    s: *rnd.Scene,

    pub const Look = struct { team: [3]f32 = style.porcelain, flash: f32 = 0, frozen: bool = false, glow: f32 = 0, hue: [3]f32 = style.gold, crack: f32 = 0, lod: u8 = 1 };
    pub fn draw(b: Builder, a: Asset, bones: []const Mat4, o: Look) void {
        const base = b.s.bones.items.len;
        b.s.bones.appendSlice(b.gpa, bones) catch return;
        b.s.skinned[@as(usize, @intFromEnum(a)) * 2 + o.lod].append(b.gpa, .{
            .inst = .{ @floatFromInt(base), o.flash, if (o.frozen) 1 else 0, o.glow },
            .team = .{ o.team[0], o.team[1], o.team[2], assets.seamFreq(a) },
            .hue = .{ o.hue[0], o.hue[1], o.hue[2], o.crack },
        }) catch {};
    }
    /// Static one-bone asset.
    pub fn prop(b: Builder, a: Asset, m: Mat4, tint: [3]f32) void {
        b.draw(a, &.{m}, .{ .team = tint });
    }
    pub fn decal(b: Builder, p: Vec2, hx: f32, hy: f32, col: [3]f32, a: f32, kind: f32, rot: f32, param: f32) void {
        b.s.decals.append(b.gpa, .{ .rect = .{ p.x, p.y, hx, hy }, .color = .{ col[0], col[1], col[2], a }, .shape = .{ kind, rot, param, 0 }, .extra = .{ 0.06, 0, 0, 0 } }) catch {}; // lint:ok
    }
    /// Full-control decal: `add` 0 = alpha blended, 1 = additive; `t` is effect progress.
    pub fn decalX(b: Builder, p: Vec2, hx: f32, hy: f32, col: [3]f32, a: f32, kind: vfx.DK, rot: f32, param: f32, h: f32, add_: f32, t: f32, seed: f32) void {
        b.s.decals.append(b.gpa, .{ .rect = .{ p.x, p.y, hx, hy }, .color = .{ col[0], col[1], col[2], a }, .shape = .{ @floatFromInt(@intFromEnum(kind)), rot, param, 0 }, .extra = .{ h, add_, t, seed } }) catch {};
    }
    pub fn light(b: Builder, p: Vec3, col: [3]f32, r: f32) void {
        b.s.lights.append(b.gpa, .{ .{ p.x, p.y, p.z, r }, .{ col[0], col[1], col[2], 0 } }) catch {};
    }
    pub fn ring(b: Builder, p: Vec2, r: f32, w: f32, col: [3]f32, a: f32) void {
        b.decal(p, r, r, col, a, 0, 0, w);
    }
};

fn hash(a: usize) f32 {
    var x: u64 = a *% 0x9E3779B97F4A7C15;
    x ^= x >> 31;
    x *%= 0xBF58476D1CE4E5B9;
    x ^= x >> 29;
    return @as(f32, @floatFromInt(x % 4096)) / 4096;
}

/// Scenery is placed in metres; map data is in units.
const to_m: f32 = 1.0 / map.unit_per_m;

fn scenery(b: Builder, cam: *const Camera) void {
    for (map.rocks, 0..) |rk0, i| {
        const rr = rk0.r * to_m;
        for (0..2) |side| {
            const p = (if (side == 0) rk0.p else map.mirror(rk0.p)).mul(to_m);
            if (!near(cam, p, rr + 1.5)) continue;
            // One anchor rock, pines around it, smaller rocks at the rim: a composed clump, not scatter.
            const sd0 = i * 131 + side * 7;
            const ar = rr * 0.42;
            b.prop(if (i % 2 == 0) .rock_a else .rock_b, Mat4.trs(.init(p.x, 0, -p.y), hash(sd0) * 6.28, 0, .init(ar, ar * 0.95, ar)), style.porcelain);
            const n: usize = @intFromFloat(@max(4, rr * 1.9));
            for (0..n) |j| {
                const sd = sd0 + 1000 + j * 17;
                const a = (@as(f32, @floatFromInt(j)) + hash(sd) * 0.6) / @as(f32, @floatFromInt(n)) * std.math.tau;
                const ring: f32 = if (j % 2 == 0) 0.80 else 0.52;
                const q = p.add(Vec2.fromAngle(a).mul(rr * ring));
                const h = hash(sd + 2);
                if (j % 4 == 3) {
                    const k = 0.45 + h * 0.4;
                    b.prop(if (h > 0.5) .rock_a else .rock_b, Mat4.trs(.init(q.x, 0, -q.y), h * 40, 0, .init(k, k, k)), style.porcelain);
                } else {
                    const k = 0.85 + h * 0.45;
                    b.prop(if (hash(sd + 3) > 0.45) .pine_a else .pine_b, Mat4.trs(.init(q.x, -0.05, -q.y), h * 40, 0, .init(k, k * (0.9 + 0.3 * hash(sd + 4)), k)), style.porcelain);
                }
            }
        }
    }
    // Lanterns mark the lane verges; each side lights its own half (x + y < S is team 0).
    for (map.lanes, 0..) |l, li| for (1..l.len) |i| {
        const a0 = l[i - 1].mul(to_m);
        const a1 = l[i].mul(to_m);
        const d = a1.sub(a0);
        if (li == 1 and i == 1) continue;
        const side = Vec2.init(-d.y, d.x).norm();
        for ([_]f32{ -1, 1 }) |sg| {
            const p = a0.add(d.mul(0.5)).add(side.mul(sg * 4.6));
            if (!near(cam, p, 1)) continue;
            b.prop(.lantern, Mat4.trs(.init(p.x, 0, -p.y), 0, 0, .init(1, 1, 1)), style.team[if (p.x + p.y < map.wf * to_m) 0 else 1]);
            b.light(.init(p.x, 1.2, -p.y), style.k(style.ember, 0.55), 4.5);
        }
    };
    // Pine wall around the playable area.
    const S = map.wf * to_m;
    for (0..260) |i| {
        const t = @as(f32, @floatFromInt(i)) / 260 * 4 * S;
        const j = hash(i + 900) * 4;
        const p: Vec2 = if (t < S) .init(t, S + 1 + j) else if (t < 2 * S) .init(S + 1 + j, t - S) else if (t < 3 * S) .init(t - 2 * S, -1 - j) else .init(-1 - j, t - 3 * S);
        if (!near(cam, p, 2.5)) continue;
        const k = 1.2 + hash(i + 50) * 0.7;
        b.prop(if (hash(i) > 0.75) .rock_a else if (hash(i + 7) > 0.4) .pine_a else .pine_b, Mat4.trs(.init(p.x, -0.1, -p.y), j * 9, 0, .init(k, k * 1.1, k)), style.porcelain);
    }
}

/// `p` and `r` in metres.
fn near(cam: *const Camera, p: Vec2, r: f32) bool {
    const k = cam.zoom;
    const d = p.sub(cam.at.mul(to_m));
    return @abs(d.x) < k * 1.15 + r and d.y < k * 1.15 + r and d.y > -k * 0.75 - r;
}

pub fn build(g: *Game, b: Builder, cam: *const Camera, fx: *vfx.Vfx, alpha: f32, time: f32, dt: f32) void {
    scenery(b, cam);
    for (0..2) |t| b.ring(map.forTeam(map.fountain, @intCast(t)).mul(to_m), map.fountain_radius * to_m, 0.2, teamColor(@intCast(t)), 0.6);
    var q = g.w.query(&.{ .unit, .pos });
    while (q.next()) |row| {
        const u = row.get(.unit);
        if (!u.alive) continue;
        const ps = row.get(.pos);
        const p = ps.prev.lerp(ps.p, alpha).mul(to_m);
        if (!near(cam, p, 4)) continue;
        const pose, const face = fx.anims.pose(g, row.e, ps.face, dt, time);
        switch (u.kind) {
            .hero => {
                const h = g.w.get(row.e, .hero).?;
                const mine = row.e.eql(g.player);
                b.ring(p, 0.95, if (mine) 0.10 else 0.07, if (mine) style.ui.good else teamColor(u.team), 0.7);
                anim.hero(b, h.kind, u.team, p, face, pose, fx.anims.get(row.e), dt);
            },
            .tower => {
                const t = g.w.get(row.e, .tower).?;
                const hp = row.w.get(row.e, .health).?;
                const at = g.w.get(row.e, .attack).?;
                const aim_at = if (g.w.get(t.target, .pos)) |tp| tp.p.mul(to_m).sub(p).angle() else 0;
                // Towers have no swing state; derive the kick from their cooldown.
                const since = row.w.get(row.e, .stats).?.attackPeriod() - at.cd;
                const strike: f32 = if (t.target.isNone()) 0 else std.math.clamp(1 - since / 0.3, 0, 1);
                anim.tower(b, u.team, t.tier, p, time, t.vulnerable, 1 - hp.hp / hp.max, strike, aim_at, pose.flash);
                // Warn the player when in range of a hostile tower.
                if (u.team != 0) if (g.w.get(g.player, .pos)) |pp| {
                    const rr = (data.tower_stats.range + u.radius) * to_m;
                    const d = pp.p.mul(to_m).dist(p);
                    if (d < rr + 4) b.ring(p, rr, 0.14, enemy, if (t.target.eql(g.player)) 0.95 else 0.4 * std.math.clamp((rr + 4 - d) / 4, 0.2, 1));
                };
            },
            .core => {
                const hp = g.w.get(row.e, .health).?;
                anim.core(b, u.team, p, time, 1 - hp.hp / hp.max, pose.flash);
            },
            else => anim.minion(b, u.kind, u.team, u.empowered, p, face, pose),
        }
    }
    // Small simulation-side markers: move pings, blinks, teleports, lifeline.
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |row| {
        const f = row.get(.fx);
        const p = row.get(.pos).p.mul(to_m);
        const R = f.radius * to_m;
        const t = std.math.clamp((f.t + alpha * game.dt) / f.dur, 0, 1);
        switch (f.kind) {
            .ring => {
                b.ring(p, R * (1 - t) + 0.1, 0.10, f.color, 1 - t);
                b.decalX(p, R, R, f.color, (1 - t) * 0.5, .glow, 0, 0, 0.06, 1, t, 0);
            },
            else => {
                b.decalX(p, R * 1.6, R * 1.6, f.color, 1, .shock, 0, 0, 0.07, 1, t, 0);
                b.decalX(p, R, R, f.color, 1 - t, .dial, 0, 1, 0.07, 1, t, 2);
                for (0..10) |i| { // vertical light streaks
                    const a = hash(i) * std.math.tau;
                    const d = R * 0.8 * @sqrt(hash(i + 9));
                    b.s.particles.append(b.gpa, .{ .pos_size = .{ p.x + @cos(a) * d, 0.6 + t * 2, -p.y + @sin(a) * d, 0.05 }, .color = .{ f.color[0] * 2, f.color[1] * 2, f.color[2] * 2, 1 - t }, .axis = .{ 0, 0.9 * (1 - t) + 0.1, 0, 0 }, .param = .{ 1, 0, t, 1 } }) catch {};
                }
            },
        }
    }
    fx.update(g, b, cam, alpha, dt);
}

/// Hero-select stage: full-detail models on lit pedestals.
pub fn showcase(b: Builder, time: f32, hovered: ?usize) void {
    for (0..data.hero_count) |i| {
        const f = slotOffset(i);
        const o = Camera.stage.add(.init(f * 3.7, 0, 0));
        const kind: data.HeroKind = @enumFromInt(i);
        const col = data.hero(kind).color;
        const hot: f32 = if (hovered == i) 1 else 0;
        b.prop(.pedestal, Mat4.trs(o, pi2 / 4, 0, .init(0.95, 1, 0.95)), col);
        b.decalX(.{ .x = o.x, .y = -o.z }, 1.2, 1.2, col, 0.4 + hot * 0.5, .dial, 0, 1 - f * 0.45 - 0.4, 0.012, 1, 0, f);
        const yaw = -pi2 + 0.32 - f * 0.12 + @sin(time * 0.5 + f) * 0.14;
        const pose: anim.Pose = .{ .time = time + f * 2 };
        const k: f32 = 1.30;
        anim.heroPosed(b, kind, ally, Mat4.translate(o.x, 0, o.z).mul(Mat4.rotY(yaw)).mul(Mat4.scale(k, k, k)), anim.idlePose(pose), pose, 0);
        b.light(o.add(.init(-1.6, 2.2, 1.8)), style.k(style.ember, 0.4), 4);
        b.light(o.add(.init(1.4, 2.4, -1.6)), .{ col[0] * 0.9, col[1] * 0.9, col[2] * 0.9 }, 4);
        for (0..8) |j| {
            const a = hash(i * 31 + j) * std.math.tau + time * 0.2;
            const t = @mod(time * 0.16 + hash(j * 7 + i), 1);
            b.s.particles.append(b.gpa, .{ .pos_size = .{ o.x + @cos(a) * 1.3, t * 3.2, o.z + @sin(a) * 1.3, 0.03 }, .color = .{ col[0] * 1.6, col[1] * 1.6, col[2] * 1.6, @sin(t * std.math.pi) }, .axis = .{ 0, 0, 0, 0 }, .param = .{ 0, 0, t, 1 } }) catch {};
        }
    }
}
pub fn single(b: Builder, st: Stage, time: f32) void {
    _ = time;
    const o = Camera.stage;
    b.prop(.pedestal, Mat4.trs(o, 0.4, 0, .init(1, 1, 1)), style.porcelain);
    if (!st.hidden) anim.heroPosed(b, st.kind, ally, Mat4.translate(o.x, 0, o.z).mul(Mat4.rotY(st.spin)).mul(Mat4.scale(1.3, 1.3, 1.3)), st.rig orelse anim.idlePose(st.pose), st.pose, st.lod);
    const col = data.hero(st.kind).color;
    b.light(o.add(.init(-1.6, 2.2, 1.8)), style.k(style.ember, 0.4), 4);
    b.light(o.add(.init(1.4, 2.4, -1.6)), .{ col[0] * 0.9, col[1] * 0.9, col[2] * 0.9 }, 4);
}
/// Horizontal slot of hero `i` on the select stage, centred.
pub fn slotOffset(i: usize) f32 {
    return @as(f32, @floatFromInt(i)) - @as(f32, @floatFromInt(data.hero_count - 1)) / 2;
}
const pi2: f32 = std.math.pi / 2.0;

/// Aim preview for a held ability key. `p` and `cursor` are in units; ability sizes are converted here.
/// A cone's radius is an angle and stays as it is.
pub fn aim(b: Builder, p0: Vec2, cursor0: Vec2, a: *const data.Ability) void {
    const p = p0.mul(to_m);
    const d = cursor0.sub(p0).mul(to_m);
    const dir = d.norm();
    const range = a.range * to_m;
    const radius = a.radius * to_m;
    const col = style.moon;
    switch (a.kind) {
        .bolt => b.decal(p.add(dir.mul(range / 2)), range / 2, radius, col, 0.45, 4, dir.angle(), 0),
        .cone => b.decal(p, range, range, col, 0.45, 3, dir.angle(), a.radius),
        .nova => b.decal(p, radius, radius, col, 0.35, 1, 0, 0),
        .zone => {
            b.ring(p, range, 0.1, col, 0.6);
            b.decal(p.add(dir.mul(@min(d.len(), range))), radius, radius, col, 0.4, 1, 0, 0);
        },
        .dash => {
            b.ring(p, range, 0.1, col, 0.6);
            const r = @max(radius, 0.7);
            b.decal(p.add(dir.mul(@min(d.len(), range))), r, r, col, 0.4, 1, 0, 0);
        },
        .self_buff => {},
        .special => b.ring(p, radius, 0.1, col, 0.5),
    }
}

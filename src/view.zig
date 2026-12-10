//! Turns simulation state into a draw list: world meshes, decals and camera maths.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const rnd = @import("gfx/renderer.zig");
const style = @import("style.zig");
const assets = @import("assets.zig");
const Asset = assets.Asset;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const hero_anim = @import("hero_anim.zig");
const rig = @import("rig.zig");
const data = game.data;
const map = game.map;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Game = game.Game;
const scene = @import("gfx/scene.zig");
const state = @import("view_state.zig");

comptime {
    std.debug.assert(Game.sight_n == scene.fog_side);
}

pub const ally = state.ally;
pub const enemy = state.enemy;
const scatter = @import("scatter.zig");
const view_aim = @import("view_aim.zig");
const vfx_sim_fx = @import("vfx_sim_fx.zig");
const zon_play = @import("vfx_zon_play.zig");
const terrain = map.terrain;

/// Which team the viewer plays lives in `view_state.side`. The far side sees the world turned 180 degrees.
pub fn teamColor(t: u8) [3]f32 {
    return state.color(t);
}
pub fn turnSign() f32 {
    return state.turnSign();
}
/// Floor height in metres under a point in metres.
pub fn gy(p: Vec2) f32 {
    return state.gy(p);
}

/// Dev close-up of a single hero in a fixed pose.
pub const Stage = struct { kind: data.HeroKind, spin: f32 = 0, fy: f32 = 1.35, fd: f32 = 5.6, pose: anim.Pose = .{ .time = 1 }, rig: ?rig.Pose = null, hidden: bool = false, lod: u8 = 0, pan: f32 = 0 };

pub const Camera = struct {
    /// Camera distance range in metres: the wheel stops at `zoom_max`, the widest view.
    pub const zoom_min: f32 = 14;
    pub const zoom_max: f32 = 30;
    pub const zoom_default: f32 = 21;

    at: Vec2 = .{ .x = 1800, .y = 1800 }, // simulation units
    zoom: f32 = zoom_default,
    locked: bool = true,
    vp: Mat4 = .identity,
    eye: Vec3 = .{},
    right: Vec3 = .{},
    up: Vec3 = .{},
    fwd: Vec3 = .{},
    shake: Vec2 = .{},
    pitch: f32 = 0.98, // radians below the horizon
    up0: f32 = 0, // look-at height (dev close-ups)
    lift: f32 = 0, // floor under the focus, eased
    fov: f32 = 0.72,
    yaw: f32 = 0,
    roll: f32 = 0,
    cinematic: bool = false,

    pub fn update(c: *Camera, aspect: f32) void {
        c.at.x = std.math.clamp(c.at.x, 0, map.wf);
        c.at.y = std.math.clamp(c.at.y, 0, map.hf);
        // `at` is in simulation units; the camera works in metres.
        const t = Vec3.init(c.at.x / map.unit_per_m + c.shake.x, c.up0 + c.lift, -c.at.y / map.unit_per_m - c.shake.y);
        const horiz = @cos(c.pitch) * c.zoom;
        const ts = turnSign();
        c.eye = t.add(.init(@sin(c.yaw) * horiz * ts, @sin(c.pitch) * c.zoom, @cos(c.yaw) * horiz * ts));
        c.fwd = t.sub(c.eye).norm();
        const base_r = c.fwd.cross(.init(0, 1, 0)).norm();
        const base_u = base_r.cross(c.fwd);
        const cr = @cos(c.roll);
        const sr = @sin(c.roll);
        c.right = base_r.mul(cr).add(base_u.mul(sr));
        c.up = c.right.cross(c.fwd);
        c.vp = Mat4.perspective(c.fov, aspect, 1, 320).mul(Mat4.lookAt(c.eye, t, c.up));
    }

    /// Studio framing for the hero-select screen, or a close-up of one subject.
    pub const stage: Vec3 = .{ .x = 70, .y = 0.04, .z = -150 };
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

    /// Scenic drifting vista over the live Moon Canyon for the Home screen.
    pub fn homeVista(c: *Camera, aspect: f32, time: f32) void {
        c.at = .{ .x = 1650 + @sin(time * 0.09) * 180, .y = 1650 + @cos(time * 0.07) * 180 };
        c.zoom = 17.5;
        c.pitch = 0.74;
        c.up0 = 0.7;
        c.lift = gy(c.at.mul(to_m));
        c.update(aspect);
    }

    /// Full-aspect studio framing for Draft and Hero Library showcases.
    pub fn studioFramed(c: *Camera, aspect: f32, pan: f32, fy: f32, fd: f32) void {
        const at = stage.add(.init(pan, fy, 0));
        c.eye = at.add(.init(0, fd * 0.06, fd));
        c.vp = Mat4.perspective(0.62, aspect, 0.1, 80).mul(Mat4.lookAt(c.eye, at, .init(0, 1, 0)));
    }

    /// Screen pixel -> point on the ground plane.
    pub fn pick(c: *const Camera, mx: f32, my: f32, w: f32, h: f32) Vec2 {
        const t = @tan(c.fov / 2);
        const nx = (mx / w * 2 - 1) * t * w / h;
        const ny = (1 - my / h * 2) * t;
        const d = c.fwd.add(c.right.mul(nx)).add(c.up.mul(ny));
        var p = c.eye;
        // March onto the rolling floor.
        var fl: f32 = 0;
        for (0..6) |_| {
            const k = if (d.y < -0.01) (fl - c.eye.y) / d.y else 500;
            p = c.eye.add(d.mul(k));
            fl = gy(.{ .x = p.x, .y = -p.z });
        }
        return .{ .x = p.x * map.unit_per_m, .y = -p.z * map.unit_per_m };
    }

    pub fn project(c: *const Camera, p: Vec2, height: f32, w: f32, h: f32) ?Vec2 {
        const q = c.vp.apply(.init(p.x / map.unit_per_m, height + gy(p.mul(to_m)), -p.y / map.unit_per_m));
        if (q[3] < 0.1) return null;
        return .{ .x = (q[0] / q[3] * 0.5 + 0.5) * w, .y = (q[1] / q[3] * 0.5 + 0.5) * h };
    }
};

/// Terrain fields for the GPU (layout in shaders/terrain.glsl).
pub const ground_w = 592;
pub const ground_h = 1184;
pub fn groundMask(gpa: std.mem.Allocator) ![]u8 {
    terrain.ensure();
    const px = try gpa.alloc(u8, ground_w * ground_h * 4);
    for (0..ground_w) |y| for (0..ground_w) |x| {
        const p = Vec2.init((@as(f32, @floatFromInt(x)) + 0.5) * terrain.size / ground_w, (@as(f32, @floatFromInt(y)) + 0.5) * terrain.size / ground_w);
        px[(y * ground_w + x) * 4 ..][0..4].* = .{ u8f(terrain.laneAt(p)), u8f(terrain.pave(p)), u8f(terrain.ash(p)), u8f(0.5 + terrain.wall(p) / 12) };
        const h: u16 = @intFromFloat(std.math.clamp((terrain.ground(p) + 2) / 8, 0, 1) * 65535);
        px[((y + ground_w) * ground_w + x) * 4 ..][0..4].* = .{ @truncate(h >> 8), @truncate(h), u8f(0.5 + terrain.water(p) / 24), u8f(0.5 - terrain.brush(p) * 0.6) };
    };
    return px;
}
fn u8f(x: f32) u8 {
    return @intFromFloat(255 * std.math.clamp(x, 0, 1));
}

pub const Builder = @import("gfx/builder.zig").Builder;

fn hash(a: usize) f32 {
    var x: u64 = a *% 0x9E3779B97F4A7C15;
    x ^= x >> 31;
    x *%= 0xBF58476D1CE4E5B9;
    x ^= x >> 29;
    return @as(f32, @floatFromInt(x % 4096)) / 4096;
}

/// Scenery is placed in metres; map data is in units.
const to_m: f32 = 1.0 / map.unit_per_m;

/// Ground tiles and water under a view centred on `at` (metres).
pub fn tiles(b: Builder, at: Vec2, reach: f32) void {
    for (0..rnd.tile_row) |y| for (0..rnd.tile_row) |x| {
        const c = Vec2.init(@as(f32, @floatFromInt(x)) * 14 - 21, @as(f32, @floatFromInt(y)) * 14 - 21);
        if (@abs(c.x - at.x) > reach + 7 or @abs(c.y - at.y) > reach + 7) continue;
        const i: u32 = @intCast(y * rnd.tile_row + x);
        b.s.tiles.append(b.gpa, i) catch {};
        if (@max(@abs(c.x - 70), @abs(c.y - 70)) < 77 and wet(c)) b.s.tiles.append(b.gpa, i + rnd.water_tile) catch {};
    };
}
fn wet(c: Vec2) bool {
    for (0..5) |j| for (0..5) |i| {
        const p = c.add(.init(@as(f32, @floatFromInt(i)) * 3.5 - 7, @as(f32, @floatFromInt(j)) * 3.5 - 7));
        if (terrain.water(p) < 2.6) return true;
    };
    return false;
}

/// The slow swell every glow shares (skin.frag `breath`), out of step from place to place: 0..1.
fn breath(time: f32, p: Vec2) f32 {
    const x = 0.5 + 0.5 * @sin(time * 1.35 + terrain.noise(p.x * 0.05, p.y * 0.05) * std.math.tau * 2);
    return x * x * (3 - 2 * x);
}

/// How far each brush patch has thinned around our own heroes, 0..1, eased over about a quarter second.
const thinned = &state.thinned;
const Ally = struct { p: Vec2, patch: u8 };

/// Our heroes standing in brush, and each patch eased toward thin (someone of ours inside) or full.
fn allies(g: *Game, alpha: f32, dt: f32, out: *[game.team_size]Ally) []Ally {
    var n: usize = 0;
    var want: [256]bool = @splat(false);
    for (g.heroes[state.side]) |e| {
        const u = g.w.get(e, .unit) orelse continue;
        if (!u.alive or u.brush == 0) continue;
        const ps = g.w.get(e, .pos).?;
        want[u.brush] = true;
        out[n] = .{ .p = ps.prev.lerp(ps.p, alpha).mul(to_m), .patch = u.brush };
        n += 1;
    }
    const k = 1 - @exp(-dt * 9);
    for (thinned, want) |*t, w| t.* += ((if (w) @as(f32, 1) else 0) - t.*) * k;
    return out[0..n];
}

/// Our heroes in brush turn translucent with their patch (same ease as the grass), never fully gone: the silhouette stays readable.
/// Enemies get 0, so a foe inside brush stays hidden by the fog rule and is never shown by the fade.
pub fn heroFade(team: u8, brush: u8) f32 {
    return state.heroFade(team, state.side, brush);
}

/// Thinning of one brush item: the whole patch goes to glass, most of all within a few metres of the hero inside,
/// the far rim keeping more of its body so the patch still reads as a place.
fn thinAt(p: Vec2, near_: []const Ally) f32 {
    const patch = terrain.brushAt(p);
    if (patch == 0 or thinned[patch] < 0.005) return 0;
    var close: f32 = 0;
    for (near_) |a| if (a.patch == patch) {
        const d = a.p.dist(p);
        close = @max(close, std.math.clamp((4.5 - d) / 3.0, 0, 1));
    };
    return thinned[patch] * (0.40 + 0.40 * close * close * (3 - 2 * close));
}

fn scenery(b: Builder, cam: *const Camera, time: f32, ours: []const Ally) void {
    tiles(b, cam.at.mul(to_m), cam.zoom * 1.25);
    for (0..assets.chunks) |y| for (0..assets.chunks) |x| {
        const i = y * assets.chunks + x;
        const c = Vec2.init((@as(f32, @floatFromInt(x)) + 0.5) * assets.chunk_m - assets.chunk_margin, (@as(f32, @floatFromInt(y)) + 0.5) * assets.chunk_m - assets.chunk_margin);
        if (!near(cam, c, assets.chunk_m * 0.5 + 2)) continue;
        b.prop(assets.chunk(i), .identity, style.porcelain);
        for (scatter.items.items[scatter.first[i]..scatter.first[i + 1]]) |it| {
            const small = assets.small(it.asset);
            if (!near(cam, it.p, if (small) 0.2 else 1.5) or (small and cam.zoom > 60)) continue;
            var yaw = it.yaw;
            var roll: f32 = 0;
            if (small and it.asset != .lily and it.asset != .pebbles) { // the wind crosses the patch as a wave
                const w = @sin(time * 1.3 + it.p.x * 0.5 + it.p.y * 0.35) * 0.10 + @sin(time * 2.9 + it.p.x * 1.7) * 0.03;
                roll = -0.06 + w;
                yaw += w * 0.4;
            }
            const fade = if (it.asset == .reed or it.asset == .rush or it.asset == .bush) thinAt(it.p, ours) else 0;
            b.draw(it.asset, &.{Mat4.trs(.init(it.p.x, it.y, -it.p.y), yaw, roll, it.s)}, .{ .hue = it.hue, .crack = it.vein, .fade = fade });
        }
    };
    for (scatter.glows.items, 0..) |g, i| { // pollen over the moon-bells, embers at the kiln mouths
        if (!near(cam, g.p, 3)) continue;
        const y = gy(g.p);
        const col = if (g.hot) style.ember else style.lumen;
        const br = breath(time, g.p);
        if (g.hot) b.light(.init(g.p.x, y + 0.5, -g.p.y), style.k(style.ember, (0.75 + 0.40 * br) * (1.0 + 0.10 * @sin(time * 5.1 + g.p.x))), 4.2);
        for (0..3) |j| {
            const h = hash(i * 7 + j);
            const t = @mod(time * (0.07 + 0.05 * h) + h * 9, 1);
            const a = h * 40 + time * (0.3 + 0.3 * h);
            const r = (if (g.hot) @as(f32, 0.4) else 1.0) * (0.4 + h);
            b.s.particles.append(b.gpa, .{ .pos_size = .{ g.p.x + @cos(a) * r, y + 0.25 + t * (0.7 + h), -g.p.y + @sin(a) * r, 0.035 + 0.02 * h }, .color = .{ col[0] * 1.3, col[1] * 1.3, col[2] * 1.3, (0.45 + 0.55 * br) * @sin(t * std.math.pi) }, .axis = .{ 0, 0, 0, 0 }, .param = .{ 0, 0, t, 1 } }) catch {};
        }
    }
    for (scatter.lamps.items) |l| {
        if (!near(cam, l.p, 4)) continue;
        const y = gy(l.p);
        b.prop(.lantern, Mat4.trs(.init(l.p.x, y, -l.p.y), l.p.x, 0, .init(1, 1, 1)), teamColor(l.team));
        b.light(.init(l.p.x, y + 1.2, -l.p.y), style.k(style.ember, 1.2 + 0.5 * breath(time, l.p)), 6.5);
    }
}

/// `p` and `r` in metres.
fn near(cam: *const Camera, p: Vec2, r: f32) bool {
    const k = cam.zoom;
    if (cam.cinematic) return p.dist(cam.at.mul(to_m)) < @max(k * 1.75, 22.0) + r;
    const d = p.sub(cam.at.mul(to_m)).mul(turnSign());
    return @abs(d.x) < k * 1.15 + r and d.y < k * 1.15 + r and d.y > -k * 0.75 - r;
}

/// Fog of war for the viewer's side: every cell the side has ever had in sight this match.
const fog_n = Game.sight_n * Game.sight_n;
var explored: [fog_n]bool = @splat(false);
var fog_clock: f32 = -1;
var fog_cells: rnd.Fog = @splat(0);
/// Eased visibility per cell, 0..1 (1 in sight, `fog_seen` seen before, 0 never), and its two blur passes.
var fog_vis: [fog_n]f32 = @splat(0);
var fog_blur: [fog_n]f32 = undefined;
var fog_tmp: [fog_n]f32 = undefined;
/// Time constants (s) of the ease: rising to ~90% in about 0.2 s, falling in about 0.5 s.
const fog_rise: f32 = 0.09;
const fog_fall: f32 = 0.22;
const fog_seen: f32 = 110.0 / 255.0;

/// Fills `fog_cells`: visibility eased per frame, then softened over neighbouring metres so the edge is not stepped.
/// A clock that runs backwards means a new match.
fn fogOfWar(g: *Game, dt: f32) void {
    if (g.time < fog_clock) {
        @memset(&explored, false);
        @memset(&fog_vis, 0);
        watch = @splat(Watch{});
    }
    fog_clock = g.time;
    const k_rise = 1 - @exp(-dt / fog_rise);
    const k_fall = 1 - @exp(-dt / fog_fall);
    for (&fog_vis, 0..) |*v, i| {
        const s = g.sightGrid()[state.side][i];
        if (s != 0) explored[i] = true;
        const target: f32 = if (s != 0) 1 else if (explored[i]) fog_seen else 0;
        v.* += (target - v.*) * (if (target > v.*) k_rise else k_fall);
    }
    const n = Game.sight_n;
    for (0..n) |y| for (0..n) |x| { // [1 2 1] along x, clamped at the map edge
        const l = fog_vis[y * n + @max(x, 1) - 1];
        const r = fog_vis[y * n + @min(x + 1, n - 1)];
        fog_tmp[y * n + x] = (l + 2 * fog_vis[y * n + x] + r) * 0.25;
    };
    for (0..n) |y| for (0..n) |x| { // then along y
        const u = fog_tmp[@max(y, 1) * n + x - n];
        const d = fog_tmp[@min(y + 1, n - 1) * n + x];
        fog_blur[y * n + x] = (u + 2 * fog_tmp[y * n + x] + d) * 0.25;
    };
    for (&fog_cells, fog_blur) |*c, v| c.* = @intFromFloat(@round(std.math.clamp(v, 0, 1) * 255));
}

/// Enemy visibility as we last saw it, one per entity slot. `t` is seconds since it last changed between seen and unseen.
const Watch = struct { e: game.Entity = .none, seen: bool = false, t: f32 = 1e3, p: Vec2 = .{ .x = 0, .y = 0 }, face: f32 = 0 };
var watch: [game.comp.World.capacity_n]Watch = @splat(.{});
/// Seconds an enemy takes to fade in as it enters our sight, and the ghost it leaves behind as it goes.
const fade_in: f32 = 0.2;
const ghost_out: f32 = 0.3;

/// Steps one enemy's sight state and returns how much of its body is still hidden (1 = not yet faded in).
/// While it is seen, its spot is kept for the ghost; the ghost uses only that spot, never its live position.
fn sightStep(e: game.Entity, seen: bool, p: Vec2, face: f32, dt: f32) f32 {
    const w = &watch[e.index];
    if (!w.e.eql(e)) w.* = .{ .e = e };
    if (seen != w.seen) {
        w.seen = seen;
        w.t = 0;
    }
    w.t += dt;
    if (!seen) return 0;
    w.p = p;
    w.face = face;
    return 1 - std.math.clamp(w.t / fade_in, 0, 1);
}

/// Enemies that just left our sight: drawn where we last saw them, dissolving over `ghost_out`.
fn ghosts(g: *Game, b: Builder, cam: *const Camera, fx: *vfx.Vfx, dt: f32) void {
    for (&watch) |*w| {
        if (w.seen or w.t >= ghost_out) continue;
        const u = g.w.get(w.e, .unit) orelse continue;
        if (!u.alive or !near(cam, w.p, 4)) continue;
        var gb = b;
        gb.fade = std.math.clamp(w.t / ghost_out, 0, 1);
        switch (u.kind) {
            .tower, .core, .barracks => continue, // buildings stay where they are: they just leave the picture
            .hero => {
                const h = g.w.get(w.e, .hero) orelse continue;
                anim.hero(gb, h.kind, u.team, w.p, w.face, .{}, fx.anims.get(w.e), dt, 0);
            },
            else => if (u.kind.wild()) anim.wild(gb, u.kind, w.p, w.face, .{}) else anim.minion(gb, u.kind, u.team, u.empowered, w.p, w.face, .{}),
        }
    }
}

pub fn merchantPos(team: u8) Vec2 {
    return map.forTeam(map.fountain.add(.{ .x = -380, .y = 320 }), team);
}

pub fn build(g: *Game, b_in: Builder, cam: *const Camera, fx: *vfx.Vfx, alpha: f32, time: f32, dt: f32) void {
    var b = b_in;
    if (g.fog and !state.reveal) {
        fogOfWar(g, dt);
        b.s.fog = &fog_cells;
    }
    var buf: [game.team_size]Ally = undefined;
    scenery(b, cam, time, allies(g, alpha, dt, &buf));
    for (0..2) |t| {
        const tm: u8 = @intCast(t);
        b.ring(map.forTeam(map.fountain, tm).mul(to_m), map.fountain_radius * to_m, 0.2, teamColor(tm), 0.6);
        const mp = merchantPos(tm).mul(to_m);
        if (near(cam, mp, 4)) {
            const y = gy(mp);
            const face = map.forTeam(map.fountain, tm).mul(to_m).sub(mp).angle();
            b.prop(.merchant, Mat4.trs(.init(mp.x, y, -mp.y), face, 0, .init(1.15, 1.15, 1.15)), teamColor(tm));
            b.light(.init(mp.x, y + 1.4, -mp.y), style.k(style.ember, 0.9 + 0.25 * breath(time, mp)), 5.0);
        }
    }
    if (g.arena_radius > 0) b.ring(Vec2.init(map.wf * 0.5, map.hf * 0.5).mul(to_m), g.arena_radius * to_m, 0.25, style.gold, 0.75);
    var q = g.w.query(&.{ .unit, .pos });
    while (q.next()) |row| {
        const u = row.get(.unit);
        if (!u.alive and u.kind != .barracks) continue;
        const ps = row.get(.pos);
        const p = ps.prev.lerp(ps.p, alpha).mul(to_m);
        const seen = state.reveal or g.seen(row.e, state.side);
        b.fade = if (u.team == state.side) 0 else sightStep(row.e, seen, p, ps.face, dt);
        if (!near(cam, p, 4) or !seen) continue;
        var pose, const face = fx.anims.pose(g, row.e, ps.face, dt, time);
        switch (u.kind) {
            .hero => {
                const h = g.w.get(row.e, .hero).?;
                const ov = zon_play.unitOverrides(g, row.e);
                pose.lift_y += ov.submerge_y + ov.bounce_y;
                pose.tint_col = ov.body_tint;
                pose.tint_alpha = ov.body_tint_alpha;
                pose.rim_col = ov.body_rim_col;
                pose.rim_k = ov.body_rim_k;
                pose.scale *= ov.body_scale;
                pose.scale_xz = ov.scale_xz;
                pose.scale_y = ov.scale_y;
                pose.whirl = ov.whirl_pose;
                pose.whirl_tilt = ov.whirl_tilt;
                const draw_face = if (ov.body_spin != 0) face + @mod(time * ov.body_spin, std.math.tau) else face;
                const draw_p = if (ov.pull_back > 0.001) p.sub(Vec2.fromAngle(face).mul(ov.pull_back)) else p;
                const hidden = ov.hide_body or (if (g.w.get(row.e, .mover)) |m| m.dash_t > 0 and m.dash_hide_body else false);
                if (!hidden) {
                    const mine = row.e.eql(g.player);
                    if (!cam.cinematic) b.ring(p, 0.95 * ov.body_scale, if (mine) 0.10 else 0.07, if (mine) style.ui.good else teamColor(u.team), 0.7);
                    if (ov.pet_body) |pb| {
                        if (ov.pet_tint_override) pose.tint_col = ov.pet_col;
                        anim.pet(b, pb, ov.pet_col, ov.pet_scale, ov.pet_glow, draw_p, draw_face, pose);
                        zon_play.syncPetOut(fx.anims.get(row.e), draw_p, draw_face, ov.pet_scale, pose.lift_y);
                    } else {
                        anim.hero(b, h.kind, u.team, draw_p, draw_face, pose, fx.anims.get(row.e), dt, @max(heroFade(u.team, u.brush), ov.body_fade));
                    }
                } else {
                    fx.anims.get(row.e).out = null;
                }
                if (ov.surf_prop) |sp| {
                    if (ov.surf_vertical) {
                        b.propTinted(sp.toAsset(), Mat4.trs(.init(p.x, gy(p), -p.y), face, 0, .init(1.0, 1.0, 1.0)), ov.surf_tint);
                    } else {
                        b.propTinted(sp.toAsset(), Mat4.trs(.init(p.x, gy(p) + @max(0, pose.lift_y - 0.14), -p.y), face, 0, .init(0.75, 0.28, 0.58)), ov.surf_tint);
                    }
                }
            },
            .tower => {
                const t = g.w.get(row.e, .tower).?;
                const hp = row.w.get(row.e, .health).?;
                const at = g.w.get(row.e, .attack).?;
                const aim_at = if (g.w.get(t.target, .pos)) |tp| tp.p.mul(to_m).sub(p).angle() else 0;
                // Towers have no swing state; derive the kick from their cooldown.
                const since = row.w.get(row.e, .stats).?.attackPeriod() - at.cd;
                const strike: f32 = if (t.target.isNone()) 0 else std.math.clamp(1 - since / 0.3, 0, 1);
                anim.tower(b, u.team, t.tier, p, time, t.vulnerable, 1 - hp.hp / hp.max, strike, aim_at, pose.hit, pose.stasis);
                // Warn the player when in range of a hostile tower.
                if (!cam.cinematic and !g.no_tower_attack and u.team != state.side) if (g.w.get(g.player, .pos)) |pp| {
                    const rr = (row.w.get(row.e, .stats).?.range + g.w.get(g.player, .unit).?.radius) * to_m; // same test as towerSystem
                    const d = pp.p.mul(to_m).dist(p);
                    if (d < rr + 4) b.ring(p, rr, 0.14, enemy, if (t.target.eql(g.player)) 0.95 else 0.4 * std.math.clamp((rr + 4 - d) / 4, 0.2, 1));
                };
            },
            .core => {
                const hp = g.w.get(row.e, .health).?;
                anim.core(b, u.team, p, time, 1 - hp.hp / hp.max, pose.hit, pose.stasis);
            },
            .barracks => {
                const hp = g.w.get(row.e, .health).?;
                const gate = map.waypoint(g.w.get(row.e, .tower).?.lane, u.team, 1).mul(to_m);
                anim.barracks(b, u.team, p, gate.sub(p).angle(), u.alive, 1 - hp.hp / hp.max, pose.hit, pose.stasis);
            },
            .summon => {
                if (g.w.get(row.e, .summon)) |sm| {
                    if (!zon_play.drawSummon(g, b, row.e, sm, p, face, pose, fx.anims.get(row.e), dt)) {
                        if (!cam.cinematic) b.ring(p, 0.52, 0.07, teamColor(u.team), 0.7);
                        switch (sm.kind) {
                            .clone => {
                                const okind = if (g.w.get(sm.owner, .hero)) |oh| oh.kind else .ash;
                                anim.hero(b, okind, u.team, p, face, pose, fx.anims.get(row.e), dt, 0.22);
                            },
                            .turret, .soldier => {
                                anim.minion(b, .ranged, u.team, true, p, face, pose);
                                b.light(.init(p.x, gy(p) + 0.9, -p.y), style.k(teamColor(u.team), 0.8), 3.0);
                            },
                            .pet => anim.minion(b, .melee, u.team, true, p, face, pose),
                        }
                    }
                } else anim.minion(b, .melee, u.team, false, p, face, pose);
            },
            else => if (u.kind.wild()) anim.wild(b, u.kind, p, face, pose) else anim.minion(b, u.kind, u.team, u.empowered, p, face, pose),
        }
    }
    b.fade = 0;
    ghosts(g, b, cam, fx, dt);
    // Active stealth wards: glowing jade/gold lantern beacons.
    for (g.wards.list) |w| {
        if (!w.active) continue;
        if (w.team != state.side and !g.inSight(state.side, w.p)) continue;
        const wm = w.p.mul(to_m);
        const wcol = if (w.team == state.side) style.ui.sprout else enemy;
        if (!cam.cinematic) {
            b.ring(wm, 0.45, 0.08, wcol, 0.9);
            b.ring(wm, game.wards.sight_radius * to_m, 0.06, wcol, 0.14);
        }
        b.light(.init(wm.x, gy(wm) + 1.1, -wm.y), style.k(wcol, 1.3), 4.5);
    }
    // Small simulation-side markers & ground telegraphs.
    vfx_sim_fx.draw(g, b, alpha, false);
    fx.update(g, b, cam.at, cam.zoom, alpha, dt);
}

/// Hero-select stage: full-detail models on lit pedestals.
pub fn showcase(b: Builder, time: f32, hovered: ?usize, offset: usize) void {
    const off = @min(offset, data.hero_count - 3);
    showcaseKinds(b, time, hovered, .{
        @fromBackingInt(@intCast(off)),
        @fromBackingInt(@intCast(off + 1)),
        @fromBackingInt(@intCast(off + 2)),
    });
}

/// Renders three specified heroes on the hero-select pedestals.
pub fn showcaseKinds(b: Builder, time: f32, hovered: ?usize, kinds: [3]data.HeroKind) void {
    tiles(b, .{ .x = Camera.stage.x, .y = -Camera.stage.z }, 60);
    for (kinds, 0..) |kind, i| {
        const idx = @intFromEnum(kind);
        const f = slotOffset(i);
        const o = Camera.stage.add(.init(f * 3.7, 0, 0));
        const col = data.hero(kind).color;
        const hot: f32 = if (hovered == idx) 1 else 0;
        b.prop(.pedestal, Mat4.trs(o, pi2 / 4, 0, .init(0.95, 1, 0.95)), col);
        b.decalX(.{ .x = o.x, .y = -o.z }, 1.2, 1.2, col, 0.4 + hot * 0.5, .dial, 0, 1 - f * 0.45 - 0.4, 0.07, 1, 0, f);
        const yaw = -pi2 + 0.32 - f * 0.12 + @sin(time * 0.5 + f) * 0.14;
        const pose: anim.Pose = .{ .time = time + f * 2 };
        const k: f32 = 1.30;
        anim.heroPosed(b, kind, ally, Mat4.translate(o.x, 0, o.z).mul(Mat4.rotY(yaw)).mul(Mat4.scale(k, k, k)), anim.idlePose(kind, pose), pose, 0);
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
    tiles(b, .{ .x = o.x, .y = -o.z }, 60);
    b.prop(.pedestal, Mat4.trs(o, 0.4, 0, .init(1, 1, 1)), style.porcelain);
    if (!st.hidden) anim.heroPosed(b, st.kind, ally, Mat4.translate(o.x, 0, o.z).mul(Mat4.rotY(st.spin)).mul(Mat4.scale(1.3, 1.3, 1.3)), st.rig orelse anim.idlePose(st.kind, st.pose), st.pose, st.lod);
    const col = data.hero(st.kind).color;
    b.light(o.add(.init(-1.6, 2.2, 1.8)), style.k(style.ember, 0.4), 4);
    b.light(o.add(.init(1.4, 2.4, -1.6)), .{ col[0] * 0.9, col[1] * 0.9, col[2] * 0.9 }, 4);
}

/// Interactive single-hero turntable stage for 5v5 Draft and Hero Library.
pub fn stageHero(b: Builder, kind: data.HeroKind, time: f32, yaw: f32, clip_slot: ?u8, clip_t: f32, side: u8) void {
    const o = Camera.stage;
    tiles(b, .{ .x = o.x, .y = -o.z }, 60);
    const col = data.hero(kind).color;
    b.prop(.pedestal, Mat4.trs(o, 0.4 + yaw * 0.2, 0, .init(1.05, 1, 1.05)), style.lacquer);
    b.decalX(.{ .x = o.x, .y = -o.z }, 1.5, 1.5, col, 0.65, .dial, 0, 1, 0.07, 1, 0, 0);
    const pose: anim.Pose = .{ .time = time };
    var rp = anim.idlePose(kind, pose);
    if (clip_slot) |slot| if (slot < 4) {
        const clip = hero_anim.castClip(kind, slot);
        if (clip_t >= 0 and clip_t < clip.length()) {
            rp = rig.lerp(rp, clip.sample(clip_t), clip.weight(clip_t));
        }
    };
    const ang = -pi2 + 0.35 + yaw;
    anim.heroPosed(b, kind, state.color(side), Mat4.translate(o.x, 0, o.z).mul(Mat4.rotY(ang)).mul(Mat4.scale(1.32, 1.32, 1.32)), rp, pose, 0);
    b.light(o.add(.init(-1.8, 2.4, 2.0)), style.k(style.ember, 0.45), 4.5);
    b.light(o.add(.init(1.6, 2.6, -1.5)), .{ col[0] * 0.95, col[1] * 0.95, col[2] * 0.95 }, 4.5);
    for (0..10) |j| {
        const a = hash(j * 17) * std.math.tau + time * 0.25;
        const t = @mod(time * 0.16 + hash(j * 11), 1);
        b.s.particles.append(b.gpa, .{ .pos_size = .{ o.x + @cos(a) * 1.4, t * 3.2, o.z + @sin(a) * 1.4, 0.03 }, .color = .{ col[0] * 1.5, col[1] * 1.5, col[2] * 1.5, @sin(t * std.math.pi) }, .axis = .{ 0, 0, 0, 0 }, .param = .{ 0, 0, t, 1 } }) catch {};
    }
}
/// Horizontal slot of hero `i` on the select stage, centred.
pub fn slotOffset(i: usize) f32 {
    return state.slotOffset(i);
}
const pi2: f32 = std.math.pi / 2.0;

/// Aim preview for a held ability key. `p` and `cursor` are in units; ability sizes are converted inside `view_aim`.
pub fn aim(b: Builder, p0: Vec2, cursor0: Vec2, a: *const data.Ability) void {
    view_aim.draw(b, p0, cursor0, a, null);
}

/// Hero-aware aim preview (reflects stateful combos, alternate forms, and stolen ultimates).
pub fn aimHero(b: Builder, p0: Vec2, cursor0: Vec2, h: *const game.comp.Hero, slot: u8) void {
    if (slot < 4) {
        const sp = game.spellbook.resolveSlot(h, slot);
        view_aim.draw(b, p0, cursor0, sp.def, h);
    }
}

test "sight fade: an enemy fades in on entering, leaves a ghost at its last seen spot, and never ghosts unseen" {
    const e: game.Entity = .{ .index = 7, .gen = 1 };
    watch[7] = .{};
    const spot: Vec2 = .init(300, 400);
    const dt: f32 = 1.0 / 60.0;
    // Never seen: no ghost, however long it stays out of sight.
    for (0..60) |_| _ = sightStep(e, false, spot, 0, dt);
    try std.testing.expect(watch[7].t >= ghost_out);
    // Entering: hidden at once (less one frame of fade), fully in after fade_in.
    try std.testing.expectApproxEqAbs(1 - dt / fade_in, sightStep(e, true, spot, 0.5, dt), 1e-5);
    for (0..30) |_| _ = sightStep(e, true, spot, 0.5, dt);
    try std.testing.expectEqual(@as(f32, 0), sightStep(e, true, spot, 0.5, dt));
    // Leaving: the ghost keeps the spot it was last seen at, and dissolves over ghost_out.
    _ = sightStep(e, false, .init(900, 900), 0, dt);
    try std.testing.expect(watch[7].t < ghost_out);
    try std.testing.expectEqual(spot.x, watch[7].p.x);
    try std.testing.expectEqual(spot.y, watch[7].p.y);
    for (0..30) |_| _ = sightStep(e, false, .init(900, 900), 0, dt);
    try std.testing.expect(watch[7].t >= ghost_out);
}

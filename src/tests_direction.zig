//! Dual-angle (East & North) direction correctness tests for all 160 heroes + explicit regression cases.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const combat = @import("sim/combat.zig");
const spellbook = @import("sim/spellbook.zig");
const data = game.data;
const comp = game.comp;
const Game = game.Game;
const Entity = game.Entity;
const Vec2 = math.Vec2;
const expect = std.testing.expect;
const pi = std.math.pi;

const center: Vec2 = .{ .x = 7000, .y = 7000 };
const to_origin_ang: f32 = std.math.atan2(-center.y, -center.x); // ~ -3*pi/4

fn isDirectionalFx(k: comp.FxKind) bool {
    return switch (k) {
        .telegraph_rect, .telegraph_cone, .telegraph_crescent, .telegraph_laser, .cone, .beam, .arrow => true,
        else => false,
    };
}

fn angDiff(a: f32, b: f32) f32 {
    return @abs(math.lerpAngle(0, a - b, 1));
}

fn freezeAndSilenceMap(g: *Game) void {
    g.next_wave = 1e9;
    for (g.heroes) |t| for (t) |e| {
        if (g.w.get(e, .bot)) |b| b.think = 1e9;
        if (!e.eql(g.player)) {
            g.w.get(e, .attack).?.cd = 1e9;
        }
    };
    var tq = g.w.query(&.{ .tower, .stats });
    while (tq.next()) |r| r.get(.stats).range = 0;
}

fn clearTransients(g: *Game) void {
    var qf = g.w.query(&.{.fx});
    while (qf.next()) |r| g.w.kill(r.e);
    var qp = g.w.query(&.{.proj});
    while (qp.next()) |r| g.w.kill(r.e);
    var qz = g.w.query(&.{.zone});
    while (qz.next()) |r| g.w.kill(r.e);
    var qs = g.w.query(&.{.summon});
    while (qs.next()) |r| g.w.kill(r.e);
    g.fields.list = @splat(.{});
    g.w.flush();
}

fn prepHero(g: *Game, kind: data.HeroKind, form: u8, stale_face: f32) void {
    clearTransients(g);
    g.switchHero(g.player, kind);
    const h = g.w.get(g.player, .hero).?;
    h.level = 18;
    h.rank = .{ 5, 5, 5, 3 };
    h.points = 0;
    h.spell.form = form;
    const buffs = g.w.get(g.player, .buffs).?;
    const st = combat.heroStats(h, buffs);
    g.w.get(g.player, .stats).?.* = st;
    g.w.get(g.player, .health).?.* = .{ .hp = st.hp, .max = st.hp };
    h.mp = st.mp;
    g.teleport(g.player, center);
    g.w.get(g.player, .pos).?.face = stale_face;
    g.w.get(g.player, .order).?.* = .{};
    g.w.get(g.player, .mover).?.* = .{};
    g.events.clearRetainingCapacity();
}

fn prepFoe(g: *Game, p: Vec2) Entity {
    const foe = g.heroes[1][0];
    const u = g.w.get(foe, .unit).?;
    u.alive = true;
    const hp = g.w.get(foe, .health).?;
    hp.max = 100000;
    hp.hp = 100000;
    g.teleport(foe, p);
    const bf = g.w.get(foe, .buffs).?;
    bf.* = .{};
    bf.add(.{ .kind = .root, .time = 4.0 });
    bf.add(.{ .kind = .shield, .value = 1e6, .time = 4.0 });
    g.w.get(foe, .order).?.* = .{};
    g.w.get(foe, .mover).?.* = .{};
    g.w.get(foe, .attack).?.cd = 1e9;
    return foe;
}

const FxSample = struct {
    kind: comp.FxKind,
    ang: f32,
    bad_to_zero: bool,
    from_to: bool,
    from_caster: bool,
};

const Capture = struct {
    fx: [32]FxSample = undefined,
    n_fx: usize = 0,
    proj: [32]f32 = undefined,
    n_proj: usize = 0,
    area_dirs: [32]f32 = undefined,
    n_area: usize = 0,
    max_dash_arc_h: f32 = 0,
    max_dash_surf_y: f32 = 0,
    max_proj_arc_h: f32 = 0,
    seen_fx: [64]u32 = undefined,
    n_seen_fx: usize = 0,
    seen_proj: [64]u32 = undefined,
    n_seen_proj: usize = 0,

    fn hasSeen(arr: []const u32, id: u32) bool {
        for (arr) |x| if (x == id) return true;
        return false;
    }

    fn sampleTick(self: *Capture, g: *Game) void {
        var fq = g.w.query(&.{ .fx, .pos });
        while (fq.next()) |r| {
            const eid: u32 = @bitCast(r.e);
            if (hasSeen(self.seen_fx[0..self.n_seen_fx], eid)) continue;
            if (self.n_seen_fx < self.seen_fx.len) {
                self.seen_fx[self.n_seen_fx] = eid;
                self.n_seen_fx += 1;
            }
            const f = r.get(.fx);
            if (!isDirectionalFx(f.kind)) continue;
            if (self.n_fx >= self.fx.len) continue;
            const p = r.get(.pos).p;
            const has_to = (f.to.x != 0 or f.to.y != 0);
            const bad_to_zero = has_to and f.to.len() < 50.0;
            const use_to = switch (f.kind) {
                .telegraph_rect, .telegraph_laser, .beam, .arrow => has_to and f.to.dist(p) > 15.0,
                else => false,
            };
            const ang = if (use_to) f.to.sub(p).angle() else f.dir;
            self.fx[self.n_fx] = .{
                .kind = f.kind,
                .ang = ang,
                .bad_to_zero = bad_to_zero,
                .from_to = use_to,
                .from_caster = p.dist(center) < 120.0,
            };
            self.n_fx += 1;
        }
        if (g.w.get(g.player, .mover)) |mv| {
            self.max_dash_arc_h = @max(self.max_dash_arc_h, mv.dash_arc_h);
            self.max_dash_surf_y = @max(self.max_dash_surf_y, mv.dash_surf_y);
        }
        var pq = g.w.query(&.{ .proj, .pos });
        while (pq.next()) |r| {
            const pr = r.get(.proj);
            if (pr.src.eql(g.player)) {
                self.max_proj_arc_h = @max(self.max_proj_arc_h, pr.arc_h);
            }
            const eid: u32 = @bitCast(r.e);
            if (hasSeen(self.seen_proj[0..self.n_seen_proj], eid)) continue;
            if (self.n_seen_proj < self.seen_proj.len) {
                self.seen_proj[self.n_seen_proj] = eid;
                self.n_seen_proj += 1;
            }
            if (!pr.src.eql(g.player)) continue;
            if (!pr.target.isNone()) continue;
            if (pr.speed <= 1.0 or pr.dir.len() < 0.1) continue;
            if (self.n_proj < self.proj.len) {
                self.proj[self.n_proj] = pr.dir.angle();
                self.n_proj += 1;
            }
        }
        for (g.events.items) |ev| {
            if (ev == .area and ev.area.src.eql(g.player) and self.n_area < self.area_dirs.len) {
                self.area_dirs[self.n_area] = ev.area.dir;
                self.n_area += 1;
            }
        }
    }
};

fn castAndCapture(g: *Game, kind: data.HeroKind, form: u8, slot: u8, dir_ang: f32, target_dist: f32, step_s: f32) Capture {
    prepHero(g, kind, form, -2.1);
    const dir = Vec2.fromAngle(dir_ang);
    _ = prepFoe(g, center.add(dir.mul(target_dist)));
    g.tick();
    g.events.clearRetainingCapacity();

    var cap: Capture = .{};
    const cursor = center.add(dir.mul(500.0));
    g.command(g.player, .{ .cast = .{ .slot = slot, .at = cursor } });
    cap.sampleTick(g);
    const ticks: usize = @intFromFloat(@ceil(step_s / game.dt));
    for (0..ticks) |_| {
        g.tick();
        cap.sampleTick(g);
    }
    return cap;
}

fn checkExplicit(
    g: *Game,
    label: []const u8,
    kind: data.HeroKind,
    form: u8,
    slot: u8,
    target_dist: f32,
    want_fx: ?comp.FxKind,
    want_proj: bool,
    want_area: bool,
) !void {
    for ([_]f32{ 0.0, pi * 0.5 }) |ang| {
        const cap = castAndCapture(g, kind, form, slot, ang, target_dist, 0.55);
        if (want_fx) |fk| {
            var found = false;
            for (cap.fx[0..cap.n_fx]) |fs| {
                if (fs.kind != fk) continue;
                found = true;
                if (fs.bad_to_zero or angDiff(fs.ang, ang) > 0.15) {
                    std.debug.print("FAIL {s} ang={d:.2}: fx {t} got={d:.2} bad_to={}\n", .{ label, ang, fk, fs.ang, fs.bad_to_zero });
                    return error.DirectionMismatch;
                }
            }
            if (!found) {
                std.debug.print("FAIL {s} ang={d:.2}: missing expected fx {t}\n", .{ label, ang, fk });
                return error.MissingExpectedFx;
            }
        }
        if (want_proj) {
            if (cap.n_proj == 0) {
                std.debug.print("FAIL {s} ang={d:.2}: missing expected linear proj\n", .{ label, ang });
                return error.MissingExpectedProj;
            }
            if (angDiff(cap.proj[0], ang) > 0.15) {
                std.debug.print("FAIL {s} ang={d:.2}: proj got={d:.2}\n", .{ label, ang, cap.proj[0] });
                return error.DirectionMismatch;
            }
        }
        if (want_area) {
            if (cap.n_area == 0) {
                std.debug.print("FAIL {s} ang={d:.2}: missing expected area event\n", .{ label, ang });
                return error.MissingExpectedArea;
            }
            if (angDiff(cap.area_dirs[0], ang) > 0.15) {
                std.debug.print("FAIL {s} ang={d:.2}: area dir got={d:.2}\n", .{ label, ang, cap.area_dirs[0] });
                return error.DirectionMismatch;
            }
        }
    }
}

test "direction: Jayce Cannon Q, Jayce Hammer E, Nidalee Cougar E/W, Nami R, Ekko Q face East and North" {
    const g = try Game.create(std.testing.allocator, .{ .seed = 7, .player = .jayce, .sandbox = true });
    defer g.destroy();
    freezeAndSilenceMap(g);

    try checkExplicit(g, "jayce Cannon Q", .jayce, 1, 0, 320, .telegraph_rect, true, false);
    try checkExplicit(g, "jayce Hammer E", .jayce, 0, 2, 180, .telegraph_rect, false, false);
    try checkExplicit(g, "nidalee Cougar E", .nidalee, 1, 2, 220, .telegraph_cone, false, true);
    try checkExplicit(g, "nidalee Cougar W", .nidalee, 1, 1, 320, null, false, true);
    try checkExplicit(g, "nami R", .nami, 0, 3, 320, .telegraph_rect, true, false);
    try checkExplicit(g, "ekko Q", .ekko, 0, 0, 320, .telegraph_rect, true, false);

    // Verify arc heights are in metres (not units): Nidalee Cougar W and Ivern W.
    const nid_w = castAndCapture(g, .nidalee, 1, 1, 0.0, 320, 0.55);
    try expect(nid_w.max_dash_arc_h >= 0.5 and nid_w.max_dash_arc_h <= 3.0);
    const ivern_w = castAndCapture(g, .ivern, 0, 1, 0.0, 320, 0.55);
    try expect(ivern_w.max_proj_arc_h >= 0.5 and ivern_w.max_proj_arc_h <= 5.0);
}

fn isUniformRingProj(angles: []const f32) bool {
    if (angles.len < 6) return false;
    var min_a: f32 = angles[0];
    var max_a: f32 = angles[0];
    for (angles[1..]) |a| {
        if (a < min_a) min_a = a;
        if (a > max_a) max_a = a;
    }
    return (max_a - min_a) > pi * 1.1;
}

test "direction: 160-hero dual-angle sweep across all slots and forms" {
    const g = try Game.create(std.testing.allocator, .{ .seed = 11, .player = .warden, .sandbox = true });
    defer g.destroy();
    freezeAndSilenceMap(g);

    var fail_count: usize = 0;
    for (std.enums.values(data.HeroKind)) |kind| {
        const hd = data.hero(kind);
        const forms: usize = if (hd.alt_abilities != null) 2 else 1;
        for (0..forms) |fi| {
            const form: u8 = @intCast(fi);
            for (0..4) |si| {
                const slot: u8 = @intCast(si);
                const east = castAndCapture(g, kind, form, slot, 0.0, 320.0, 0.60);
                const north = castAndCapture(g, kind, form, slot, pi * 0.5, 320.0, 0.60);

                for ([_]struct { name: []const u8, cap: *const Capture }{
                    .{ .name = "East", .cap = &east },
                    .{ .name = "North", .cap = &north },
                }) |side| {
                    if (side.cap.max_dash_arc_h > 12.0 or side.cap.max_dash_surf_y > 12.0 or side.cap.max_proj_arc_h > 12.0) {
                        std.debug.print("ARC FAIL [{s} form={d} slot={d} {s}]: dash_arc_h={d:.2} dash_surf_y={d:.2} proj_arc_h={d:.2}\n", .{
                            @tagName(kind), form, slot, side.name, side.cap.max_dash_arc_h, side.cap.max_dash_surf_y, side.cap.max_proj_arc_h,
                        });
                        fail_count += 1;
                    }
                    for (side.cap.fx[0..side.cap.n_fx]) |fs| {
                        if (fs.bad_to_zero) {
                            std.debug.print("DIR FAIL [{s} form={d} slot={d} {s}] {t}: .to near (0,0)\n", .{ @tagName(kind), form, slot, side.name, fs.kind });
                            fail_count += 1;
                        }
                        if (angDiff(fs.ang, to_origin_ang) < 0.25) {
                            std.debug.print("DIR FAIL [{s} form={d} slot={d} {s}] {t}: points toward (0,0) ang={d:.2}\n", .{ @tagName(kind), form, slot, side.name, fs.kind, fs.ang });
                            fail_count += 1;
                        }
                    }
                    if (!isUniformRingProj(side.cap.proj[0..side.cap.n_proj])) {
                        for (side.cap.proj[0..side.cap.n_proj]) |pa| {
                            if (angDiff(pa, to_origin_ang) < 0.25) {
                                std.debug.print("DIR FAIL [{s} form={d} slot={d} {s}] proj: points toward (0,0) ang={d:.2}\n", .{ @tagName(kind), form, slot, side.name, pa });
                                fail_count += 1;
                                break;
                            }
                        }
                    }
                }

                // Compare East vs North rotation for directional Fx emitted from the caster
                if (east.n_fx > 0 and north.n_fx > 0) {
                    const n_cmp = @min(east.n_fx, north.n_fx);
                    for (0..n_cmp) |i| {
                        if (east.fx[i].kind != north.fx[i].kind) continue;
                        if (!east.fx[i].from_caster or !north.fx[i].from_caster) continue;
                        const rot_delta = angDiff(north.fx[i].ang, east.fx[i].ang);
                        if (rot_delta < 0.35 or @abs(rot_delta - pi * 0.5) > 0.45) {
                            std.debug.print("DIR FAIL [{s} form={d} slot={d}] fx[{d}] {t} did not rotate 90deg: east={d:.2} north={d:.2}\n", .{ @tagName(kind), form, slot, i, east.fx[i].kind, east.fx[i].ang, north.fx[i].ang });
                            fail_count += 1;
                        }
                    }
                }

                // Compare East vs North rotation for linear projectiles
                if (east.n_proj > 0 and north.n_proj > 0 and
                    !isUniformRingProj(east.proj[0..east.n_proj]) and
                    !isUniformRingProj(north.proj[0..north.n_proj]))
                {
                    const rot_delta = angDiff(north.proj[0], east.proj[0]);
                    if (rot_delta < 0.35 or @abs(rot_delta - pi * 0.5) > 0.45) {
                        std.debug.print("DIR FAIL [{s} form={d} slot={d}] proj did not rotate 90deg: east={d:.2} north={d:.2}\n", .{ @tagName(kind), form, slot, east.proj[0], north.proj[0] });
                        fail_count += 1;
                    }
                }
            }
        }
    }
    try expect(fail_count == 0);
}

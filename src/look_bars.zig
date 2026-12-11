const std = @import("std");
const look = @import("look.zig");
const App = @import("app.zig").App;
const Vec2 = @import("math").Vec2;
const Sheet = look.Sheet;
const sandbox = look.sandbox;
const warm = look.warm;
const u = look.u;
const step: f32 = 1.0 / 60.0;

fn snap(a: *App, s: *Sheet, name: []const u8, at: Vec2, span: f32) !void {
    _ = name;
    const W = a.r.extent.width;
    const H = a.r.extent.height;
    const px = try a.r.gpa.alloc(u8, @as(usize, W) * H * 4);
    defer a.gpa.free(px);
    a.r.capture = px;
    try a.frame(step, true);
    const fw: f32 = @floatFromInt(W);
    const fh: f32 = @floatFromInt(H);
    const sp = a.cam.project(at, 3.0, fw, fh) orelse return error.HeroOffScreen;
    const k = fh / 720.0;
    const sc = span / 240.0;
    const bw = span * k;
    const bh = 200 * sc * k;
    const x0 = sp.x - bw / 2;
    const y0 = sp.y - 130 * sc * k;
    const out = try a.gpa.alloc(u8, s.tw * s.th * 3);
    for (0..s.th) |y| for (0..s.tw) |x| {
        const sx = std.math.clamp(x0 + (@as(f32, @floatFromInt(x)) + 0.5) * bw / @as(f32, @floatFromInt(s.tw)), 0, fw - 1);
        const sy = std.math.clamp(y0 + (@as(f32, @floatFromInt(y)) + 0.5) * bh / @as(f32, @floatFromInt(s.th)), 0, fh - 1);
        const i = (@as(usize, @intFromFloat(sy)) * W + @as(usize, @intFromFloat(sx))) * 4;
        const o = (y * s.tw + x) * 3;
        out[o] = px[i + 2];
        out[o + 1] = px[i + 1];
        out[o + 2] = px[i];
    };
    try s.tiles.append(a.gpa, out);
}

fn panelSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 1, .tw = 840, .th = 156 };
    try sandbox(a, .warden);
    const g = a.g;
    const php = g.w.get(g.player, .health).?;
    const max = php.max;
    php.hp = 0.9 * max;
    var ft: f32 = 0;
    while (ft < 1.0) : (ft += step) try a.frame(step, false);
    g.hit(.{ .src = g.player, .dst = g.player, .amount = 0.55 * max, .dtype = .physical, .flags = .{ .ability = true } });
    while (g.damage.items.len > 0) try a.frame(step, false);
    php.hp = 0.2 * max;
    php.shield = 0.1 * max;
    const heal_at = 4;
    for (0..8) |i| {
        if (i == heal_at) php.hp = 0.8 * max;
        try panelSnap(a, &s);
        ft = 0;
        while (ft + step * 0.5 < 0.25) : (ft += step) try a.frame(step, false);
    }
    try s.finish(topic);
}

fn panelSnap(a: *App, s: *Sheet) !void {
    const W = a.r.extent.width;
    const H = a.r.extent.height;
    const px = try a.r.gpa.alloc(u8, @as(usize, W) * H * 4);
    defer a.gpa.free(px);
    a.r.capture = px;
    try a.frame(step, true);
    const k = @as(f32, @floatFromInt(H)) / 720.0;
    const vw = @as(f32, @floatFromInt(W)) / k;
    const x0 = (vw / 2 - 330 + 216) * k;
    const y0 = (720 - 112 + 56) * k;
    const bw = 280 * k;
    const bh = 52 * k;
    const out = try a.gpa.alloc(u8, s.tw * s.th * 3);
    for (0..s.th) |y| for (0..s.tw) |x| {
        const sx = std.math.clamp(x0 + (@as(f32, @floatFromInt(x)) + 0.5) * bw / @as(f32, @floatFromInt(s.tw)), 0, @as(f32, @floatFromInt(W - 1)));
        const sy = std.math.clamp(y0 + (@as(f32, @floatFromInt(y)) + 0.5) * bh / @as(f32, @floatFromInt(s.th)), 0, @as(f32, @floatFromInt(H - 1)));
        const i = (@as(usize, @intFromFloat(sy)) * W + @as(usize, @intFromFloat(sx))) * 4;
        const o = (y * s.tw + x) * 3;
        out[o] = px[i + 2];
        out[o + 1] = px[i + 1];
        out[o + 2] = px[i];
    };
    try s.tiles.append(a.gpa, out);
}

pub fn barsSheet(a: *App, topic: []const u8) !void {
    if (std.mem.eql(u8, topic, "barpanel")) return panelSheet(a, topic);
    if (std.mem.eql(u8, topic, "floats")) return floatsSheet(a, topic);
    if (std.mem.eql(u8, topic, "cc")) return ccSheet(a, topic);
    var s: Sheet = .{ .app = a, .cols = 4, .tw = 360, .th = 300 };
    try sandbox(a, .warden);
    const g = a.g;
    var tq = g.w.query(&.{ .tower, .attack });
    while (tq.next()) |tw| tw.get(.attack).cd = 1e9;
    for (g.heroes[1]) |e| g.teleport(e, u(110, 60));
    const mid = u(look.arena + 2, 39);
    const dst = g.heroes[1][0];
    g.teleport(dst, mid);
    g.w.get(dst, .pos).?.face = std.math.pi;
    g.teleport(g.player, mid.add(.{ .x = -200, .y = 0 }));
    g.command(g.player, .stop);
    g.w.get(g.player, .attack).?.cd = 1e9;
    a.cam.zoom = 7.5;
    a.cam.pitch = 0.80;
    a.cam.up0 = 0.8;
    a.cam.at = mid;
    try warm(a, 1.4);
    a.fx.reset();
    try warm(a, 0.6);
    g.w.get(dst, .pos).?.* = .{ .p = mid, .prev = mid, .face = std.math.pi };
    const hp = g.w.get(dst, .health).?;
    const max = hp.max;

    if (std.mem.eql(u8, topic, "barflow")) {
        hp.hp = 0.5 * max;
        var ft: f32 = 0;
        while (ft < 0.8) : (ft += step) try a.frame(step, false);
        hp.hp = 0.7 * max;
        for (0..8) |_| {
            try snap(a, &s, "flow", mid, 110);
            ft = 0;
            while (ft + step * 0.5 < 0.25) : (ft += step) try a.frame(step, false);
        }
        try s.finish(topic);
        return;
    }

    try snap(a, &s, "full", mid, 240);

    g.hit(.{ .src = g.player, .dst = dst, .amount = 0.3 * max, .dtype = .physical, .flags = .{ .ability = true } });
    while (g.damage.items.len > 0) try a.frame(step, false);
    var t: f32 = 0;
    for ([_]f32{ 0.05, 0.2, 0.6 }) |want| {
        while (t + step * 0.5 < want) : (t += step) try a.frame(step, false);
        try snap(a, &s, "hit", mid, 240);
        t += step;
    }

    hp.hp = @min(max, hp.hp + 0.5 * max);
    t = 0;
    for ([_]f32{ 0.05, 0.3, 0.8 }) |want| {
        while (t + step * 0.5 < want) : (t += step) try a.frame(step, false);
        try snap(a, &s, "heal", mid, 240);
        t += step;
    }

    hp.hp = 0.18 * max;
    t = 0;
    while (t + step * 0.5 < 0.4) : (t += step) try a.frame(step, false);
    try snap(a, &s, "low", mid, 240);

    g.hit(.{ .src = g.player, .dst = dst, .amount = hp.hp + 10, .dtype = .true_damage, .flags = .{ .ability = true } });
    while (g.damage.items.len > 0) try a.frame(step, false);
    t = 0;
    for ([_]f32{ 0.1, 0.25, 0.6 }) |want| {
        while (t + step * 0.5 < want) : (t += step) try a.frame(step, false);
        try snap(a, &s, "dying", mid, 240);
        t += step;
    }
    try s.finish(topic);
}

pub fn hudSheet(a: *App, topic: []const u8, kind: @import("sim/game.zig").data.HeroKind) !void {
    var s: Sheet = .{ .app = a, .cols = 1, .tw = 1280, .th = 720 };
    a.hide_ui = false;
    try sandbox(a, kind);
    const g = a.g;
    look.levelTo(g, 8);
    const hp = g.w.get(g.player, .health).?;
    const hr = g.w.get(g.player, .hero).?;
    const mid = g.w.get(g.player, .pos).?.p;
    if (kind == .mordekaiser) {
        const foe = g.heroes[1][0];
        const fp = mid.add(.{ .x = 120, .y = 0 });
        g.teleport(foe, fp);
        try warm(a, 0.2);
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
        try warm(a, 0.6);
        g.command(g.player, .{ .attack = foe });
        try warm(a, 1.4);
        g.command(g.player, .stop);
        g.hit(.{ .src = foe, .dst = g.player, .amount = 400, .dtype = .physical });
        try warm(a, 0.35);
        std.debug.print("hud morde pool {d:.1} / {d:.1}\n", .{ hr.kit.mordekaiser.pool, hp.max * 0.30 });
        try s.add("morde stored");
        g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
        try warm(a, 0.25);
        std.debug.print("hud morde w1 shield {d:.1} pool {d:.1}\n", .{ hp.shield, hr.kit.mordekaiser.pool });
        try s.add("morde w1");
        try s.finish(topic);
        return;
    }
    hp.hp = hp.max * 0.62;
    hp.shield = 260;
    hr.gold = 1425;
    hr.cs = 37;
    hr.mp = 260;
    hr.items[0] = .dorans_blade;
    hr.items[1] = .boots;
    _ = g.spawnMinion(.melee, 1, 1, mid.add(.{ .x = 420, .y = 140 }), false);
    try warm(a, 0.3);
    try s.add("hud");
    try s.finish(topic);
}

pub fn floatsSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 2, .tw = 520, .th = 320 };
    try sandbox(a, .warden);
    const g = a.g;
    var tq = g.w.query(&.{ .tower, .attack });
    while (tq.next()) |tw| tw.get(.attack).cd = 1e9;
    for (g.heroes[1]) |e| g.teleport(e, u(110, 60));
    const mid = u(look.arena + 2, 39);
    const hero_dst = g.heroes[1][0];
    g.teleport(hero_dst, mid.add(.{ .x = -60, .y = 0 }));
    const minion_p = mid.add(.{ .x = 200, .y = 0 });
    const minion = g.spawnMinion(.melee, 1, 1, minion_p, false);
    g.w.get(minion, .stats).?.ms = 0;
    g.teleport(g.player, mid.add(.{ .x = -260, .y = 0 }));
    g.command(g.player, .stop);
    g.w.get(g.player, .attack).?.cd = 1e9;
    a.cam.zoom = 10.5;
    a.cam.pitch = 0.85;
    a.cam.up0 = 0.0;
    a.cam.at = mid;
    try warm(a, 1.0);
    g.hit(.{ .src = g.player, .dst = hero_dst, .amount = 185, .dtype = .physical, .flags = .{ .basic = true } });
    g.hit(.{ .src = g.player, .dst = hero_dst, .amount = 340, .dtype = .physical, .flags = .{ .basic = true, .crit = true } });
    g.hit(.{ .src = g.player, .dst = minion, .amount = 9999, .dtype = .physical, .flags = .{ .basic = true } });
    while (g.damage.items.len > 0) try a.frame(step, false);
    var t: f32 = 0;
    for ([_]f32{ 0.04, 0.24, 0.48, 0.70 }) |want| {
        while (t + step * 0.5 < want) : (t += step) try a.frame(step, false);
        try snap(a, &s, "floats", mid.add(.{ .x = 0, .y = -180 }), 480);
        t += step;
    }
    try s.finish(topic);
}

fn ccSnap(a: *App, s: *Sheet, at: Vec2) !void {
    const W = a.r.extent.width;
    const H = a.r.extent.height;
    const px = try a.r.gpa.alloc(u8, @as(usize, W) * H * 4);
    defer a.gpa.free(px);
    a.r.capture = px;
    try a.frame(step, true);
    const fw: f32 = @floatFromInt(W);
    const fh: f32 = @floatFromInt(H);
    const sp = a.cam.project(at, 1.6, fw, fh) orelse return error.HeroOffScreen;
    const k = fh / 720.0;
    const bw = 720.0 * k;
    const bh = 432.0 * k;
    const x0 = sp.x - bw * 0.5;
    const y0 = sp.y - bh * 0.56;
    const out = try a.gpa.alloc(u8, s.tw * s.th * 3);
    for (0..s.th) |y| for (0..s.tw) |x| {
        const sx = std.math.clamp(x0 + (@as(f32, @floatFromInt(x)) + 0.5) * bw / @as(f32, @floatFromInt(s.tw)), 0, fw - 1);
        const sy = std.math.clamp(y0 + (@as(f32, @floatFromInt(y)) + 0.5) * bh / @as(f32, @floatFromInt(s.th)), 0, fh - 1);
        const i = (@as(usize, @intFromFloat(sy)) * W + @as(usize, @intFromFloat(sx))) * 4;
        const o = (y * s.tw + x) * 3;
        out[o] = px[i + 2];
        out[o + 1] = px[i + 1];
        out[o + 2] = px[i];
    };
    try s.tiles.append(a.gpa, out);
}

fn ccSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 2, .tw = 720, .th = 432 };
    try sandbox(a, .warden);
    const g = a.g;
    const game = @import("sim/game.zig");
    var tq = g.w.query(&.{ .tower, .attack });
    while (tq.next()) |tw| tw.get(.attack).cd = 1e9;
    for (g.heroes[1]) |e| g.teleport(e, u(110, 60));
    const mid = u(look.arena + 2, 39);
    const p = g.player;
    const e0 = g.heroes[1][0];
    const e1 = g.heroes[1][1];
    const mon = g.spawnMonster(.blue_buff, mid.add(.{ .x = -120, .y = -110 }), -0.6, 0);
    const creep = g.spawnMinion(.siege, 1, 1, mid.add(.{ .x = 120, .y = -110 }), false);
    const units = [_]game.Entity{ p, e0, e1, mon, creep };
    const spots = [_]Vec2{
        mid.add(.{ .x = -230, .y = 90 }),
        mid.add(.{ .x = -10, .y = 90 }),
        mid.add(.{ .x = 210, .y = 90 }),
        mid.add(.{ .x = -120, .y = -110 }),
        mid.add(.{ .x = 120, .y = -110 }),
    };
    for (units, spots) |e, sp| {
        g.teleport(e, sp);
        g.command(e, .stop);
        if (g.w.get(e, .attack)) |at| at.cd = 1e9;
        if (g.w.get(e, .stats)) |st| st.ms = 0;
        g.w.get(e, .pos).?.face = -std.math.pi * 0.5;
    }
    a.cam.zoom = 16.0;
    a.cam.pitch = 0.80;
    a.cam.up0 = 1.6;
    a.cam.at = mid;
    try warm(a, 1.4);
    a.fx.reset();
    try warm(a, 0.4);
    for (units, spots) |e, sp| {
        g.w.get(e, .pos).?.* = .{ .p = sp, .prev = sp, .face = -std.math.pi * 0.5 };
        if (g.w.get(e, .health)) |hp| hp.hp = hp.max * 0.72;
    }

    g.w.get(p, .buffs).?.add(.{ .kind = .shield, .value = 280, .time = 4 });
    _ = game.effect.applyCc(g, e0, p, .slow, 3.0, 0.3);
    _ = game.effect.applyCc(g, e0, p, .stun, 2.0, 1);
    _ = game.effect.applyCc(g, p, e0, .knockup, 1.2, 0);
    _ = game.effect.applyCc(g, p, e1, .suppress, 2.0, 1);
    g.w.get(mon, .buffs).?.add(.{ .kind = .stasis, .time = 2.5, .src = p });
    try warm(a, 0.25);
    game.effect.displaceUnit(g, creep, spots[4].add(.{ .x = -150, .y = 0 }), 140);
    try warm(a, 0.05);
    a.hud.banner_t = 0;
    try ccSnap(a, &s, mid);

    for (units, spots) |e, sp| {
        g.w.get(e, .buffs).?.* = .{};
        g.teleport(e, sp);
        if (g.w.get(e, .mover)) |mv| mv.dash_t = 0;
    }
    _ = game.effect.applyCc(g, e0, p, .taunt, 2.0, 0);
    _ = game.effect.applyCc(g, p, e0, .charm, 2.0, 0);
    _ = game.effect.applyCc(g, p, e1, .fear, 2.0, 0);
    _ = game.effect.applyCc(g, p, mon, .root, 2.0, 0);
    _ = game.effect.applyCc(g, p, creep, .slow, 2.0, 0.4);
    try warm(a, 0.55);
    a.hud.banner_t = 0;
    try ccSnap(a, &s, mid);

    for (units) |e| g.w.get(e, .buffs).?.* = .{};
    _ = game.effect.applyCc(g, e0, p, .polymorph, 2.0, 0);
    _ = game.effect.applyCc(g, p, e0, .silence, 2.0, 0);
    _ = game.effect.applyCc(g, p, e1, .grounded, 2.0, 0);
    _ = game.effect.applyCc(g, p, mon, .disarm, 2.0, 0);
    _ = game.effect.applyCc(g, p, creep, .blind, 2.0, 0);
    try warm(a, 0.25);
    a.hud.banner_t = 0;
    try ccSnap(a, &s, mid);

    for (units) |e| g.w.get(e, .buffs).?.* = .{};
    _ = game.effect.applyCc(g, e0, p, .slow, 2.0, 0.3);
    g.w.get(p, .hero).?.recall = 2.4;
    g.w.get(e0, .buffs).?.add(.{ .kind = .nearsight, .time = 4.0, .dur = 4.0, .src = p });
    _ = game.effect.applyCc(g, p, e1, .charm, 1.0, 0);
    _ = game.effect.applyCc(g, p, e1, .fear, 2.5, 0);
    _ = game.effect.applyCc(g, p, mon, .stun, 2.0, 1);
    _ = game.effect.applyCc(g, p, creep, .root, 2.0, 0);
    try warm(a, 0.35);
    a.hud.banner_t = 0;
    try ccSnap(a, &s, mid);

    try s.finish(topic);
}

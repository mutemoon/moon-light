//! Bar sequence: `zig build look -- bars`. One enemy hero through full, a hit, a heal, low hp, and death.
//! Each tile is a crop around the hero's head at full resolution, so the bars read at size.
const std = @import("std");
const look = @import("look.zig");
const App = @import("app.zig").App;
const Vec2 = @import("math.zig").Vec2;
const Sheet = look.Sheet;
const sandbox = look.sandbox;
const warm = look.warm;
const u = look.u;
const step: f32 = 1.0 / 60.0;

/// One frame, cropped around `at` (a world point 3 m up, as the bar sits).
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
    const k = fh / 720.0; // pixels per virtual unit, as ui.zig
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

/// The HUD panel's hp and mp bars, cropped at full resolution: a hit, then a heal, eight frames 0.25 s apart.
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

/// Crop the panel's hp and mp bars (virtual px: x centre-330+216, y 720-112+56, 280 x 52) at full resolution.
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

    if (std.mem.eql(u8, topic, "barflow")) { // eight frames 0.25 s apart: flow, breath and a heal shimmer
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

    // Each entry: a time after the event, and what the frame is called.
    try snap(a, &s, "full", mid, 240);

    g.hit(.{ .src = g.player, .dst = dst, .amount = 0.3 * max, .dtype = .physical, .flags = .{ .ability = true } });
    while (g.damage.items.len > 0) try a.frame(step, false);
    var t: f32 = 0;
    for ([_]f32{ 0.05, 0.2, 0.6 }) |want| {
        while (t + step * 0.5 < want) : (t += step) try a.frame(step, false);
        try snap(a, &s, "hit", mid, 240);
        t += step;
    }

    hp.hp = @min(max, hp.hp + 0.5 * max); // heal: soft climb and shimmer
    t = 0;
    for ([_]f32{ 0.05, 0.3, 0.8 }) |want| {
        while (t + step * 0.5 < want) : (t += step) try a.frame(step, false);
        try snap(a, &s, "heal", mid, 240);
        t += step;
    }

    hp.hp = 0.18 * max; // low hp: the fill breathes
    t = 0;
    while (t + step * 0.5 < 0.4) : (t += step) try a.frame(step, false);
    try snap(a, &s, "low", mid, 240);

    g.hit(.{ .src = g.player, .dst = dst, .amount = hp.hp + 10, .dtype = .true_damage, .flags = .{ .ability = true } }); // death: the bar shrinks into grey
    while (g.damage.items.len > 0) try a.frame(step, false);
    t = 0;
    for ([_]f32{ 0.1, 0.25, 0.6 }) |want| {
        while (t + step * 0.5 < want) : (t += step) try a.frame(step, false);
        try snap(a, &s, "dying", mid, 240);
        t += step;
    }
    try s.finish(topic);
}

/// Fast HUD preview (sandbox, no 300s match): `zig build look -- hud`.
pub fn hudSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 1, .tw = 1280, .th = 720 };
    a.hide_ui = false;
    try sandbox(a, .warden);
    const g = a.g;
    look.levelTo(g, 8);
    const hp = g.w.get(g.player, .health).?;
    hp.hp = hp.max * 0.62;
    hp.shield = 260;
    const hr = g.w.get(g.player, .hero).?;
    hr.gold = 1425;
    hr.cs = 37;
    hr.mp = 260;
    hr.items[0] = .short_blade;
    hr.items[1] = .boots;
    const mid = g.w.get(g.player, .pos).?.p;
    _ = g.spawnMinion(.melee, 1, 1, mid.add(.{ .x = 420, .y = 140 }), false);
    try warm(a, 0.3);
    try s.add("hud");
    try s.finish(topic);
}

/// Gold pickup (bold outlined, rising on the slain unit) vs damage numbers (pop up then fall): `zig build look -- floats`.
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

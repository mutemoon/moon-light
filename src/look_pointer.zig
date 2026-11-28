//! Look sheet for the game's own pointer: each scene in a live match or pause menu, cropped and enlarged around the
//! hotspot. The kind is read back from the frame that was drawn, so the label is what the game really chose.
const std = @import("std");
const app_mod = @import("app.zig");
const look = @import("look.zig");
const pointer = @import("pointer.zig");
const view = @import("view.zig");
const math = @import("math.zig");
const game = @import("sim/game.zig");

const App = app_mod.App;
const Vec2 = math.Vec2;
const crop: f32 = 44; // virtual px either side of the hotspot
const tile_px: u32 = 320;
const tile: usize = tile_px;
const step: f32 = 1.0 / 60.0;

pub fn pointerSheet(a: *App, topic: []const u8) !void {
    var s: look.Sheet = .{ .app = a, .cols = 4, .tw = tile_px, .th = tile_px };
    try look.match(a, .warden, 60, null);
    const me = a.g.w.get(a.g.player, .pos).?.p;

    // Default over open ground next to the hero.
    a.fake_mouse = screenOf(a, me.add(.{ .x = 420, .y = 150 }));
    try look.warm(a, 0.2);
    try tileNow(a, &s, "default", 0);

    // Friendly: the hero itself.
    a.fake_mouse = screenOf(a, me);
    try look.warm(a, 0.1);
    try tileNow(a, &s, "ally", 0);

    // Attack-move mode (A): crosshair over the ground.
    a.attack_mode = true;
    a.fake_mouse = screenOf(a, me.add(.{ .x = 300, .y = -220 }));
    try look.warm(a, 0.1);
    try tileNow(a, &s, "attack-move", 0);
    a.attack_mode = false;

    // Window edge: the camera scrolls (only when it is not locked to the hero), so the chevron points that way.
    a.cam.locked = false;
    a.fake_mouse = .{ .x = 1, .y = 360 };
    try look.warm(a, 0.1);
    try tileNow(a, &s, "edge left", 0);
    a.fake_mouse = .{ .x = a.ui.w - 1, .y = 360 };
    try look.warm(a, 0.1);
    try tileNow(a, &s, "edge right", 0);
    a.fake_mouse = null;

    // Ground move: the ripple ring lands where the click was (0.12 s in).
    a.fake_mouse = screenOf(a, me.add(.{ .x = -260, .y = 200 }));
    try look.warm(a, 0.05);
    a.pointer.splash(a.ui.mx, a.ui.my);
    try look.warm(a, 0.12);
    try tileNow(a, &s, "ripple 0.12s", 0);

    // Held: the arrow sits at the press scale.
    try look.warm(a, 0.5);
    a.fake_mouse = screenOf(a, me.add(.{ .x = 420, .y = 150 }));
    try look.warm(a, 0.1);
    a.pointer.scale = pointer.press_scale;
    try tileNow(a, &s, "held", 0);

    // A clickable UI button: pause menu, then scan for the first button the pointer lands on.
    a.pause.open = true;
    try look.warm(a, 0.1);
    if (try findButton(a)) try tileNow(a, &s, "button", 0);
    a.pause.open = false;

    // Enemy: last, because it moves the camera off the hero.
    if (findUnit(a, false)) |e| {
        // Bring the camera to it, so that it stands in the middle of the window.
        const ep = a.g.w.get(e, .pos).?.p;
        a.cam.locked = false;
        a.cam.at = ep;
        try look.warm(a, 0.5);
        a.fake_mouse = screenOf(a, ep);
        try look.warm(a, 0.1);
        try tileNow(a, &s, "enemy", 0);
    }

    try s.finish(topic);
}

/// Advances one frame with time `dt`, captures it, and crops around the hotspot.
fn tileNow(a: *App, s: *look.Sheet, name: []const u8, dt: f32) !void {
    const w = a.r.extent.width;
    const h = a.r.extent.height;
    const px = try a.r.gpa.alloc(u8, @as(usize, w) * h * 4);
    defer a.r.gpa.free(px);
    a.r.capture = px;
    try a.frame(dt, true);
    const k = @as(f32, @floatFromInt(h)) / 720;
    const cx = a.ui.mx * k;
    const cy = a.ui.my * k;
    const r = crop * k;
    const out = try a.gpa.alloc(u8, tile * tile * 3);
    for (0..tile) |y| for (0..tile) |x| {
        // Outside the window is painted dark, never clamped: a clamp would smear the edge column into a streak.
        const sx = cx - r + (@as(f32, @floatFromInt(x)) + 0.5) / tile * 2 * r;
        const sy = cy - r + (@as(f32, @floatFromInt(y)) + 0.5) / tile * 2 * r;
        const o = (y * tile + x) * 3;
        if (sx < 0 or sy < 0 or sx >= @as(f32, @floatFromInt(w)) or sy >= @as(f32, @floatFromInt(h))) {
            @memset(out[o..][0..3], 24);
            continue;
        }
        const i = (@as(usize, @intFromFloat(sy)) * w + @as(usize, @intFromFloat(sx))) * 4;
        out[o] = px[i + 2];
        out[o + 1] = px[i + 1];
        out[o + 2] = px[i];
    };
    try s.tiles.append(a.gpa, out);
    std.debug.print("pointer {s}: kind {s}\n", .{ name, @tagName(a.pointer_kind) });
}

/// Virtual-canvas position of a point on the ground, using the camera that drew the last frame.
fn screenOf(a: *App, p: Vec2) Vec2 {
    return a.cam.project(p, 0, a.ui.w, a.ui.h) orelse .{ .x = -1000, .y = -1000 };
}

/// The first unit that the other side can see and aim at (or, with `ours`, one of our own).
fn findUnit(a: *App, ours: bool) ?game.Entity {
    var q = a.g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |row| {
        if (a.g.aliveUnit(row.e) == null) continue;
        const team = row.get(.unit).team;
        const vs = @import("view_state.zig").side;
        if (ours and team != vs) continue;
        if (!ours and (team == vs or !a.g.aimable(row.e, vs))) continue;
        if (row.e == a.g.player) continue;
        return row.e;
    }
    return null;
}

/// Sweeps the screen until the pointer lands on a clickable button. Returns false if none was found.
fn findButton(a: *App) !bool {
    var y: f32 = 20;
    while (y < 700) : (y += 10) {
        var x: f32 = 20;
        while (x < a.ui.w - 20) : (x += 10) {
            a.fake_mouse = .{ .x = x, .y = y };
            try a.frame(0, false);
            if (a.ui.hot != null) return true;
        }
    }
    return false;
}

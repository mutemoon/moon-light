//! The game's own pointer. The system cursor is hidden over the window and this is drawn last in the UI layer,
//! carved from the same wood as the panels (shaders/ui.frag mode 9). Pure logic here; no GLFW.
const std = @import("std");
const ui_mod = @import("ui.zig");
const game = @import("sim/game.zig");
const math = @import("math");
const Vec2 = math.Vec2;

/// Shader kinds; the numbers are read by ui.frag as uv.x.
pub const Kind = enum(u8) {
    arrow = 0,
    click = 1, // a clickable UI button
    enemy = 2, // an enemy unit or tower under the pointer
    ally = 3, // a friendly unit under the pointer
    attack_move = 4, // attack-move mode (A): crosshair
    edge = 5, // the pointer is on a window edge that scrolls the camera
    ripple = 6, // landing ring after a ground move
};

/// Cell in virtual pixels that the shader's 32-unit drawing spans. Every kind is drawn inside it.
pub const cell: f32 = 32;
/// Drawn size as a share of `cell`: 1.15 puts the arrow at about 22 virtual px tall.
pub const draw_size: f32 = 1.15;
/// Scale while a button is held: the pointer shrinks a little, then springs back on release.
pub const press_scale: f32 = 0.86;
/// How long a ground-move ripple lasts, in seconds.
pub const ripple_life: f32 = 0.35;

/// What is under the pointer this frame. Filled in by the match loop.
pub const Hover = struct {
    over_ui: bool = false, // any panel
    over_ui_button: bool = false, // a clickable button
    enemy: bool = false,
    ally: bool = false,
    attack_mode: bool = false,
    edge_x: i8 = 0, // -1 left edge, +1 right edge, 0 none (only meaningful off the UI)
    edge_y: i8 = 0, // -1 top edge, +1 bottom edge
};

/// Picks the kind to show. Order: UI first, then attack mode, edge scrolling, units.
pub fn choose(h: Hover) Kind {
    if (h.over_ui) return if (h.over_ui_button) .click else .arrow;
    if (h.attack_mode) return .attack_move;
    if (h.edge_x != 0 or h.edge_y != 0) return .edge;
    if (h.enemy) return .enemy;
    if (h.ally) return .ally;
    return .arrow;
}

/// Rotation for the edge chevron: its tip points along the scroll direction, 0 = up.
pub fn edgeAngle(dx: i8, dy: i8) f32 {
    return std.math.atan2(@as(f32, @floatFromInt(dx)), @as(f32, @floatFromInt(-dy)));
}

/// Edge flags for a pointer at (x, y) on a `w` x `h` virtual canvas, `zone` pixels wide.
pub fn edgeAt(x: f32, y: f32, w: f32, h: f32, zone: f32) struct { x: i8, y: i8 } {
    return .{
        .x = if (x <= zone) -1 else if (x >= w - zone) 1 else 0,
        .y = if (y <= zone) -1 else if (y >= h - zone) 1 else 0,
    };
}

/// Per-frame pointer state: the eased press scale and the most recent ground-move ripple.
pub const State = struct {
    scale: f32 = 1,
    ripple_x: f32 = 0,
    ripple_y: f32 = 0,
    ripple_age: f32 = ripple_life, // >= ripple_life means no ripple is showing

    /// Eases toward the press scale. A quick exponential, so it reads as a tap and never lags a click.
    pub fn update(s: *State, dt: f32, held: bool) void {
        const target: f32 = if (held) press_scale else 1;
        s.scale += (target - s.scale) * (1 - @exp(-dt * 30));
        s.ripple_age = @min(s.ripple_age + dt, ripple_life);
    }

    pub fn splash(s: *State, x: f32, y: f32) void {
        s.ripple_x = x;
        s.ripple_y = y;
        s.ripple_age = 0;
    }
};

/// Draws only the ground-move ripple (used when the OS hardware cursor renders the pointer itself).
pub fn drawRipple(u: *ui_mod.Ui, s: *const State) void {
    if (s.ripple_age < ripple_life) {
        const t = s.ripple_age / ripple_life;
        drawCell(u, s.ripple_x, s.ripple_y, .ripple, 0, t, true);
    }
}

/// Draws the pointer at (x, y), the hotspot, in virtual pixels. Ripple first, so the pointer sits on top.
pub fn draw(u: *ui_mod.Ui, s: *const State, kind: Kind, x: f32, y: f32, angle: f32) void {
    drawRipple(u, s);
    // Arrows hang their tip on the hotspot and take the press scale; crosshair and chevron are centred and do not.
    const arrow = kind == .arrow or kind == .click or kind == .enemy or kind == .ally;
    drawCell(u, x, y, kind, angle, if (arrow) s.scale else 1, !arrow);
}

fn drawCell(u: *ui_mod.Ui, x: f32, y: f32, kind: Kind, angle: f32, value: f32, centred: bool) void {
    const side = cell * draw_size;
    const half: f32 = if (centred or kind == .ripple) side / 2 else 0;
    const kind_f: f32 = @floatFromInt(@intFromEnum(kind));
    u.quad(
        .{ .x = x - half, .y = y - half, .w = side, .h = side },
        .{ kind_f, angle, kind_f, angle },
        @splat(1),
        @splat(0),
        .{ 9, 0, 0, value },
    );
}

test "a button wins over everything, attack mode over the world, edges over units" {
    const t = std.testing.expect;
    const e = std.testing.expectEqual;
    try e(Kind.click, choose(.{ .over_ui = true, .over_ui_button = true, .enemy = true }));
    try e(Kind.arrow, choose(.{ .over_ui = true, .enemy = true }));
    try e(Kind.attack_move, choose(.{ .attack_mode = true, .enemy = true }));
    try e(Kind.edge, choose(.{ .edge_x = -1, .enemy = true }));
    try e(Kind.enemy, choose(.{ .enemy = true }));
    try e(Kind.ally, choose(.{ .ally = true }));
    try e(Kind.arrow, choose(.{}));
    try t(edgeAngle(1, 0) > 1.5 and edgeAngle(1, 0) < 1.7); // right points right
    try t(@abs(edgeAngle(0, -1)) < 0.001); // top points up
}

test "edge zones: the corners give both axes, the middle gives none" {
    const e = std.testing.expectEqual;
    const left_top = edgeAt(1, 1, 1280, 720, 3);
    try e(@as(i8, -1), left_top.x);
    try e(@as(i8, -1), left_top.y);
    const mid = edgeAt(640, 360, 1280, 720, 3);
    try e(@as(i8, 0), mid.x);
    try e(@as(i8, 0), mid.y);
    const right = edgeAt(1279, 500, 1280, 720, 3);
    try e(@as(i8, 1), right.x);
}

test "press scale eases in and out, and a splash plays once" {
    var s: State = .{};
    for (0..60) |_| s.update(1.0 / 60.0, true);
    try std.testing.expect(@abs(s.scale - press_scale) < 0.01);
    for (0..60) |_| s.update(1.0 / 60.0, false);
    try std.testing.expect(@abs(s.scale - 1) < 0.01);

    s.splash(100, 200);
    try std.testing.expect(s.ripple_age == 0);
    for (0..60) |_| s.update(1.0 / 60.0, false);
    try std.testing.expectEqual(ripple_life, s.ripple_age);
}

/// A friendly unit under the pointer, with the same reach as the enemy hover in app.zig.
/// `side` is the viewing side and `sign` its turn sign (units stand toward the camera).
pub fn friendAt(g: *game.Game, p: Vec2, side: u8, sign: f32) bool {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |row| {
        const u = row.get(.unit);
        if (u.team != side or g.aliveUnit(row.e) == null) continue;
        const tall: f32 = switch (u.kind) {
            .tower, .core, .barracks => 160,
            .hero => 70,
            else => 40,
        };
        const at = row.get(.pos).p;
        if (Vec2.segDist(p, at, at.add(.{ .x = 0, .y = tall * sign })) - u.radius < 50) return true;
    }
    return false;
}

//! OS hardware cursors rasterized once from the game's wooden SDF pointer art (matching ui.frag mode 9).
//! Zero swapchain/DWM frame lag: only focus/hover/slot changes call GLFW.
const std = @import("std");
const c = @import("c");
const builtin = @import("builtin");
const style = @import("style.zig");
const pointer = @import("pointer.zig");

const is_windows = builtin.os.tag == .windows;
const slot_count = 13; // 0..3 arrows (arrow/click/enemy/ally), 4 attack_move, 5..12 8-way edge chevrons
const max_side = 64;

var cursors: [slot_count]?*c.GLFWcursor = @splat(null);
var ready = false;
var cur_slot: u8 = 0;
var cur_active: ?bool = null;
var cur_applied_slot: u8 = 255;

const Vec2 = struct {
    x: f32,
    y: f32,
    fn sub(a: Vec2, b: Vec2) Vec2 { return .{ .x = a.x - b.x, .y = a.y - b.y }; }
    fn add(a: Vec2, b: Vec2) Vec2 { return .{ .x = a.x + b.x, .y = a.y + b.y }; }
    fn mul(a: Vec2, k: f32) Vec2 { return .{ .x = a.x * k, .y = a.y * k }; }
    fn dot(a: Vec2, b: Vec2) f32 { return a.x * b.x + a.y * b.y; }
    fn len(a: Vec2) f32 { return @sqrt(a.dot(a)); }
};

fn toLin(rgb: [3]f32) [3]f32 {
    return .{ std.math.pow(f32, @max(rgb[0], 0), 2.2), std.math.pow(f32, @max(rgb[1], 0), 2.2), std.math.pow(f32, @max(rgb[2], 0), 2.2) };
}
fn mix3(a: [3]f32, b: [3]f32, t: f32) [3]f32 {
    return .{ a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t };
}
fn scale3(a: [3]f32, k: f32) [3]f32 {
    return .{ a[0] * k, a[1] * k, a[2] * k };
}
fn toU8(v: f32) u8 {
    const s = std.math.pow(f32, std.math.clamp(v, 0, 1), 1.0 / 2.2);
    return @intFromFloat(@round(s * 255.0));
}

fn hash21(x: f32, y: f32) f32 {
    const h = @sin(x * 127.1 + y * 311.7) * 43758.5453;
    return h - @floor(h);
}
fn vnoise(x: f32, y: f32) f32 {
    const ix = @floor(x);
    const iy = @floor(y);
    var fx = x - ix;
    var fy = y - iy;
    fx = fx * fx * (3 - 2 * fx);
    fy = fy * fy * (3 - 2 * fy);
    const a = hash21(ix, iy) + (hash21(ix + 1, iy) - hash21(ix, iy)) * fx;
    const b = hash21(ix, iy + 1) + (hash21(ix + 1, iy + 1) - hash21(ix, iy + 1)) * fx;
    return a + (b - a) * fy;
}
fn fbm(x: f32, y: f32) f32 {
    return vnoise(x, y) * 0.5 + vnoise(x * 2.03 + 7.1, y * 2.03 + 7.1) * 0.3 + vnoise(x * 4.1 + 3.7, y * 4.1 + 3.7) * 0.2;
}

const arrow_pts = [_]Vec2{
    .{ .x = 0.0, .y = 0.0 },
    .{ .x = 0.0, .y = 16.5 },
    .{ .x = 4.0, .y = 12.8 },
    .{ .x = 6.9, .y = 19.2 },
    .{ .x = 9.6, .y = 18.0 },
    .{ .x = 6.8, .y = 11.8 },
    .{ .x = 12.0, .y = 11.8 },
};

fn sdPoly7(a: Vec2) f32 {
    var dd = a.sub(arrow_pts[0]).dot(a.sub(arrow_pts[0]));
    var sg: f32 = 1;
    var j: usize = arrow_pts.len - 1;
    for (0..arrow_pts.len) |i| {
        const pi = arrow_pts[i];
        const pj = arrow_pts[j];
        const ej = pj.sub(pi);
        const w = a.sub(pi);
        const t = std.math.clamp(w.dot(ej) / ej.dot(ej), 0, 1);
        const bq = w.sub(ej.mul(t));
        dd = @min(dd, bq.dot(bq));
        const c0 = a.y >= pi.y;
        const c1 = a.y < pj.y;
        const c2 = ej.x * w.y > ej.y * w.x;
        if ((c0 and c1 and c2) or (!c0 and !c1 and !c2)) sg = -sg;
        j = i;
    }
    return sg * @sqrt(dd);
}

fn halfPlane(q: Vec2, x0: Vec2, y0: Vec2, g: Vec2) f32 {
    const e = y0.sub(x0);
    const l = e.len();
    var n: Vec2 = .{ .x = e.y / l, .y = -e.x / l };
    if (n.dot(g.sub(x0)) > 0) n = n.mul(-1);
    return q.sub(x0).dot(n);
}

fn slotAngle(slot: u8) f32 {
    const k: usize = slot - 5;
    const raw = if (k >= 4) k + 1 else k;
    const dx: i8 = @as(i8, @intCast(raw / 3)) - 1;
    const dy: i8 = @as(i8, @intCast(raw % 3)) - 1;
    return pointer.edgeAngle(dx, dy);
}

fn rasterize(slot: u8, side: u32, buf: *[max_side * max_side * 4]u8) ?*c.GLFWcursor {
    const unit = @as(f32, @floatFromInt(side)) / pointer.cell;
    const c_slot = toLin(style.ui.slot);
    const c_bark = toLin(style.ui.bark);
    const c_bark_hi = toLin(style.ui.bark_hi);
    const c_moss = toLin(style.ui.moss_hi);
    const c_sprout = toLin(style.ui.sprout);
    const c_bad = toLin(style.ui.bad);
    const c_good = toLin(style.ui.good);
    const c_text = toLin(style.ui.text);

    for (0..side) |py| for (0..side) |px| {
        const vx = (@as(f32, @floatFromInt(px)) + 0.5) / unit;
        const vy = (@as(f32, @floatFromInt(py)) + 0.5) / unit;
        // Fade out inside the outermost 1px border so halos never clip abruptly against the bitmap edge.
        const edge_m = @min(@min(@as(f32, @floatFromInt(px)), @as(f32, @floatFromInt(side - 1 - px))), @min(@as(f32, @floatFromInt(py)), @as(f32, @floatFromInt(side - 1 - py))));
        const edge_fade = std.math.clamp(edge_m / 1.5, 0, 1);

        var col = c_slot;
        var alpha: f32 = 0;

        if (slot == 4) { // attack-move crosshair
            const q: Vec2 = .{ .x = vx - 16.0, .y = vy - 16.0 };
            const ring = @abs(q.len() - 7.5) - 0.9;
            const bhx = @abs(q.x) - 12.3;
            const bhy = q.y;
            const dh = Vec2.len(.{ .x = @max(@abs(bhx) - 2.2, 0), .y = @max(@abs(bhy) - 0.9, 0) }) + @min(@max(@abs(bhx) - 2.2, @abs(bhy) - 0.9), 0);
            const bvx = q.x;
            const bvy = @abs(q.y) - 12.3;
            const dv = Vec2.len(.{ .x = @max(@abs(bvx) - 0.9, 0), .y = @max(@abs(bvy) - 2.2, 0) }) + @min(@max(@abs(bvx) - 0.9, @abs(bvy) - 2.2), 0);
            const d = @min(@min(ring, dh), @min(dv, q.len() - 1.4));
            const cov = std.math.clamp(0.5 - (d - 1.0) * unit, 0, 1);
            col = mix3(c_slot, c_bad, std.math.clamp(0.5 - d * unit, 0, 1));
            alpha = cov;
        } else {
            var d: f32 = 100;
            var fill = c_text;
            var glow_col = c_sprout;
            if (slot >= 5) { // edge chevron
                const ang = slotAngle(slot);
                const s = @sin(ang);
                const co = @cos(ang);
                const cx = vx - 16.0;
                const cy = vy - 16.0;
                const q: Vec2 = .{ .x = cx * co + cy * s, .y = -cx * s + cy * co };
                const A: Vec2 = .{ .x = 0.0, .y = -6.5 };
                const B: Vec2 = .{ .x = 5.5, .y = 4.5 };
                const C: Vec2 = .{ .x = -5.5, .y = 4.5 };
                const G: Vec2 = .{ .x = 0.0, .y = 2.5 / 3.0 };
                d = @max(@max(halfPlane(q, A, B, G), halfPlane(q, B, C, G)), halfPlane(q, C, A, G));
            } else { // wooden carved arrow offset (+2, +2) so rim & halo around tip stay inside bitmap
                const a: Vec2 = .{ .x = vx - 2.0, .y = vy - 2.0 };
                d = sdPoly7(a) + (vnoise(a.x * 0.9, a.y * 0.9) - 0.5) * 0.45;
                const grain = fbm(a.x * 0.8, a.y * 0.8);
                const wood = mix3(c_bark, c_bark_hi, std.math.clamp(0.35 + 0.5 * grain - a.y * 0.02, 0, 1));
                const tint = switch (slot) {
                    1 => c_sprout,
                    2 => c_bad,
                    3 => c_good,
                    else => wood,
                };
                fill = mix3(wood, tint, if (slot == 0) 0 else 0.6);
                const ldx = a.x - 4.6;
                const ldy = a.y - 7.2;
                const lqx = ldx * 0.8 + ldy * 0.6;
                const lqy = -ldx * 0.6 + ldy * 0.8;
                const leaf = @sqrt((lqx / 3.4) * (lqx / 3.4) + (lqy / 1.5) * (lqy / 1.5)) - 1.0;
                fill = mix3(fill, scale3(c_moss, 0.8 + 0.3 * grain), std.math.clamp(0.5 - leaf * 6.0, 0, 1));
                glow_col = switch (slot) {
                    2 => c_bad,
                    3 => c_good,
                    else => c_sprout,
                };
            }
            const cov = std.math.clamp(0.5 - d * unit, 0, 1);
            const body = std.math.clamp(0.5 - (d + 1.1) * unit, 0, 1);
            const bodyc = mix3(c_slot, fill, body);
            const halo = @exp(-@max(d, 0) * unit * 0.95) * 0.32 * edge_fade;
            alpha = @max(cov, halo);
            col = mix3(glow_col, bodyc, cov / @max(alpha, 1e-4));
        }

        const o = (py * side + px) * 4;
        buf[o + 0] = toU8(col[0]);
        buf[o + 1] = toU8(col[1]);
        buf[o + 2] = toU8(col[2]);
        buf[o + 3] = @intFromFloat(@round(std.math.clamp(alpha, 0, 1) * 255.0));
    };

    const hot: c_int = if (slot < 4) @intFromFloat(@round(2.0 * unit)) else @intCast(side / 2);
    const img: c.GLFWimage = .{ .width = @intCast(side), .height = @intCast(side), .pixels = buf };
    return c.glfwCreateCursor(&img, hot, hot);
}

fn ensure() void {
    if (ready) return;
    ready = true;
    const dpi: u32 = if (is_windows) @import("win/window.zig").systemDpi() else 96;
    const side: u32 = std.math.clamp((36 * dpi + 48) / 96, 32, max_side);
    var buf: [max_side * max_side * 4]u8 = undefined;
    for (&cursors, 0..) |*slot_cur, i| slot_cur.* = rasterize(@intCast(i), side, &buf);
}

fn slotOf(kind: pointer.Kind, edge_x: i8, edge_y: i8) u8 {
    return switch (kind) {
        .arrow => 0,
        .click => 1,
        .enemy => 2,
        .ally => 3,
        .attack_move => 4,
        .edge => blk: {
            if (edge_x == 0 and edge_y == 0) break :blk 0;
            const raw: usize = @intCast((@as(i32, edge_x) + 1) * 3 + (@as(i32, edge_y) + 1));
            break :blk @intCast(5 + (if (raw > 4) raw - 1 else raw));
        },
        .ripple => 0,
    };
}

pub fn sync(window: *c.GLFWwindow) void {
    ensure();
    const active = c.glfwGetWindowAttrib(window, c.GLFW_FOCUSED) != 0 and c.glfwGetWindowAttrib(window, c.GLFW_HOVERED) != 0;
    if (cur_active == active and (!active or cur_applied_slot == cur_slot)) return;
    cur_active = active;
    if (active) {
        cur_applied_slot = cur_slot;
        c.glfwSetCursor(window, cursors[cur_slot]);
    } else {
        cur_applied_slot = 255;
        c.glfwSetCursor(window, null);
    }
}

pub fn set(window: *c.GLFWwindow, kind: pointer.Kind, edge_x: i8, edge_y: i8) void {
    cur_slot = slotOf(kind, edge_x, edge_y);
    sync(window);
}

/// GLFW callback for both pointer enter/leave and focus changes.
pub fn onChange(window: ?*c.GLFWwindow, _: c_int) callconv(.c) void {
    sync(window.?);
}

pub fn deinit() void {
    for (&cursors) |*slot_cur| {
        if (slot_cur.*) |cur| c.glfwDestroyCursor(cur);
        slot_cur.* = null;
    }
    ready = false;
    cur_slot = 0;
    cur_active = null;
    cur_applied_slot = 255;
}

//! Team communication pings (world + minimap radial wheel, 3D ground beacons, minimap ripples, audio).
const std = @import("std");
const math = @import("math");
const ui = @import("ui.zig");
const style = @import("style.zig");
const view = @import("view.zig");
const game = @import("sim/game.zig");
const sound_mod = @import("audio/sound.zig");
const cues = @import("audio/cues.zig");
const Vec2 = math.Vec2;
const Ui = ui.Ui;
const Rect = ui.Rect;

pub const Kind = enum(u8) { danger, omw, assist, missing };

pub const Ping = struct {
    kind: Kind = .danger,
    p: Vec2 = .{},
    age: f32 = 9,
};

pub const System = struct {
    list: [8]Ping = @splat(.{}),
    next: usize = 0,
    wheel_open: bool = false,
    wheel_mx: f32 = 0,
    wheel_my: f32 = 0,
    wheel_world: Vec2 = .{},
    budget: f32 = 6,
    last_msg: [40]u8 = undefined,
    last_len: usize = 0,
    last_t: f32 = 0,
    last_kind: Kind = .danger,

    pub fn reset(s: *System) void {
        s.* = .{};
    }

    pub fn tick(s: *System, dt: f32) void {
        s.budget = @min(6.0, s.budget + dt * 0.6);
        s.last_t = @max(0, s.last_t - dt);
        for (&s.list) |*p| if (p.age < 4.0) {
            p.age += dt;
        };
    }

    pub fn openWheel(s: *System, mx: f32, my: f32, world_p: Vec2) void {
        s.wheel_open = true;
        s.wheel_mx = mx;
        s.wheel_my = my;
        s.wheel_world = world_p;
    }

    pub fn emit(s: *System, kind: Kind, world_p: Vec2, sound: *sound_mod.Sound) void {
        if (s.budget < 1.0) return;
        s.budget -= 1.0;
        s.list[s.next] = .{ .kind = kind, .p = world_p, .age = 0 };
        s.next = (s.next + 1) % s.list.len;
        const msg = switch (kind) {
            .danger => "[信号] 撤退！此处危险",
            .omw => "[信号] 正在路上",
            .assist => "[信号] 请求协助！",
            .missing => "[信号] 敌人不见了？",
        };
        @memcpy(s.last_msg[0..msg.len], msg);
        s.last_len = msg.len;
        s.last_t = 3.2;
        s.last_kind = kind;
        sound.ui(switch (kind) {
            .danger => .ping_danger,
            .omw => .ping_omw,
            .assist => .ping_assist,
            .missing => .ping_missing,
        });
    }

    pub fn color(k: Kind) [3]f32 {
        return switch (k) {
            .danger => style.ui.bad,
            .omw => style.ui.magic,
            .assist => style.ui.good,
            .missing => style.ui.honey,
        };
    }

    pub fn badge(k: Kind) []const u8 {
        return switch (k) {
            .danger => "!",
            .omw => "→",
            .assist => "+",
            .missing => "?",
        };
    }

    /// 3D world beacons (expanding ground rings + rising vertical marker).
    pub fn drawWorld(s: *const System, b: view.Builder) void {
        const toM = 1.0 / game.map.unit_per_m;
        for (s.list) |p| {
            if (p.age >= 3.5) continue;
            const wm = p.p.mul(toM);
            const col = color(p.kind);
            const fade = std.math.clamp(1.0 - p.age / 3.5, 0, 1);
            const wave = @mod(p.age * 1.4, 1.0);
            b.ring(wm, 0.5 + wave * 3.0, 0.14, col, fade * (1 - wave));
            b.ring(wm, 0.9, 0.10, col, fade * 0.9);
        }
    }

    /// Screen-space ping tags, minimap ripples, radial ping wheel, and ping chat toast.
    pub fn drawUi(s: *System, u: *Ui, cam: *const view.Camera, mini_rect: Rect, side: u8, sound: *sound_mod.Sound) void {
        // 1. World-projected icon badges
        for (s.list) |p| {
            if (p.age >= 3.5) continue;
            if (cam.project(p.p, 1.4 + @sin(p.age * 7) * 0.18, u.w, u.h)) |sp| {
                if (sp.x > 10 and sp.x < u.w - 10 and sp.y > 10 and sp.y < u.h - 10) {
                    const fade = std.math.clamp(1.0 - p.age / 3.5, 0, 1);
                    const c = ui.rgba(color(p.kind), fade);
                    const tag_r: Rect = .{ .x = sp.x - 13, .y = sp.y - 13, .w = 26, .h = 26 };
                    u.round(tag_r, 13, ui.rgba(style.ink, 0.75 * fade), c, 1.8);
                    u.shadowed(sp.x, sp.y, 15, .center, c, "{s}", .{badge(p.kind)});
                }
            }
            // 2. Minimap pulsing ripple
            const nx = p.p.x / game.map.width;
            const ny = p.p.y / game.map.height;
            const mx = mini_rect.x + (if (side == 0) nx else 1 - nx) * mini_rect.w;
            const my = mini_rect.y + (if (side == 0) 1 - ny else ny) * mini_rect.h;
            const wave = @mod(p.age * 1.5, 1.0);
            const rad = 4 + wave * 14;
            const col = ui.rgba(color(p.kind), (1 - wave) * 0.95);
            u.round(.{ .x = mx - rad, .y = my - rad, .w = rad * 2, .h = rad * 2 }, rad, @splat(0), col, 1.8);
        }

        // 3. Ping toast line above bottom HUD
        if (s.last_t > 0) {
            const a = std.math.clamp(s.last_t / 0.6, 0, 1);
            const tr: Rect = .{ .x = 14, .y = u.h - 148, .w = 200, .h = 26 };
            u.round(tr, 4, ui.rgba(style.ui.panel, 0.85 * a), ui.rgba(color(s.last_kind), 0.9 * a), 1.2);
            u.label(tr.x + 12, tr.y + 13, 13, .left, ui.rgba(color(s.last_kind), a), s.last_msg[0..s.last_len]);
        }

        // 4. Radial 4-way ping wheel
        if (!s.wheel_open) return;
        u.captured = true;
        const cx = std.math.clamp(s.wheel_mx, 86, u.w - 86);
        const cy = std.math.clamp(s.wheel_my, 86, u.h - 86);
        u.round(.{ .x = cx - 22, .y = cy - 22, .w = 44, .h = 44 }, 22, ui.rgba(style.ui.panel, 0.9), ui.rgba(style.ui.bark_hi, 0.9), 1.5);
        u.label(cx, cy, 11, .center, ui.rgba(style.ui.dim, 1), "信号");

        const opts = [_]struct { k: Kind, name: []const u8, dx: f32, dy: f32 }{
            .{ .k = .danger, .name = "撤退 !", .dx = 0, .dy = -56 },
            .{ .k = .omw, .name = "在路上 →", .dx = 68, .dy = 0 },
            .{ .k = .assist, .name = "协助 +", .dx = 0, .dy = 56 },
            .{ .k = .missing, .name = "不见了 ?", .dx = -68, .dy = 0 },
        };
        var picked = false;
        for (opts) |o| {
            const br: Rect = .{ .x = cx + o.dx - 38, .y = cy + o.dy - 16, .w = 76, .h = 32 };
            const hov = u.hover(br);
            const col = color(o.k);
            u.round(br, 6, if (hov) ui.rgba(col, 0.30) else ui.rgba(style.ui.panel, 0.92), ui.rgba(col, if (hov) 1.0 else 0.75), if (hov) 2.0 else 1.2);
            u.label(br.x + 38, br.y + 16, 12, .center, ui.rgba(col, 1), o.name);
            if (u.button(br)) {
                s.emit(o.k, s.wheel_world, sound);
                s.wheel_open = false;
                picked = true;
            }
        }
        if (!picked and (u.rclicked or (u.clicked and !((Rect{ .x = cx - 108, .y = cy - 76, .w = 216, .h = 152 }).has(u.mx, u.my))))) {
            s.wheel_open = false;
        }
    }
};

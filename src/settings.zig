const std = @import("std");
const ui = @import("ui.zig");
const style = @import("style.zig");
const plat = @import("platform.zig");
const sound_mod = @import("audio/sound.zig");
const cues = @import("audio/cues.zig");
const view = @import("view.zig");
const Key = plat.Key;
const Ui = ui.Ui;
const Rect = ui.Rect;

const white = ui.rgba(style.ui.text, 1);
const dim = ui.rgba(style.ui.dim, 1);
const leaf_c = ui.rgba(style.ui.sprout, 1);
const honey = ui.rgba(style.ui.honey, 1);
const bad = ui.rgba(style.ui.bad, 1);
const rim_lo = ui.rgba(style.ui.bark, 1);

pub const Action = enum(u8) {
    q,
    w,
    e,
    r,
    blink,
    ward,
    recall,
    shop,
    ping,
    atk_move,
    stop,
    cam_lock,
};

pub const Config = struct {
    master: f32 = 1.0,
    sfx: f32 = 1.0,
    music: f32 = 0.75,
    ambience: f32 = 0.85,
    announce: f32 = 1.0,
    cam_speed: f32 = 1.0,
    cam_zoom: f32 = view.Camera.zoom_default,
    keys: [12]c_int = .{
        Key.q, Key.w, Key.e, Key.r,
        Key.d, Key.f, Key.b, Key.p,
        Key.g, Key.a, Key.s, Key.y,
    },
    item_keys: [6]c_int = .{ Key.key_1, Key.key_1 + 1, Key.key_1 + 2, Key.key_1 + 3, Key.key_1 + 4, Key.key_1 + 5 },

    pub fn keyOf(c: *const Config, act: Action) c_int {
        return c.keys[@intFromEnum(act)];
    }

    pub fn applyAudio(c: *const Config, s: *sound_mod.Sound) void {
        s.setMaster(c.master);
        s.setBus(.world, c.sfx);
        s.setBus(.music, c.music);
        s.setBus(.bed, c.ambience);
        s.setBus(.announce, c.announce);
        s.setBus(.ui, c.announce);
    }

    pub fn save(c: *const Config, io: std.Io) void {
        var buf: [1024]u8 = undefined;
        var w = std.Io.Writer.fixed(&buf);
        w.print("master={d:.2}\nsfx={d:.2}\nmusic={d:.2}\nambience={d:.2}\nannounce={d:.2}\ncam_speed={d:.2}\ncam_zoom={d:.2}\n", .{
            c.master, c.sfx, c.music, c.ambience, c.announce, c.cam_speed, c.cam_zoom,
        }) catch return;
        for (c.keys, 0..) |k, i| w.print("k{d}={d}\n", .{ i, k }) catch return;
        for (c.item_keys, 0..) |k, i| w.print("i{d}={d}\n", .{ i, k }) catch return;
        std.Io.Dir.cwd().writeFile(io, .{ .sub_path = "moon_settings.cfg", .data = w.buffered() }) catch {};
    }

    pub fn load(io: std.Io, gpa: std.mem.Allocator) Config {
        var c: Config = .{};
        const raw = std.Io.Dir.cwd().readFileAlloc(io, "moon_settings.cfg", gpa, .limited(4096)) catch return c;
        defer gpa.free(raw);
        var lines = std.mem.splitScalar(u8, raw, '\n');
        while (lines.next()) |line| {
            const eq = std.mem.indexOfScalar(u8, line, '=') orelse continue;
            const k = line[0..eq];
            const v = std.mem.trim(u8, line[eq + 1 ..], "\r ");
            if (std.mem.eql(u8, k, "master")) c.master = std.math.clamp(std.fmt.parseFloat(f32, v) catch c.master, 0, 1)
            else if (std.mem.eql(u8, k, "sfx")) c.sfx = std.math.clamp(std.fmt.parseFloat(f32, v) catch c.sfx, 0, 1)
            else if (std.mem.eql(u8, k, "music")) c.music = std.math.clamp(std.fmt.parseFloat(f32, v) catch c.music, 0, 1)
            else if (std.mem.eql(u8, k, "ambience")) c.ambience = std.math.clamp(std.fmt.parseFloat(f32, v) catch c.ambience, 0, 1)
            else if (std.mem.eql(u8, k, "announce")) c.announce = std.math.clamp(std.fmt.parseFloat(f32, v) catch c.announce, 0, 1)
            else if (std.mem.eql(u8, k, "cam_speed")) c.cam_speed = std.math.clamp(std.fmt.parseFloat(f32, v) catch c.cam_speed, 0.5, 2.0)
            else if (std.mem.eql(u8, k, "cam_zoom")) {
                const z = std.fmt.parseFloat(f32, v) catch c.cam_zoom;
                if (std.math.isFinite(z)) c.cam_zoom = std.math.clamp(z, view.Camera.zoom_min, view.Camera.zoom_max);
            } else if (k.len >= 2 and k[0] == 'k') {
                const idx = std.fmt.parseInt(usize, k[1..], 10) catch continue;
                if (idx < c.keys.len) c.keys[idx] = std.fmt.parseInt(c_int, v, 10) catch c.keys[idx];
            } else if (k.len >= 2 and k[0] == 'i') {
                const idx = std.fmt.parseInt(usize, k[1..], 10) catch continue;
                if (idx < c.item_keys.len) c.item_keys[idx] = std.fmt.parseInt(c_int, v, 10) catch c.item_keys[idx];
            }
        }
        return c;
    }
};

pub const Panel = struct {
    open: bool = false,
    tab: enum { audio, keys } = .audio,
    listening: ?u8 = null,
    cfg: Config = .{},
    zoom_dirty: f32 = 0,

    pub fn setZoom(p: *Panel, z: f32) void {
        const nz = std.math.clamp(z, view.Camera.zoom_min, view.Camera.zoom_max);
        if (@abs(nz - p.cfg.cam_zoom) <= 1e-4) return;
        p.cfg.cam_zoom = nz;
        p.zoom_dirty = 0.35;
    }

    pub fn tickSave(p: *Panel, io: std.Io, dt: f32) void {
        if (p.zoom_dirty <= 0) return;
        p.zoom_dirty -= dt;
        if (p.zoom_dirty <= 0) {
            p.zoom_dirty = 0;
            p.cfg.save(io);
        }
    }

    pub fn flushSave(p: *Panel, io: std.Io) void {
        if (p.zoom_dirty <= 0) return;
        p.zoom_dirty = 0;
        p.cfg.save(io);
    }

    pub fn keyName(k: c_int, buf: *[8]u8) []const u8 {
        if (k == Key.space) return "Space";
        if (k == Key.tab) return "Tab";
        if (k >= 'A' and k <= 'Z') {
            buf[0] = @intCast(k);
            return buf[0..1];
        }
        if (k >= '0' and k <= '9') {
            buf[0] = @intCast(k);
            return buf[0..1];
        }
        return std.fmt.bufPrint(buf, "#{d}", .{k}) catch "?";
    }

    pub fn draw(p: *Panel, u: *Ui, io: std.Io, sound: *sound_mod.Sound, pressed: []const bool) void {
        if (!p.open) return;
        u.captured = true;
        u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui.rgba(style.ink, 0.65));
        const r: Rect = .{ .x = u.w / 2 - 260, .y = u.h / 2 - 220, .w = 520, .h = 440 };
        u.panel(r);
        u.label(r.x + 22, r.y + 26, 20, .left, leaf_c, "游戏设置");
        const close_r: Rect = .{ .x = r.x + r.w - 38, .y = r.y + 12, .w = 26, .h = 26 };
        u.slot(close_r);
        u.label(close_r.x + 13, close_r.y + 13, 16, .center, white, "×");
        if (u.button(close_r)) {
            p.open = false;
            p.listening = null;
            return;
        }

        for ([_]struct { t: @TypeOf(p.tab), name: []const u8 }{
            .{ .t = .audio, .name = "音频与镜头" },
            .{ .t = .keys, .name = "按键绑定" },
        }, 0..) |tb, i| {
            const tr: Rect = .{ .x = r.x + 22 + @as(f32, @floatFromInt(i)) * 136, .y = r.y + 52, .w = 128, .h = 26 };
            const sel = p.tab == tb.t;
            u.round(tr, 3, if (sel) ui.rgba(style.ui.moss, 0.8) else ui.rgba(style.ui.slot, 0.85), if (sel) leaf_c else rim_lo, 1.2);
            u.label(tr.x + tr.w / 2, tr.y + 13, 13, .center, if (sel) leaf_c else dim, tb.name);
            if (u.button(tr)) {
                p.tab = tb.t;
                p.listening = null;
            }
        }

        var changed = false;
        if (p.tab == .audio) {
            const rows = [_]struct { name: []const u8, ptr: *f32, lo: f32, hi: f32, pct: bool }{
                .{ .name = "主音量", .ptr = &p.cfg.master, .lo = 0, .hi = 1, .pct = true },
                .{ .name = "技能与战斗音效", .ptr = &p.cfg.sfx, .lo = 0, .hi = 1, .pct = true },
                .{ .name = "背景音乐", .ptr = &p.cfg.music, .lo = 0, .hi = 1, .pct = true },
                .{ .name = "环境氛围声", .ptr = &p.cfg.ambience, .lo = 0, .hi = 1, .pct = true },
                .{ .name = "播报与信号音", .ptr = &p.cfg.announce, .lo = 0, .hi = 1, .pct = true },
                .{ .name = "镜头滚屏灵敏度", .ptr = &p.cfg.cam_speed, .lo = 0.5, .hi = 2.0, .pct = false },
            };
            for (rows, 0..) |row, i| {
                const ry = r.y + 104 + @as(f32, @floatFromInt(i)) * 44;
                u.label(r.x + 24, ry + 10, 14, .left, white, row.name);
                const bar_r: Rect = .{ .x = r.x + 174, .y = ry + 3, .w = 240, .h = 16 };
                const frac = std.math.clamp((row.ptr.* - row.lo) / (row.hi - row.lo), 0, 1);
                u.bar(bar_r, frac, ui.rgba(style.ui.moss_hi, 1));
                if (u.button(bar_r)) {
                    const nf = std.math.clamp((u.mx - bar_r.x) / bar_r.w, 0, 1);
                    row.ptr.* = row.lo + nf * (row.hi - row.lo);
                    changed = true;
                }
                const minus_r: Rect = .{ .x = r.x + 148, .y = ry, .w = 22, .h = 22 };
                const plus_r: Rect = .{ .x = r.x + 418, .y = ry, .w = 22, .h = 22 };
                u.slot(minus_r);
                u.slot(plus_r);
                u.label(minus_r.x + 11, minus_r.y + 11, 13, .center, white, "-");
                u.label(plus_r.x + 11, plus_r.y + 11, 13, .center, white, "+");
                const step = (row.hi - row.lo) * 0.1;
                if (u.button(minus_r)) {
                    row.ptr.* = @max(row.lo, row.ptr.* - step);
                    changed = true;
                }
                if (u.button(plus_r)) {
                    row.ptr.* = @min(row.hi, row.ptr.* + step);
                    changed = true;
                }
                if (row.pct) {
                    u.print(r.x + r.w - 22, ry + 10, 13, .right, honey, "{d:.0}%", .{row.ptr.* * 100});
                } else {
                    u.print(r.x + r.w - 22, ry + 10, 13, .right, honey, "{d:.1}x", .{row.ptr.*});
                }
            }
        } else {
            if (p.listening) |slot| {
                if (Key.escape < pressed.len and pressed[@intCast(Key.escape)]) {
                    p.listening = null;
                } else {
                    for (pressed, 0..) |hit, code| {
                        if (!hit) continue;
                        const ok = (code >= 'A' and code <= 'Z') or (code >= '0' and code <= '9') or code == Key.space;
                        if (!ok) continue;
                        if (slot < 12) p.cfg.keys[slot] = @intCast(code) else p.cfg.item_keys[slot - 12] = @intCast(code);
                        p.listening = null;
                        changed = true;
                        break;
                    }
                }
            }
            const names = [12][]const u8{ "技能 Q", "技能 W", "技能 E", "技能 R", "闪现", "插眼(饰品)", "回城", "商店", "快捷信号", "攻击移动", "停止移动", "锁定镜头" };
            for (names, 0..) |nm, i| {
                const col: f32 = @floatFromInt(i % 2);
                const row: f32 = @floatFromInt(i / 2);
                const bx = r.x + 22 + col * 244;
                const by = r.y + 92 + row * 40;
                u.label(bx, by + 13, 13, .left, white, nm);
                const kr: Rect = .{ .x = bx + 114, .y = by, .w = 114, .h = 26 };
                const active = p.listening != null and p.listening.? == i;
                u.round(kr, 3, if (active) ui.rgba(style.ui.moss, 0.85) else ui.rgba(style.ui.slot, 0.9), if (active) honey else rim_lo, 1.2);
                var kb: [8]u8 = undefined;
                u.label(kr.x + kr.w / 2, kr.y + 13, 12, .center, if (active) honey else leaf_c, if (active) "请按键..." else keyName(p.cfg.keys[i], &kb));
                if (u.button(kr)) p.listening = @intCast(i);
            }
            u.label(r.x + 22, r.y + 344, 12, .left, dim, "物品栏 1–6");
            for (0..6) |j| {
                const kr: Rect = .{ .x = r.x + 110 + @as(f32, @floatFromInt(j)) * 64, .y = r.y + 332, .w = 56, .h = 26 };
                const active = p.listening != null and p.listening.? == 12 + j;
                u.round(kr, 3, if (active) ui.rgba(style.ui.moss, 0.85) else ui.rgba(style.ui.slot, 0.9), if (active) honey else rim_lo, 1.2);
                var kb: [8]u8 = undefined;
                u.label(kr.x + kr.w / 2, kr.y + 13, 12, .center, if (active) honey else leaf_c, if (active) "..." else keyName(p.cfg.item_keys[j], &kb));
                if (u.button(kr)) p.listening = @intCast(12 + j);
            }
        }

        const reset_r: Rect = .{ .x = r.x + 22, .y = r.y + r.h - 46, .w = 128, .h = 32 };
        u.round(reset_r, 3, ui.rgba(style.ui.slot, 0.9), rim_lo, 1);
        u.label(reset_r.x + 64, reset_r.y + 16, 13, .center, dim, "恢复默认");
        if (u.button(reset_r)) {
            const z = p.cfg.cam_zoom;
            p.cfg = .{};
            p.cfg.cam_zoom = z;
            p.listening = null;
            changed = true;
        }
        const ok_r: Rect = .{ .x = r.x + r.w - 150, .y = r.y + r.h - 46, .w = 128, .h = 32 };
        u.round(ok_r, 3, ui.rgba(style.ui.moss, 0.85), leaf_c, 1.2);
        u.label(ok_r.x + 64, ok_r.y + 16, 13, .center, leaf_c, "完成");
        if (u.button(ok_r)) {
            p.open = false;
            p.listening = null;
        }
        if (changed) {
            p.zoom_dirty = 0;
            p.cfg.applyAudio(sound);
            p.cfg.save(io);
        }
    }
};

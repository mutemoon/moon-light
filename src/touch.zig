//! Multi-touch virtual joystick, skill wheel aiming, and safe-area layout helpers for iOS.
const std = @import("std");
const math = @import("math.zig");
const game = @import("sim/game.zig");
const view = @import("view.zig");
const ui_mod = @import("ui.zig");
const style = @import("style.zig");
const icons = @import("icons.zig");
const hud_mod = @import("hud.zig");

const Vec2 = math.Vec2;
const Ui = ui_mod.Ui;
const Rect = ui_mod.Rect;
const Game = game.Game;
const data = game.data;

pub const Phase = enum(u8) { began = 0, moved = 1, ended = 2, cancelled = 3 };

const Role = enum { ui, stick, skill, blink, minimap, cam_pan };

const Finger = struct {
    active: bool = false,
    id: u64 = 0,
    start: Vec2 = .{},
    cur: Vec2 = .{},
    role: Role = .ui,
    slot: u8 = 0,
};

pub const Layout = struct {
    atk: Rect,
    skills: [4]Rect,
    blink: Rect,
    recall: Rect,
    shop_btn: Rect,
    lock_btn: Rect,
    cancel_btn: Rect,

    pub fn compute(u: *const Ui) Layout {
        const sr = u.safe_right;
        const sb = u.safe_bottom;
        const rx = u.w - 30 - sr;
        const by = u.h - 26 - sb;
        const atk_r: Rect = .{ .x = rx - 110, .y = by - 110, .w = 110, .h = 110 };
        // Arc around the attack button: Q, W, E, R (generous spacing and hit targets).
        const offsets = [4][2]f32{
            .{ -206, -74 },
            .{ -178, -162 },
            .{ -106, -220 },
            .{ -20, -234 },
        };
        var sk: [4]Rect = undefined;
        for (0..4) |i| {
            const s: f32 = if (i == 3) 82 else 72;
            sk[i] = .{ .x = rx + offsets[i][0] - s * 0.5, .y = by + offsets[i][1] - s * 0.5, .w = s, .h = s };
        }
        return .{
            .atk = atk_r,
            .skills = sk,
            .blink = .{ .x = rx - 294, .y = by - 60, .w = 56, .h = 56 },
            .recall = .{ .x = rx - 364, .y = by - 60, .w = 56, .h = 56 },
            .shop_btn = .{ .x = 12 + u.safe_left, .y = 12 + u.safe_top + 184, .w = 96, .h = 36 },
            .lock_btn = .{ .x = 12 + u.safe_left + 104, .y = 12 + u.safe_top + 184, .w = 72, .h = 36 },
            .cancel_btn = .{ .x = rx - 62, .y = by - 320, .w = 58, .h = 58 },
        };
    }
};

pub const Touch = struct {
    fingers: [8]Finger = @splat(.{}),
    pending_tap: ?Vec2 = null,
    stick_center: Vec2 = .{},
    stick_pos: Vec2 = .{},
    stick_dir: Vec2 = .{},
    stick_on: bool = false,
    move_cd: f32 = 0,
    was_moving: bool = false,
    aim_slot: ?u8 = null, // 0..3 for QWER, 4 for blink
    aim_dir: Vec2 = .{ .x = 1, .y = 0 },
    aim_screen: Vec2 = .{},
    aim_dragging: bool = false,
    aim_cancel: bool = false,
    atk_down: bool = false,
    pan_delta: Vec2 = .{},
    release_aim: ?struct { slot: u8, dir: Vec2, dragged: bool } = null,

    pub fn event(t: *Touch, id: u64, phase: Phase, vx: f32, vy: f32, u: *const Ui, in_match: bool) void {
        const p: Vec2 = .{ .x = vx, .y = vy };
        switch (phase) {
            .began => {
                const slot = t.allocFinger() orelse return;
                slot.* = .{ .active = true, .id = id, .start = p, .cur = p, .role = .ui };
                if (!in_match) {
                    t.pending_tap = p;
                    return;
                }
                const lay = Layout.compute(u);
                if (hud_mod.Hud.mapPickAt(u, p) != null) {
                    slot.role = .minimap;
                } else if (hitCircle(lay.blink, p)) {
                    slot.role = .blink;
                    t.aim_slot = 4;
                    t.aim_dragging = false;
                    t.aim_cancel = false;
                    t.aim_screen = .{};
                } else if (hitSkill(lay, p)) |si| {
                    slot.role = .skill;
                    slot.slot = si;
                    t.aim_slot = si;
                    t.aim_dragging = false;
                    t.aim_cancel = false;
                    t.aim_screen = .{};
                } else if (hitCircle(lay.atk, p)) {
                    t.atk_down = true;
                    t.pending_tap = p;
                } else if (hitCircle(lay.recall, p) or lay.shop_btn.has(p.x, p.y) or lay.lock_btn.has(p.x, p.y)) {
                    t.pending_tap = p;
                } else if (p.x < u.w * 0.42 and !u.captured) {
                    slot.role = .stick;
                    t.stick_on = true;
                    t.stick_center = p;
                    t.stick_pos = p;
                    t.stick_dir = .{};
                } else if (!u.captured) {
                    slot.role = .cam_pan;
                } else {
                    t.pending_tap = p;
                }
            },
            .moved => {
                const f = t.findFinger(id) orelse return;
                const prev = f.cur;
                f.cur = p;
                if (f.role == .stick) {
                    const max_r: f32 = 58;
                    const d = p.sub(t.stick_center);
                    const len = d.len();
                    if (len > max_r) {
                        t.stick_pos = t.stick_center.add(d.mul(max_r / len));
                    } else t.stick_pos = p;
                    t.stick_dir = if (len > 8) d.mul(1.0 / len) else .{};
                } else if (f.role == .skill or f.role == .blink) {
                    const lay = Layout.compute(u);
                    t.aim_cancel = hitCircle(lay.cancel_btn, p);
                    const d = p.sub(f.start);
                    const len = d.len();
                    const clamp_r: f32 = 52;
                    t.aim_screen = if (len > clamp_r) d.mul(clamp_r / len) else d;
                    if (len > 14) {
                        t.aim_dragging = true;
                        // Screen +y is down, world +y is up (and flipped for side 1).
                        const world_d: Vec2 = .{ .x = d.x, .y = -d.y };
                        t.aim_dir = world_d.norm().mul(view.turnSign());
                    }
                } else if (f.role == .cam_pan) {
                    t.pan_delta = t.pan_delta.add(p.sub(prev));
                }
            },
            .ended, .cancelled => {
                const f = t.findFinger(id) orelse return;
                if (f.role == .stick) {
                    t.stick_on = false;
                    t.stick_dir = .{};
                } else if (f.role == .skill or f.role == .blink) {
                    if (phase == .ended and !t.aim_cancel) {
                        t.release_aim = .{ .slot = if (f.role == .blink) 4 else f.slot, .dir = t.aim_dir, .dragged = t.aim_dragging };
                    }
                    t.aim_slot = null;
                    t.aim_dragging = false;
                    t.aim_cancel = false;
                    t.aim_screen = .{};
                } else if (f.role == .cam_pan) {
                    if (phase == .ended and p.sub(f.start).len() < 10) t.pending_tap = p;
                } else if (f.role == .ui) {
                    t.atk_down = false;
                }
                f.active = false;
            },
        }
    }

    pub fn applyMatch(t: *Touch, g: *Game, cam: *view.Camera, u: *Ui, dt: f32) void {
        const p = g.player;
        const pos = g.w.get(p, .pos).?.p;
        const lay = Layout.compute(u);

        // Minimap drag moves camera.
        for (&t.fingers) |*f| if (f.active and f.role == .minimap) {
            if (hud_mod.Hud.mapPickAt(u, f.cur)) |mp| {
                cam.locked = false;
                cam.at = mp;
            }
        };
        // Right-side blank area drag pans camera.
        if (t.pan_delta.len() > 0.5) {
            cam.locked = false;
            const s = view.turnSign() * 30.0;
            cam.at.x = std.math.clamp(cam.at.x - t.pan_delta.x * s, 0, game.map.wf);
            cam.at.y = std.math.clamp(cam.at.y + t.pan_delta.y * s, 0, game.map.hf);
        }
        t.pan_delta = .{};

        // Virtual joystick -> throttled move / stop commands.
        t.move_cd = @max(0, t.move_cd - dt);
        if (t.stick_on and t.stick_dir.len() > 0.05) {
            const world_dir: Vec2 = .{ .x = t.stick_dir.x * view.turnSign(), .y = -t.stick_dir.y * view.turnSign() };
            if (t.move_cd <= 0) {
                g.command(p, .{ .move = pos.add(world_dir.mul(220)) });
                t.move_cd = 0.066;
            }
            t.was_moving = true;
        } else if (t.was_moving) {
            g.command(p, .stop);
            t.was_moving = false;
        }

        // Skill release -> cast toward dragged vector or auto-target.
        if (t.release_aim) |rel| {
            t.release_aim = null;
            const dir = if (rel.dragged) rel.dir else autoAimDir(g, p, pos);
            if (rel.slot == 4) {
                g.command(p, .{ .blink = pos.add(dir.mul(450)) });
            } else {
                const hero = g.w.get(p, .hero).?;
                const rng = data.hero(hero.kind).abilities[rel.slot].range;
                g.command(p, .{ .cast = .{ .slot = rel.slot, .at = pos.add(dir.mul(@max(rng * 0.75, 250))) } });
            }
        }

        // Direct action buttons when tapped.
        if (t.pending_tap) |tap| {
            if (hitCircle(lay.atk, tap)) {
                g.command(p, .{ .attack_move = pos });
                t.pending_tap = null;
            } else if (hitCircle(lay.recall, tap)) {
                g.command(p, .recall);
                t.pending_tap = null;
            }
        }
    }

    pub fn drawOverlay(t: *const Touch, u: *Ui, g: *Game, shop_open: *bool, cam: *view.Camera) void {
        const lay = Layout.compute(u);
        const rim = ui_mod.rgba(style.ui.bark_hi, 1);
        const slot_bg = ui_mod.rgba(style.ui.slot, 0.85);
        const leaf = ui_mod.rgba(style.ui.sprout, 1);

        const hero = g.w.get(g.player, .hero).?;
        const d = data.hero(hero.kind);

        // Quick toggles under the top-left minimap.
        if (u.button(lay.shop_btn)) shop_open.* = !shop_open.*;
        u.slab(lay.shop_btn, if (shop_open.*) 1 else 0);
        if (game.shop.canShop(g, g.player)) u.round(lay.shop_btn, 4, @splat(0), leaf, 1.2);
        u.print(lay.shop_btn.x + lay.shop_btn.w / 2, lay.shop_btn.y + 18, 13, .center, ui_mod.rgba(style.ui.honey, 1), "商店 ●{d:.0}", .{@floor(hero.gold)});

        if (u.button(lay.lock_btn)) cam.locked = !cam.locked;
        u.slab(lay.lock_btn, if (cam.locked) 1 else 0);
        u.label(lay.lock_btn.x + lay.lock_btn.w / 2, lay.lock_btn.y + 18, 13, .center, ui_mod.rgba(style.ui.text, 1), if (cam.locked) "锁定" else "自由");

        // Virtual joystick visual.
        if (t.stick_on) {
            u.round(.{ .x = t.stick_center.x - 58, .y = t.stick_center.y - 58, .w = 116, .h = 116 }, 58, slot_bg, rim, 2);
            u.round(.{ .x = t.stick_pos.x - 24, .y = t.stick_pos.y - 24, .w = 48, .h = 48 }, 24, leaf, rim, 1.5);
        } else {
            const bx = 96 + u.safe_left;
            const by = u.h - 96 - u.safe_bottom;
            u.round(.{ .x = bx - 48, .y = by - 48, .w = 96, .h = 96 }, 48, ui_mod.rgba(style.ui.slot, 0.52), ui_mod.rgba(style.ui.bark_hi, 0.75), 1.8);
        }

        // Right-hand combat wheel.
        u.round(lay.atk, lay.atk.w / 2, slot_bg, if (t.atk_down) leaf else rim, if (t.atk_down) 2.8 else 2);
        u.label(lay.atk.x + lay.atk.w / 2, lay.atk.y + lay.atk.h / 2, 20, .center, ui_mod.rgba(style.ui.text, 1), "攻");
        for (0..4) |i| {
            const r = lay.skills[i];
            const a = &d.abilities[i];
            const can = game.abilities.ready(hero, @intCast(i));
            const lit: f32 = if (hero.rank[i] == 0) 0.15 else if (can) 1 else 0.45;
            const active_aim = t.aim_slot == @as(u8, @intCast(i));
            u.icon(r, r.w / 2, icons.ability(a.style), a.color, lit, if (active_aim) leaf else rim);
            if (hero.cd[i] > 0) {
                u.sweep(r, r.w / 2, hero.cd[i] / hero.cd_max[i]);
                u.shadowed(r.x + r.w / 2, r.y + r.h / 2, 16, .center, ui_mod.rgba(style.ui.text, 1), "{d:.0}", .{hero.cd[i]});
            }
            if (active_aim and t.aim_dragging) {
                const cx = r.x + r.w * 0.5;
                const cy = r.y + r.h * 0.5;
                const knob = Vec2{ .x = cx + t.aim_screen.x, .y = cy + t.aim_screen.y };
                u.round(.{ .x = knob.x - 10, .y = knob.y - 10, .w = 20, .h = 20 }, 10, if (t.aim_cancel) ui_mod.rgba(style.ui.bad, 0.9) else leaf, rim, 1.5);
            }
            if (game.abilities.canLevel(hero, @intCast(i))) {
                const lb: Rect = .{ .x = r.x - 12, .y = r.y - 12, .w = 30, .h = 26 };
                u.round(lb, 4, leaf, ui_mod.rgba(style.ui.text, 1), 1);
                u.label(lb.x + 15, lb.y + 13, 16, .center, ui_mod.rgba(style.ink, 1), "+");
                if (u.button(lb)) g.command(g.player, .{ .level = @intCast(i) });
            }
        }
        u.icon(lay.blink, lay.blink.w / 2, icons.blink, style.ui.sprout, if (hero.blink_cd > 0) 0.3 else 1, if (t.aim_slot == 4) leaf else rim);
        if (hero.blink_cd > 0) {
            u.sweep(lay.blink, lay.blink.w / 2, hero.blink_cd / 180);
            u.shadowed(lay.blink.x + lay.blink.w / 2, lay.blink.y + lay.blink.h / 2, 14, .center, ui_mod.rgba(style.ui.text, 1), "{d:.0}", .{hero.blink_cd});
        }
        u.round(lay.recall, lay.recall.w / 2, slot_bg, rim, 1.5);
        u.label(lay.recall.x + lay.recall.w / 2, lay.recall.y + lay.recall.h / 2, 14, .center, ui_mod.rgba(style.ui.text, 1), "回");

        // Skill cancel zone when dragging any skill or blink.
        if (t.aim_slot != null) {
            const bad = ui_mod.rgba(style.ui.bad, 1);
            const bg = ui_mod.rgba(style.ui.bad, if (t.aim_cancel) 0.65 else 0.25);
            u.round(lay.cancel_btn, lay.cancel_btn.w / 2, bg, bad, if (t.aim_cancel) 2.5 else 1.5);
            u.label(lay.cancel_btn.x + lay.cancel_btn.w / 2, lay.cancel_btn.y + lay.cancel_btn.h / 2, 13, .center, ui_mod.rgba(style.ui.text, 1), "取消");
        }
    }

    fn allocFinger(t: *Touch) ?*Finger {
        for (&t.fingers) |*f| if (!f.active) return f;
        return null;
    }
    fn findFinger(t: *Touch, id: u64) ?*Finger {
        for (&t.fingers) |*f| if (f.active and f.id == id) return f;
        return null;
    }
};

fn hitCircle(r: Rect, p: Vec2) bool {
    const cx = r.x + r.w * 0.5;
    const cy = r.y + r.h * 0.5;
    const rad = r.w * 0.52;
    return (p.x - cx) * (p.x - cx) + (p.y - cy) * (p.y - cy) <= rad * rad;
}

fn hitSkill(lay: Layout, p: Vec2) ?u8 {
    for (0..4) |i| if (hitCircle(lay.skills[i], p)) return @intCast(i);
    return null;
}

fn autoAimDir(g: *Game, player: game.Entity, pos: Vec2) Vec2 {
    var best_d: f32 = 1200 * 1200;
    var best_dir: ?Vec2 = null;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |row| {
        if (!g.aimable(row.e, @import("view_state.zig").side)) continue;
        const d = row.get(.pos).p.sub(pos);
        const l2 = d.dot(d);
        if (l2 > 1 and l2 < best_d) {
            best_d = l2;
            best_dir = d.norm();
        }
    }
    if (best_dir) |d| return d;
    if (g.w.get(player, .pos)) |ps| return .{ .x = @cos(ps.face), .y = @sin(ps.face) };
    return .{ .x = 1, .y = 0 };
}

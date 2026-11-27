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

const Role = enum { ui, stick, skill, blink, minimap };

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

    pub fn compute(u: *const Ui) Layout {
        const sr = u.safe_right;
        const sb = u.safe_bottom;
        const rx = u.w - 30 - sr;
        const by = u.h - 28 - sb;
        const atk_r: Rect = .{ .x = rx - 94, .y = by - 94, .w = 94, .h = 94 };
        // Arc around the attack button: Q, W, E, R.
        const offsets = [4][2]f32{
            .{ -175, -64 },
            .{ -152, -138 },
            .{ -92, -186 },
            .{ -18, -196 },
        };
        var sk: [4]Rect = undefined;
        for (0..4) |i| {
            const s: f32 = if (i == 3) 68 else 60;
            sk[i] = .{ .x = rx + offsets[i][0] - s * 0.5, .y = by + offsets[i][1] - s * 0.5, .w = s, .h = s };
        }
        return .{
            .atk = atk_r,
            .skills = sk,
            .blink = .{ .x = rx - 235, .y = by - 58, .w = 50, .h = 50 },
            .recall = .{ .x = rx - 295, .y = by - 58, .w = 50, .h = 50 },
            .shop_btn = .{ .x = 16 + u.safe_left, .y = 66, .w = 72, .h = 34 },
            .lock_btn = .{ .x = rx - 72, .y = 66, .w = 72, .h = 34 },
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
    aim_dragging: bool = false,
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
                } else if (hitSkill(lay, p)) |si| {
                    slot.role = .skill;
                    slot.slot = si;
                    t.aim_slot = si;
                    t.aim_dragging = false;
                } else if (hitCircle(lay.atk, p) or hitCircle(lay.recall, p) or lay.shop_btn.has(p.x, p.y) or lay.lock_btn.has(p.x, p.y)) {
                    t.pending_tap = p;
                } else if (p.x < u.w * 0.45 and !u.captured) {
                    slot.role = .stick;
                    t.stick_on = true;
                    t.stick_center = p;
                    t.stick_pos = p;
                    t.stick_dir = .{};
                } else {
                    t.pending_tap = p;
                }
            },
            .moved => {
                const f = t.findFinger(id) orelse return;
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
                    const d = p.sub(f.start);
                    if (d.len() > 14) {
                        t.aim_dragging = true;
                        // Screen +y is down, world +y is up (and flipped for side 1).
                        const world_d: Vec2 = .{ .x = d.x, .y = -d.y };
                        t.aim_dir = world_d.norm().mul(view.turnSign());
                    }
                }
            },
            .ended, .cancelled => {
                const f = t.findFinger(id) orelse return;
                if (f.role == .stick) {
                    t.stick_on = false;
                    t.stick_dir = .{};
                } else if (f.role == .skill or f.role == .blink) {
                    if (phase == .ended) t.release_aim = .{ .slot = if (f.role == .blink) 4 else f.slot, .dir = t.aim_dir, .dragged = t.aim_dragging };
                    t.aim_slot = null;
                    t.aim_dragging = false;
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

        // Quick top toggles for touch.
        if (u.button(lay.shop_btn)) shop_open.* = !shop_open.*;
        u.slab(lay.shop_btn, if (shop_open.*) 1 else 0);
        u.label(lay.shop_btn.x + lay.shop_btn.w / 2, lay.shop_btn.y + 17, 13, .center, ui_mod.rgba(style.ui.text, 1), "商店");

        if (u.button(lay.lock_btn)) cam.locked = !cam.locked;
        u.slab(lay.lock_btn, if (cam.locked) 1 else 0);
        u.label(lay.lock_btn.x + lay.lock_btn.w / 2, lay.lock_btn.y + 17, 13, .center, ui_mod.rgba(style.ui.text, 1), if (cam.locked) "锁定" else "自由");

        // Virtual joystick visual.
        if (t.stick_on) {
            u.round(.{ .x = t.stick_center.x - 58, .y = t.stick_center.y - 58, .w = 116, .h = 116 }, 58, slot_bg, rim, 2);
            u.round(.{ .x = t.stick_pos.x - 24, .y = t.stick_pos.y - 24, .w = 48, .h = 48 }, 24, leaf, rim, 1.5);
        } else {
            const bx = 96 + u.safe_left;
            const by = u.h - 96 - u.safe_bottom;
            u.round(.{ .x = bx - 48, .y = by - 48, .w = 96, .h = 96 }, 48, ui_mod.rgba(style.ui.slot, 0.35), ui_mod.rgba(style.ui.bark, 0.5), 1.5);
        }

        // Right-hand combat wheel.
        const hero = g.w.get(g.player, .hero).?;
        const d = data.hero(hero.kind);
        u.round(lay.atk, lay.atk.w / 2, slot_bg, rim, 2);
        u.label(lay.atk.x + lay.atk.w / 2, lay.atk.y + lay.atk.h / 2, 20, .center, ui_mod.rgba(style.ui.text, 1), "攻");
        for (0..4) |i| {
            const r = lay.skills[i];
            const a = &d.abilities[i];
            const can = game.abilities.ready(hero, @intCast(i));
            const lit: f32 = if (hero.rank[i] == 0) 0.15 else if (can) 1 else 0.45;
            u.icon(r, r.w / 2, icons.ability(a.style), a.color, lit, if (t.aim_slot == @as(u8, @intCast(i))) leaf else rim);
            if (hero.cd[i] > 0) {
                u.sweep(r, r.w / 2, hero.cd[i] / hero.cd_max[i]);
                u.shadowed(r.x + r.w / 2, r.y + r.h / 2, 16, .center, ui_mod.rgba(style.ui.text, 1), "{d:.0}", .{hero.cd[i]});
            }
            if (game.abilities.canLevel(hero, @intCast(i))) {
                const lb: Rect = .{ .x = r.x + r.w / 2 - 14, .y = r.y - 24, .w = 28, .h = 20 };
                u.round(lb, 4, leaf, ui_mod.rgba(style.ui.text, 1), 1);
                u.label(lb.x + 14, lb.y + 10, 15, .center, ui_mod.rgba(style.ink, 1), "+");
                if (u.button(lb)) g.command(g.player, .{ .level = @intCast(i) });
            }
        }
        u.icon(lay.blink, lay.blink.w / 2, icons.blink, style.ui.sprout, if (hero.blink_cd > 0) 0.3 else 1, rim);
        u.round(lay.recall, lay.recall.w / 2, slot_bg, rim, 1.5);
        u.label(lay.recall.x + lay.recall.w / 2, lay.recall.y + lay.recall.h / 2, 14, .center, ui_mod.rgba(style.ui.text, 1), "回");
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
        if (!g.aimable(row.e, view.side)) continue;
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

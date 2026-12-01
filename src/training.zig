//! Training ground: three dummies on an empty lane, instant resets. Toggled from its own panel or Z X C V.
const std = @import("std");
const c = @import("c");
const math = @import("math");
const game = @import("sim/game.zig");
const combat = @import("sim/combat.zig");
const style = @import("style.zig");
const ui_mod = @import("ui.zig");
const hud_kits = @import("hud_kits.zig");
const is_ios = @import("platform.zig").is_ios;
const Vec2 = math.Vec2;
/// Points written in the 106-unit layout frame (map centre 53,53) -> simulation units.
fn layoutPoint(x: f32, y: f32) Vec2 {
    const k: f32 = 14000.0 / 106.0;
    return .{ .x = x * k, .y = y * k };
}
const Game = game.Game;

/// Clear stretch of lane between two towers.
pub const arena: Vec2 = layoutPoint(39, 39);
const homes = [_]Vec2{ arena.add(.{ .x = 260, .y = 260 }), arena.add(.{ .x = 470, .y = 250 }), arena.add(.{ .x = 250, .y = 470 }) };

pub const Training = struct {
    free: bool = true, // no cooldowns, full mana
    fight: bool = false, // dummies swing back (feeds the cracks)
    down: [homes.len]f32 = @splat(0),

    pub fn start(t: *Training, g: *Game) void {
        const h = g.w.get(g.player, .hero).?;
        while (h.level < game.data.max_level) g.giveXp(g.player, game.data.xpForNext(h.level));
        for (0..5) |_| for (0..4) |i| g.command(g.player, .{ .level = @intCast(3 - i) });
        h.gold = 20000;
        // Towers stay as scenery.
        var q = g.w.query(&.{ .tower, .stats });
        while (q.next()) |r| r.get(.stats).range = 0;
        t.reset(g);
    }

    pub fn reset(t: *Training, g: *Game) void {
        const h = g.w.get(g.player, .hero).?;
        h.kit = .{};
        h.cd = @splat(0);
        revive(g, g.player, arena, 0);
        for (g.heroes[1][0..homes.len], homes) |e, p| revive(g, e, p, std.math.pi);
        for (g.heroes[1][homes.len..], 0..) |e, i| g.teleport(e, .{ .x = 13000 - 300 * @as(f32, @floatFromInt(i)), .y = 13500 });
        for (g.heroes[0][1..], 0..) |e, i| g.teleport(e, .{ .x = 1000 + 300 * @as(f32, @floatFromInt(i)), .y = 500 });
        t.down = @splat(0);
    }

    fn revive(g: *Game, e: game.Entity, p: Vec2, face: f32) void {
        g.w.get(e, .unit).?.alive = true;
        g.w.get(e, .buffs).?.* = .{};
        const hp = g.w.get(e, .health).?;
        hp.hp = hp.max;
        g.w.get(e, .hero).?.mp = g.w.get(e, .stats).?.mp;
        g.teleport(e, p);
        g.w.get(e, .pos).?.face = face;
    }

    /// Runs once per frame before the simulation advances.
    pub fn update(t: *Training, g: *Game, dt: f32) void {
        const h = g.w.get(g.player, .hero).?;
        if (t.free and h.cast.slot > 3) {
            h.cd = @splat(0);
            h.blink_cd = 0;
            h.mp = g.w.get(g.player, .stats).?.mp;
        }
        if (!g.w.get(g.player, .unit).?.alive) h.respawn = @min(h.respawn, 1);
        for (g.heroes[1][0..homes.len], homes, &t.down) |e, p, *d| {
            const at = g.w.get(e, .attack).?;
            if (!t.fight) at.cd = 1e6 else if (at.cd > 1e3) at.cd = 0;
            const u = g.w.get(e, .unit).?;
            const hp = g.w.get(e, .health).?;
            if (!u.alive) {
                d.* += dt;
                if (d.* > 1.5) {
                    revive(g, e, p, std.math.pi);
                    d.* = 0;
                }
                continue;
            }
            const o = g.w.get(e, .order).?;
            if (t.fight and g.aliveUnit(g.player) != null and g.w.get(e, .pos).?.p.dist(g.w.get(g.player, .pos).?.p) <= combat.reach(g, e, g.player)) {
                if (o.kind != .attack) g.command(e, .{ .attack = g.player });
            } else if (o.kind == .attack) {
                g.command(e, .stop);
            }
            // Left alone, a dummy heals and walks back to its mark.
            if (g.time - hp.last_hit > 2.5) {
                hp.hp = @min(hp.max, hp.hp + hp.max * dt);
                const m = g.w.get(e, .mover).?;
                if (g.w.get(e, .pos).?.p.dist(p) > 40 and !m.moving) g.command(e, .{ .move = p });
            }
        }
    }

    pub fn switchTo(t: *Training, g: *Game, anims: anytype, store: anytype, kind: game.data.HeroKind) void {
        _ = t;
        g.switchHero(g.player, kind);
        anims.get(g.player).* = .{};
        store.slot(g.player).* = .{};
    }

    const keys = [_]c_int{ 'Z', 'X', 'C', 'V' };

    /// Panel under the top-left corner. `pressed` is this frame's key edge table.
    /// Returns a hero kind if the player picked another hero to switch to.
    pub fn panel(t: *Training, u: *ui_mod.Ui, g: *Game, pressed: []const bool) ?game.data.HeroKind {
        const h = g.w.get(g.player, .hero).?;
        const r: ui_mod.Rect = if (is_ios)
            .{ .x = 12 + u.safe_left + 188, .y = 12 + u.safe_top, .w = 186, .h = 192 }
        else
            .{ .x = 10, .y = 28, .w = 204, .h = 192 };
        u.panel(r);
        u.label(r.x + 14, r.y + 18, 14, .left, ui_mod.rgba(style.ui.sprout, 1), "训练场");
        const rows = [_]struct { key: []const u8, name: []const u8, on: ?bool }{
            .{ .key = "Z", .name = "无冷却 · 无消耗", .on = t.free },
            .{ .key = "X", .name = "木桩还手", .on = t.fight },
            .{ .key = "C", .name = hud_kits.trainChargeLabel(h.kind), .on = null },
            .{ .key = "V", .name = "重置场地", .on = null },
        };
        for (rows, 0..) |row, i| {
            const b: ui_mod.Rect = .{ .x = r.x + 10, .y = r.y + 32 + @as(f32, @floatFromInt(i)) * 24, .w = r.w - 20, .h = 21 };
            if (u.hover(b)) u.round(b, 4, ui_mod.rgba(style.ui.moss, 0.5), @splat(0), 0);
            if (!is_ios) u.label(b.x + 8, b.y + 10.5, 12, .left, ui_mod.rgba(style.ui.sprout, 1), row.key);
            u.label(b.x + (if (is_ios) @as(f32, 8) else 28), b.y + 10.5, 12, .left, ui_mod.rgba(style.ui.text, 1), row.name);
            if (row.on) |on| u.label(b.x + b.w - 8, b.y + 10.5, 12, .right, ui_mod.rgba(if (on) style.ui.good else style.ui.dim, 1), if (on) "开" else "关");
            if (!u.button(b) and !pressed[@intCast(keys[i])]) continue;
            switch (i) {
                0 => t.free = !t.free,
                1 => t.fight = !t.fight,
                2 => hud_kits.trainCharge(h, g.w.get(g.player, .health).?.max),
                else => t.reset(g),
            }
        }
        var picked: ?game.data.HeroKind = null;
        const kinds = std.enums.values(game.data.HeroKind);
        const cols: usize = 6;
        const gap: f32 = 4;
        const bw = (r.w - 20 - gap * @as(f32, @floatFromInt(cols - 1))) / @as(f32, @floatFromInt(cols));
        for (kinds, 0..) |k, i| {
            const col = i % cols;
            const row = i / cols;
            const b: ui_mod.Rect = .{ .x = r.x + 10 + @as(f32, @floatFromInt(col)) * (bw + gap), .y = r.y + 132 + @as(f32, @floatFromInt(row)) * 26, .w = bw, .h = 22 };
            const cur = h.kind == k;
            const bg = ui_mod.rgba(if (cur) style.ui.moss else style.ui.slot, if (cur or u.hover(b)) 0.85 else 0.55);
            const rim = ui_mod.rgba(if (cur) style.ui.sprout else style.ui.bark, 1);
            u.round(b, 4, bg, rim, if (cur) 1.5 else 1);
            u.label(b.x + b.w / 2, b.y + b.h / 2, 12, .center, ui_mod.rgba(style.ui.text, 1), game.data.hero(k).name);
            if (!cur and u.button(b)) picked = k;
        }
        return picked;
    }
};

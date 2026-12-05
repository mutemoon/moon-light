//! Training ground: three dummies on an empty lane, instant resets, DPS tracker, and 160-hero/dummy picker.
const std = @import("std");
const c = @import("c");
const math = @import("math");
const game = @import("sim/game.zig");
const combat = @import("sim/combat.zig");
const style = @import("style.zig");
const ui_mod = @import("ui.zig");
const hud_kits = @import("hud_kits.zig");
const hero_select = @import("hero_select.zig");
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
    page: usize = 0,
    picker: hero_select.PickerState = .{},
    pick_target: Target = .player,
    prev_hp: [homes.len]f32 = @splat(0),
    dps_sum: f32 = 0,
    dps_t: f32 = 0,
    dps: f32 = 0,
    last_hit: f32 = 0,

    pub const Target = enum { player, dummy };
    pub const Choice = struct { target: Target, kind: game.data.HeroKind };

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
        for (g.heroes[1][0..homes.len], homes, 0..) |e, p, i| {
            revive(g, e, p, std.math.pi);
            t.prev_hp[i] = g.w.get(e, .health).?.hp;
        }
        for (g.heroes[1][homes.len..], 0..) |e, i| g.teleport(e, .{ .x = 13000 - 300 * @as(f32, @floatFromInt(i)), .y = 13500 });
        for (g.heroes[0][1..], 0..) |e, i| g.teleport(e, .{ .x = 1000 + 300 * @as(f32, @floatFromInt(i)), .y = 500 });
        t.down = @splat(0);
        t.dps_sum = 0;
        t.dps_t = 0;
        t.dps = 0;
        t.last_hit = 0;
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
        t.picker.blink += dt;
        const h = g.w.get(g.player, .hero).?;
        if (t.free and h.cast.slot > 3) {
            h.cd = @splat(0);
            h.blink_cd = 0;
            h.mp = g.w.get(g.player, .stats).?.mp;
        }
        if (!g.w.get(g.player, .unit).?.alive) h.respawn = @min(h.respawn, 1);

        var frame_dmg: f32 = 0;
        for (g.heroes[1][0..homes.len], homes, &t.down, &t.prev_hp) |e, p, *d, *php| {
            const at = g.w.get(e, .attack).?;
            if (!t.fight) at.cd = 1e6 else if (at.cd > 1e3) at.cd = 0;
            const u = g.w.get(e, .unit).?;
            const hp = g.w.get(e, .health).?;
            if (!u.alive) {
                if (php.* > 0) frame_dmg += php.*;
                php.* = 0;
                d.* += dt;
                if (d.* > 1.5) {
                    revive(g, e, p, std.math.pi);
                    php.* = hp.hp;
                    d.* = 0;
                }
                continue;
            }
            if (hp.hp < php.* - 0.5) frame_dmg += php.* - hp.hp;
            php.* = hp.hp;

            const o = g.w.get(e, .order).?;
            if (t.fight and g.aliveUnit(g.player) != null and g.w.get(e, .pos).?.p.dist(g.w.get(g.player, .pos).?.p) <= combat.reach(g, e, g.player)) {
                if (o.kind != .attack) g.command(e, .{ .attack = g.player });
            } else if (o.kind == .attack) {
                g.command(e, .stop);
            }
            // Left alone, a dummy heals and walks back to its mark.
            if (g.time - hp.last_hit > 2.5) {
                hp.hp = @min(hp.max, hp.hp + hp.max * dt);
                php.* = hp.hp;
                const m = g.w.get(e, .mover).?;
                if (g.w.get(e, .pos).?.p.dist(p) > 40 and !m.moving) g.command(e, .{ .move = p });
            }
        }
        if (frame_dmg > 0) {
            t.last_hit = frame_dmg;
            t.dps_sum += frame_dmg;
            t.dps_t = if (t.dps_t <= 0) dt else t.dps_t + dt;
            t.dps = t.dps_sum / @max(t.dps_t, 0.25);
        } else if (t.dps_t > 0) {
            t.dps_t += dt;
            if (t.dps_t > 3.0) {
                t.dps_sum = 0;
                t.dps_t = 0;
                t.dps = 0;
            } else {
                t.dps = t.dps_sum / @max(t.dps_t, 0.25);
            }
        }
    }

    pub fn switchTo(t: *Training, g: *Game, anims: anytype, store: anytype, kind: game.data.HeroKind) void {
        _ = t;
        g.switchHero(g.player, kind);
        anims.get(g.player).* = .{};
        store.slot(g.player).* = .{};
    }

    pub fn switchDummy(t: *Training, g: *Game, anims: anytype, store: anytype, kind: game.data.HeroKind) void {
        for (g.heroes[1][0..homes.len], homes, 0..) |e, p, i| {
            g.switchHero(e, kind);
            const dh = g.w.get(e, .hero).?;
            while (dh.level < game.data.max_level) g.giveXp(e, game.data.xpForNext(dh.level));
            for (0..5) |_| for (0..4) |s| g.command(e, .{ .level = @intCast(3 - s) });
            revive(g, e, p, std.math.pi);
            anims.get(e).* = .{};
            store.slot(e).* = .{};
            t.prev_hp[i] = g.w.get(e, .health).?.hp;
        }
        t.down = @splat(0);
    }

    pub fn applyChoice(t: *Training, g: *Game, anims: anytype, store: anytype, choice: Choice) void {
        switch (choice.target) {
            .player => t.switchTo(g, anims, store, choice.kind),
            .dummy => t.switchDummy(g, anims, store, choice.kind),
        }
    }

    const keys = [_]c_int{ 'Z', 'X', 'C', 'V' };

    /// Panel under the top-left corner. Returns a hero/dummy switch choice if picked.
    pub fn panel(
        t: *Training,
        u: *ui_mod.Ui,
        g: *Game,
        pressed: []const bool,
        chars: []const u21,
        backspace: bool,
        esc: bool,
        scroll: f32,
    ) ?Choice {
        const h = g.w.get(g.player, .hero).?;
        const dummy_h = g.w.get(g.heroes[1][0], .hero).?;
        const block_hotkeys = t.picker.focused or t.picker.drawer_open;

        if (t.picker.drawer_open) {
            t.picker.handleTyping(chars, backspace, esc);
        } else if (!is_ios and pressed[@intCast('H')]) {
            t.pick_target = .player;
            t.picker.drawer_open = true;
        }

        const r: ui_mod.Rect = if (is_ios)
            .{ .x = 12 + u.safe_left + 188, .y = 12 + u.safe_top, .w = 204, .h = 248 }
        else
            .{ .x = 10, .y = 28, .w = 224, .h = 248 };
        u.panel(r);
        u.label(r.x + 14, r.y + 18, 14, .left, ui_mod.rgba(style.ui.sprout, 1), "训练场");
        const st_mp = g.w.get(g.player, .stats).?.mp;

        const rows = [_]struct { key: []const u8, name: []const u8, on: ?bool }{
            .{ .key = "Z", .name = "无冷却 · 无消耗", .on = t.free },
            .{ .key = "X", .name = "木桩还手", .on = t.fight },
            .{ .key = "C", .name = hud_kits.trainChargeLabel(h.kind), .on = null },
            .{ .key = "V", .name = "重置场地", .on = null },
        };
        for (rows, 0..) |row, i| {
            const b: ui_mod.Rect = .{ .x = r.x + 10, .y = r.y + 32 + @as(f32, @floatFromInt(i)) * 23, .w = r.w - 20, .h = 20 };
            if (u.hover(b)) u.round(b, 4, ui_mod.rgba(style.ui.moss, 0.5), @splat(0), 0);
            if (!is_ios) u.label(b.x + 8, b.y + 10, 12, .left, ui_mod.rgba(style.ui.sprout, 1), row.key);
            u.label(b.x + (if (is_ios) @as(f32, 8) else 28), b.y + 10, 12, .left, ui_mod.rgba(style.ui.text, 1), row.name);
            if (row.on) |on| u.label(b.x + b.w - 8, b.y + 10, 12, .right, ui_mod.rgba(if (on) style.ui.good else style.ui.dim, 1), if (on) "开" else "关");
            if (!u.button(b) and (block_hotkeys or !pressed[@intCast(keys[i])])) continue;
            switch (i) {
                0 => t.free = !t.free,
                1 => t.fight = !t.fight,
                2 => hud_kits.trainCharge(h, g.w.get(g.player, .health).?.max, st_mp),
                else => t.reset(g),
            }
        }

        // Live DPS readout
        u.print(r.x + 14, r.y + 132, 11, .left, ui_mod.rgba(style.ui.dim, 1), "秒伤 {d:.0} · 单次 {d:.0}", .{ t.dps, t.last_hit });

        // Hero & Dummy 160-hero modal launchers
        const half_w = (r.w - 26) * 0.5;
        const p_btn: ui_mod.Rect = .{ .x = r.x + 10, .y = r.y + 148, .w = half_w, .h = 24 };
        const d_btn: ui_mod.Rect = .{ .x = r.x + 16 + half_w, .y = r.y + 148, .w = half_w, .h = 24 };
        inline for (.{
            .{ p_btn, "己: ", game.data.hero(h.kind).name, Target.player },
            .{ d_btn, "靶: ", game.data.hero(dummy_h.kind).name, Target.dummy },
        }) |item| {
            const br = item[0];
            const active = t.picker.drawer_open and t.pick_target == item[3];
            u.round(br, 4, ui_mod.rgba(if (active or u.hover(br)) style.ui.moss else style.ui.slot, 0.85), ui_mod.rgba(if (active) style.ui.sprout else style.ui.bark, 1), 1);
            u.print(br.x + br.w * 0.5, br.y + 12, 11, .center, ui_mod.rgba(style.ui.text, 1), "{s}{s}", .{ item[1], item[2] });
            if (u.button(br)) {
                if (t.picker.drawer_open and t.pick_target == item[3]) {
                    t.picker.drawer_open = false;
                } else {
                    t.pick_target = item[3];
                    t.picker.drawer_open = true;
                }
            }
        }

        // Compact quick-switch grid (8 per page)
        var picked: ?Choice = null;
        const kinds = std.enums.values(game.data.HeroKind);
        const per_page: usize = 8;
        const pages = (kinds.len + per_page - 1) / per_page;
        if (t.page >= pages) t.page = 0;
        const pg_start = t.page * per_page;
        const pg_end = @min(pg_start + per_page, kinds.len);
        const cols: usize = 4;
        const gap: f32 = 4;
        const bw = (r.w - 20 - gap * @as(f32, @floatFromInt(cols - 1))) / @as(f32, @floatFromInt(cols));
        for (kinds[pg_start..pg_end], 0..) |k, i| {
            const col = i % cols;
            const row = i / cols;
            const b: ui_mod.Rect = .{ .x = r.x + 10 + @as(f32, @floatFromInt(col)) * (bw + gap), .y = r.y + 180 + @as(f32, @floatFromInt(row)) * 28, .w = bw, .h = 24 };
            const cur = h.kind == k;
            const bg = ui_mod.rgba(if (cur) style.ui.moss else style.ui.slot, if (cur or u.hover(b)) 0.85 else 0.55);
            const rim = ui_mod.rgba(if (cur) style.ui.sprout else style.ui.bark, 1);
            u.round(b, 4, bg, rim, if (cur) 1.5 else 1);
            u.label(b.x + b.w / 2, b.y + b.h / 2, 11, .center, ui_mod.rgba(style.ui.text, 1), game.data.hero(k).name);
            if (!cur and u.button(b)) picked = .{ .target = .player, .kind = k };
        }
        if (pages > 1) {
            const pb: ui_mod.Rect = .{ .x = r.x + r.w - 58, .y = r.y + 10, .w = 22, .h = 16 };
            const nb: ui_mod.Rect = .{ .x = r.x + r.w - 32, .y = r.y + 10, .w = 22, .h = 16 };
            u.round(pb, 3, ui_mod.rgba(style.ui.slot, 0.7), ui_mod.rgba(style.ui.bark, 1), 1);
            u.round(nb, 3, ui_mod.rgba(style.ui.slot, 0.7), ui_mod.rgba(style.ui.bark, 1), 1);
            u.label(pb.x + 11, pb.y + 8, 11, .center, ui_mod.rgba(style.ui.text, 1), "<");
            u.label(nb.x + 11, nb.y + 8, 11, .center, ui_mod.rgba(style.ui.text, 1), ">");
            if (u.button(pb)) t.page = if (t.page > 0) t.page - 1 else pages - 1;
            if (u.button(nb)) t.page = (t.page + 1) % pages;
        }

        if (t.picker.drawer_open) {
            const cur = if (t.pick_target == .player) h.kind else dummy_h.kind;
            const title = if (t.pick_target == .player) "切换己方英雄 (160)" else "切换木桩英雄 (160)";
            if (t.picker.drawGridModal(u, title, cur, scroll)) |k| {
                picked = .{ .target = t.pick_target, .kind = k };
            }
        }
        return picked;
    }
};
